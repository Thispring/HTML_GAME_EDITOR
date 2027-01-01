#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// 요청문 파일(request.md)을 저장할 때 고를 수 있는 인코딩.
@interface RequestEncoding : NSObject

@property(class, nonatomic, readonly) NSArray<RequestEncoding*>* all;
// 고른 값은 다음 실행에도 유지된다. 처음에는 UTF-8이다.
@property(class, nonatomic) RequestEncoding* selected;

@property(nonatomic, readonly) NSString* identifier;
@property(nonatomic, readonly) NSString* name; // 현재 언어로 표시할 이름

// 담을 수 없는 글자가 하나라도 있으면 바꾸지 않고 nil을 반환한다.
- (nullable NSData*)encode:(NSString*)text;
// 담을 수 없는 글자를 겹치지 않게 모은다.
- (NSArray<NSString*>*)unsupportedCharactersIn:(NSString*)text;

@end

NS_ASSUME_NONNULL_END
