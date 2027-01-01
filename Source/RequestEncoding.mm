#import "RequestEncoding.h"
#import "Language.h"

static NSString* const kEncodingKey = @"exportEncoding";

@implementation RequestEncoding {
    NSStringEncoding _encoding;
    NSData* _mark; // 파일 맨 앞에 붙여 인코딩을 알리는 표시(BOM)
    BOOL _isUnicode;
}

static RequestEncoding* Make(NSString* identifier, NSStringEncoding encoding, const char* mark, NSUInteger markLength, BOOL isUnicode) {
    RequestEncoding* result = [[RequestEncoding alloc] init];
    result->_identifier = identifier;
    result->_encoding = encoding;
    result->_mark = [NSData dataWithBytes:mark length:markLength];
    result->_isUnicode = isUnicode;
    return result;
}

+ (NSArray<RequestEncoding*>*)all {
    static NSArray* all = @[
        Make(@"utf-8", NSUTF8StringEncoding, "", 0, YES),
        Make(@"utf-8-bom", NSUTF8StringEncoding, "\xEF\xBB\xBF", 3, YES),
        Make(@"utf-16le", NSUTF16LittleEndianStringEncoding, "\xFF\xFE", 2, YES),
        Make(@"utf-32le", NSUTF32LittleEndianStringEncoding, "\xFF\xFE\0\0", 4, YES),
        Make(@"cp949", CFStringConvertEncodingToNSStringEncoding(kCFStringEncodingDOSKorean), "", 0, NO),
    ];
    return all;
}

+ (RequestEncoding*)selected {
    NSString* identifier = [NSUserDefaults.standardUserDefaults stringForKey:kEncodingKey];
    for (RequestEncoding* encoding in self.all) {
        if ([encoding.identifier isEqual:identifier]) return encoding;
    }
    return self.all[0];
}

+ (void)setSelected:(RequestEncoding*)encoding {
    [NSUserDefaults.standardUserDefaults setObject:encoding.identifier forKey:kEncodingKey];
}

- (NSString*)name {
    if ([_identifier isEqual:@"utf-8"]) return TrString("UTF-8 (권장)", "UTF-8 (Recommended)");
    if ([_identifier isEqual:@"utf-8-bom"]) return @"UTF-8 (BOM)";
    if ([_identifier isEqual:@"utf-16le"]) return @"UTF-16 LE (BOM)";
    if ([_identifier isEqual:@"utf-32le"]) return @"UTF-32 LE (BOM)";
    return TrString("CP949 (한국어 Windows)", "CP949 (Korean Windows)");
}

// macOS 파일 이름처럼 자음과 모음이 나뉜 한글은 합쳐야 CP949에 담을 수 있다.
- (NSString*)prepare:(NSString*)text {
    return _isUnicode ? text : text.precomposedStringWithCanonicalMapping;
}

- (NSData*)encode:(NSString*)text {
    NSData* body = [[self prepare:text] dataUsingEncoding:_encoding allowLossyConversion:NO];
    if (!body) return nil;
    NSMutableData* data = [_mark mutableCopy];
    [data appendData:body];
    return data;
}

- (NSArray<NSString*>*)unsupportedCharactersIn:(NSString*)text {
    NSMutableOrderedSet<NSString*>* found = [NSMutableOrderedSet orderedSet];
    NSString* prepared = [self prepare:text];
    [prepared enumerateSubstringsInRange:NSMakeRange(0, prepared.length)
                                 options:NSStringEnumerationByComposedCharacterSequences
                              usingBlock:^(NSString* character, NSRange, NSRange, BOOL*) {
        if (![character canBeConvertedToEncoding:self->_encoding]) [found addObject:character];
    }];
    return found.array;
}

@end
