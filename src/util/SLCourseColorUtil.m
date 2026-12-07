#import "SLCourseColorUtil.h"
#import "SLAppPrefs.h"
#import "SLLocalize.h"

@implementation SLThemePalette
- (void)dealloc {
    [_key release];
    [_name release];
    [_primary release];
    [_primaryContainer release];
    [_onPrimaryContainer release];
    [_secondaryContainer release];
    [_onSecondaryContainer release];
    [_background release];
    [_surface release];
    [_surfaceContainer release];
    [_surfaceContainerLow release];
    [_surfaceContainerHigh release];
    [_surfaceVariant release];
    [_textPrimary release];
    [_textSecondary release];
    [super dealloc];
}
@end

@implementation SLCourseColorUtil

+ (int32_t)javaHash:(NSString *)s {
    if (!s) return 0;
    int64_t h = 0;
    NSUInteger len = s.length;
    for (NSUInteger i = 0; i < len; i++) {
        unichar u = [s characterAtIndex:i];
        h = ((h * 31) + (int64_t)u) & 0xFFFFFFFFLL;
    }
    return (int32_t)h;
}

+ (double)stableHueForGroupId:(NSString *)groupId {
    int32_t h = [self javaHash:groupId];
    double prod = (double)h * 137.508;
    double rem = fmod(prod, 360.0);
    if (rem < 0) rem += 360.0;
    return rem;
}

+ (UIColor *)colorFromHex:(NSString *)hex {
    if (!hex || hex.length == 0) return [UIColor colorWithRed:0.404 green:0.314 blue:0.643 alpha:1.0];
    NSString *clean = [hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([clean hasPrefix:@"#"]) clean = [clean substringFromIndex:1];
    unsigned long long val = 0;
    [[NSScanner scannerWithString:clean] scanHexLongLong:&val];
    if (clean.length == 6) {
        return [UIColor colorWithRed:((val >> 16) & 0xFF) / 255.0
                               green:((val >> 8) & 0xFF) / 255.0
                                blue:(val & 0xFF) / 255.0
                               alpha:1.0];
    } else if (clean.length == 8) {
        return [UIColor colorWithRed:((val >> 16) & 0xFF) / 255.0
                               green:((val >> 8) & 0xFF) / 255.0
                                blue:(val & 0xFF) / 255.0
                               alpha:((val >> 24) & 0xFF) / 255.0];
    }
    return [UIColor colorWithRed:0.404 green:0.314 blue:0.643 alpha:1.0];
}

+ (NSString *)hexFromColor:(UIColor *)color {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"#FF%02X%02X%02X",
            (int)round(r * 255.0), (int)round(g * 255.0), (int)round(b * 255.0)];
}

+ (UIColor *)colorWithHue:(double)hue saturation:(double)s lightness:(double)l {
    double h = fmod(hue, 360.0);
    if (h < 0) h += 360.0;
    double c = (1.0 - fabs(2.0 * l - 1.0)) * s;
    double x = c * (1.0 - fabs(fmod(h / 60.0, 2.0) - 1.0));
    double m = l - c / 2.0;
    double r = 0, g = 0, b = 0;
    if (h < 60) { r = c; g = x; }
    else if (h < 120) { r = x; g = c; }
    else if (h < 180) { g = c; b = x; }
    else if (h < 240) { g = x; b = c; }
    else if (h < 300) { r = x; b = c; }
    else { r = c; b = x; }
    return [UIColor colorWithRed:(r + m) green:(g + m) blue:(b + m) alpha:1.0];
}

