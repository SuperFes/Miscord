#ifndef RUNNER_KDE_TITLE_BAR_H_
#define RUNNER_KDE_TITLE_BAR_H_

#include <gtk/gtk.h>

// Asks KWin to draw `window`'s title bar in the KDE colour scheme at `path`
// (a .colors file written from Miscord's theme): on Wayland through
// org_kde_kwin_server_decoration_palette, on X11 through the
// _KDE_NET_WM_COLOR_SCHEME property. Kept and asked again if the window is
// shown anew. Elsewhere nothing listens, and nothing changes.
void kde_title_bar_set(GtkWindow* window, const char* path);

#endif  // RUNNER_KDE_TITLE_BAR_H_
