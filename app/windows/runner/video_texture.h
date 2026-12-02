#ifndef RUNNER_VIDEO_TEXTURE_H_
#define RUNNER_VIDEO_TEXTURE_H_

#include <flutter/flutter_engine.h>

// "miscord/video": textures a call's video is drawn into, as on Linux
// (linux/runner/video_texture.cc). Each is a pixel buffer the core fills
// (core/crates/miscord-bridge/src/video.rs).
void VideoTexturesRegister(flutter::FlutterEngine* engine);

#endif  // RUNNER_VIDEO_TEXTURE_H_
