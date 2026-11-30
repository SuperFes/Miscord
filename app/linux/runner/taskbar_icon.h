#ifndef RUNNER_TASKBAR_ICON_H_
#define RUNNER_TASKBAR_ICON_H_

#include <gtk/gtk.h>

// Sets the icon the taskbar shows for `window` from the PNG at `path`: the
// window icon on X11, and on Wayland through xdg-toplevel-icon-v1 where the
// compositor has it (KDE Plasma), since there the taskbar otherwise only
// knows the .desktop file's icon. Kept and set again if the window is
// shown anew.
void taskbar_icon_set(GtkWindow* window, const char* path);

#endif  // RUNNER_TASKBAR_ICON_H_
