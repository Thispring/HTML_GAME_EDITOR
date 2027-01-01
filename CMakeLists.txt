cmake_minimum_required(VERSION 3.24)
set(CMAKE_OSX_DEPLOYMENT_TARGET "13.0" CACHE STRING "지원할 최소 macOS 버전")
project(HTMLGameEditor LANGUAGES CXX OBJCXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_OBJCXX_STANDARD 20) # 번역 누락을 빌드할 때 찾는 consteval에 필요하다
set(CMAKE_EXPORT_COMPILE_COMMANDS ON) # VS Code 코드 분석용
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Debug)
endif()

set(IMGUI_DIR ${CMAKE_SOURCE_DIR}/ThirdParty/imgui)
add_library(imgui STATIC
  ${IMGUI_DIR}/imgui.cpp
  ${IMGUI_DIR}/imgui_draw.cpp
  ${IMGUI_DIR}/imgui_tables.cpp
  ${IMGUI_DIR}/imgui_widgets.cpp
  ${IMGUI_DIR}/backends/imgui_impl_metal.mm
  ${IMGUI_DIR}/backends/imgui_impl_osx.mm)
target_include_directories(imgui SYSTEM PUBLIC ${IMGUI_DIR} ${IMGUI_DIR}/backends)
target_compile_options(imgui PRIVATE $<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>)
target_link_libraries(imgui PUBLIC
  "-framework Cocoa" "-framework Carbon" "-framework GameController"
  "-framework Metal" "-framework QuartzCore")

add_executable(HTMLGameEditor MACOSX_BUNDLE
  Source/main.mm
  Source/Controls.mm
  Source/EditorWindow.mm
  Source/Fonts.mm
  Source/GameView.mm
  Source/Language.mm
  Source/LocalServer.mm
  Source/Memo.mm
  Source/MemoPanel.mm
  Source/SelfTest.mm
  Source/RequestEncoding.mm)
target_compile_options(HTMLGameEditor PRIVATE -fobjc-arc -Wall -Wextra)
target_link_libraries(HTMLGameEditor PRIVATE imgui "-framework MetalKit" "-framework WebKit"
  "-framework Network" "-framework UniformTypeIdentifiers")
set_target_properties(HTMLGameEditor PROPERTIES
  MACOSX_BUNDLE_INFO_PLIST ${CMAKE_SOURCE_DIR}/Support/Info.plist.in
  MACOSX_BUNDLE_BUNDLE_NAME "HTML Game Editor"
  MACOSX_BUNDLE_GUI_IDENTIFIER "com.thispring.html-game-editor"
  MACOSX_BUNDLE_SHORT_VERSION_STRING "0.1.0")

# JS나 시험용 게임만 고쳐도 반영되도록 빌드할 때마다 복사한다.
set(APP_RESOURCES "$<TARGET_BUNDLE_CONTENT_DIR:HTMLGameEditor>/Resources")
add_custom_target(copy_resources ALL
  COMMAND ${CMAKE_COMMAND} -E copy_directory ${CMAKE_SOURCE_DIR}/Resources ${APP_RESOURCES}
  COMMAND ${CMAKE_COMMAND} -E copy_directory ${CMAKE_SOURCE_DIR}/TestGames ${APP_RESOURCES}/TestGames
  COMMAND ${CMAKE_COMMAND} -E copy_directory ${CMAKE_SOURCE_DIR}/Tests ${APP_RESOURCES}/Tests
  VERBATIM)
add_dependencies(copy_resources HTMLGameEditor)

enable_testing()
# -language는 저장된 설정을 바꾸지 않고 이번 실행에만 적용된다.
foreach(name canvas-dodge css-targets module-catch import-memo languages windows)
  add_test(NAME ${name} COMMAND HTMLGameEditor --selftest ${name} -language ko)
endforeach()
# 화면 전체를 둘로 나눠 쓰므로 다른 검증의 창을 가리지 않게 혼자 실행한다.
set_tests_properties(windows PROPERTIES RUN_SERIAL TRUE)
