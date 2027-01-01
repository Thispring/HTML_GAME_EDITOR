#import "Language.h"

static NSString* const kLanguageKey = @"language";

// 모든 칸이 채워져 있고, %@나 %ld 같은 자리 표시가 영어와 같은 순서인지 확인한다.
static constexpr bool HasSameFormat(const char* a, const char* b) {
    while (true) {
        while (*a && *a != '%') a++;
        while (*b && *b != '%') b++;
        if (*a != *b) return false;
        if (!*a) return true;
        a++, b++;
        if (*a != *b) return false;
        if (*a == 'l' && a[1] != b[1]) return false;
    }
}
static constexpr bool IsTableComplete() {
    for (const auto& row : kTranslations) {
        for (const char* text : row) {
            if (!text || !*text || !HasSameFormat(row[kEnglish], text)) return false;
        }
    }
    return true;
}
static_assert(IsTableComplete(), "번역표에 빈 칸이 있거나 %@, %ld 같은 자리 표시가 영어와 다릅니다");

static const LanguageInfo& InitialLanguage() {
    NSString* code = [NSUserDefaults.standardUserDefaults stringForKey:kLanguageKey]
                         ?: NSLocale.preferredLanguages.firstObject;
    // "ko-KR"은 한국어지만 "kok"(콘칸어)는 아니므로 구분 기호까지 비교한다.
    code = [code stringByAppendingString:@"-"];
    for (const LanguageInfo& info : kLanguages) {
        if ([code hasPrefix:[@(info.code) stringByAppendingString:@"-"]]) return info;
    }
    return kLanguages[1];
}

static const LanguageInfo*& Current() {
    static const LanguageInfo* current = &InitialLanguage();
    return current;
}

Language CurrentLanguage() {
    return Current()->language;
}

void SetLanguage(Language language) {
    for (const LanguageInfo& info : kLanguages) {
        if (info.language != language) continue;
        Current() = &info;
        [NSUserDefaults.standardUserDefaults setObject:@(info.code) forKey:kLanguageKey];
    }
}

const char* Tr(const char* korean, TranslationKey english) {
    int column = Current()->column;
    return column < 0 ? korean : english.row[column];
}
