#ifndef RUNNER_APP_ICON_H_
#define RUNNER_APP_ICON_H_

#include <windows.h>

#include <cstdint>
#include <string>
#include <vector>

// The app icon picked in the settings: on the window (and so the taskbar),
// and on Miscord's Start menu and desktop shortcuts. `png` is the picture
// (256 pixels square at most); `id` names its .ico kept under
// %LOCALAPPDATA%\Miscord\icons. No picture puts Miscord's own back. The
// window's icons are kept in `big_icon` and `small_icon`, freed when replaced.
// Returns an error, or an empty string.
std::string SetAppIcon(HWND window, const std::vector<uint8_t>* png,
                       const std::string& id, HICON* big_icon, HICON* small_icon);

#endif  // RUNNER_APP_ICON_H_
