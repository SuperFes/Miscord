# Miscord on Windows

Each release has two downloads for 64-bit Windows:

- **`Miscord-<version>-windows-x64-setup.exe`**, the installer. It installs for
  you alone, in `%LOCALAPPDATA%\Programs\Miscord`, so no administrator is
  needed. It adds Miscord to the Start menu, opens `matrix:` links in it, and
  uninstalls cleanly from Settings → Apps. Miscord installed this way updates
  itself: when a new release is out, Update downloads its installer, checks it
  against the release's checksums, and on Restart runs it quietly. That closes
  Miscord, puts the new one in place and opens it again.
- **`Miscord-<version>-windows-x64.zip`**, the same files to unzip anywhere and
  run `miscord.exe`. It tells you when a release is out, and you download that
  yourself.

With winget, once it's been accepted there:

```powershell
winget install SuperFes.Miscord
```

## Trying channels in their own windows

A channel or DM in a window of its own (Shift+click, or **Open in new
window**), and a call popped out, are on for Linux under Wayland but not yet
on Windows: Flutter's support for more than one window starts with the app
there, so a fault in it would keep Miscord from opening. To try them, start
Miscord with `MISCORD_MORE_WINDOWS` set to `1`:

```powershell
$env:MISCORD_MORE_WINDOWS = '1'; & "$env:LOCALAPPDATA\Programs\Miscord\miscord.exe"
```

Without it Miscord starts as usual. The same works on Linux under X11.

## Building the installer

On Windows with [Inno Setup 6](https://jrsoftware.org/isinfo.php), after
`flutter build windows --release` in `app\`:

```powershell
& "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" /DAppVersion=0.33.0 /DFileVersion=0.33.0 `
  "/DSourceDir=$PWD\build\windows\x64\runner\Release" "/DOutputDir=$PWD\build" windows\installer\miscord.iss
```

## winget (for maintainers)

`.github/workflows/winget.yml` writes the manifests from a published release
(not a draft: winget checks the installer can be downloaded) and submits
them to microsoft/winget-pkgs as a pull request. It needs the `WINGET_TOKEN`
secret: a classic GitHub token with `public_repo` and `workflow`, from an
account that may open pull requests there. Without it, the workflow prints the manifests and
stops. It can also be run from the Actions tab for a release already out.

No Windows machine is needed for any of this. The workflow runs on GitHub's
Windows runners. To make the token:

1. Go to github.com → your picture → Settings → Developer settings →
   Personal access tokens → **Tokens (classic)** → Generate new token
   (classic). Fine-grained tokens can't open pull requests in someone else's
   repository, so use a classic one.
2. Name it `winget`, pick an expiry (or none), and tick **public_repo** and
   **workflow**. wingetcreate first brings your fork of winget-pkgs up to
   date, and GitHub refuses that without **workflow** whenever Microsoft has
   changed their own workflows since ("The forked repository could not be
   synced").
3. Generate it and copy it. GitHub shows it only once.
4. In this repository, go to Settings → Secrets and variables → Actions → New
   repository secret, name it `WINGET_TOKEN`, and paste the token. Or run
   `gh secret set WINGET_TOKEN --repo SuperFes/Miscord`, which asks for it.

The first submission forks microsoft/winget-pkgs into your account and opens
a pull request from that fork. On that first pull request, Microsoft's bot
asks you to agree to their contributor licence, by a comment on the pull
request. After that, each published release is submitted by itself. Each one
waits for winget's checks and a reviewer, which usually takes a day or two.
