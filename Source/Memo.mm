#import "Memo.h"
#import "Language.h"
#import <CommonCrypto/CommonDigest.h>

@implementation Memo

- (NSDictionary*)dictionary {
    NSMutableDictionary* json = [@{
        @"id" : @(_number),
        @"createdAt" : [NSISO8601DateFormatter stringFromDate:_createdAt
                                                     timeZone:NSTimeZone.localTimeZone
                                                formatOptions:NSISO8601DateFormatWithInternetDateTime],
        @"frame" : @(_pick.frame),
        @"timeMs" : @(round(_pick.timeMs * 100) / 100),
        @"viewport" : @[ @(_pick.viewport.width), @(_pick.viewport.height) ],
        @"memo" : _text,
        @"keep" : _keep,
        @"export" : @(_included),
    } mutableCopy];
    if (_pick.hasPosition) json[@"position"] = @[ @(_pick.position.x), @(_pick.position.y) ];
    if (_pick.target) json[@"target"] = _pick.target;
    return json;
}

// 사람이 고친 파일도 안전하게 읽도록 형식을 확인하고, 맞지 않으면 nil을 반환한다.
+ (Memo*)memoWithDictionary:(NSDictionary*)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    for (NSString* key in @[ @"id", @"frame", @"timeMs" ]) {
        if (![json[key] isKindOfClass:NSNumber.class]) return nil;
    }
    if (![json[@"memo"] isKindOfClass:NSString.class]) return nil;
    auto pair = [](id value) -> NSArray<NSNumber*>* {
        if (![value isKindOfClass:NSArray.class] || [value count] != 2) return nil;
        for (id item in value) if (![item isKindOfClass:NSNumber.class]) return nil;
        return value;
    };
    Memo* memo = [[Memo alloc] init];
    memo.number = [json[@"id"] integerValue];
    NSString* created = [json[@"createdAt"] isKindOfClass:NSString.class] ? json[@"createdAt"] : @"";
    memo.createdAt = [[[NSISO8601DateFormatter alloc] init] dateFromString:created] ?: NSDate.date;
    memo.text = json[@"memo"];
    memo.keep = [json[@"keep"] isKindOfClass:NSString.class] ? json[@"keep"] : @"";
    memo.included = [json[@"export"] isKindOfClass:NSNumber.class] ? [json[@"export"] boolValue] : YES;
    GamePick* pick = [[GamePick alloc] init];
    pick.frame = [json[@"frame"] integerValue];
    pick.timeMs = [json[@"timeMs"] doubleValue];
    if (NSArray<NSNumber*>* size = pair(json[@"viewport"])) {
        pick.viewport = NSMakeSize(size[0].doubleValue, size[1].doubleValue);
    }
    if (NSArray<NSNumber*>* position = pair(json[@"position"])) {
        pick.hasPosition = YES;
        pick.position = NSMakePoint(position[0].doubleValue, position[1].doubleValue);
    }
    if ([json[@"target"] isKindOfClass:NSDictionary.class]) pick.target = json[@"target"];
    memo.pick = pick;
    return memo;
}

@end

@implementation MemoStore {
    NSURL* _gameFile;
    NSMutableArray<Memo*>* _memos;
}

+ (NSURL*)defaultDirectory {
    NSURL* support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                          inDomains:NSUserDomainMask].firstObject;
    return [support URLByAppendingPathComponent:@"HTML Game Editor/Projects"];
}

- (instancetype)initWithGameFile:(NSURL*)htmlFile directory:(NSURL*)directory {
    self = [super init];
    _gameFile = htmlFile;
    // 이름이 같은 게임 폴더를 구분하도록 경로의 해시를 붙인다.
    NSURL* game = htmlFile.URLByDeletingLastPathComponent.URLByResolvingSymlinksInPath;
    NSData* path = [game.path dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(path.bytes, (CC_LONG)path.length, hash);
    _folder = [directory URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%02x%02x%02x%02x",
                                                      game.lastPathComponent, hash[0], hash[1], hash[2], hash[3]]];
    _memos = [NSMutableArray array];
    for (NSURL* file in [NSFileManager.defaultManager contentsOfDirectoryAtURL:self.memoFolder
                                                    includingPropertiesForKeys:nil options:0 error:nil]) {
        if (![file.pathExtension isEqual:@"json"]) continue;
        NSData* data = [NSData dataWithContentsOfURL:file];
        Memo* memo = data ? [Memo memoWithDictionary:[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]] : nil;
        if (memo) [_memos addObject:memo];
        else NSLog(@"메모를 읽을 수 없습니다: %@", file.path);
    }
    [_memos sortUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"number" ascending:YES] ]];
    return self;
}

