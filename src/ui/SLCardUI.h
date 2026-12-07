#import <UIKit/UIKit.h>
#import "SLCourseColorUtil.h"

// 安卓二级页统一顶栏：圆形返回按钮 + 28sp 粗体大标题（右侧可选文字按钮）。
// 调用方负责隐藏系统导航栏；此函数会把它再隐藏一次并给表格让出顶部空间。
void SLInstallAndroidHeader(UIViewController *vc, NSString *title, NSString *rightTitle, id rightTarget, SEL rightAction);

@interface SLCardUI : NSObject
+ (UIView *)cardWithFrame:(CGRect)frame palette:(SLThemePalette *)pal;
+ (UILabel *)sectionHeaderWithTitle:(NSString *)title frame:(CGRect)frame palette:(SLThemePalette *)pal;
+ (UIButton *)manageActionCardWithFrame:(CGRect)frame
                                  title:(NSString *)title
                               subtitle:(NSString *)subtitle
                                   icon:(UIImage *)icon
                                palette:(SLThemePalette *)pal
                                 target:(id)target
                                 action:(SEL)action;
@end
