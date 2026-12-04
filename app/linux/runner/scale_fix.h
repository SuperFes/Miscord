#ifndef RUNNER_SCALE_FIX_H_
#define RUNNER_SCALE_FIX_H_

// Keeps Flutter's windows sharp after a move to a screen of another scale,
// on Wayland: see scale_fix.cc. Call once, before any window is made.
void scale_fix_install();

#endif  // RUNNER_SCALE_FIX_H_
