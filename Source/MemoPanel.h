#pragma once
#import "Memo.h"
#include "imgui.h"

NS_ASSUME_NONNULL_BEGIN

// 오른쪽 메모 패널. 글 입력은 한글 조합이 자연스러운 macOS 입력창(NSTextView)을 쓰고, 나머지는 ImGui로 그린다.
@interface MemoPanel : NSObject

- (instancetype)initWithHost:(NSView*)host game:(GameView*)game directory:(NSURL*)directory;

// 다른 게임의 메모로 바꾼다. 작성 중인 내용은 지워지므로 먼저 confirmDiscard를 부른다.
- (void)openGameFile:(NSURL*)htmlFile;
// 작성 중인 메모가 있으면 버릴지 묻는다. 계속해도 되면 YES.
- (BOOL)confirmDiscard;
@property(nonatomic, readonly) BOOL hasUnsavedDraft;
- (void)save;
- (void)drawAt:(ImVec2)position size:(ImVec2)size;

@end

NS_ASSUME_NONNULL_END
