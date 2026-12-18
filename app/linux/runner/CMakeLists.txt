cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "kde_title_bar.cc"
  "main.cc"
  "my_application.cc"
  "scale_fix.cc"
  "taskbar_icon.cc"
  "video_texture.cc"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the application ID.
add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Add dependency libraries. Add any application-specific dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)
# video_texture.cc finds libmiscord_bridge's video functions at run time.
target_link_libraries(${BINARY_NAME} PRIVATE ${CMAKE_DL_LIBS})

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# The taskbar icon on Wayland goes through xdg-toplevel-icon-v1 (KDE Plasma),
# when the protocol's description is here to build it from; with it,
# MISCORD_TOPLEVEL_ICON also brings Wayland to kde_title_bar.cc.
find_program(WAYLAND_SCANNER wayland-scanner)
pkg_check_modules(WAYLAND_CLIENT IMPORTED_TARGET wayland-client)
# The protocols are kept here (protocols/, MIT, from wayland-protocols
# 1.50): the AppImage is built on Ubuntu 22.04, whose wayland-protocols
# is older than xdg-toplevel-icon, which left both this and KDE's title
# bar colours out of it.
set(TOPLEVEL_ICON_XML "${CMAKE_CURRENT_SOURCE_DIR}/protocols/xdg-toplevel-icon-v1.xml")
set(XDG_SHELL_XML "${CMAKE_CURRENT_SOURCE_DIR}/protocols/xdg-shell.xml")
if(WAYLAND_SCANNER AND WAYLAND_CLIENT_FOUND AND EXISTS "${TOPLEVEL_ICON_XML}" AND EXISTS "${XDG_SHELL_XML}")
  enable_language(C)
  set(PROTOCOL_DIR "${CMAKE_CURRENT_BINARY_DIR}/protocols")
  file(MAKE_DIRECTORY "${PROTOCOL_DIR}")
  foreach(xml "${TOPLEVEL_ICON_XML}" "${XDG_SHELL_XML}")
    get_filename_component(name "${xml}" NAME_WE)
    add_custom_command(
      OUTPUT "${PROTOCOL_DIR}/${name}-client-protocol.h" "${PROTOCOL_DIR}/${name}-protocol.c"
      COMMAND "${WAYLAND_SCANNER}" client-header "${xml}" "${PROTOCOL_DIR}/${name}-client-protocol.h"
      COMMAND "${WAYLAND_SCANNER}" private-code "${xml}" "${PROTOCOL_DIR}/${name}-protocol.c"
      DEPENDS "${xml}")
    target_sources(${BINARY_NAME} PRIVATE "${PROTOCOL_DIR}/${name}-protocol.c" "${PROTOCOL_DIR}/${name}-client-protocol.h")
  endforeach()
  target_include_directories(${BINARY_NAME} PRIVATE "${PROTOCOL_DIR}")
  target_compile_definitions(${BINARY_NAME} PRIVATE MISCORD_TOPLEVEL_ICON)
  target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::WAYLAND_CLIENT ${CMAKE_DL_LIBS})
  # GDK's wl_proxy_add_listener calls have to reach ours (taskbar_icon.cc).
  target_link_options(${BINARY_NAME} PRIVATE "-Wl,--export-dynamic-symbol=wl_proxy_add_listener")
endif()
