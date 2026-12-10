#ifndef MISCORD_WPE_ENGINE_H_
#define MISCORD_WPE_ENGINE_H_

#include <cstdint>
#include <memory>
#include <string>

// The WPE WebKit engine (libmiscord_web_wpe.so, through web_backend.h):
// a web page drawn off screen by WPE WebKit, for the official players of
// the sites that only allow those (YouTube, Vimeo, TikTok, Spotify,
// SoundCloud). WPE hands each frame to us instead of to a window; input
// comes from whoever shows the frames. No Flutter in here, so a test can
// drive a real page without the app.
namespace wpe_engine {

// What a page tells whoever shows it. Called on the GLib main thread.
class Delegate {
 public:
  virtual ~Delegate() = default;
  // A new frame, RGBA (premultiplied), `width` by `height` device pixels.
  virtual void Frame(const uint8_t* rgba, int width, int height) = 0;
  // The pointer's look over the page, as CSS names it ("pointer", "text"…).
  virtual void Cursor(const char* name) = 0;
  // The page asks to fill the screen (a player's fullscreen button), or
  // stops.
  virtual void Fullscreen(bool on) = 0;
  // A link the page would go to, or open in a new window: ours to open in
  // the browser, since the page itself stays the player.
  virtual void Open(const char* url) = 0;
  // The page's process went away; the page shows nothing more.
  virtual void Crashed() = 0;
};

enum class Pointer { kMove, kDown, kUp, kEnter, kLeave };

// Modifier bits as WPE has them: Control 1, Shift 2, Alt 4, Meta 8.
class Page {
 public:
  // Loads `html` as if it came from `base` (an iframe page; the base is
  // the referrer the players see), `width` by `height` logical pixels at
  // `scale`. The pages share one session that keeps nothing on disk.
  Page(Delegate* delegate, const std::string& html, const std::string& base, int width, int height, double scale);
  ~Page();

  Page(const Page&) = delete;
  Page& operator=(const Page&) = delete;

  void Resize(int width, int height, double scale);
  // `button`: 1 primary, 2 middle, 3 secondary; `buttons` the ones held.
  void PointerEvent(Pointer kind, double x, double y, int button, unsigned buttons, unsigned modifiers);
  // Deltas in logical pixels, down and right positive.
  void Scroll(double x, double y, double dx, double dy, bool precise, unsigned modifiers);
  // `keyval` an X keysym (Unicode ones 0x01000000 + code point).
  void Key(bool down, unsigned keyval, unsigned modifiers);
  void Focus(bool on);
  // Out of fullscreen, as the page's own Escape would.
  void LeaveFullscreen();
  // Runs `script` in the page (tests).
  void Run(const std::string& script);

  struct State;

 private:
  std::unique_ptr<State> state_;
};

}  // namespace wpe_engine

#endif  // MISCORD_WPE_ENGINE_H_
