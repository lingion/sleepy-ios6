#import <UIKit/UIKit.h>

// Android 的设置类页面统一是「染色背景 + 白色卡片分组 + 平顶栏」。
// iOS 6 的 grouped table 默认是蓝灰条纹背景加高光导航栏，所以所有
// 设置/管理类表格页都继承这里，由基类统一铺主题色与单元格底色。
@interface SLThemeTableViewController : UITableViewController
// 子类如果自己绘制了安卓式顶栏（例如所有课表页的自定义 scroll），返回 YES。
- (BOOL)slUsesOwnAndroidHeader;
@end
