#import "SLNavAppearance.h"
#import "SLCourseColorUtil.h"

@implementation SLNavAppearance

// Android's TopAppBar is a flat surface-colored bar with the title in
// onBackground and no gloss. iOS 6's default UINavigationBar is a glossy blue
// gradient, so every secondary page looked like a 2012 app store screenshot.
// A 1pt stretchable background image is the only reliable way to flatten the
// bar on iOS 6 (setBackgroundColor alone keeps the system gradient).
+ (void)applyToNavigationController:(UINavigationController *)nav {
    if (!nav || !nav.navigationBar) return;
    UINavigationBar *bar = nav.navigationBar;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];

    UIGraphicsBeginImageContextWithOptions(CGSizeMake(1.0, 1.0), NO, 0.0);
    [pal.background setFill];
    UIRectFill(CGRectMake(0, 0, 1.0, 1.0));
    UIImage *bg = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    if ([bar respondsToSelector:@selector(setBackgroundImage:forBarMetrics:)]) {
        [bar setBackgroundImage:bg forBarMetrics:UIBarMetricsDefault];
    }
    if ([bar respondsToSelector:@selector(setShadowImage:)]) {
        [bar setShadowImage:[[[UIImage alloc] init] autorelease]];
    }
    bar.tintColor = pal.primary;
    if ([bar respondsToSelector:@selector(setTintColor:)]) {
        [[UIBarButtonItem appearance] setTintColor:pal.primary];
    }
    // UIBarButtonItem on iOS 6 always paints a bordered capsule around its
    // title. Android's TopAppBar uses bare text/icon actions, so supply an
    // empty stretchable background for all button states.
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(1.0, 1.0), NO, 0.0);
    UIImage *clear = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (clear) {
        [[UIBarButtonItem appearance] setBackgroundImage:clear
                                               forState:UIControlStateNormal
                                             barMetrics:UIBarMetricsDefault];
        [[UIBarButtonItem appearance] setBackgroundImage:clear
                                               forState:UIControlStateHighlighted
                                             barMetrics:UIBarMetricsDefault];
    }
    NSDictionary *titleAttrs = @{
        UITextAttributeTextColor: pal.textPrimary,
        UITextAttributeFont: [UIFont boldSystemFontOfSize:17.0],
        UITextAttributeTextShadowColor: [UIColor clearColor]
    };
    if ([bar respondsToSelector:@selector(setTitleTextAttributes:)]) {
        [bar setTitleTextAttributes:titleAttrs];
    }
}

+ (UIBarButtonItem *)backButtonWithTitle:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    CGFloat w = MAX(52.0, [title sizeWithFont:[UIFont boldSystemFontOfSize:16.0]].width + 24.0);
    btn.frame = CGRectMake(0, 0, w, 32);
    btn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    btn.titleEdgeInsets = UIEdgeInsetsMake(0, 2, 0, 0);
    [btn setTitle:[NSString stringWithFormat:@"‹ %@", title] forState:UIControlStateNormal];
    [btn setTitleColor:[[SLCourseColorUtil currentPalette] primary] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:16.0];
    [btn addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return [[[UIBarButtonItem alloc] initWithCustomView:btn] autorelease];
}

+ (void)applyToBarButtonItem:(UIBarButtonItem *)item {
    if (!item) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    NSDictionary *attrs = @{
        UITextAttributeTextColor: pal.primary,
        UITextAttributeTextShadowColor: [UIColor clearColor],
        UITextAttributeFont: [UIFont boldSystemFontOfSize:16.0]
    };
    if ([item respondsToSelector:@selector(setTitleTextAttributes:forState:)]) {
        [item setTitleTextAttributes:attrs forState:UIControlStateNormal];
        [item setTitleTextAttributes:attrs forState:UIControlStateHighlighted];
        [item setTitleTextAttributes:attrs forState:UIControlStateDisabled];
    }
}

@end
