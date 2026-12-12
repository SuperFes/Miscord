#include <limits.h>
#include <string.h>
#include <unistd.h>

#include <string>

#include "my_application.h"

// `miscord ctl …` is miscord-ctl beside us (the launcher's right-click
// actions use it), without starting Flutter or GTK.
static void run_ctl(char** argv) {
  char self[PATH_MAX];
  ssize_t n = readlink("/proc/self/exe", self, sizeof(self) - 1);
  if (n <= 0) return;
  self[n] = '\0';
  std::string ctl(self);
  ctl = ctl.substr(0, ctl.rfind('/') + 1) + "miscord-ctl";
  argv[1] = const_cast<char*>(ctl.c_str());
  execv(ctl.c_str(), argv + 1);
}

int main(int argc, char** argv) {
  if (argc > 1 && strcmp(argv[1], "ctl") == 0) {
    run_ctl(argv);
    g_printerr("miscord: no miscord-ctl beside Miscord\n");
    return 3;
  }
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
