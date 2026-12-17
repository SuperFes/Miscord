#include "kde_title_bar.h"

#include <string>

#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#ifdef MISCORD_TOPLEVEL_ICON
#include <gdk/gdkwayland.h>
#include <wayland-client.h>

// Plasma's server-decoration-palette protocol, its two interfaces as
// wayland-scanner would write them: three requests, no events. Written out
// here so building needs nothing of Plasma's.
extern const wl_interface miscord_kde_palette_interface;

namespace {
const wl_interface* palette_types[] = {&miscord_kde_palette_interface, &wl_surface_interface, nullptr};
const wl_message manager_requests[] = {{"create", "no", palette_types}};
const wl_message palette_requests[] = {{"set_palette", "s", palette_types + 2}, {"release", "", palette_types + 2}};
}  // namespace

const wl_interface miscord_kde_palette_manager_interface = {
    "org_kde_kwin_server_decoration_palette_manager", 1, 1, manager_requests, 0, nullptr};
const wl_interface miscord_kde_palette_interface = {
    "org_kde_kwin_server_decoration_palette", 1, 2, palette_requests, 0, nullptr};
#endif

namespace {

std::string g_path;
bool g_following = false;

#ifdef MISCORD_TOPLEVEL_ICON
wl_display* g_display = nullptr;
wl_event_queue* g_queue = nullptr;
wl_proxy* g_manager = nullptr;
bool g_looked = false;
wl_surface* g_surface = nullptr;
wl_proxy* g_palette = nullptr;

void registry_global(void*, wl_registry* registry, uint32_t name, const char* interface, uint32_t) {
  if (std::string(interface) == miscord_kde_palette_manager_interface.name) {
    g_manager = static_cast<wl_proxy*>(wl_registry_bind(registry, name, &miscord_kde_palette_manager_interface, 1));
  }
}

void registry_global_remove(void*, wl_registry*, uint32_t) {}

const wl_registry_listener kRegistry = {registry_global, registry_global_remove};

// KWin's palette manager, looked for once, on a queue of our own so GDK's
// events aren't touched.
bool find_manager(GdkDisplay* display) {
  if (g_looked) return g_manager != nullptr;
  g_looked = true;
  g_display = gdk_wayland_display_get_wl_display(display);
  g_queue = wl_display_create_queue(g_display);
  auto* wrapper = static_cast<wl_display*>(wl_proxy_create_wrapper(g_display));
  wl_proxy_set_queue(reinterpret_cast<wl_proxy*>(wrapper), g_queue);
  wl_registry* registry = wl_display_get_registry(wrapper);
  wl_proxy_wrapper_destroy(wrapper);
  wl_registry_add_listener(registry, &kRegistry, nullptr);
  wl_display_roundtrip_queue(g_display, g_queue);
  wl_registry_destroy(registry);
  return g_manager != nullptr;
}

void set_wayland(GdkWindow* gdk_window) {
  if (!find_manager(gdk_window_get_display(gdk_window))) return;
  wl_surface* surface = gdk_wayland_window_get_wl_surface(gdk_window);
  if (surface == nullptr) return;
  if (surface != g_surface) {
    // A window shown anew has a new surface, and the old one's gone with
    // its palette: forgotten here, as there's nothing left to tell.
    if (g_palette != nullptr) wl_proxy_destroy(g_palette);
    g_palette = wl_proxy_marshal_constructor(g_manager, 0, &miscord_kde_palette_interface, nullptr, surface);
    g_surface = surface;
  }
  wl_proxy_marshal(g_palette, 0, g_path.c_str());
  wl_display_flush(g_display);
}
#endif  // MISCORD_TOPLEVEL_ICON

void apply(GtkWindow* window) {
  if (g_path.empty()) return;
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
  if (gdk_window == nullptr) return;
#ifdef GDK_WINDOWING_X11
  if (GDK_IS_X11_WINDOW(gdk_window)) {
    gdk_property_change(gdk_window, gdk_atom_intern_static_string("_KDE_NET_WM_COLOR_SCHEME"),
                        gdk_atom_intern_static_string("STRING"), 8, GDK_PROP_MODE_REPLACE,
                        reinterpret_cast<const guchar*>(g_path.c_str()), static_cast<gint>(g_path.size()));
    return;
  }
#endif
#ifdef MISCORD_TOPLEVEL_ICON
  if (GDK_IS_WAYLAND_WINDOW(gdk_window)) set_wayland(gdk_window);
#endif
}

void mapped(GtkWidget* widget, gpointer) { apply(GTK_WINDOW(widget)); }

}  // namespace

void kde_title_bar_set(GtkWindow* window, const char* path) {
  g_path = path;
  if (!g_following) {
    g_following = true;
    g_signal_connect_after(window, "map", G_CALLBACK(mapped), nullptr);
  }
  apply(window);
}
