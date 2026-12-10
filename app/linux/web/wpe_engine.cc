#include "wpe_engine.h"

#include "web_backend.h"

#include <wpe/webkit.h>
#include <wpe/wpe-platform.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <new>
#include <vector>

// WPE's platform API wants a display, a toplevel and a view of our own to
// draw into: WPE's own ones put pages in Wayland windows, on a DRM screen,
// or nowhere at all. With no EGL display offered, the web process paints
// with the CPU into shared memory, which is what we hand on.

namespace {

bool Debugging() {
  static const bool on = g_getenv("MISCORD_WEB_DEBUG") != nullptr;
  return on;
}

}  // namespace

// The display: one for every page, connected the first time it's needed.
#define MISCORD_TYPE_WEB_DISPLAY (miscord_web_display_get_type())
G_DECLARE_FINAL_TYPE(MiscordWebDisplay, miscord_web_display, MISCORD, WEB_DISPLAY, WPEDisplay)
#define MISCORD_TYPE_WEB_TOPLEVEL (miscord_web_toplevel_get_type())
G_DECLARE_FINAL_TYPE(MiscordWebToplevel, miscord_web_toplevel, MISCORD, WEB_TOPLEVEL, WPEToplevel)
#define MISCORD_TYPE_WEB_SURFACE (miscord_web_surface_get_type())
G_DECLARE_FINAL_TYPE(MiscordWebSurface, miscord_web_surface, MISCORD, WEB_SURFACE, WPEView)

struct _MiscordWebDisplay {
  WPEDisplay parent_instance;
  WPEKeymap* keymap;
};

struct _MiscordWebToplevel {
  WPEToplevel parent_instance;
  wpe_engine::Page::State* page;
};

struct _MiscordWebSurface {
  WPEView parent_instance;
  wpe_engine::Page::State* page;
};

struct wpe_engine::Page::State {
  Delegate* delegate;
  WebKitWebView* view;
  WPEView* surface;
  WPEToplevel* toplevel;
  double scale;
  bool fullscreen;
  // Frames turned to RGBA, kept to save allocating one for each.
  std::vector<uint8_t> rgba;
  // The pointer's last place, for moves' deltas.
  double x, y;
  // The frame drawn but not yet told WebKit about, held back to pace it to
  // the screen's rate; and when the last one was let go.
  WPEBuffer* held;
  guint pacer;
  gint64 last_frame;
};

G_DEFINE_FINAL_TYPE(MiscordWebDisplay, miscord_web_display, WPE_TYPE_DISPLAY)
G_DEFINE_FINAL_TYPE(MiscordWebToplevel, miscord_web_toplevel, WPE_TYPE_TOPLEVEL)
G_DEFINE_FINAL_TYPE(MiscordWebSurface, miscord_web_surface, WPE_TYPE_VIEW)

// --- The surface: where WebKit's frames land.

// About 60 frames a second, as the screens most have.
constexpr gint64 kFrameMicros = 16667;

static gboolean let_go(gpointer data) {
  auto* page = static_cast<wpe_engine::Page::State*>(data);
  page->pacer = 0;
  page->last_frame = g_get_monotonic_time();
  if (page->held != nullptr) {
    WPEBuffer* buffer = page->held;
    page->held = nullptr;
    wpe_view_buffer_rendered(page->surface, buffer);
    g_object_unref(buffer);
  }
  return G_SOURCE_REMOVE;
}

static gboolean surface_render_buffer(WPEView* view, WPEBuffer* buffer, const WPERectangle*, guint, GError** error) {
  auto* self = MISCORD_WEB_SURFACE(view);
  wpe_engine::Page::State* page = self->page;
  if (page != nullptr && WPE_IS_BUFFER_SHM(buffer)) {
    auto* shm = WPE_BUFFER_SHM(buffer);
    const int width = wpe_buffer_get_width(buffer);
    const int height = wpe_buffer_get_height(buffer);
    const guint stride = wpe_buffer_shm_get_stride(shm);
    gsize size = 0;
    const auto* argb = static_cast<const uint8_t*>(g_bytes_get_data(wpe_buffer_shm_get_data(shm), &size));
    if (width > 0 && height > 0 && size >= stride * static_cast<gsize>(height)) {
      page->rgba.resize(static_cast<size_t>(width) * height * 4);
      uint8_t* out = page->rgba.data();
      // ARGB8888 is B, G, R, A in memory on little-endian machines.
      for (int row = 0; row < height; row++) {
        const uint8_t* in = argb + static_cast<size_t>(row) * stride;
        for (int col = 0; col < width; col++, in += 4, out += 4) {
          out[0] = in[2];
          out[1] = in[1];
          out[2] = in[0];
          out[3] = in[3];
        }
      }
      page->delegate->Frame(page->rgba.data(), width, height);
    }
  } else if (page != nullptr && Debugging()) {
    g_message("web: a %s frame, not drawn", G_OBJECT_TYPE_NAME(buffer));
  }
  // Copied already: WebKit may paint the next one into it, but no sooner
  // than a screen would show it.
  wpe_view_buffer_released(view, buffer);
  if (page == nullptr) {
    wpe_view_buffer_rendered(view, buffer);
    return TRUE;
  }
  const gint64 due = page->last_frame + kFrameMicros - g_get_monotonic_time();
  if (due <= 0) {
    page->last_frame = g_get_monotonic_time();
    wpe_view_buffer_rendered(view, buffer);
    return TRUE;
  }
  g_set_object(&page->held, buffer);
  if (page->pacer == 0) page->pacer = g_timeout_add(static_cast<guint>((due + 999) / 1000), let_go, page);
  return TRUE;
}

