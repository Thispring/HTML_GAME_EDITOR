#import "Language.h"
#import <Foundation/Foundation.h>

static NSString* const kLanguageKey = @"language";

static Language InitialLanguage() {
    NSString* code = [NSUserDefaults.standardUserDefaults stringForKey:kLanguageKey]
                         ?: NSLocale.preferredLanguages.firstObject;
    return [code hasPrefix:@"ko"] ? Language::Korean : Language::English;
}

static Language& Storage() {
    static Language language = InitialLanguage();
    return language;
}

Language CurrentLanguage() {
    return Storage();
}

void SetLanguage(Language language) {
    Storage() = language;
    [NSUserDefaults.standardUserDefaults setObject:language == Language::Korean ? @"ko" : @"en"
                                            forKey:kLanguageKey];
}