+ (UIColor *)colorForCourse:(SLCourse *)course dark:(BOOL)isDark colorless:(BOOL)colorless {
    NSString *trimmed = [course.color stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL hasCustom = trimmed.length > 0 && ![[trimmed uppercaseString] isEqualToString:@"#FF6750A4"];
    if (course.colorMode == SLCourseColorModeCustom && trimmed.length > 0) {
        return [self colorFromHex:trimmed];
    }
    if (course.colorMode == SLCourseColorModeGroup && hasCustom) {
        return [self colorFromHex:trimmed];
    }
    if (colorless) {
        return isDark ? [UIColor colorWithWhite:0.20 alpha:1.0] : [UIColor colorWithWhite:0.93 alpha:1.0];
    }
    NSString *seed = course.groupId.length > 0 ? course.groupId : course.courseName;
    double hue = [self stableHueForGroupId:seed];
    SLAppPrefs *prefs = [SLAppPrefs shared];
    if (prefs.courseColorMode == 2 && prefs.courseColorSeedHue >= 0) {
        hue = fmod(prefs.courseColorSeedHue + hue * 0.35, 360.0);
    }
    return [self colorWithHue:hue saturation:(isDark ? 0.40 : 0.55) lightness:(isDark ? 0.28 : 0.84)];
}

+ (UIColor *)contrastTextColorForBackground:(UIColor *)bg {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [bg getRed:&r green:&g blue:&b alpha:&a];
    double lum = 0.299 * r + 0.587 * g + 0.114 * b;
    return lum < 0.52 ? [UIColor whiteColor] : [UIColor colorWithWhite:0.12 alpha:1.0];
}

+ (NSString *)canonicalThemeKey:(NSString *)key {
    if ([key isEqualToString:@"purple"]) return @"default";
    if ([key isEqualToString:@"blue"]) return @"ocean";
    if ([key isEqualToString:@"green"]) return @"spring";
    if ([key isEqualToString:@"pink"]) return @"peach";
    if ([key isEqualToString:@"orange"]) return @"slate";
    return key ?: @"default";
}

+ (NSArray *)presetThemes {
    return @[
        @{@"key": @"default", @"name": SLL(@"淡紫"), @"primary": @"#FF6750A4", @"darkPrimary": @"#FFD0BCFF"},
        @{@"key": @"spring",  @"name": SLL(@"春绿"), @"primary": @"#FF386A20", @"darkPrimary": @"#FF9CD67D"},
        @{@"key": @"ocean",   @"name": SLL(@"海蓝"), @"primary": @"#FF0061A4", @"darkPrimary": @"#FF9ECAFF"},
        @{@"key": @"peach",   @"name": SLL(@"蜜桃粉"), @"primary": @"#FF9D4400", @"darkPrimary": @"#FFFFB689"},
        @{@"key": @"slate",   @"name": SLL(@"石板灰"), @"primary": @"#FF3F4945", @"darkPrimary": @"#FFA7C2BD"}
    ];
}

static NSDictionary *SLPresetRoles(BOOL dark) {
    static NSDictionary *light = nil;
    static NSDictionary *darkMap = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        light = [@{
            @"default": @{@"primary":@"#FF6750A4", @"primaryContainer":@"#FFEADDFF", @"onPrimaryContainer":@"#FF21005D",
                          @"secondaryContainer":@"#FFE8DEF8", @"onSecondaryContainer":@"#FF1D192B",
                          @"background":@"#FFFEF7FF", @"surface":@"#FFFEF7FF", @"surfaceContainer":@"#FFF3EDF7",
                          @"surfaceContainerLow":@"#FFF7F2FA", @"surfaceContainerHigh":@"#FFECE6F0",
                          @"surfaceVariant":@"#FFE7E0EC", @"textPrimary":@"#FF1D1B20", @"textSecondary":@"#FF49454F"},
            @"spring": @{@"primary":@"#FF386A20", @"primaryContainer":@"#FFB7F397", @"onPrimaryContainer":@"#FF002200",
                         @"secondaryContainer":@"#FFD9E7CC", @"onSecondaryContainer":@"#FF131F0F",
                         @"background":@"#FFFCFDF6", @"surface":@"#FFFCFDF6", @"surfaceContainer":@"#FFF0F1EA",
                         @"surfaceContainerLow":@"#FFF6F7F0", @"surfaceContainerHigh":@"#FFEAEBE5",
                         @"surfaceVariant":@"#FFDFE4D7", @"textPrimary":@"#FF1A1C18", @"textSecondary":@"#FF43483E"},
            @"ocean": @{@"primary":@"#FF0061A4", @"primaryContainer":@"#FFD1E4FF", @"onPrimaryContainer":@"#FF001D36",
                        @"secondaryContainer":@"#FFD7E3F7", @"onSecondaryContainer":@"#FF101C2B",
                        @"background":@"#FFFDFCFF", @"surface":@"#FFFDFCFF", @"surfaceContainer":@"#FFEEF0F4",
                        @"surfaceContainerLow":@"#FFF7F8FA", @"surfaceContainerHigh":@"#FFE8E9EE",
                        @"surfaceVariant":@"#FFDFE2EB", @"textPrimary":@"#FF1A1C1E", @"textSecondary":@"#FF43474E"},
            @"peach": @{@"primary":@"#FF9D4400", @"primaryContainer":@"#FFFFDBC8", @"onPrimaryContainer":@"#FF341000",
                        @"secondaryContainer":@"#FFFFDBC8", @"onSecondaryContainer":@"#FF2B160A",
                        @"background":@"#FFFFFBFF", @"surface":@"#FFFFFBFF", @"surfaceContainer":@"#FFFCEEE5",
                        @"surfaceContainerLow":@"#FFFFF4ED", @"surfaceContainerHigh":@"#FFF6E8DE",
                        @"surfaceVariant":@"#FFF4DED4", @"textPrimary":@"#FF201A17", @"textSecondary":@"#FF52443D"},
            @"slate": @{@"primary":@"#FF3F4945", @"primaryContainer":@"#FFC3D2CD", @"onPrimaryContainer":@"#FF00201C",
                        @"secondaryContainer":@"#FFD2E7E0", @"onSecondaryContainer":@"#FF0B1D1A",
                        @"background":@"#FFFAFDFB", @"surface":@"#FFFAFDFB", @"surfaceContainer":@"#FFEEF1EE",
                        @"surfaceContainerLow":@"#FFF4F6F4", @"surfaceContainerHigh":@"#FFE8EBE9",
                        @"surfaceVariant":@"#FFDBE5E1", @"textPrimary":@"#FF191C1B", @"textSecondary":@"#FF3F4945"}
        } mutableCopy];
        darkMap = [@{
            @"default": @{@"primary":@"#FFD0BCFF", @"primaryContainer":@"#FF4F378B", @"onPrimaryContainer":@"#FFEADDFF",
                          @"secondaryContainer":@"#FF4A4458", @"onSecondaryContainer":@"#FFE8DEF8",
                          @"background":@"#FF141218", @"surface":@"#FF141218", @"surfaceContainer":@"#FF211F26",
                          @"surfaceContainerLow":@"#FF1D1B20", @"surfaceContainerHigh":@"#FF2B2930",
                          @"surfaceVariant":@"#FF49454F", @"textPrimary":@"#FFE6E0E9", @"textSecondary":@"#FFCAC4D0"},
            @"spring": @{@"primary":@"#FF9CD67D", @"primaryContainer":@"#FF1E5109", @"onPrimaryContainer":@"#FFB7F397",
                         @"secondaryContainer":@"#FF3D4B35", @"onSecondaryContainer":@"#FFD9E7CC",
                         @"background":@"#FF1A1C18", @"surface":@"#FF1A1C18", @"surfaceContainer":@"#FF262924",
                         @"surfaceContainerLow":@"#FF22241F", @"surfaceContainerHigh":@"#FF31332E",
                         @"surfaceVariant":@"#FF43483E", @"textPrimary":@"#FFE3E3DC", @"textSecondary":@"#FFC4C8BC"},
            @"ocean": @{@"primary":@"#FF9ECAFF", @"primaryContainer":@"#FF00497D", @"onPrimaryContainer":@"#FFD1E4FF",
                        @"secondaryContainer":@"#FF3B4858", @"onSecondaryContainer":@"#FFD7E3F7",
                        @"background":@"#FF1A1C1E", @"surface":@"#FF1A1C1E", @"surfaceContainer":@"#FF26282C",
                        @"surfaceContainerLow":@"#FF222426", @"surfaceContainerHigh":@"#FF313338",
                        @"surfaceVariant":@"#FF43474E", @"textPrimary":@"#FFE3E2E6", @"textSecondary":@"#FFC3C7CF"},
            @"peach": @{@"primary":@"#FFFFB689", @"primaryContainer":@"#FF783200", @"onPrimaryContainer":@"#FFFFDBC8",
                        @"secondaryContainer":@"#FF5D4132", @"onSecondaryContainer":@"#FFFFDBC8",
                        @"background":@"#FF201A17", @"surface":@"#FF201A17", @"surfaceContainer":@"#FF2D2622",
                        @"surfaceContainerLow":@"#FF28221E", @"surfaceContainerHigh":@"#FF38312D",
                        @"surfaceVariant":@"#FF52443D", @"textPrimary":@"#FFECE0DA", @"textSecondary":@"#FFD7C2B8"},
            @"slate": @{@"primary":@"#FFA7C2BD", @"primaryContainer":@"#FF25403C", @"onPrimaryContainer":@"#FFC3D2CD",
                        @"secondaryContainer":@"#FF384B47", @"onSecondaryContainer":@"#FFD2E7E0",
                        @"background":@"#FF191C1B", @"surface":@"#FF191C1B", @"surfaceContainer":@"#FF252927",
                        @"surfaceContainerLow":@"#FF212523", @"surfaceContainerHigh":@"#FF303432",
                        @"surfaceVariant":@"#FF3F4945", @"textPrimary":@"#FFE0E3E0", @"textSecondary":@"#FFBEC9C4"}
        } mutableCopy];
    });
    return dark ? darkMap : light;
}