static void surface_set_cursor_from_name(WPEView* view, const char* name) {
  auto* self = MISCORD_WEB_SURFACE(view);
  if (self->page != nullptr) self->page->delegate->Cursor(name);
}

static void surface_set_cursor_from_bytes(WPEView* view, GBytes*, guint, guint, guint, guint, guint) {
  surface_set_cursor_from_name(view, "default");
}

static void miscord_web_surface_class_init(MiscordWebSurfaceClass* klass) {
  auto* view = WPE_VIEW_CLASS(klass);
  view->render_buffer = surface_render_buffer;
  view->set_cursor_from_name = surface_set_cursor_from_name;
  view->set_cursor_from_bytes = surface_set_cursor_from_bytes;
}

// The parent classes go unused, which clang would otherwise warn of.
static void miscord_web_surface_init(MiscordWebSurface*) { (void)miscord_web_surface_parent_class; }

// --- The toplevel: one for each page, standing for the card it's in.

static gboolean toplevel_resize(WPEToplevel* toplevel, int width, int height) {
  wpe_toplevel_resized(toplevel, width, height);
  return TRUE;
}

static gboolean toplevel_set_fullscreen(WPEToplevel* toplevel, gboolean on) {
  auto* self = MISCORD_WEB_TOPLEVEL(toplevel);
  wpe_engine::Page::State* page = self->page;
  const auto state = wpe_toplevel_get_state(toplevel);
  wpe_toplevel_state_changed(
      toplevel, static_cast<WPEToplevelState>(on ? state | WPE_TOPLEVEL_STATE_FULLSCREEN
                                                 : state & ~WPE_TOPLEVEL_STATE_FULLSCREEN));
  if (page != nullptr && page->fullscreen != static_cast<bool>(on)) {
    page->fullscreen = on;
    page->delegate->Fullscreen(on);
  }
  return TRUE;
}

static void miscord_web_toplevel_class_init(MiscordWebToplevelClass* klass) {
  auto* toplevel = WPE_TOPLEVEL_CLASS(klass);
  toplevel->resize = toplevel_resize;
  toplevel->set_fullscreen = toplevel_set_fullscreen;
}

static void miscord_web_toplevel_init(MiscordWebToplevel*) { (void)miscord_web_toplevel_parent_class; }

// --- The display.

static gboolean display_connect(WPEDisplay*, GError**) { return TRUE; }

static WPEView* display_create_view(WPEDisplay* display) {
  return WPE_VIEW(g_object_new(MISCORD_TYPE_WEB_SURFACE, "display", display, nullptr));
}

static WPEKeymap* display_get_keymap(WPEDisplay* display) {
  auto* self = MISCORD_WEB_DISPLAY(display);
  if (self->keymap == nullptr) self->keymap = wpe_keymap_xkb_new();
  return self->keymap;
}

static guint display_get_n_screens(WPEDisplay*) { return 0; }

static void display_dispose(GObject* object) {
  g_clear_object(&MISCORD_WEB_DISPLAY(object)->keymap);
  G_OBJECT_CLASS(miscord_web_display_parent_class)->dispose(object);
}

static void miscord_web_display_class_init(MiscordWebDisplayClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = display_dispose;
  auto* display = WPE_DISPLAY_CLASS(klass);
  display->connect = display_connect;
  display->create_view = display_create_view;
  display->get_keymap = display_get_keymap;
  display->get_n_screens = display_get_n_screens;
}

