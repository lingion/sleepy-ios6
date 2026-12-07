#import "SLLocalize.h"
#import "SLAppPrefs.h"

static NSBundle *sCachedBundle = nil;
static NSString *sCachedLang = nil;

void SLLocalizeInvalidateCache(void) {
    [sCachedBundle release];
    sCachedBundle = nil;
    [sCachedLang release];
    sCachedLang = nil;
}

// 磁盘上的真实 .lproj 目录名：iOS6/7 老式项目用 region 码而非现代 zh-Hans 写法，
// 简体对应基础语言目录 zh_CN（与 CFBundleDevelopmentRegion 一致），繁体 zh_TW；
// en/ja/es 本身即目录名。
static NSString *SLMapLanguageToLprojName(NSString *lang) {
    if ([lang isEqualToString:@"zh-Hans"]) return @"zh_CN";
    if ([lang isEqualToString:@"zh-Hant"]) return @"zh_TW";
    return lang;
}

NSString *SLL(NSString *key) {
    if (key.length == 0) return key;
    NSString *lang = [SLAppPrefs shared].language;
    if (lang.length == 0 || [lang isEqualToString:@"system"]) {
        return NSLocalizedString(key, nil);
    }
    if (![lang isEqualToString:sCachedLang]) {
        [sCachedLang release];
        sCachedLang = [lang copy];
        [sCachedBundle release];
        sCachedBundle = nil;
        NSString *dirName = SLMapLanguageToLprojName(lang);
        NSString *path = [[NSBundle mainBundle] pathForResource:dirName ofType:@"lproj"];
        if (path.length > 0) {
            sCachedBundle = [[NSBundle bundleWithPath:path] retain];
        }
    }
    if (sCachedBundle) {
        NSString *v = [sCachedBundle localizedStringForKey:key value:key table:nil];
        return v.length > 0 ? v : key;
    }
    return NSLocalizedString(key, nil);
}
