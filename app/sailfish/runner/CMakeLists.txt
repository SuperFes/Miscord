cmake_minimum_required(VERSION 3.10)
project(miscord-sailfish-runner CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC OFF)

# APP_NAME: the binary's name, which is also /usr/share/<name>, where the
# engine (lib/), the app's AOT code, its assets and ICU data live.
set(APP_NAME "harbour-miscord" CACHE STRING "Binary and share directory name")
# ENGINE_DIR: holds libflutter_engine.so and flutter_embedder.h.
set(ENGINE_DIR "" CACHE PATH "Flutter engine for aarch64 Linux")

find_package(Qt5 5.6 REQUIRED COMPONENTS Gui DBus Qml Positioning)
find_package(PkgConfig REQUIRED)
# MGConfItem, for Sailfish's dconf settings (the notch).
pkg_check_modules(MLITE REQUIRED mlite5)
# Nemo keepalive (waking the phone to check while out of sight), and EGL
# for the engine's image-upload context.
pkg_check_modules(KEEPALIVE REQUIRED keepalive)
pkg_check_modules(EGL REQUIRED egl)
# GLES, for drawing video frames (video.h).
pkg_check_modules(GLES REQUIRED glesv2)
# GStreamer, for the cameras through droidcamsrc (camera.h).
pkg_check_modules(GST REQUIRED gstreamer-1.0 gstreamer-app-1.0 gstreamer-video-1.0)
# The resource manager, for a call's sound to be a call's (call_audio.h).
pkg_check_modules(RESOURCE REQUIRED libresourceqt5)

add_executable(${APP_NAME} main.cpp)
target_include_directories(${APP_NAME} PRIVATE ${ENGINE_DIR} ${Qt5Gui_PRIVATE_INCLUDE_DIRS} ${MLITE_INCLUDE_DIRS} ${KEEPALIVE_INCLUDE_DIRS} ${EGL_INCLUDE_DIRS} ${GLES_INCLUDE_DIRS} ${GST_INCLUDE_DIRS} ${RESOURCE_INCLUDE_DIRS})
target_link_libraries(${APP_NAME} PRIVATE Qt5::Gui Qt5::DBus Qt5::Qml Qt5::Positioning ${MLITE_LIBRARIES} ${KEEPALIVE_LIBRARIES} ${EGL_LIBRARIES} ${GLES_LIBRARIES} ${GST_LIBRARIES} ${RESOURCE_LIBRARIES} ${ENGINE_DIR}/libflutter_engine.so dl pthread)
set_target_properties(${APP_NAME} PROPERTIES
  BUILD_WITH_INSTALL_RPATH ON
  INSTALL_RPATH "/usr/share/${APP_NAME}/lib")
# Beside its bundle, as Flutter lays a Linux bundle out; the package links
# /usr/bin/<name> to it.
install(TARGETS ${APP_NAME} RUNTIME DESTINATION share/${APP_NAME})
