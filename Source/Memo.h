#pragma once
#import "GameView.h"
#import "RequestEncoding.h"

NS_ASSUME_NONNULL_BEGIN

// 한 프레임에 남긴 수정 요청.
@interface Memo : NSObject
@property(nonatomic) NSInteger number;
@property(nonatomic) NSDate* createdAt;
@property(nonatomic) GamePick* pick;
@property(nonatomic, copy) NSString* text; // 수정할 내용
@property(nonatomic, copy) NSString* keep; // 유지할 것
@property(nonatomic) BOOL included;        // 요청문에 넣을지 여부
@end

// 게임 하나의 메모를 앱 전용 폴더에 저장한다. 게임 폴더에는 아무것도 쓰지 않는다.
@interface MemoStore : NSObject

@property(class, nonatomic, readonly) NSURL* defaultDirectory;
@property(nonatomic, readonly) NSURL* folder;
@property(nonatomic, readonly) NSArray<Memo*>* memos; // 번호순

- (instancetype)initWithGameFile:(NSURL*)htmlFile directory:(NSURL*)directory;

// 새 메모면 번호를 매겨 저장하고, 이미 있는 메모면 덮어쓴다. screenshot이 nil이면 기존 그림을 유지한다.
- (BOOL)save:(Memo*)memo screenshot:(nullable NSData*)png error:(NSError**)error;
// 메모와 그림을 휴지통으로 옮긴다.
- (BOOL)remove:(Memo*)memo error:(NSError**)error;
- (nullable NSURL*)screenshotFor:(Memo*)memo;

// 포함 표시된 메모로 AI 요청문과 그림을 담은 폴더를 만들고, 요청문 파일의 위치를 반환한다.
// 인코딩에 담을 수 없는 글자가 있으면 아무것도 만들지 않고, 그 글자들을 unsupported로 알린다.
- (nullable NSURL*)exportRequestWithEncoding:(RequestEncoding*)encoding
                                        text:(NSString* _Nullable* _Nonnull)text
                                 unsupported:(NSArray<NSString*>* _Nullable* _Nonnull)unsupported
                                       error:(NSError**)error;

@end

NS_ASSUME_NONNULL_END
