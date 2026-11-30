#include "taskbar_icon.h"

#include <string>

#ifdef MISCORD_TOPLEVEL_ICON
#include <dlfcn.h>
#include <gdk/gdkwayland.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>

#include <map>
#include <vector>

#include "xdg-toplevel-icon-v1-client-protocol.h"
#endif

namespace {

// The window and the icon it should have, to set again when it's remapped.
GtkWindow* g_window = nullptr;
std::string g_path;

#ifdef MISCORD_TOPLEVEL_ICON

// GTK 3 doesn't say which xdg_toplevel belongs to a window, and the icon
// protocol needs it. GDK hands each toplevel to wl_proxy_add_listener with
// its GdkWindow as the data, so that call is watched for them.
std::map<GdkWindow*, wl_proxy*> g_toplevels;

wl_display* g_display = nullptr;
wl_event_queue* g_queue = nullptr;
xdg_toplevel_icon_manager_v1* g_icons = nullptr;
wl_shm* g_shm = nullptr;
bool g_looked = false;

void set_wayland_icon();

}  // namespace

extern "C" int wl_proxy_add_listener(wl_proxy* proxy, void (**implementation)(void), void* data) {
  using Real = int (*)(wl_proxy*, void (**)(void), void*);
  static Real real = reinterpret_cast<Real>(dlsym(RTLD_NEXT, "wl_proxy_add_listener"));
  int result = real(proxy, implementation, data);
  if (strcmp(wl_proxy_get_class(proxy), "xdg_toplevel") == 0) {
    g_toplevels[static_cast<GdkWindow*>(data)] = proxy;
    // Shown again: a new toplevel, without the icon yet.
    if (g_window != nullptr && !g_path.empty()) {
      g_idle_add(
          [](gpointer) -> gboolean {
            set_wayland_icon();
            return G_SOURCE_REMOVE;
          },
          nullptr);
    }
  }
  return result;
}