static void miscord_web_display_init(MiscordWebDisplay*) {}

namespace {

WPEDisplay* Display() {
  static WPEDisplay* display = [] {
    auto* d = WPE_DISPLAY(g_object_new(MISCORD_TYPE_WEB_DISPLAY, nullptr));
    GError* error = nullptr;
    if (!wpe_display_connect(d, &error)) {
      g_warning("web: %s", error->message);
      g_error_free(error);
    }
    return d;
  }();
  return display;
}

// One session for every page, kept in memory: no cookies or storage carry
// from one play to the next, or reach the disk.
WebKitNetworkSession* Session() {
  static WebKitNetworkSession* session = webkit_network_session_new_ephemeral();
  return session;
}

guint32 Now() { return static_cast<guint32>(g_get_monotonic_time() / 1000); }

const char* PolicyName(WebKitPolicyDecisionType type) {
  switch (type) {
    case WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION:
      return "navigation";
    case WEBKIT_POLICY_DECISION_TYPE_NEW_WINDOW_ACTION:
      return "new window";
    default:
      return "response";
  }
}

// The page stays the player: a new window, or a link the player itself
// follows (its title, "Watch on YouTube"), opens in the browser instead.
gboolean OnDecidePolicy(WebKitWebView*, WebKitPolicyDecision* decision, WebKitPolicyDecisionType type, gpointer data) {
  auto* page = static_cast<wpe_engine::Page::State*>(data);
  if (type == WEBKIT_POLICY_DECISION_TYPE_RESPONSE) return FALSE;
  WebKitNavigationAction* action =
      webkit_navigation_policy_decision_get_navigation_action(WEBKIT_NAVIGATION_POLICY_DECISION(decision));
  const char* uri = webkit_uri_request_get_uri(webkit_navigation_action_get_request(action));
  const bool gesture = webkit_navigation_action_is_user_gesture(action);
  const char* frame = webkit_navigation_action_get_frame_name(action);
  if (Debugging()) {
    g_message("web: %s to %s (frame %s, gesture %d, type %d)", PolicyName(type), uri, frame ? frame : "-", gesture,
              webkit_navigation_action_get_navigation_type(action));
  }
  if (type == WEBKIT_POLICY_DECISION_TYPE_NEW_WINDOW_ACTION) {
    if (uri != nullptr && g_str_has_prefix(uri, "https://")) page->delegate->Open(uri);
    webkit_policy_decision_ignore(decision);
    return TRUE;
  }
  return FALSE;
}

// window.open(), which a player's title and logo use: no window, but the
// link, to open in the browser.
WebKitWebView* OnCreate(WebKitWebView*, WebKitNavigationAction* action, gpointer data) {
  const char* uri = webkit_uri_request_get_uri(webkit_navigation_action_get_request(action));
  if (Debugging()) g_message("web: window for %s", uri);
  if (uri != nullptr && g_str_has_prefix(uri, "https://")) static_cast<wpe_engine::Page::State*>(data)->delegate->Open(uri);
  return nullptr;
}

gboolean OnWebProcessTerminated(WebKitWebView*, WebKitWebProcessTerminationReason, gpointer data) {
  static_cast<wpe_engine::Page::State*>(data)->delegate->Crashed();
  return FALSE;
}

// Context menus would show WebKit's own (Back, Reload…), which mean
// nothing here.
gboolean OnContextMenu(WebKitWebView*, WebKitContextMenu*, gpointer) { return TRUE; }

WPEModifiers Modifiers(unsigned keys, unsigned buttons) {
  unsigned m = keys & 0x1f;
  if (buttons & 1) m |= WPE_MODIFIER_POINTER_BUTTON1;
  if (buttons & 2) m |= WPE_MODIFIER_POINTER_BUTTON2;
  if (buttons & 4) m |= WPE_MODIFIER_POINTER_BUTTON3;
  return static_cast<WPEModifiers>(m);
}

void Send(WPEView* view, WPEEvent* event) {
  wpe_view_event(view, event);
  wpe_event_unref(event);
}

}  // namespace

