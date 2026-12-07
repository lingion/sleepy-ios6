#import <Foundation/Foundation.h>

// 更新日志 Markdown 解析（对应安卓 MarkdownBlocks.kt）——纯 Foundation，无 UIKit 依赖。
// 解析出确定性的块/行内结构，由调用方（SLUpdateDialogViewController）显式排版，
// 不依赖任何第三方 Markdown 渲染黑盒。
//
// 覆盖 release notes 实际用到的语法：# 标题、- 列表、**粗体**、`代码`、[文字](链接)、
// 普通段落；其余语法原样当文本显示。
//
// 块以 NSDictionary 表示，键 "type"：
//   @"heading"   -> "level" (NSNumber 1-6), "text" (NSString)
//   @"bullet"    -> "items" (NSArray<NSString *>)
//   @"paragraph" -> "text" (NSString)
//
// 行内 span 以 NSDictionary 表示，键 "type"：
//   @"text" -> "text"
//   @"bold" -> "text"
//   @"code" -> "text"
//   @"link" -> "text", "url"
@interface SLMarkdownBlocks : NSObject
+ (NSArray *)parse:(NSString *)markdown;
+ (NSArray *)parseInline:(NSString *)text;
@end
