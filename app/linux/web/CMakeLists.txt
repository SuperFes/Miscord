cmake_minimum_required(VERSION 3.13)
project(miscord_web LANGUAGES CXX)

# The sites' own players, drawn off screen into Flutter textures:
#   libmiscord_web.so      the channel and textures; always built, and
#                          finds an engine at run time (web_pages.cc)
#   libmiscord_web_wpe.so  WPE WebKit, where it's here to build against
#   miscord-web-qt         Qt WebEngine, a process of its own, likewise
# Without an engine on the system the cards open on the site.
add_library(miscord_web SHARED "web_view.cc" "web_pages.cc")
target_compile_features(miscord_web PRIVATE cxx_std_17)
target_compile_options(miscord_web PRIVATE -Wall -Werror -fvisibility=hidden)
target_compile_options(miscord_web PRIVATE "$<$<NOT:$<CONFIG:Debug>>:-O3>")
target_link_libraries(miscord_web PRIVATE flutter PkgConfig::GTK ${CMAKE_DL_LIBS})
add_dependencies(miscord_web flutter_assemble)
set_target_properties(miscord_web PROPERTIES INSTALL_RPATH "$ORIGIN")

pkg_check_modules(WPE IMPORTED_TARGET wpe-webkit-2.0 wpe-platform-2.0)
if(WPE_FOUND)
  add_library(miscord_web_wpe SHARED "wpe_engine.cc")
  target_compile_features(miscord_web_wpe PRIVATE cxx_std_17)
  target_compile_options(miscord_web_wpe PRIVATE -Wall -Werror -fvisibility=hidden)
  target_compile_options(miscord_web_wpe PRIVATE "$<$<NOT:$<CONFIG:Debug>>:-O3>")
  target_link_libraries(miscord_web_wpe PRIVATE PkgConfig::WPE)
endif()

find_package(Qt6 6.5 QUIET COMPONENTS Core Gui Qml Quick WebEngineQuick)
if(Qt6_FOUND)
  add_subdirectory("qt")
endif()
