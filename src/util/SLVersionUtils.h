#import <Foundation/Foundation.h>

// 版本号语义比较（对应安卓 VersionUtils.kt）：只提取字符串中的数字片段按位比较，
// 能处理 "v1.2.3"、"1.2.3-debug"、"1.0" 等形式；缺位按 0 补齐。
@interface SLVersionUtils : NSObject
+ (NSComparisonResult)compare:(NSString *)left to:(NSString *)right;
// 便捷判断：left 的版本号是否严格新于 right。
+ (BOOL)version:(NSString *)left isNewerThan:(NSString *)right;
@end
