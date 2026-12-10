// Which engine draws pages, and the two of them behind web::Page: WPE
// WebKit in libmiscord_web_wpe.so (web_backend.h), loaded only if the
// system has a WPE WebKit it links with; or Qt WebEngine in miscord-web-qt,
// a process of its own (qt/miscord_web_qt.cpp has the messages).

#include <dlfcn.h>
#include <gio/gio.h>
#include <glib-unix.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <unistd.h>

#include <csignal>
#include <cstdio>
#include <cstring>
#include <string>

#include "web_backend.h"
#include "web_page.h"

namespace web {
namespace {

// Where our files are: lib/ beside the executable (the bundle's lib/, the
// AppImage's usr/bin/lib/), or MISCORD_WEB_DIR's.
std::string OurDir() {
  if (const char* dir = g_getenv("MISCORD_WEB_DIR")) return dir;
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe == nullptr) return "";
  g_autofree gchar* dir = g_path_get_dirname(exe);
  return std::string(dir) + "/lib";
}

const MiscordWebBackend* Wpe() {
  static const MiscordWebBackend* found = [] () -> const MiscordWebBackend* {
    const std::string path = OurDir() + "/libmiscord_web_wpe.so";
    void* lib = dlopen(path.c_str(), RTLD_NOW | RTLD_LOCAL);
    // A distro's package, with it in the system's library folders.
    if (lib == nullptr) lib = dlopen("libmiscord_web_wpe.so", RTLD_NOW | RTLD_LOCAL);
    if (lib == nullptr) {
      g_debug("web: no WPE WebKit: %s", dlerror());
      return nullptr;
    }
    auto get = reinterpret_cast<const MiscordWebBackend* (*)()>(dlsym(lib, "miscord_web_wpe_backend"));
    const MiscordWebBackend* backend = get != nullptr ? get() : nullptr;
    return backend != nullptr && backend->version >= 1 ? backend : nullptr;
  }();
  return found;
}

// The helper, when it's there and its Qt WebEngine is.
const std::string& QtHelper() {
  static const std::string found = [] () -> std::string {
    std::string path = OurDir() + "/miscord-web-qt";
    if (!g_file_test(path.c_str(), G_FILE_TEST_IS_EXECUTABLE)) {
      g_autofree gchar* on_path = g_find_program_in_path("miscord-web-qt");
      if (on_path == nullptr) return "";
      path = on_path;
    }
    const gchar* argv[] = {path.c_str(), "--check", nullptr};
    gint status = 1;
    g_autofree gchar* err = nullptr;
    if (!g_spawn_sync(nullptr, const_cast<gchar**>(argv), nullptr, G_SPAWN_STDOUT_TO_DEV_NULL, nullptr, nullptr,
                      nullptr, &err, &status, nullptr) ||
        !g_spawn_check_wait_status(status, nullptr)) {
      g_debug("web: no Qt WebEngine: %s", err != nullptr ? err : "");
      return "";
    }
    return path;
  }();
  return found;
}

// --- WPE WebKit, in this process.

class WpePage : public Page {
 public:
  WpePage(const MiscordWebBackend* b, Delegate* delegate, const std::string& html, const std::string& base, int width,
          int height, double scale)
      : b_(b) {
    MiscordWebDelegate d{};
    d.data = delegate;
    d.frame = [](void* data, const uint8_t* rgba, int w, int h) { static_cast<Delegate*>(data)->Frame(rgba, w, h); };
    d.cursor = [](void* data, const char* name) { static_cast<Delegate*>(data)->Cursor(name); };
    d.fullscreen = [](void* data, int on) { static_cast<Delegate*>(data)->Fullscreen(on != 0); };
    d.open = [](void* data, const char* url) { static_cast<Delegate*>(data)->Open(url); };
    d.crashed = [](void* data) { static_cast<Delegate*>(data)->Crashed(); };
    page_ = b_->page_new(&d, html.c_str(), base.c_str(), width, height, scale);
  }
  ~WpePage() override { b_->page_free(page_); }

  void Resize(int width, int height, double scale) override { b_->resize(page_, width, height, scale); }
  void PointerEvent(Pointer kind, double x, double y, int button, unsigned buttons, unsigned modifiers) override {
    b_->pointer(page_, static_cast<int>(kind), x, y, button, buttons, modifiers);
  }
  void Scroll(double x, double y, double dx, double dy, bool precise, unsigned modifiers) override {
    b_->scroll(page_, x, y, dx, dy, precise, modifiers);
  }
  void Key(bool down, unsigned keyval, unsigned modifiers) override { b_->key(page_, down, keyval, modifiers); }
  void Focus(bool on) override { b_->focus(page_, on); }
  void LeaveFullscreen() override { b_->leave_fullscreen(page_); }

