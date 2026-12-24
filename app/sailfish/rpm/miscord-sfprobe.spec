# A test of the Sailfish runner with a tiny Flutter app, before Miscord.
# Built by app/sailfish/build.sh in Jolla's Sailfish SDK; the Flutter
# bundle and engine are prepared on the host into sailfish/stage/.
Name:       miscord-sfprobe
Summary:    Miscord's Sailfish runner test
Version:    0.8
Release:    1
License:    MIT
URL:        https://github.com/SuperFes/Miscord
Source0:    %{name}-%{version}.tar.gz
BuildRequires: cmake
BuildRequires: pkgconfig(Qt5Gui)
BuildRequires: pkgconfig(mlite5)
# The engine bundles its own C++ library and needs nothing more.
%define __provides_exclude_from ^%{_datadir}/%{name}/lib/.*$
%define __requires_exclude ^libflutter_engine.*$

%description
Draws a small Flutter app with Miscord's Sailfish runner, to check the
window, touch, keyboard and clipboard.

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
install -m 755 stage/lib/*.so %{buildroot}%{_datadir}/%{name}/lib/
cp -r stage/bundle/. %{buildroot}%{_datadir}/%{name}/
install -D -m 644 rpm/%{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
install -D -m 644 stage/icon.png %{buildroot}%{_datadir}/icons/hicolor/172x172/apps/%{name}.png

%files
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/172x172/apps/%{name}.png
