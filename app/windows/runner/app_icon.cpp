#include "app_icon.h"

#include <objbase.h>
#include <shlobj.h>
#include <shobjidl.h>

#include <fstream>

#include "resource.h"

namespace {

std::wstring Wide(const std::string& text) {
  int n = MultiByteToWideChar(CP_UTF8, 0, text.data(),
                              static_cast<int>(text.size()), nullptr, 0);
  std::wstring out(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      out.data(), n);
  return out;
}

std::wstring KnownFolder(REFKNOWNFOLDERID id) {
  PWSTR path = nullptr;
  std::wstring out;
  if (SUCCEEDED(SHGetKnownFolderPath(id, 0, nullptr, &path))) out = path;
  CoTaskMemFree(path);
  return out;
}

std::wstring OwnPath() {
  wchar_t path[MAX_PATH];
  DWORD n = GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (n == 0 || n == MAX_PATH) return std::wstring();
  return std::wstring(path, n);
}

// The PNG's width and height, from its IHDR.
bool PngSize(const std::vector<uint8_t>& png, uint32_t* width,
             uint32_t* height) {
  if (png.size() < 24 || png[0] != 0x89 || png[1] != 'P') return false;
  auto be = [&png](size_t at) {
    return (uint32_t(png[at]) << 24) | (uint32_t(png[at + 1]) << 16) |
           (uint32_t(png[at + 2]) << 8) | uint32_t(png[at + 3]);
  };
  *width = be(16);
  *height = be(20);
  return *width > 0 && *width <= 256 && *height > 0 && *height <= 256;
}

// An .ico holding the PNG as it is, as Windows Vista and later read them.
bool WriteIco(const std::wstring& path, const std::vector<uint8_t>& png,
              uint32_t width, uint32_t height) {
  std::ofstream out(path, std::ios::binary | std::ios::trunc);
  if (!out) return false;
  auto u16 = [&out](uint16_t v) { out.write(reinterpret_cast<char*>(&v), 2); };
  auto u32 = [&out](uint32_t v) { out.write(reinterpret_cast<char*>(&v), 4); };
  u16(0);  // reserved
  u16(1);  // an icon
  u16(1);  // one picture
  out.put(static_cast<char>(width == 256 ? 0 : width));
  out.put(static_cast<char>(height == 256 ? 0 : height));
  out.put(0);  // no palette
  out.put(0);  // reserved
  u16(1);      // planes
  u16(32);     // bits per pixel
  u32(static_cast<uint32_t>(png.size()));
  u32(6 + 16);  // where the picture starts
  out.write(reinterpret_cast<const char*>(png.data()),
            static_cast<std::streamsize>(png.size()));
  return out.good();
}

// Points a shortcut of ours, if it's there, at the icon.
void RelinkIcon(const std::wstring& lnk, const std::wstring& icon, int index) {
  if (GetFileAttributesW(lnk.c_str()) == INVALID_FILE_ATTRIBUTES) return;
  IShellLinkW* link = nullptr;
  if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&link)))) {
    return;
  }
  IPersistFile* file = nullptr;
  if (SUCCEEDED(link->QueryInterface(IID_PPV_ARGS(&file)))) {
    if (SUCCEEDED(file->Load(lnk.c_str(), STGM_READWRITE))) {
      // Only ours: one that starts this Miscord.
      wchar_t target[MAX_PATH] = {};
      link->GetPath(target, MAX_PATH, nullptr, 0);
      if (_wcsicmp(target, OwnPath().c_str()) == 0 &&
          SUCCEEDED(link->SetIconLocation(icon.c_str(), index)) &&
          SUCCEEDED(file->Save(lnk.c_str(), TRUE))) {
        SHChangeNotify(SHCNE_UPDATEITEM, SHCNF_PATHW, lnk.c_str(), nullptr);
      }
    }
    file->Release();
  }
  link->Release();
}

}  // namespace

std::string SetAppIcon(HWND window, const std::vector<uint8_t>* png,
                       const std::string& id, HICON* big_icon, HICON* small_icon) {
  HICON new_big = nullptr;
  HICON new_small = nullptr;
  std::wstring icon_path;
  int icon_index = 0;
  if (png == nullptr) {
    HINSTANCE self = GetModuleHandle(nullptr);
    new_big = static_cast<HICON>(LoadImageW(
        self, MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
        GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), 0));
    new_small = static_cast<HICON>(LoadImageW(
        self, MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
        GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0));
    icon_path = OwnPath();
  } else {
    uint32_t width = 0, height = 0;
    if (!PngSize(*png, &width, &height)) return "not a PNG of 256 pixels or less";
    auto make = [png](int side) {
      return CreateIconFromResourceEx(
          const_cast<PBYTE>(png->data()), static_cast<DWORD>(png->size()),
          TRUE, 0x00030000, side, side, LR_DEFAULTCOLOR);
    };
    new_big = make(GetSystemMetrics(SM_CXICON));
    new_small = make(GetSystemMetrics(SM_CXSMICON));
    if (new_big == nullptr) return "Windows couldn't read the picture";
    std::wstring dir = KnownFolder(FOLDERID_LocalAppData);
    if (!dir.empty()) {
      dir += L"\\Miscord";
      CreateDirectoryW(dir.c_str(), nullptr);
      dir += L"\\icons";
      CreateDirectoryW(dir.c_str(), nullptr);
      icon_path = dir + L"\\" + Wide(id) + L".ico";
      if (!WriteIco(icon_path, *png, width, height)) icon_path.clear();
    }
  }
  SendMessageW(window, WM_SETICON, ICON_BIG, reinterpret_cast<LPARAM>(new_big));
  SendMessageW(window, WM_SETICON, ICON_SMALL,
               reinterpret_cast<LPARAM>(new_small ? new_small : new_big));
  if (*big_icon) DestroyIcon(*big_icon);
  if (*small_icon) DestroyIcon(*small_icon);
  *big_icon = new_big;
  *small_icon = new_small;
  if (icon_path.empty()) return "couldn't save the icon for the shortcuts";
  // The installer's shortcuts: the Start menu's, and the desktop's if
  // asked for; and the taskbar's, if it's pinned there.
  for (const KNOWNFOLDERID& folder : {FOLDERID_Programs, FOLDERID_Desktop}) {
    std::wstring dir = KnownFolder(folder);
    if (!dir.empty()) RelinkIcon(dir + L"\\Miscord.lnk", icon_path, icon_index);
  }
  std::wstring roaming = KnownFolder(FOLDERID_RoamingAppData);
  if (!roaming.empty()) {
    RelinkIcon(roaming +
                   L"\\Microsoft\\Internet Explorer\\Quick Launch\\User "
                   L"Pinned\\TaskBar\\Miscord.lnk",
               icon_path, icon_index);
  }
  return std::string();
}
