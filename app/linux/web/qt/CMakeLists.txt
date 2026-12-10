cmake_minimum_required(VERSION 3.16)
project(miscord_web_qt LANGUAGES CXX)

# miscord-web-qt: the sites' own players drawn by Qt WebEngine, for where
# the system has that and no WPE WebKit (Fedora, Bazzite). A process of its
# own, so Qt and Chromium never meet GTK, or the AppImage's libraries, in
# Miscord's. Built against Qt 6.5 or later; runs on any later Qt 6.
find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Qml Quick WebEngineQuick)
set(CMAKE_AUTOMOC ON)
add_executable(miscord-web-qt "miscord_web_qt.cpp")
target_compile_features(miscord-web-qt PRIVATE cxx_std_17)
target_compile_options(miscord-web-qt PRIVATE -Wall)
target_link_libraries(miscord-web-qt PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::WebEngineQuick)
