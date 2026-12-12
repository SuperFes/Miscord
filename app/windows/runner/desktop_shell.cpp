#include "desktop_shell.h"

#include <windows.h>
#include <objbase.h>
#include <propkey.h>
#include <propvarutil.h>
#include <shellapi.h>
#include <shobjidl.h>

#include <string>

namespace {

// This program, and the folder it's in.
std::wstring OwnPath() {
  wchar_t path[MAX_PATH];
  DWORD n = GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (n == 0 || n == MAX_PATH) return std::wstring();
  return std::wstring(path, n);
}

// An argument quoted for a command line, as CommandLineToArgvW reads it.
std::wstring Quote(const std::wstring& arg) {
  if (!arg.empty() && arg.find_first_of(L" \t\"") == std::wstring::npos) {
    return arg;
  }
  std::wstring out = L"\"";
  size_t slashes = 0;
  for (wchar_t c : arg) {
    if (c == L'\\') {
      slashes++;
      continue;
    }
    if (c == L'"') out.append(slashes * 2 + 1, L'\\');
    else out.append(slashes, L'\\');
    slashes = 0;
    out.push_back(c);
  }
  out.append(slashes * 2, L'\\');
  out.push_back(L'"');
  return out;
}

}  // namespace

int RunCtlIfAsked() {
  int argc = 0;
  wchar_t** argv = CommandLineToArgvW(GetCommandLineW(), &argc);
  if (argv == nullptr) return -1;
  if (argc < 2 || std::wstring(argv[1]) != L"ctl") {
    LocalFree(argv);
    return -1;
  }
  std::wstring self = OwnPath();
  std::wstring ctl = self.substr(0, self.find_last_of(L"\\/") + 1) + L"miscord-ctl.exe";
  std::wstring line = Quote(ctl);
  for (int i = 2; i < argc; i++) line += L" " + Quote(argv[i]);
  LocalFree(argv);

  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process{};
  if (!CreateProcessW(ctl.c_str(), line.data(), nullptr, nullptr, FALSE,
                      CREATE_NO_WINDOW, nullptr, nullptr, &startup,
                      &process)) {
    return 3;
  }
  WaitForSingleObject(process.hProcess, 10000);
  DWORD code = 1;
  GetExitCodeProcess(process.hProcess, &code);
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  return static_cast<int>(code);
}

namespace {

struct Task {
  const wchar_t* title;
  const wchar_t* arguments;
};

constexpr Task kTasks[] = {
    {L"Mute or unmute", L"ctl mute toggle"},
    {L"Deafen or undeafen", L"ctl deafen toggle"},
    {L"Leave the call", L"ctl leave"},
    {L"Do Not Disturb", L"ctl status dnd"},
    {L"Online", L"ctl status online"},
};

IShellLinkW* MakeTask(const std::wstring& exe, const Task& task) {
  IShellLinkW* link = nullptr;
  if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&link)))) {
    return nullptr;
  }
  link->SetPath(exe.c_str());
  link->SetArguments(task.arguments);
  link->SetIconLocation(exe.c_str(), 0);
  link->SetDescription(task.title);
  IPropertyStore* props = nullptr;
  if (SUCCEEDED(link->QueryInterface(IID_PPV_ARGS(&props)))) {
    PROPVARIANT title;
    if (SUCCEEDED(InitPropVariantFromString(task.title, &title))) {
      props->SetValue(PKEY_Title, title);
      props->Commit();
      PropVariantClear(&title);
    }
    props->Release();
  }
  return link;
}

}  // namespace

void SetJumpList() {
  std::wstring exe = OwnPath();
  if (exe.empty()) return;
  ICustomDestinationList* list = nullptr;
  if (FAILED(CoCreateInstance(CLSID_DestinationList, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&list)))) {
    return;
  }
  UINT max_slots = 0;
  IObjectArray* removed = nullptr;
  if (SUCCEEDED(list->BeginList(&max_slots, IID_PPV_ARGS(&removed)))) {
    IObjectCollection* tasks = nullptr;
    if (SUCCEEDED(CoCreateInstance(CLSID_EnumerableObjectCollection, nullptr,
                                   CLSCTX_INPROC_SERVER,
                                   IID_PPV_ARGS(&tasks)))) {
      for (const Task& task : kTasks) {
        if (IShellLinkW* link = MakeTask(exe, task)) {
          tasks->AddObject(link);
          link->Release();
        }
      }
      IObjectArray* array = nullptr;
      if (SUCCEEDED(tasks->QueryInterface(IID_PPV_ARGS(&array)))) {
        list->AddUserTasks(array);
        array->Release();
      }
      tasks->Release();
    }
    list->CommitList();
    if (removed != nullptr) removed->Release();
  }
  list->Release();
}
