#pragma once
#import "GameView.h"
#import "MemoPanel.h"
#import <MetalKit/MetalKit.h>

NS_ASSUME_NONNULL_BEGIN

@class EditorWindowController;

// 모든 창이 함께 쓰는 것. 앱(main.mm)이 구현한다.
@protocol EditorWindowOwner <NSObject>

@property(nonatomic, readonly) NSArray<EditorWindowController*>* windows;
@property(nonatomic, readonly) NSArray<NSURL*>* testGames;   // 시작 HTML 파일
@property(nonatomic, readonly) NSArray<NSURL*>* recentGames; // 최근에 연 순서
- (void)addRecentGame:(NSURL*)htmlFile;

// htmlFile이 nil이면 게임을 고르지 않은 창을 연다. 이미 열린 게임이면 그 창을 앞으로 가져온다.
- (void)openWindowWithGame:(nullable NSURL*)htmlFile;
// 메모는 게임 폴더마다 하나이므로 같은 폴더의 게임은 한 창에서만 연다. 그런 창이 있으면 앞으로 가져오고 YES.
- (BOOL)showWindowWithGame:(NSURL*)htmlFile except:(nullable EditorWindowController*)window;
- (void)windowDidClose:(EditorWindowController*)window;
- (void)languageDidChange;

@end

// 에디터 창 하나: 게임 하나, 메모 패널 하나, 그리고 이 창만의 ImGui 상태.
@interface EditorWindowController : NSObject <NSWindowDelegate, MTKViewDelegate>

@property(nonatomic, readonly) NSWindow* window;
@property(nonatomic, readonly) GameView* game;
@property(nonatomic, readonly) MemoPanel* memos;

- (instancetype)initWithOwner:(id<EditorWindowOwner>)owner device:(id<MTLDevice>)device memoDirectory:(NSURL*)directory;

- (void)openGame:(NSURL*)htmlFile;
- (void)layoutGameView;
// ImGui 함수가 이 창의 상태를 쓰게 한다.
- (void)makeCurrent;

@end

// 입력을 ImGui에 넘기기 전에, 입력이 들어온 창의 ImGui 상태로 바꾸는 앱.
@interface EditorApplication : NSApplication
@end

NS_ASSUME_NONNULL_END
