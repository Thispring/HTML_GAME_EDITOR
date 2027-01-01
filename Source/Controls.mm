#import "Controls.h"

float ButtonWidth(const char* label, float minimum) {
    return MAX(minimum, ImGui::CalcTextSize(label).x + 20);
}

@interface DropdownMenu : NSMenu
@property(nonatomic, copy) void (^onSelect)(NSInteger index);
@end

@implementation DropdownMenu
- (void)choose:(NSMenuItem*)item {
    _onSelect(item.tag);
}
@end

static NSMenuItem* AddItems(DropdownMenu* menu, NSArray<NSString*>* items, NSInteger selected) {
    NSMenuItem* current = nil;
    for (NSUInteger i = 0; i < items.count; i++) {
        NSMenuItem* item = [menu addItemWithTitle:items[i] action:@selector(choose:) keyEquivalent:@""];
        item.target = menu;
        item.tag = i;
        if ((NSInteger)i == selected) {
            item.state = NSControlStateValueOn;
            current = item;
        }
    }
    return current;
}

void Dropdown(const char* identifier, NSView* host, float width, NSArray<NSString*>* items, NSInteger selected,
              void (^onSelect)(NSInteger)) {
    const float height = 30;
    ImVec2 origin = ImGui::GetCursorScreenPos();
    if (width <= 0) width = ImGui::GetContentRegionAvail().x;
    ImGui::PushID(identifier);
    bool pressed = ImGui::Button("##button", ImVec2(width, height));
    ImGui::PopID();

    // 이름은 왼쪽, 화살표는 오른쪽에 그린다.
    ImDrawList* draw = ImGui::GetWindowDrawList();
    ImU32 color = ImGui::GetColorU32(ImGuiCol_Text);
    ImVec2 arrow(origin.x + width - 16, origin.y + height / 2);
    ImGui::PushClipRect(origin, ImVec2(arrow.x - 8, origin.y + height), true);
    ImGui::GetWindowDrawList()->AddText(ImVec2(origin.x + 10, origin.y + (height - ImGui::GetFontSize()) / 2), color,
                                        items[selected].UTF8String);
    ImGui::PopClipRect();
    draw->AddTriangleFilled(ImVec2(arrow.x - 5, arrow.y - 3), ImVec2(arrow.x + 5, arrow.y - 3), ImVec2(arrow.x, arrow.y + 4), color);
    if (!pressed) return;

    ShowMenu(host, origin, width, items, selected, onSelect);
}

void ShowMenu(NSView* host, ImVec2 position, float width, NSArray<NSString*>* items, NSInteger selected,
              void (^onSelect)(NSInteger)) {
    // 메뉴가 열려 있는 동안에도 화면이 다시 그려지므로, ImGui로 그리는 도중이 아닐 때 연다.
    NSPoint point = NSMakePoint(position.x, host.bounds.size.height - position.y);
    [NSRunLoop.mainRunLoop performBlock:^{
        DropdownMenu* menu = [[DropdownMenu alloc] init];
        menu.minimumWidth = width;
        menu.onSelect = onSelect;
        NSMenuItem* current = AddItems(menu, items, selected);
        [menu popUpMenuPositioningItem:current atLocation:point inView:host];
    }];
}
