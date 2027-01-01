# Miscord for Sailfish OS: the app, its Rust core and Flutter's engine,
# drawn by app/sailfish/runner.
# Built by app/sailfish/build.sh in Jolla's Sailfish SDK; the Flutter
# bundle and engine are prepared on the host into sailfish/stage/.
# build.sh sets the version from VERSION.
%define miscord_version 0.0.0
Name:       harbour-miscord
Summary:    Chat, voice and video on Matrix, with servers and channels
Version:    %{miscord_version}
Release:    1
License:    MIT
URL:        https://github.com/SuperFes/Miscord
Source0:    %{name}-%{version}.tar.gz
BuildRequires: cmake
BuildRequires: pkgconfig(Qt5Gui)
BuildRequires: pkgconfig(Qt5Qml)
BuildRequires: pkgconfig(Qt5Positioning)
BuildRequires: pkgconfig(mlite5)
BuildRequires: pkgconfig(keepalive)
BuildRequires: pkgconfig(egl)
BuildRequires: pkgconfig(glesv2)
BuildRequires: pkgconfig(gstreamer-1.0)
BuildRequires: pkgconfig(gstreamer-app-1.0)
BuildRequires: pkgconfig(gstreamer-video-1.0)
BuildRequires: pkgconfig(libresourceqt5)
# The engine bundles its own C++ library and needs nothing more; libmpv
# needs the phone's ffmpeg, which RPM finds by itself. Nothing in lib/ is
# offered to other packages.
%define __provides_exclude_from ^%{_datadir}/%{name}/lib/.*$
%define __requires_exclude ^(libflutter_engine|libmiscord_bridge|libmpv).*$

%description
Miscord is a Matrix client shaped like the chat apps people already know:
servers with channels, voice and video calls, and end-to-end encryption.

%prep
%setup -q -n %{name}-%{version}

%build
cmake -S runner -B build -DCMAKE_BUILD_TYPE=Release -DAPP_NAME=%{name} -DENGINE_DIR=$PWD/stage/engine -DCMAKE_INSTALL_PREFIX=%{_prefix}
cmake --build build -j4

%install
DESTDIR=%{buildroot} cmake --install build
mkdir -p %{buildroot}%{_bindir}
ln -s ../share/%{name}/%{name} %{buildroot}%{_bindir}/%{name}
mkdir -p %{buildroot}%{_datadir}/%{name}/lib
install -m 755 stage/lib/*.so* %{buildroot}%{_datadir}/%{name}/lib/
cp -r stage/bundle/. %{buildroot}%{_datadir}/%{name}/
install -D -m 644 rpm/%{name}.service %{buildroot}%{_datadir}/dbus-1/services/app.miscord.harbour_miscord.service
install -D -m 644 rpm/%{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
install -D -m 644 stage/icon.png %{buildroot}%{_datadir}/icons/hicolor/172x172/apps/%{name}.png

%post
# A Miscord already running quits, so its next start is this version
# (runner/main.cpp); one from before 0.50 just ends.
pkill -HUP -x %{name} || :

%files
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/dbus-1/services/app.miscord.harbour_miscord.service
%{_datadir}/icons/hicolor/172x172/apps/%{name}.png
