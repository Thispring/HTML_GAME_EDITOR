#import "Fonts.h"
#import <CoreText/CoreText.h>
#include <map>
#include <string>
#include <vector>

// 모두 macOS에 들어 있는 글꼴이다.
static const char* const kKoreanFont = "AppleSDGothicNeo-Regular";
static const char* const kLatinFont = "HelveticaNeue"; // 키릴 문자 포함
static const char* const kJapaneseFont = "HiraginoSans-W3";
static const char* const kSimplifiedFont = "HiraginoSansGB-W3";
static const char* const kTraditionalFont = "STHeitiTC-Light";

struct FontFile {
    NSData* data = nil;
    int index = 0;   // 한 파일에 든 여러 글꼴 중 순서
    float scale = 1; // 글꼴마다 다른 여백을 맞춰 글자 크기를 비슷하게 한다
};

static FontFile Load(const char* name) {
    CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)@(name), 16, nullptr);
    NSString* actual = CFBridgingRelease(CTFontCopyPostScriptName(font));
    NSURL* url = CFBridgingRelease(CTFontCopyAttribute(font, kCTFontURLAttribute));
    // ImGui는 글자의 위아래 여백까지 합친 높이를 기준으로 크기를 정한다.
    float height = (CTFontGetAscent(font) + CTFontGetDescent(font)) / 16;
    CFRelease(font);
    FontFile file;
    if (![actual isEqual:@(name)] || !url) return file; // 없는 글꼴이면 macOS가 다른 글꼴을 준다
    NSArray* descriptors = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url));
    for (NSUInteger i = 0; i < descriptors.count; i++) {
        NSString* candidate = CFBridgingRelease(CTFontDescriptorCopyAttribute((__bridge CTFontDescriptorRef)descriptors[i], kCTFontNameAttribute));
        if ([candidate isEqual:@(name)]) file.index = (int)i;
    }
    // 글꼴 파일이 크므로(최대 55MB) 통째로 읽지 않고 필요한 부분만 메모리에 올린다.
    file.data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedAlways error:nil];
    file.scale = height / 1.2f;
    return file;
}

static const char* PrimaryFont(Language language) {
    switch (language) {
        case Language::Korean:
        case Language::English: return kKoreanFont;
        case Language::Japanese: return kJapaneseFont;
        case Language::ChineseSimplified: return kSimplifiedFont;
        case Language::ChineseTraditional: return kTraditionalFont;
        default: return kLatinFont;
    }
}

ImFont* FontFor(Language language) {
    static std::map<std::string, FontFile> files;
    const char* primary = PrimaryFont(language);
    ImFontAtlas* atlas = ImGui::GetIO().Fonts;
    for (ImFont* font : atlas->Fonts) {
        if (!strcmp(font->Sources[0]->Name, primary)) return font;
    }

    // 같은 한자도 언어마다 모양이 달라, 앞에 둔 글꼴의 글자를 먼저 쓴다.
    std::vector<const char*> names = {primary};
    for (const char* name : {kKoreanFont, kLatinFont, kJapaneseFont, kSimplifiedFont, kTraditionalFont}) {
        if (name != primary) names.push_back(name);
    }
    ImFont* font = nullptr;
    for (const char* name : names) {
        if (!files.count(name)) files[name] = Load(name);
        const FontFile& file = files[name];
        if (!file.data) continue;
        ImFontConfig config;
        config.FontDataOwnedByAtlas = false;
        config.FontNo = file.index;
        config.MergeMode = font != nullptr;
        config.ExtraSizeScale = file.scale;
        snprintf(config.Name, sizeof(config.Name), "%s", primary);
        if (ImFont* added = atlas->AddFontFromMemoryTTF((void*)file.data.bytes, (int)file.data.length, 16, &config)) font = added;
    }
    if (!font) {
        ImFontConfig config;
        snprintf(config.Name, sizeof(config.Name), "%s", primary);
        font = atlas->AddFontDefault(&config);
    }
    return font;
}
