#import <UIKit/UIKit.h>

@interface SLIcons : NSObject
typedef enum {
    SLIconColorCurrent = 0,
    SLIconColorWhite,
    SLIconColorBlack
} SLIconColor;

UIImage *SLIconImage(NSString *name, SLIconColor color);

+ (UIImage *)materialIcon:(NSString *)name color:(UIColor *)color;
+ (UIImage *)sl_tintedImage:(UIImage *)image color:(UIColor *)color;
+ (UIImage *)tabScheduleIcon;
+ (UIImage *)tabTodayIcon;
+ (UIImage *)tabManageIcon;
+ (UIImage *)tabMineIcon;
+ (UIImage *)clockEmptyIconWithColor:(UIColor *)color;
+ (UIImage *)clockScheduleIcon;
+ (UIImage *)calendarIcon;
+ (UIImage *)bellIcon;
+ (UIImage *)schoolIcon;
+ (UIImage *)paletteIcon;
+ (UIImage *)tuneIcon;
+ (UIImage *)widgetIcon;
+ (UIImage *)saveIcon;
+ (UIImage *)infoIcon;
+ (UIImage *)shareNodesIcon;
+ (UIImage *)importActionIcon;
+ (UIImage *)newTableActionIcon;
+ (UIImage *)newPeriodActionIcon;
+ (UIImage *)editActionIcon;
+ (UIImage *)exportActionIcon;
+ (UIImage *)addCourseActionIcon;
@end
