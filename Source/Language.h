#pragma once
#import <Foundation/Foundation.h>
#include "Translations.h"

enum class Language { Korean, English, Japanese, ChineseSimplified, ChineseTraditional, Spanish, Portuguese, French, German, Russian };

// 드롭다운에 보여줄 순서와 이름. 이름은 언어를 몰라도 찾을 수 있게 그 언어로 적는다.
struct LanguageInfo {
    Language language;
    const char* code; // 저장할 때와 macOS 언어를 고를 때 쓰는 이름
    const char* name;
    int column; // 번역표의 칸. 한국어는 코드에 직접 적으므로 없다.
};
inline constexpr LanguageInfo kLanguages[] = {
    {Language::Korean, "ko", "한국어", -1},
    {Language::English, "en", "English", kEnglish},
    {Language::Japanese, "ja", "日本語", kJapanese},
    {Language::ChineseSimplified, "zh-Hans", "简体中文", kChineseSimplified},
    {Language::ChineseTraditional, "zh-Hant", "繁體中文", kChineseTraditional},
    {Language::Spanish, "es", "Español", kSpanish},
    {Language::Portuguese, "pt", "Português (Brasil)", kPortuguese},
    {Language::French, "fr", "Français", kFrench},
    {Language::German, "de", "Deutsch", kGerman},
    {Language::Russian, "ru", "Русский", kRussian},
};

// 저장된 언어를 쓰고, 없으면 macOS 언어를 따른다(지원하지 않으면 영어).
Language CurrentLanguage();
void SetLanguage(Language language);

// 영어 문구로 번역표의 줄을 찾는다. 빌드할 때 계산하며, 번역이 없으면 throw 때문에 빌드가 실패한다.
struct TranslationKey {
    const char* const* row;
    consteval TranslationKey(const char* english) : row(nullptr) {
        for (const auto& candidate : kTranslations) {
            const char *a = candidate[kEnglish], *b = english;
            while (*a && *a == *b) a++, b++;
            if (*a == *b) row = candidate;
        }
        if (!row) throw "Translations.h에 이 영어 문구의 번역이 없습니다";
    }
};

// 현재 언어에 맞는 문구를 고른다.
const char* Tr(const char* korean, TranslationKey english);

// NSString 형식(stringWithFormat 등)에는 이 함수와 %@를 쓴다.
// %s는 글자를 UTF-8이 아닌 macOS 기본 C 인코딩으로 읽어 한글이 깨진다.
inline NSString* TrString(const char* korean, TranslationKey english) {
    return @(Tr(korean, english));
}
