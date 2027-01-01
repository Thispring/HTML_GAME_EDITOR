#pragma once
#import <WebKit/WebKit.h>

NS_ASSUME_NONNULL_BEGIN

// 정지 화면에서 고른 위치. 좌표는 게임 화면의 왼쪽 위가 원점이다.
@interface GamePick : NSObject
@property(nonatomic) NSInteger frame;
@property(nonatomic) double timeMs;
@property(nonatomic) NSSize viewport;
@property(nonatomic) BOOL hasPosition; // NO면 화면 전체
@property(nonatomic) NSPoint position;
@property(nonatomic, nullable) NSDictionary* target; // time_control.js의 describeElement 결과
@end

// 게임을 실행하는 화면. 로컬 서버로 게임을 열고, 시간 제어 스크립트를 주입해 상태를 전달받는다.
@interface GameView : NSObject

@property(nonatomic, readonly) NSView* view; // 웹뷰와 선택 표시를 담은 뷰
@property(nonatomic, readonly) WKWebView* webView;
@property(nonatomic, readonly, nullable) NSURL* gameFile; // 시작 HTML 파일
@property(nonatomic, readonly) BOOL ready;                // 첫 프레임까지 그리고 정지한 상태
@property(nonatomic, readonly) BOOL playing;
@property(nonatomic, readonly) NSInteger frame;
@property(nonatomic, readonly) double timeMs;
@property(nonatomic, readonly, nullable) NSString* lastError;
@property(nonatomic, copy, nullable) void (^onPick)(GamePick* pick);

- (void)loadGame:(NSURL*)htmlFile;
- (void)reload;
// 창을 닫을 때 부른다. 게임과 서버를 멈추고 웹뷰를 놓아준다.
- (void)close;
- (void)play;
- (void)pause;
- (void)step;

// 화면 전체를 대상으로 고른다.
- (void)pickWholeScreen;
- (void)clearMarker;
// 현재 화면을 PNG로 만든다. 고른 위치는 빨간 원으로 표시한다.
- (void)captureForPick:(GamePick*)pick completion:(void (^)(NSData* _Nullable png))completion;

@end

NS_ASSUME_NONNULL_END
