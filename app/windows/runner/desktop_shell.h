#ifndef RUNNER_DESKTOP_SHELL_H_
#define RUNNER_DESKTOP_SHELL_H_

// `miscord.exe ctl …`: miscord-ctl.exe beside us, run without a console
// window flashing up (the jump list's tasks use it). Returns its exit
// code, or -1 when this launch isn't one of those.
int RunCtlIfAsked();

// The taskbar button's jump list: mute, deafen, leave the call, Do Not
// Disturb and online, each `miscord.exe ctl …`.
void SetJumpList();

#endif  // RUNNER_DESKTOP_SHELL_H_