 private:
  const MiscordWebBackend* b_;
  MiscordWebPage* page_ = nullptr;
};

// --- Qt WebEngine, in miscord-web-qt.

// What the AppImage's start-up sets for its bundled GTK, which a system Qt
// (its GTK theme plugin, say) mustn't pick up.
const char* const kNotForQt[] = {"GTK_PATH",           "GTK_EXE_PREFIX",        "GTK_DATA_PREFIX", "GTK_IM_MODULE_FILE",
                                 "GTK_THEME",          "GDK_PIXBUF_MODULE_FILE", "GI_TYPELIB_PATH", "GSETTINGS_SCHEMA_DIR",
                                 "QT_QPA_PLATFORMTHEME"};

class QtPage : public Page {
 public:
  QtPage(const std::string& helper, Delegate* delegate, const std::string& html, const std::string& base, int width,
         int height, double scale)
      : delegate_(delegate) {
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0, pair) != 0) {
      g_warning("web: socketpair: %s", g_strerror(errno));
      return;
    }
    sock_ = pair[0];
    g_autoptr(GSubprocessLauncher) launcher = g_subprocess_launcher_new(G_SUBPROCESS_FLAGS_NONE);
    for (const char* name : kNotForQt) g_subprocess_launcher_unsetenv(launcher, name);
    g_autofree gchar* factor = g_strdup_printf("%g", scale > 0 ? scale : 1.0);
    g_subprocess_launcher_setenv(launcher, "QT_SCALE_FACTOR", factor, TRUE);
    // The child's end, as its fd 3.
    g_subprocess_launcher_take_fd(launcher, pair[1], 3);
    const std::string w = std::to_string(width < 1 ? 1 : width);
    const std::string h = std::to_string(height < 1 ? 1 : height);
    const gchar* argv[] = {helper.c_str(), "--fd", "3", "--width", w.c_str(), "--height", h.c_str(), nullptr};
    GError* error = nullptr;
    process_ = g_subprocess_launcher_spawnv(launcher, argv, &error);
    if (process_ == nullptr) {
      g_warning("web: %s", error->message);
      g_error_free(error);
      close(sock_);
      sock_ = -1;
      return;
    }
    watch_ = g_unix_fd_add(sock_, static_cast<GIOCondition>(G_IO_IN | G_IO_HUP | G_IO_ERR), OnReadable, this);
    Send("load " + base + "\n" + html);
  }

  ~QtPage() override {
    if (watch_ != 0) g_source_remove(watch_);
    if (sock_ >= 0) close(sock_);
    if (frame_ != nullptr) munmap(frame_, frame_size_);
    if (frame_fd_ >= 0) close(frame_fd_);
    if (process_ != nullptr) {
      // Closing the socket ends it; this makes sure, Chromium and all.
      g_subprocess_send_signal(process_, SIGTERM);
      g_subprocess_wait_async(process_, nullptr, nullptr, nullptr);
      g_object_unref(process_);
    }
  }

  void Resize(int width, int height, double) override {
    // The scale is the one it started with: Qt takes it once.
    Send("resize " + std::to_string(width) + " " + std::to_string(height));
  }
  void PointerEvent(Pointer kind, double x, double y, int button, unsigned buttons, unsigned modifiers) override {
    char m[128];
    snprintf(m, sizeof(m), "pointer %d %.2f %.2f %d %u %u", static_cast<int>(kind), x, y, button, buttons, modifiers);
    Send(m);
  }
  void Scroll(double x, double y, double dx, double dy, bool precise, unsigned modifiers) override {
    char m[128];
    snprintf(m, sizeof(m), "scroll %.2f %.2f %.2f %.2f %d %u", x, y, dx, dy, precise ? 1 : 0, modifiers);
    Send(m);
  }
  void Key(bool down, unsigned keyval, unsigned modifiers) override {
    Send("key " + std::to_string(down ? 1 : 0) + " " + std::to_string(keyval) + " " + std::to_string(modifiers));
  }
  void Focus(bool on) override { Send(on ? "focus 1" : "focus 0"); }
  void LeaveFullscreen() override { Send("leave"); }

 private:
  void Send(const std::string& message) {
    if (sock_ >= 0) send(sock_, message.data(), message.size(), MSG_NOSIGNAL | MSG_DONTWAIT);
  }

  static gboolean OnReadable(gint, GIOCondition condition, gpointer data) {
    auto* self = static_cast<QtPage*>(data);
    if (condition & G_IO_IN) {
      char buffer[8192];
      int fd = -1;
      iovec iov{buffer, sizeof(buffer) - 1};
      msghdr msg{};
      msg.msg_iov = &iov;
      msg.msg_iovlen = 1;
      alignas(cmsghdr) char control[CMSG_SPACE(sizeof(int))];
      msg.msg_control = control;
      msg.msg_controllen = sizeof(control);
      const ssize_t got = recvmsg(self->sock_, &msg, MSG_CMSG_CLOEXEC);
      if (got > 0) {
        for (cmsghdr* c = CMSG_FIRSTHDR(&msg); c != nullptr; c = CMSG_NXTHDR(&msg, c)) {
          if (c->cmsg_level == SOL_SOCKET && c->cmsg_type == SCM_RIGHTS) memcpy(&fd, CMSG_DATA(c), sizeof(int));
        }
        buffer[got] = '\0';
        self->Handle(buffer, fd);
        return G_SOURCE_CONTINUE;
      }
    }
    // Gone: crashed, or its Qt couldn't start.
    self->watch_ = 0;
    self->delegate_->Crashed();
    return G_SOURCE_REMOVE;
  }

  void Handle(const char* message, int fd) {
    int w = 0, h = 0;
    if (sscanf(message, "frame %d %d", &w, &h) == 2) {
      const size_t size = static_cast<size_t>(w) * h * 4;
      if (fd >= 0) {
        if (frame_ != nullptr) munmap(frame_, frame_size_);
        if (frame_fd_ >= 0) close(frame_fd_);
        frame_fd_ = fd;
        void* mapped = mmap(nullptr, size, PROT_READ, MAP_SHARED, fd, 0);
        frame_ = mapped == MAP_FAILED ? nullptr : static_cast<uint8_t*>(mapped);
        frame_size_ = frame_ != nullptr ? size : 0;
      }
      if (frame_ != nullptr && size == frame_size_) delegate_->Frame(frame_, w, h);
      // Copied: it may draw the next.
      Send("ack");
      return;
    }
    if (fd >= 0) close(fd);
    if (strncmp(message, "cursor ", 7) == 0) {
      delegate_->Cursor(message + 7);
    } else if (strncmp(message, "fullscreen ", 11) == 0) {
      delegate_->Fullscreen(message[11] == '1');
    } else if (strncmp(message, "open ", 5) == 0) {
      delegate_->Open(message + 5);
    } else if (strcmp(message, "crashed") == 0) {
      delegate_->Crashed();
    }
  }

  Delegate* delegate_;
  int sock_ = -1;
  guint watch_ = 0;
  GSubprocess* process_ = nullptr;
  int frame_fd_ = -1;
  uint8_t* frame_ = nullptr;
  size_t frame_size_ = 0;
};

}  // namespace

Engine Available() {
  static const Engine engine = [] {
    const char* chosen = g_getenv("MISCORD_WEB");
    if (chosen != nullptr && strcmp(chosen, "none") == 0) return Engine::kNone;
    const bool any = chosen == nullptr || *chosen == '\0';
    if ((any || strcmp(chosen, "wpe") == 0) && Wpe() != nullptr) return Engine::kWpe;
    if ((any || strcmp(chosen, "qt") == 0) && !QtHelper().empty()) return Engine::kQt;
    return Engine::kNone;
  }();
  return engine;
}

const char* EngineName(Engine engine) {
  switch (engine) {
    case Engine::kWpe:
      return "wpe";
    case Engine::kQt:
      return "qt";
    default:
      return "none";
  }
}

std::unique_ptr<Page> NewPage(Delegate* delegate, const std::string& html, const std::string& base, int width,
                              int height, double scale) {
  switch (Available()) {
    case Engine::kWpe:
      return std::make_unique<WpePage>(Wpe(), delegate, html, base, width, height, scale);
    case Engine::kQt:
      return std::make_unique<QtPage>(QtHelper(), delegate, html, base, width, height, scale);
    default:
      return nullptr;
  }
}

}  // namespace web
