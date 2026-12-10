// Loads a player page through the engine, as the app would, and saves
// frames: web/test/play <player URL> <out dir> [click after seconds].
// Not part of the app; for trying players against WPE by hand.
// Build from app/linux/web:
//   g++ -std=c++17 -o /tmp/x test/play.cc web_pages.cc $(pkg-config --cflags --libs gio-2.0) -ldl
// and run with MISCORD_WEB_DIR set to where libmiscord_web_wpe.so and
// miscord-web-qt are (MISCORD_WEB=wpe or qt picks one).
#include <glib.h>

#include <cstdio>
#include <string>

#include "../web_page.h"

namespace {

GMainLoop* loop;

class Saver : public web::Delegate {
 public:
  explicit Saver(std::string dir) : dir_(std::move(dir)) {}
  void Frame(const uint8_t* rgba, int w, int h) override {
    frames_++;
    last_ = rgba;
    w_ = w;
    h_ = h;
  }
  void Save(const char* name) {
    if (last_ == nullptr) {
      fprintf(stderr, "no frame for %s\n", name);
      return;
    }
    std::string path = dir_ + "/" + name + ".ppm";
    FILE* f = fopen(path.c_str(), "wb");
    fprintf(f, "P6 %d %d 255\n", w_, h_);
    for (int i = 0; i < w_ * h_; i++) fwrite(last_ + i * 4, 1, 3, f);
    fclose(f);
    fprintf(stderr, "%s: frame %d, %dx%d\n", name, frames_, w_, h_);
  }
  void Cursor(const char* name) override { fprintf(stderr, "cursor %s\n", name); }
  void Fullscreen(bool on) override { fprintf(stderr, "fullscreen %d\n", on); }
  void Open(const char* url) override { fprintf(stderr, "open %s\n", url); }
  void Crashed() override { fprintf(stderr, "crashed\n"); }
  int frames_ = 0;

 private:
  std::string dir_;
  const uint8_t* last_ = nullptr;
  int w_ = 0, h_ = 0;
};

}  // namespace

int main(int argc, char** argv) {
  if (argc < 3) return 2;
  loop = g_main_loop_new(nullptr, FALSE);
  std::string html =
      "<!doctype html><html><head><meta charset=utf-8><style>html,body{margin:0;height:100%;overflow:hidden;"
      "background:#000}iframe{border:0;width:100%;height:100%;display:block}</style></head><body>"
      "<iframe src=\"" + std::string(argv[1]) +
      "\" allow=\"autoplay; encrypted-media; fullscreen; picture-in-picture\" allowfullscreen></iframe></body></html>";
  static Saver saver(argv[2]);
  static auto page = web::NewPage(&saver, html, "https://miscord.me/", 640, 360, 1.0);
  fprintf(stderr, "engine %s\n", web::EngineName(web::Available()));
  if (!page) return 1;
  page->Focus(true);
  static int click = argc > 3 ? atoi(argv[3]) : 0;
  static int tick = 0;
  g_timeout_add_seconds(1, [](gpointer) -> gboolean {
    tick++;
    if (tick == 6) saver.Save("a-6s");
    if (click && tick == click) {
      page->PointerEvent(web::Pointer::kEnter, 320, 180, 0, 0, 0);
      page->PointerEvent(web::Pointer::kMove, 320, 180, 0, 0, 0);
      page->PointerEvent(web::Pointer::kDown, 320, 180, 1, 1, 0);
      page->PointerEvent(web::Pointer::kUp, 320, 180, 1, 0, 0);
      fprintf(stderr, "clicked\n");
    }
    if (tick == 12) saver.Save("b-12s");
    if (tick == 14) saver.Save("c-14s");
    if (tick == 15) {
      fprintf(stderr, "frames %d\n", saver.frames_);
      g_main_loop_quit(loop);
    }
    return TRUE;
  }, nullptr);
  g_main_loop_run(loop);
  return 0;
}