- (NSArray<Memo*>*)memos {
    return _memos;
}

- (NSURL*)memoFolder {
    return [_folder URLByAppendingPathComponent:@"memos"];
}

- (NSURL*)fileFor:(NSInteger)number extension:(NSString*)extension {
    return [self.memoFolder URLByAppendingPathComponent:[NSString stringWithFormat:@"%ld.%@", (long)number, extension]];
}

- (NSURL*)screenshotFor:(Memo*)memo {
    NSURL* file = [self fileFor:memo.number extension:@"png"];
    return [NSFileManager.defaultManager fileExistsAtPath:file.path] ? file : nil;
}

- (BOOL)save:(Memo*)memo screenshot:(NSData*)png error:(NSError**)error {
    if (![NSFileManager.defaultManager createDirectoryAtURL:self.memoFolder withIntermediateDirectories:YES attributes:nil error:error]) {
        return NO;
    }
    BOOL isNew = memo.number == 0;
    if (isNew) {
        memo.number = _memos.lastObject.number + 1;
        // 읽지 못한 파일이 있어도 덮어쓰지 않는다.
        while ([NSFileManager.defaultManager fileExistsAtPath:[self fileFor:memo.number extension:@"json"].path]) memo.number++;
    }
    NSData* json = [NSJSONSerialization dataWithJSONObject:memo.dictionary
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys |
                                                           NSJSONWritingWithoutEscapingSlashes
                                                     error:error];
    BOOL ok = json && (!png || [png writeToURL:[self fileFor:memo.number extension:@"png"] options:NSDataWritingAtomic error:error]) &&
              [json writeToURL:[self fileFor:memo.number extension:@"json"] options:NSDataWritingAtomic error:error];
    if (isNew) {
        if (ok) [_memos addObject:memo];
        else memo.number = 0;
    }
    return ok;
}

- (BOOL)remove:(Memo*)memo error:(NSError**)error {
    NSURL* screenshot = [self screenshotFor:memo];
    if (![NSFileManager.defaultManager trashItemAtURL:[self fileFor:memo.number extension:@"json"] resultingItemURL:nil error:error]) {
        return NO;
    }
    if (screenshot) [NSFileManager.defaultManager trashItemAtURL:screenshot resultingItemURL:nil error:nil];
    [_memos removeObject:memo];
    return YES;
}

#pragma mark - 요청문

static NSString* Quote(NSString* text) {
    return [@"> " stringByAppendingString:[text stringByReplacingOccurrencesOfString:@"\n" withString:@"\n> "]];
}

