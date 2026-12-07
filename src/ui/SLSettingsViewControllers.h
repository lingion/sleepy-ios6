#import <UIKit/UIKit.h>
#import "SLThemeTableViewController.h"

@interface SLAppearanceViewController : SLThemeTableViewController
@end

// 自定义主题编辑器（对应安卓 CustomThemeEditorScreen：选取 primary/secondary 色相与
// 表面色相/灰度，派生并保存一套具名自定义主题）。existingKey 传 nil 新建，传
// "custom:<id>" 则编辑已有主题。
@interface SLCustomThemeEditorViewController : SLThemeTableViewController
- (instancetype)initWithEditingKey:(NSString *)existingKey;
@end

@interface SLDisplaySettingsViewController : SLThemeTableViewController
@end

@interface SLGeneralSettingsViewController : SLThemeTableViewController <UITextFieldDelegate>
@end

@interface SLWidgetSettingsViewController : SLThemeTableViewController
@end

@interface SLHolidaySettingsViewController : SLThemeTableViewController
@end

@interface SLHolidayOverrideViewController : SLThemeTableViewController
@end

@interface SLReminderSettingsViewController : UIViewController <UIAlertViewDelegate, UITextFieldDelegate>
@end

// 课表提醒总览（对应安卓 TableReminderScreen：一次查看/切换所有课表是否参与提醒）
@interface SLTableReminderViewController : SLThemeTableViewController
@end

@interface SLAboutViewController : SLThemeTableViewController
@end

// 语言设置（对应安卓 LocaleHelper 的应用内语言切换：跟随系统/简体中文/English）。
@interface SLLanguageViewController : SLThemeTableViewController
@end

@interface SLManagePageViewController : UIViewController
@end

@interface SLAddChoiceViewController : UIViewController
@property (nonatomic, assign) NSInteger choiceMode;
- (instancetype)initWithChoiceMode:(NSInteger)mode;
@end

@interface SLAddTableChoiceViewController : SLAddChoiceViewController
@end

@interface SLAddCourseChoiceViewController : SLAddChoiceViewController
@end

@interface SLMineViewController : UIViewController
@end
