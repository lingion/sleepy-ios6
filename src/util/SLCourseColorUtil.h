#import <Foundation/Foundation.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
#else
#import <AppKit/AppKit.h>
#define UIColor NSColor
#endif
#import "SLModels.h"

@interface SLThemePalette : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, retain) UIColor *primary;
@property (nonatomic, retain) UIColor *primaryContainer;
@property (nonatomic, retain) UIColor *onPrimaryContainer;
@property (nonatomic, retain) UIColor *secondaryContainer;
@property (nonatomic, retain) UIColor *onSecondaryContainer;
@property (nonatomic, retain) UIColor *background;
@property (nonatomic, retain) UIColor *surface;
@property (nonatomic, retain) UIColor *surfaceContainer;
@property (nonatomic, retain) UIColor *surfaceContainerLow;
@property (nonatomic, retain) UIColor *surfaceContainerHigh;
@property (nonatomic, retain) UIColor *surfaceVariant;
@property (nonatomic, retain) UIColor *textPrimary;
@property (nonatomic, retain) UIColor *textSecondary;
@property (nonatomic, assign) BOOL isDark;
@end

@interface SLCourseColorUtil : NSObject

+ (int32_t)javaHash:(NSString *)s;
+ (double)stableHueForGroupId:(NSString *)groupId;
+ (UIColor *)colorFromHex:(NSString *)hex;
+ (NSString *)hexFromColor:(UIColor *)color;
+ (UIColor *)colorForCourse:(SLCourse *)course dark:(BOOL)isDark colorless:(BOOL)colorless;
+ (UIColor *)contrastTextColorForBackground:(UIColor *)bg;
+ (NSArray *)presetThemes; // NSArray<NSDictionary *>
+ (NSString *)canonicalThemeKey:(NSString *)key;
+ (SLThemePalette *)currentPalette;

// 自定义主题派生（移植自安卓 CustomSchemeDeriver.kt 的色相替换模板法：
// 以 primary 的色相驱动 primary 族，secondary 驱动 secondary 族，
// surfaceHue/surfaceChroma 驱动表面中性色，明度/饱和度结构照抄模板色板）。
+ (SLThemePalette *)paletteForPrimaryHex:(NSString *)primaryHex dark:(BOOL)dark name:(NSString *)name key:(NSString *)key;
+ (SLThemePalette *)customPaletteWithKey:(NSString *)key
                                     name:(NSString *)name
                               primaryHex:(NSString *)primaryHex
                             secondaryHex:(NSString *)secondaryHex
                               surfaceHue:(double)surfaceHue
                            surfaceChroma:(double)surfaceChromaPercent
                                     dark:(BOOL)dark;

@end
