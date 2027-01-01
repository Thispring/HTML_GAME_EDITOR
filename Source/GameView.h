#pragma once
#import <WebKit/WebKit.h>

NS_ASSUME_NONNULL_BEGIN

// 게임을 실행하는 웹뷰. 시간 제어 스크립트를 주입하고 게임의 진행 상태를 전달받는다.
@interface GameView : NSObject

@property(nonatomic, readonly) WKWebView* webView;
@property(nonatomic, readonly, nullable) NSURL* gameURL;
@property(nonatomic, readonly) BOOL ready; // 첫 프레임까지 그리고 정지한 상태
@property(nonatomic, readonly) BOOL playing;
@property(nonatomic, readonly) NSInteger frame;
@property(nonatomic, readonly) double timeMs;
@property(nonatomic, readonly, nullable) NSString* lastError;

- (void)loadGame:(NSURL*)indexURL;
- (void)reload;
- (void)play;
- (void)pause;
- (void)step;

@end

NS_ASSUME_NONNULL_END