+ (SLThemePalette *)currentPalette {
    SLAppPrefs *prefs = [SLAppPrefs shared];
    BOOL dark = prefs.darkMode;
    NSString *key = [self canonicalThemeKey:prefs.themeKey];
    NSString *primaryHex = dark ? @"#FFD0BCFF" : @"#FF6750A4";
    NSString *name = SLL(@"淡紫");
    for (NSDictionary *d in [self presetThemes]) {
        if ([d[@"key"] isEqualToString:key]) {
            primaryHex = dark ? d[@"darkPrimary"] : d[@"primary"];
            name = d[@"name"];
            break;
        }
    }
    if ([key hasPrefix:@"custom:"]) {
        NSString *cid = [key substringFromIndex:7];
        NSData *data = [prefs.customThemesJson dataUsingEncoding:NSUTF8StringEncoding];
        NSArray *arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([arr isKindOfClass:[NSArray class]]) {
            for (NSDictionary *item in arr) {
                if ([item[@"id"] isEqualToString:cid]) {
                    primaryHex = item[@"primary"] ?: primaryHex;
                    name = item[@"name"] ?: SLL(@"自定义");
                    NSString *secondaryHex = item[@"secondary"];
                    if (secondaryHex.length > 0 || item[@"surfaceHue"]) {
                        double sHue = item[@"surfaceHue"] ? [item[@"surfaceHue"] doubleValue] : [self stableHueForGroupId:primaryHex];
                        double sChroma = item[@"surfaceChroma"] ? [item[@"surfaceChroma"] doubleValue] : 8.0;
                        return [self customPaletteWithKey:key name:name primaryHex:primaryHex secondaryHex:(secondaryHex.length > 0 ? secondaryHex : primaryHex) surfaceHue:sHue surfaceChroma:sChroma dark:dark];
                    }
                    break;
                }
            }
        }
    }

    return [self paletteForPrimaryHex:primaryHex dark:dark name:name key:key];
}