namespace wpe_engine {

Page::Page(Delegate* delegate, const std::string& html, const std::string& base, int width, int height,
           double scale)
    : state_(new State{delegate, nullptr, nullptr, nullptr, scale, false, {}, 0, 0, nullptr, 0, 0}) {
  State* s = state_.get();
  WebKitSettings* settings = webkit_settings_new_with_settings(
      "enable-media", TRUE, "media-playback-requires-user-gesture", FALSE, "enable-fullscreen", TRUE,
      "enable-developer-extras", FALSE, "enable-write-console-messages-to-stdout", Debugging(), nullptr);
  webkit_settings_set_user_agent_with_application_details(settings, "Miscord", nullptr);
  // The player starts the moment it's asked for: the play button was
  // pressed already, on the card.
  WebKitWebsitePolicies* policies = webkit_website_policies_new_with_policies("autoplay", WEBKIT_AUTOPLAY_ALLOW, nullptr);
  s->view = WEBKIT_WEB_VIEW(g_object_new(WEBKIT_TYPE_WEB_VIEW, "display", Display(), "network-session", Session(),
                                         "settings", settings, "website-policies", policies, nullptr));
  g_object_unref(settings);
  g_object_unref(policies);

  s->surface = webkit_web_view_get_wpe_view(s->view);
  MISCORD_WEB_SURFACE(s->surface)->page = s;
  s->toplevel = WPE_TOPLEVEL(g_object_new(MISCORD_TYPE_WEB_TOPLEVEL, "display", Display(), "max-views", 1, nullptr));
  MISCORD_WEB_TOPLEVEL(s->toplevel)->page = s;
  wpe_view_set_toplevel(s->surface, s->toplevel);
  wpe_toplevel_state_changed(s->toplevel, WPE_TOPLEVEL_STATE_ACTIVE);
  Resize(width, height, scale);
  wpe_view_map(s->surface);
  wpe_view_set_visible(s->surface, TRUE);

  g_signal_connect(s->view, "decide-policy", G_CALLBACK(OnDecidePolicy), s);
  g_signal_connect(s->view, "create", G_CALLBACK(OnCreate), s);
  g_signal_connect(s->view, "web-process-terminated", G_CALLBACK(OnWebProcessTerminated), s);
  g_signal_connect(s->view, "context-menu", G_CALLBACK(OnContextMenu), s);
  webkit_web_view_load_html(s->view, html.c_str(), base.c_str());
}

Page::~Page() {
  State* s = state_.get();
  g_signal_handlers_disconnect_by_data(s->view, s);
  MISCORD_WEB_SURFACE(s->surface)->page = nullptr;
  MISCORD_WEB_TOPLEVEL(s->toplevel)->page = nullptr;
  if (s->pacer != 0) g_source_remove(s->pacer);
  g_clear_object(&s->held);
  // Stops the sound at once, before the web process gets round to going.
  webkit_web_view_try_close(s->view);
  wpe_view_unmap(s->surface);
  g_object_unref(s->view);
  g_object_unref(s->toplevel);
}

void Page::Resize(int width, int height, double scale) {
  State* s = state_.get();
  width = width < 1 ? 1 : width;
  height = height < 1 ? 1 : height;
  if (scale != s->scale || wpe_toplevel_get_scale(s->toplevel) != scale) {
    s->scale = scale;
    wpe_toplevel_scale_changed(s->toplevel, scale);
  }
  wpe_toplevel_resized(s->toplevel, width, height);
  wpe_view_resized(s->surface, width, height);
}

void Page::PointerEvent(Pointer kind, double x, double y, int button, unsigned buttons, unsigned modifiers) {
  State* s = state_.get();
  const WPEModifiers m = Modifiers(modifiers, buttons);
  const WPEInputSource mouse = WPE_INPUT_SOURCE_MOUSE;
  switch (kind) {
    case Pointer::kDown:
    case Pointer::kUp: {
      const WPEEventType type = kind == Pointer::kDown ? WPE_EVENT_POINTER_DOWN : WPE_EVENT_POINTER_UP;
      guint count = 0;
      // How many presses in a row this makes, for double clicks.
      if (kind == Pointer::kDown) count = wpe_view_compute_press_count(s->surface, x, y, button, Now());
      Send(s->surface, wpe_event_pointer_button_new(type, s->surface, mouse, Now(), m, button, x, y, count));
      break;
    }
    case Pointer::kMove:
    case Pointer::kEnter:
    case Pointer::kLeave: {
      const WPEEventType type = kind == Pointer::kMove    ? WPE_EVENT_POINTER_MOVE
                                : kind == Pointer::kEnter ? WPE_EVENT_POINTER_ENTER
                                                          : WPE_EVENT_POINTER_LEAVE;
      Send(s->surface, wpe_event_pointer_move_new(type, s->surface, mouse, Now(), m, x, y, x - s->x, y - s->y));
      break;
    }
  }
  s->x = x;
  s->y = y;
}

void Page::Scroll(double x, double y, double dx, double dy, bool precise, unsigned modifiers) {
  State* s = state_.get();
  // WPE's deltas run the other way to Flutter's: positive is up and left.
  Send(s->surface, wpe_event_scroll_new(s->surface, precise ? WPE_INPUT_SOURCE_TOUCHPAD : WPE_INPUT_SOURCE_MOUSE,
                                        Now(), Modifiers(modifiers, 0), -dx, -dy, precise, FALSE, x, y));
}

void Page::Key(bool down, unsigned keyval, unsigned modifiers) {
  State* s = state_.get();
  guint keycode = 0;
  WPEKeymapEntry* entries = nullptr;
  guint n = 0;
  WPEKeymap* keymap = wpe_display_get_keymap(Display());
  if (keymap != nullptr && wpe_keymap_get_entries_for_keyval(keymap, keyval, &entries, &n) && n > 0) {
    keycode = entries[0].keycode;
  }
  g_free(entries);
  Send(s->surface, wpe_event_keyboard_new(down ? WPE_EVENT_KEYBOARD_KEY_DOWN : WPE_EVENT_KEYBOARD_KEY_UP, s->surface,
                                          WPE_INPUT_SOURCE_KEYBOARD, Now(), Modifiers(modifiers, 0), keycode,
                                          keyval));
}

void Page::Focus(bool on) {
  State* s = state_.get();
  if (on) {
    wpe_view_focus_in(s->surface);
  } else {
    wpe_view_focus_out(s->surface);
  }
}

void Page::LeaveFullscreen() {
  State* s = state_.get();
  if (s->fullscreen) wpe_toplevel_unfullscreen(s->toplevel);
}

void Page::Run(const std::string& script) {
  webkit_web_view_evaluate_javascript(state_->view, script.c_str(), -1, nullptr, nullptr, nullptr, nullptr, nullptr);
}

}  // namespace wpe_engine

