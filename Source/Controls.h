#pragma once
#import <Cocoa/Cocoa.h>
#include "imgui.h"

// 글자가 잘리지 않는 버튼 폭. 짧은 글자에서는 minimum을 쓴다.
float ButtonWidth(const char* label, float minimum);

// 현재 값을 보여주는 드롭다운 버튼을 ImGui로 그리고, 누르면 macOS 메뉴로 목록을 연다.
// ImGui 목록은 웹뷰와 입력창 뒤로 가려지지만 macOS 메뉴는 항상 위에 뜬다.
void Dropdown(const char* identifier, NSView* host, float width, NSArray<NSString*>* items, NSInteger selected,
              void (^onSelect)(NSInteger index));

// position(ImGui 좌표)에 macOS 메뉴를 연다. 선택한 항목이 없으면 selected는 -1.
void ShowMenu(NSView* host, ImVec2 position, float width, NSArray<NSString*>* items, NSInteger selected,
              void (^onSelect)(NSInteger index));
