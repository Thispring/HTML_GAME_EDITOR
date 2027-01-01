#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// 게임 폴더 하나를 읽기 전용으로 제공하는 HTTP 서버. 이 Mac(127.0.0.1)에서만 접속할 수 있다.
// file://에서는 막히는 ES 모듈과 fetch를 쓸 수 있게 한다.
@interface LocalServer : NSObject

@property(nonatomic, readonly) NSURL* root;

- (instancetype)initWithRoot:(NSURL*)root;
// 준비되면 메인 스레드에서 주소를 전달한다. 실패하면 nil을 전달한다.
- (void)startWithCompletion:(void (^)(NSURL* _Nullable baseURL))completion;
- (void)stop;

@end

NS_ASSUME_NONNULL_END