// --- libmiscord_web_wpe.so's face (web_backend.h).

namespace {

// Hands a page's news to the delegate on the other side of the C line.
class Relay : public wpe_engine::Delegate {
 public:
  explicit Relay(const MiscordWebDelegate& to) : to_(to) {}
  void Frame(const uint8_t* rgba, int width, int height) override { to_.frame(to_.data, rgba, width, height); }
  void Cursor(const char* name) override { to_.cursor(to_.data, name); }
  void Fullscreen(bool on) override { to_.fullscreen(to_.data, on); }
  void Open(const char* url) override { to_.open(to_.data, url); }
  void Crashed() override { to_.crashed(to_.data); }

 private:
  MiscordWebDelegate to_;
};

}  // namespace

struct MiscordWebPage {
  Relay relay;
  wpe_engine::Page page;
};

namespace {

wpe_engine::Page& P(MiscordWebPage* page) { return page->page; }

const MiscordWebBackend backend = {
    1,
    [](const MiscordWebDelegate* delegate, const char* html, const char* base, int width, int height,
       double scale) -> MiscordWebPage* {
      // The relay first, as the page may speak while it's being made.
      auto* page = static_cast<MiscordWebPage*>(operator new(sizeof(MiscordWebPage)));
      new (&page->relay) Relay(*delegate);
      new (&page->page) wpe_engine::Page(&page->relay, html, base, width, height, scale);
      return page;
    },
    [](MiscordWebPage* page) {
      page->page.~Page();
      page->relay.~Relay();
      operator delete(page);
    },
    [](MiscordWebPage* page, int width, int height, double scale) { P(page).Resize(width, height, scale); },
    [](MiscordWebPage* page, int kind, double x, double y, int button, unsigned buttons, unsigned modifiers) {
      if (kind < 0 || kind > static_cast<int>(wpe_engine::Pointer::kLeave)) return;
      P(page).PointerEvent(static_cast<wpe_engine::Pointer>(kind), x, y, button, buttons, modifiers);
    },
    [](MiscordWebPage* page, double x, double y, double dx, double dy, int precise, unsigned modifiers) {
      P(page).Scroll(x, y, dx, dy, precise != 0, modifiers);
    },
    [](MiscordWebPage* page, int down, unsigned keyval, unsigned modifiers) {
      P(page).Key(down != 0, keyval, modifiers);
    },
    [](MiscordWebPage* page, int on) { P(page).Focus(on != 0); },
    [](MiscordWebPage* page) { P(page).LeaveFullscreen(); },
    [](MiscordWebPage* page, const char* script) { P(page).Run(script); },
};

}  // namespace

extern "C" __attribute__((visibility("default"))) const MiscordWebBackend* miscord_web_wpe_backend(void) {
  return &backend;
}
