#pragma once

enum class Language { Korean, English };

// 저장된 언어를 쓰고, 없으면 macOS 언어를 따른다(한국어가 아니면 영어).
Language CurrentLanguage();
void SetLanguage(Language language);

// 현재 언어에 맞는 문구를 고른다. 두 언어를 나란히 적어 번역이 빠지지 않게 한다.
inline const char* Tr(const char* korean, const char* english) {
    return CurrentLanguage() == Language::Korean ? korean : english;
}