- (NSString*)requestText:(NSArray<Memo*>*)memos images:(NSDictionary<NSNumber*, NSURL*>*)images {
    NSMutableString* text = [NSMutableString string];
    [text appendFormat:@"# %@\n\n", TrString("HTML 게임 수정 요청", "HTML game change request")];
    [text appendFormat:@"- %@: `%@`\n", TrString("게임 폴더", "Game folder"), _gameFile.URLByDeletingLastPathComponent.path];
    [text appendFormat:@"- %@: `%@`\n\n", TrString("시작 파일", "Entry file"), _gameFile.lastPathComponent];
    [text appendFormat:@"%@\n\n", TrString(
        "아래 메모에 적힌 내용만 수정하고, 나머지 동작과 디자인은 그대로 두세요. "
        "메모는 게임을 특정 프레임에서 멈추고 남긴 것이며, 스크린샷의 빨간 원이 클릭한 위치입니다. "
        "수정이 끝나면 바꾼 파일과 내용을 메모 번호별로 요약하세요.",
        "Change only what the memos below describe and leave all other behavior and design as is. "
        "Each memo was written with the game paused on a specific frame; the red circle in the screenshot marks the clicked point. "
        "When finished, summarize the changed files and edits for each memo number.")];
    for (Memo* memo in memos) {
        GamePick* pick = memo.pick;
        NSDictionary* target = pick.target;
        [text appendFormat:@"## %@ %ld\n\n", TrString("메모", "Memo"), (long)memo.number];
        [text appendFormat:@"- %@: %ld (%.2f%@)\n", TrString("프레임", "Frame"), (long)pick.frame, pick.timeMs / 1000, TrString("초", "s")];
        if (pick.hasPosition) {
            [text appendFormat:@"- %@: (%.0f, %.0f), %@ %.0f×%.0f\n", TrString("클릭한 위치", "Clicked point"), pick.position.x, pick.position.y,
                               TrString("게임 화면 크기", "game view size"), pick.viewport.width, pick.viewport.height];
        } else {
            [text appendFormat:@"- %@\n", TrString("대상: 화면 전체", "Target: whole screen")];
        }
        if (target) {
            [text appendFormat:@"- %@: `%@`\n", TrString("대상 요소", "Target element"), target[@"selector"]];
            NSArray* canvas = target[@"canvasPosition"];
            NSArray* size = target[@"canvasSize"];
            if (canvas.count == 2 && size.count == 2) {
                [text appendFormat:@"- %@: (%@, %@), %@ %@×%@\n", TrString("Canvas 안의 좌표", "Point in the canvas"), canvas[0], canvas[1],
                                   TrString("Canvas 크기", "canvas size"), size[0], size[1]];
            }
            if (target[@"text"]) [text appendFormat:@"- %@: \"%@\"\n", TrString("요소의 글자", "Element text"), target[@"text"]];
            if ([target[@"styles"] isKindOfClass:NSDictionary.class]) {
                NSDictionary* styles = target[@"styles"];
                NSMutableArray* parts = [NSMutableArray array];
                for (NSString* key in [styles.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
                    [parts addObject:[NSString stringWithFormat:@"%@: %@", key, styles[key]]];
                }
                [text appendFormat:@"- %@: `%@`\n", TrString("적용된 스타일", "Computed styles"), [parts componentsJoinedByString:@"; "]];
            }
        }
        if (images[@(memo.number)]) [text appendFormat:@"- %@: `%@`\n", TrString("스크린샷", "Screenshot"), images[@(memo.number)].path];
        [text appendFormat:@"\n**%@**\n\n%@\n\n", TrString("수정할 내용", "What to change"), Quote(memo.text)];
        if (memo.keep.length) [text appendFormat:@"**%@**\n\n%@\n\n", TrString("유지할 것", "What to keep"), Quote(memo.keep)];
    }
    return text;
}

- (NSURL*)exportRequestWithEncoding:(RequestEncoding*)encoding
                               text:(NSString**)text
                        unsupported:(NSArray<NSString*>**)unsupported
                              error:(NSError**)error {
    NSArray<Memo*>* selected = [_memos filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"included == YES"]];
    NSDateFormatter* formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd_HHmmss";
    NSString* name = [formatter stringFromDate:NSDate.date];
    NSURL* exports = [_folder URLByAppendingPathComponent:@"exports"];
    NSURL* folder = [exports URLByAppendingPathComponent:name];
    for (int i = 2; [NSFileManager.defaultManager fileExistsAtPath:folder.path]; i++) {
        folder = [exports URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%d", name, i]];
    }
    NSMutableDictionary<NSNumber*, NSURL*>* images = [NSMutableDictionary dictionary];
    for (Memo* memo in selected) {
        if (![self screenshotFor:memo]) continue;
        images[@(memo.number)] = [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"memo-%ld.png", (long)memo.number]];
    }

    *text = [self requestText:selected images:images];
    NSData* data = [encoding encode:*text];
    if (!data) {
        *unsupported = [encoding unsupportedCharactersIn:*text];
        return nil;
    }

    if (![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:error]) return nil;
    // 나중에 메모를 고쳐도 이미 보낸 요청이 달라지지 않도록 그림을 복사해 둔다.
    for (Memo* memo in selected) {
        NSURL* copy = images[@(memo.number)];
        if (copy && ![NSFileManager.defaultManager copyItemAtURL:[self screenshotFor:memo] toURL:copy error:error]) return nil;
    }
    NSURL* file = [folder URLByAppendingPathComponent:@"request.md"];
    return [data writeToURL:file options:NSDataWritingAtomic error:error] ? file : nil;
}

@end
