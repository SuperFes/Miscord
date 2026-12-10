#ifndef MISCORD_WEB_PAGE_H_
#define MISCORD_WEB_PAGE_H_

#include <cstdint>
#include <memory>
#include <string>

// A web page drawn off screen, for the official players of the sites that
// only allow those (YouTube, Vimeo, TikTok, Spotify, SoundCloud): by WPE
// WebKit in-process where the system has it (libmiscord_web_wpe.so), or by
// Qt WebEngine in a helper process (miscord-web-qt) where it has that
// instead. Frames come to a delegate; input goes to the page. No Flutter in
// here, so a test can drive a real page without the app.
namespace web {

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
  // A link the page would open in a new window: ours to open in the
  // browser, since the page itself stays the player.
  virtual void Open(const char* url) = 0;
  // The page's process went away; the page shows nothing more.
  virtual void Crashed() = 0;
};

enum class Pointer { kMove, kDown, kUp, kEnter, kLeave };

// Modifier bits: Control 1, Shift 2, Alt 4, Meta 8.
class Page {
 public:
  virtual ~Page() = default;
  virtual void Resize(int width, int height, double scale) = 0;
  // `button`: 1 primary, 2 middle, 3 secondary; `buttons` the ones held, as
  // bits 1, 2 and 4.
  virtual void PointerEvent(Pointer kind, double x, double y, int button, unsigned buttons, unsigned modifiers) = 0;
  // Deltas in logical pixels, down and right positive.
  virtual void Scroll(double x, double y, double dx, double dy, bool precise, unsigned modifiers) = 0;
  // `keyval` an X keysym (Unicode ones 0x01000000 + code point).
  virtual void Key(bool down, unsigned keyval, unsigned modifiers) = 0;
  virtual void Focus(bool on) = 0;
  // Out of fullscreen, as the page's own Escape would.
  virtual void LeaveFullscreen() = 0;
};

enum class Engine { kNone, kWpe, kQt };

// Which engine pages get here, looked for the first time it's asked:
// MISCORD_WEB (wpe, qt or none) chooses, for trying one or the other.
Engine Available();
const char* EngineName(Engine engine);

// Loads `html` as if it came from `base` (an iframe page; the base is the
// referrer the players see), `width` by `height` logical pixels at
// `scale`. Null when there's no engine.
std::unique_ptr<Page> NewPage(Delegate* delegate, const std::string& html, const std::string& base, int width,
                              int height, double scale);

}  // namespace web

#endif  // MISCORD_WEB_PAGE_H_
