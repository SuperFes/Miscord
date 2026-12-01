#ifndef RUNNER_VIDEO_TEXTURE_H_
#define RUNNER_VIDEO_TEXTURE_H_

#include <flutter_linux/flutter_linux.h>

// "miscord/video": textures for the video in calls. "create" makes one and
// returns {texture, view}: Flutter's texture ID, and the view Rust draws
// into (show_video); "dispose" with the view frees both. Frames come from
// libmiscord_bridge, which Dart has loaded by the time it asks.
void video_textures_register(FlView* view);

#endif  // RUNNER_VIDEO_TEXTURE_H_