namespace {

void registry_global(void*, wl_registry* registry, uint32_t name, const char* interface, uint32_t) {
  if (strcmp(interface, xdg_toplevel_icon_manager_v1_interface.name) == 0) {
    g_icons = static_cast<xdg_toplevel_icon_manager_v1*>(
        wl_registry_bind(registry, name, &xdg_toplevel_icon_manager_v1_interface, 1));
  } else if (strcmp(interface, wl_shm_interface.name) == 0) {
    g_shm = static_cast<wl_shm*>(wl_registry_bind(registry, name, &wl_shm_interface, 1));
  }
}

void registry_global_remove(void*, wl_registry*, uint32_t) {}

const wl_registry_listener kRegistry = {registry_global, registry_global_remove};

// Finds the icon manager and shared memory, on a queue of our own so GDK's
// events aren't touched.
bool find_globals() {
  if (g_looked) return g_icons != nullptr && g_shm != nullptr;
  g_looked = true;
  GdkDisplay* display = gdk_display_get_default();
  if (!GDK_IS_WAYLAND_DISPLAY(display)) return false;
  g_display = gdk_wayland_display_get_wl_display(display);
  g_queue = wl_display_create_queue(g_display);
  auto* wrapper = static_cast<wl_display*>(wl_proxy_create_wrapper(g_display));
  wl_proxy_set_queue(reinterpret_cast<wl_proxy*>(wrapper), g_queue);
  wl_registry* registry = wl_display_get_registry(wrapper);
  wl_proxy_wrapper_destroy(wrapper);
  wl_registry_add_listener(registry, &kRegistry, nullptr);
  wl_display_roundtrip_queue(g_display, g_queue);
  wl_registry_destroy(registry);
  return g_icons != nullptr && g_shm != nullptr;
}

// A square ARGB buffer of `pixbuf` scaled to `size`, in shared memory.
wl_buffer* buffer_of(GdkPixbuf* pixbuf, int size) {
  g_autoptr(GdkPixbuf) scaled = gdk_pixbuf_scale_simple(pixbuf, size, size, GDK_INTERP_HYPER);
  if (scaled == nullptr) return nullptr;
  g_autoptr(GdkPixbuf) rgba = gdk_pixbuf_get_has_alpha(scaled) ? GDK_PIXBUF(g_object_ref(scaled))
                                                              : gdk_pixbuf_add_alpha(scaled, FALSE, 0, 0, 0);
  const int stride = size * 4;
  const int bytes = stride * size;
  int fd = memfd_create("miscord-icon", MFD_CLOEXEC);
  if (fd < 0) return nullptr;
  if (ftruncate(fd, bytes) < 0) {
    close(fd);
    return nullptr;
  }
  auto* data = static_cast<uint8_t*>(mmap(nullptr, bytes, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0));
  if (data == MAP_FAILED) {
    close(fd);
    return nullptr;
  }
  const guchar* pixels = gdk_pixbuf_read_pixels(rgba);
  const int src_stride = gdk_pixbuf_get_rowstride(rgba);
  // RGBA, straight alpha, to Wayland's ARGB8888: premultiplied, BGRA in
  // memory on little-endian machines.
  for (int y = 0; y < size; y++) {
    for (int x = 0; x < size; x++) {
      const guchar* p = pixels + y * src_stride + x * 4;
      uint8_t* q = data + y * stride + x * 4;
      const unsigned a = p[3];
      q[0] = p[2] * a / 255;
      q[1] = p[1] * a / 255;
      q[2] = p[0] * a / 255;
      q[3] = a;
    }
  }
  munmap(data, bytes);
  wl_shm_pool* pool = wl_shm_create_pool(g_shm, fd, bytes);
  wl_buffer* buffer = wl_shm_pool_create_buffer(pool, 0, size, size, stride, WL_SHM_FORMAT_ARGB8888);
  wl_shm_pool_destroy(pool);
  close(fd);
  return buffer;
}

void set_wayland_icon() {
  if (g_window == nullptr || g_path.empty() || !find_globals()) return;
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(g_window));
  auto found = g_toplevels.find(gdk_window);
  if (found == g_toplevels.end()) return;
  g_autoptr(GError) error = nullptr;
  g_autoptr(GdkPixbuf) pixbuf = gdk_pixbuf_new_from_file(g_path.c_str(), &error);
  if (pixbuf == nullptr) {
    g_warning("taskbar icon: %s", error->message);
    return;
  }
  auto* wrapper = static_cast<xdg_toplevel_icon_manager_v1*>(wl_proxy_create_wrapper(g_icons));
  xdg_toplevel_icon_v1* icon = xdg_toplevel_icon_manager_v1_create_icon(wrapper);
  wl_proxy_wrapper_destroy(wrapper);
  std::vector<wl_buffer*> buffers;
  for (int size : {16, 22, 24, 32, 48, 64, 96, 128, 256}) {
    if (wl_buffer* buffer = buffer_of(pixbuf, size)) {
      xdg_toplevel_icon_v1_add_buffer(icon, buffer, 1);
      buffers.push_back(buffer);
    }
  }
  xdg_toplevel_icon_manager_v1_set_icon(g_icons, reinterpret_cast<xdg_toplevel*>(found->second), icon);
  // The compositor has what it needs once the icon is set.
  xdg_toplevel_icon_v1_destroy(icon);
  for (wl_buffer* buffer : buffers) wl_buffer_destroy(buffer);
  wl_display_flush(g_display);
}

#endif  // MISCORD_TOPLEVEL_ICON

}  // namespace

void taskbar_icon_set(GtkWindow* window, const char* path) {
  g_window = window;
  g_path = path;
  g_autoptr(GError) error = nullptr;
  // X11, and anything else that reads the window icon.
  if (!gtk_window_set_icon_from_file(window, path, &error)) {
    g_warning("taskbar icon: %s", error->message);
  }
#ifdef MISCORD_TOPLEVEL_ICON
  set_wayland_icon();
#endif
}
