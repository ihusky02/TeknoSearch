cmake_minimum_required(VERSION 3.20)
project(teknosearch VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

if(NOT DEFINED CLICK_ARCH)
    if(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64|arm64")
        set(CLICK_ARCH "arm64")
    elseif(CMAKE_SYSTEM_PROCESSOR MATCHES "arm")
        set(CLICK_ARCH "armhf")
    else()
        set(CLICK_ARCH "amd64")
    endif()
endif()

find_package(Qt6 REQUIRED COMPONENTS
    Core
    Gui
    Qml
    Quick
    QuickControls2
    Network
    Sql
    WebEngineCore
    WebEngineQuick
)

add_executable(teknosearch
    src/main.cpp
    src/SecurityInterceptor.h
    src/SecurityInterceptor.cpp
    src/BrowserController.h
    src/BrowserController.cpp
)

target_link_libraries(teknosearch PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::Network
    Qt6::Sql
    Qt6::WebEngineCore
    Qt6::WebEngineQuick
)

configure_file(manifest.json.in ${CMAKE_CURRENT_BINARY_DIR}/manifest.json @ONLY)

install(TARGETS teknosearch RUNTIME DESTINATION bin)
install(FILES
    ${CMAKE_CURRENT_BINARY_DIR}/manifest.json
    teknosearch.apparmor
    teknosearch.desktop
    teknosearch.url-dispatcher
    DESTINATION .
)
install(DIRECTORY assets DESTINATION .)
install(DIRECTORY qml DESTINATION .)
