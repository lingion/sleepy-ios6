#import <UIKit/UIKit.h>

@interface SLPillTabBarController : UIViewController
@property (nonatomic, copy) NSArray *viewControllers;
@property (nonatomic, assign) NSUInteger selectedIndex;
@property (nonatomic, readonly) UIViewController *selectedViewController;
- (CGFloat)bottomBarInset;
- (void)rebuildTabs;
- (void)installCurrentTab;
@end