+ (SLThemePalette *)paletteForPrimaryHex:(NSString *)primaryHex dark:(BOOL)dark name:(NSString *)name key:(NSString *)key {
    SLThemePalette *p = [[[SLThemePalette alloc] init] autorelease];
    p.key = key;
    p.name = name;
    p.isDark = dark;
    NSString *canonical = [self canonicalThemeKey:key];
    NSDictionary *roles = SLPresetRoles(dark)[canonical] ?: SLPresetRoles(dark)[@"default"];
    p.primary = [self colorFromHex:roles[@"primary"]];
    p.primaryContainer = [self colorFromHex:roles[@"primaryContainer"]];
    p.onPrimaryContainer = [self colorFromHex:roles[@"onPrimaryContainer"]];
    p.secondaryContainer = [self colorFromHex:roles[@"secondaryContainer"]];
    p.onSecondaryContainer = [self colorFromHex:roles[@"onSecondaryContainer"]];
    p.background = [self colorFromHex:roles[@"background"]];
    p.surface = [self colorFromHex:roles[@"surface"]];
    p.surfaceContainer = [self colorFromHex:roles[@"surfaceContainer"]];
    p.surfaceContainerLow = [self colorFromHex:roles[@"surfaceContainerLow"]];
    p.surfaceContainerHigh = [self colorFromHex:roles[@"surfaceContainerHigh"]];
    p.surfaceVariant = [self colorFromHex:roles[@"surfaceVariant"]];
    p.textPrimary = [self colorFromHex:roles[@"textPrimary"]];
    p.textSecondary = [self colorFromHex:roles[@"textSecondary"]];
    return p;
}

// 色相替换：保留模板角色的 S/V 结构，替换为种子色相（对应安卓 CustomSchemeDeriver.deriveChromatic）。
// S 极低（中性色）时替换无意义，照抄模板，避免噪声。
+ (UIColor *)sl_deriveChromaticFromTemplate:(UIColor *)templateColor hueDegrees:(CGFloat)hueDegrees {
    CGFloat h, s, v, a;
    [templateColor getHue:&h saturation:&s brightness:&v alpha:&a];
    if (s < 0.02) return templateColor;
    CGFloat hh = fmod(hueDegrees, 360.0);
    if (hh < 0) hh += 360.0;
    return [UIColor colorWithHue:hh / 360.0 saturation:s brightness:v alpha:1.0];
}

