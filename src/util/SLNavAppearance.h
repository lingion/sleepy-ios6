#import <UIKit/UIKit.h>

@interface SLNavAppearance : NSObject
+ (void)applyToNavigationController:(UINavigationController *)nav;
+ (void)applyToBarButtonItem:(UIBarButtonItem *)item;
+ (UIBarButtonItem *)backButtonWithTitle:(NSString *)title target:(id)target action:(SEL)action;
@end
