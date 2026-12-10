cmake_minimum_required(VERSION 3.13)
project(miscord_web LANGUAGES CXX)

# libmiscord_web.so: web pages for the sites' own players, drawn by WPE
# WebKit into Flutter textures. The runner loads it if it's there, so
# Miscord still starts on a system without WPE WebKit.
add_library(miscord_web SHARED "web_engine.cc" "web_view.cc")
target_compile_features(miscord_web PRIVATE cxx_std_17)
target_compile_options(miscord_web PRIVATE -Wall -Werror -fvisibility=hidden)
target_compile_options(miscord_web PRIVATE "$<$<NOT:$<CONFIG:Debug>>:-O3>")
target_link_libraries(miscord_web PRIVATE flutter PkgConfig::GTK PkgConfig::WPE)
add_dependencies(miscord_web flutter_assemble)
set_target_properties(miscord_web PROPERTIES INSTALL_RPATH "$ORIGIN")
