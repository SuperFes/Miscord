#ifndef MISCORD_WEB_BACKEND_H_
#define MISCORD_WEB_BACKEND_H_

// The WPE WebKit engine's side of libmiscord_web, in libmiscord_web_wpe.so,
// as plain C: the two are built on different machines (the engine where
// there's a WPE WebKit new enough, the rest with the app), so nothing of
// either's C++ crosses between them.

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// What a page tells whoever shows it, on the GLib main thread; see
// web::Delegate (web_page.h).
typedef struct {
  void* data;
  void (*frame)(void* data, const uint8_t* rgba, int width, int height);
  void (*cursor)(void* data, const char* name);
  void (*fullscreen)(void* data, int on);
  void (*open)(void* data, const char* url);
  void (*crashed)(void* data);
} MiscordWebDelegate;

typedef struct MiscordWebPage MiscordWebPage;

// Version 1. A later engine may add to the end; never changes what's here.
typedef struct {
  uint32_t version;
  // `delegate` is copied; `html` loaded as if from `base`.
  MiscordWebPage* (*page_new)(const MiscordWebDelegate* delegate, const char* html, const char* base, int width,
                              int height, double scale);
  void (*page_free)(MiscordWebPage* page);
  void (*resize)(MiscordWebPage* page, int width, int height, double scale);
  // `kind` a web::Pointer.
  void (*pointer)(MiscordWebPage* page, int kind, double x, double y, int button, unsigned buttons, unsigned modifiers);
  void (*scroll)(MiscordWebPage* page, double x, double y, double dx, double dy, int precise, unsigned modifiers);
  void (*key)(MiscordWebPage* page, int down, unsigned keyval, unsigned modifiers);
  void (*focus)(MiscordWebPage* page, int on);
  void (*leave_fullscreen)(MiscordWebPage* page);
  void (*run)(MiscordWebPage* page, const char* script);
} MiscordWebBackend;

// libmiscord_web_wpe.so's one export.
const MiscordWebBackend* miscord_web_wpe_backend(void);

#ifdef __cplusplus
}
#endif

#endif  // MISCORD_WEB_BACKEND_H_
