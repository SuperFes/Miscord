// YouTube's player through the engine: `f` asks for fullscreen, leaving
// gives it back, and its title opens in the browser.
// Build from app/linux/web:
//   g++ -std=c++17 -o /tmp/x test/fullscreen.cc web_pages.cc $(pkg-config --cflags --libs gio-2.0) -ldl
// and run with MISCORD_WEB_DIR set to where libmiscord_web_wpe.so and
// miscord-web-qt are (MISCORD_WEB=wpe or qt picks one).
#include <glib.h>

#include <cstdio>
#include <string>

#include "../web_page.h"

namespace {
GMainLoop* loop;
int fullscreen_on = 0, fullscreen_off = 0, opened = 0;
class D : public web::Delegate {
  void Frame(const uint8_t* rgba, int w, int h) override {
    if (!save) return;
    save = false;
    FILE* f = fopen("fs-frame.ppm", "wb");
    fprintf(f, "P6 %d %d 255\n", w, h);
    for (int i = 0; i < w * h; i++) fwrite(rgba + i * 4, 1, 3, f);
    fclose(f);
  }
 public:
  bool save = false;
 private:
  void Cursor(const char*) override {}
  void Fullscreen(bool on) override {
    fprintf(stderr, "fullscreen %d\n", on);
    (on ? fullscreen_on : fullscreen_off)++;
  }
  void Open(const char* url) override {
    fprintf(stderr, "open %s\n", url);
    opened++;
  }
  void Crashed() override { fprintf(stderr, "crashed\n"); }
};
}  // namespace

int main() {
  loop = g_main_loop_new(nullptr, FALSE);
  std::string html =
      "<!doctype html><style>html,body{margin:0;height:100%}iframe{border:0;width:100%;height:100%}</style>"
      "<iframe src=\"https://www.youtube-nocookie.com/embed/jNQXAC9IVRw?autoplay=1&rel=0\" "
      "allow=\"autoplay; fullscreen\" allowfullscreen></iframe>";
  static D d;
  static auto page = web::NewPage(&d, html, "https://miscord.me/", 640, 360, 1.0);
  fprintf(stderr, "engine %s\n", web::EngineName(web::Available()));
  if (!page) return 1;
  page->Focus(true);
  static int tick = 0;
  g_timeout_add(500, [](gpointer) -> gboolean {
    tick++;
    if (tick == 10) {
      // Into the player first, as a click would.
      page->PointerEvent(web::Pointer::kEnter, 320, 300, 0, 0, 0);
      page->PointerEvent(web::Pointer::kMove, 320, 300, 0, 0, 0);
      page->PointerEvent(web::Pointer::kDown, 320, 200, 1, 1, 0);
      page->PointerEvent(web::Pointer::kUp, 320, 200, 1, 0, 0);
    }
    if (tick == 12) { page->Key(true, 'f', 0); page->Key(false, 'f', 0); }
    if (tick == 16) page->LeaveFullscreen();
    if (tick == 19) {
      page->PointerEvent(web::Pointer::kMove, 110, 24, 0, 0, 0);
      d.save = true;
    }
    if (tick == 20) {
      // The title, top left.
      page->PointerEvent(web::Pointer::kMove, 120, 22, 0, 0, 0);
      page->PointerEvent(web::Pointer::kDown, 120, 22, 1, 1, 0);
      page->PointerEvent(web::Pointer::kUp, 120, 22, 1, 0, 0);
    }
    if (tick == 26) {
      fprintf(stderr, "on %d off %d opened %d\n", fullscreen_on, fullscreen_off, opened);
      g_main_loop_quit(loop);
    }
    return TRUE;
  }, nullptr);
  g_main_loop_run(loop);
}