// 表面族派生：模板明度 V 照抄 + surfaceHue/surfaceChroma 低饱和中性色（对应 deriveSurface）。
+ (UIColor *)sl_deriveSurfaceFromTemplate:(UIColor *)templateColor hueDegrees:(CGFloat)hueDegrees chroma:(CGFloat)chroma {
    CGFloat h, s, v, a;
    [templateColor getHue:&h saturation:&s brightness:&v alpha:&a];
    CGFloat hh = fmod(hueDegrees, 360.0);
    if (hh < 0) hh += 360.0;
    return [UIColor colorWithHue:hh / 360.0 saturation:chroma brightness:v alpha:1.0];
}

+ (CGFloat)sl_hueDegreesOfHex:(NSString *)hex fallback:(CGFloat)fallback {
    if (hex.length == 0) return fallback;
    UIColor *c = [self colorFromHex:hex];
    CGFloat h, s, v, a;
    [c getHue:&h saturation:&s brightness:&v alpha:&a];
    if (s < 0.02) return fallback;
    return h * 360.0;
}

+ (SLThemePalette *)customPaletteWithKey:(NSString *)key
                                     name:(NSString *)name
                               primaryHex:(NSString *)primaryHex
                             secondaryHex:(NSString *)secondaryHex
                               surfaceHue:(double)surfaceHue
                            surfaceChroma:(double)surfaceChromaPercent
                                     dark:(BOOL)dark {
    // 模板色板：先走现有预设派生逻辑得到结构完整的基底（与非自定义主题共用同一套深浅
    // V/S 常量，保证视觉语言一致），再按安卓算法对每个角色族重新上色相。
    SLThemePalette *tpl = [self paletteForPrimaryHex:primaryHex dark:dark name:name key:key];
    CGFloat primaryHue = [self sl_hueDegreesOfHex:primaryHex fallback:0];
    CGFloat secondaryHue = [self sl_hueDegreesOfHex:(secondaryHex.length > 0 ? secondaryHex : primaryHex) fallback:primaryHue];
    CGFloat sHue = fmod(surfaceHue, 360.0);
    if (sHue < 0) sHue += 360.0;
    CGFloat sChroma = MIN(MAX(surfaceChromaPercent, 0.0), 48.0) / 100.0;

    SLThemePalette *p = [[[SLThemePalette alloc] init] autorelease];
    p.key = key;
    p.name = name;
    p.isDark = dark;
    p.primary = [self sl_deriveChromaticFromTemplate:tpl.primary hueDegrees:primaryHue];
    p.primaryContainer = [self sl_deriveChromaticFromTemplate:tpl.primaryContainer hueDegrees:primaryHue];
    p.onPrimaryContainer = [self sl_deriveChromaticFromTemplate:tpl.onPrimaryContainer hueDegrees:primaryHue];
    p.secondaryContainer = [self sl_deriveChromaticFromTemplate:tpl.secondaryContainer hueDegrees:secondaryHue];
    p.onSecondaryContainer = [self sl_deriveChromaticFromTemplate:tpl.onSecondaryContainer hueDegrees:secondaryHue];
    p.background = [self sl_deriveSurfaceFromTemplate:tpl.background hueDegrees:sHue chroma:sChroma];
    p.surface = [self sl_deriveSurfaceFromTemplate:tpl.surface hueDegrees:sHue chroma:sChroma];
    p.surfaceContainer = [self sl_deriveSurfaceFromTemplate:tpl.surfaceContainer hueDegrees:sHue chroma:sChroma];
    p.surfaceContainerLow = [self sl_deriveSurfaceFromTemplate:tpl.surfaceContainerLow hueDegrees:sHue chroma:sChroma];
    p.surfaceContainerHigh = [self sl_deriveSurfaceFromTemplate:tpl.surfaceContainerHigh hueDegrees:sHue chroma:sChroma];
    p.surfaceVariant = [self sl_deriveSurfaceFromTemplate:tpl.surfaceVariant hueDegrees:sHue chroma:sChroma];
    p.textPrimary = tpl.textPrimary;
    p.textSecondary = tpl.textSecondary;
    return p;
}

@end
