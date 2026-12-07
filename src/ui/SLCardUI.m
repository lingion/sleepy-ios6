#import "SLCardUI.h"
#import "SLLabel.h"
#import "SLIcons.h"
#import "SLCourseColorUtil.h"

void SLInstallAndroidHeader(UIViewController *vc, NSString *title, NSString *rightTitle, id rightTarget, SEL rightAction) {
    if (!vc) return;
    [vc.navigationController setNavigationBarHidden:YES animated:NO];
    UIView *host = ([vc isKindOfClass:[UITableViewController class]] && vc.navigationController)
        ? vc.navigationController.view : vc.view;
    UIView *old = [host viewWithTag:0x5A11];
    if (old) [old removeFromSuperview];
    UIView *old2 = [vc.view viewWithTag:0x5A11];
    if (old2) [old2 removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat statusTop = [[UIApplication sharedApplication] statusBarFrame].size.height;
    // iOS 6 的 UINavigationController 即使在导航栏隐藏时，也可能把子控制器视图
    // 下移 44pt。这里按视图在窗口中的真实位置回推，让自绘顶栏永远贴着状态栏。
    CGRect inWindow = [vc.view convertRect:vc.view.bounds toView:nil];
    // Android SleepySubpageScaffold: TopAppBar 52dp，状态栏下 11dp 起。
    CGFloat top = statusTop - inWindow.origin.y + 11.0;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, top, host.bounds.size.width, 52.0)];
    header.tag = 0x5A11;
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.backgroundColor = pal.background;

    UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
    // Android GlasmioIsolatedIconButton: 44dp 圆形玻璃盘，左缘 4dp，24dp 返回箭头。
    back.frame = CGRectMake(4, 0, 44, 44);
    back.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.96];
    back.layer.cornerRadius = 22.0;
    back.layer.borderWidth = 0.0;
    [back setImage:SLIconImage(@"mat_arrow_back", SLIconColorCurrent) forState:UIControlStateNormal];
    [back addTarget:vc action:@selector(sl_androidHeaderBack) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:back];

    CGFloat titleX = 53.0;
    CGFloat titleW = host.bounds.size.width - titleX - (rightTitle.length > 0 ? 68.0 : 16.0);
    UILabel *lbl = [[SLLabel alloc] initWithFrame:CGRectMake(titleX, 0, titleW, 52)];
    lbl.text = title;
    lbl.font = [UIFont boldSystemFontOfSize:28.0];
    lbl.textColor = pal.textPrimary;
    lbl.backgroundColor = [UIColor clearColor];
    [header addSubview:lbl];

    if (rightTitle.length > 0) {
        UIButton *right = [UIButton buttonWithType:UIButtonTypeCustom];
        right.frame = CGRectMake(host.bounds.size.width - 52.0, 4.0, 44.0, 44.0);
        right.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [right setTitle:rightTitle forState:UIControlStateNormal];
        [right setTitleColor:pal.primary forState:UIControlStateNormal];
        right.titleLabel.font = [UIFont boldSystemFontOfSize:16.0];
        if (rightTarget && rightAction) [right addTarget:rightTarget action:rightAction forControlEvents:UIControlEventTouchUpInside];
        [header addSubview:right];
    }
    [host addSubview:header];

    if ([vc isKindOfClass:[UITableViewController class]]) {
        UITableView *tv = ((UITableViewController *)vc).tableView;
        CGRect tvInWindow = [tv convertRect:tv.bounds toView:nil];
        UIEdgeInsets in = tv.contentInset;
        in.top = statusTop + 63.0 - tvInWindow.origin.y;
        tv.contentInset = in;
        tv.scrollIndicatorInsets = in;
        if (tv.contentOffset.y > -in.top) tv.contentOffset = CGPointMake(0, -in.top);
    }
}

@interface UIViewController (SLAndroidHeader)
- (void)sl_androidHeaderBack;
@end
@implementation UIViewController (SLAndroidHeader)
- (void)sl_androidHeaderBack {
    if (self.navigationController.viewControllers.count > 1) {
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}
@end

@implementation SLCardUI

+ (UIView *)cardWithFrame:(CGRect)frame palette:(SLThemePalette *)pal {
    UIView *v = [[[UIView alloc] initWithFrame:frame] autorelease];
    v.backgroundColor = pal.surfaceContainer;
    v.layer.cornerRadius = 16.0;
    v.layer.masksToBounds = YES;
    return v;
}

+ (UILabel *)sectionHeaderWithTitle:(NSString *)title frame:(CGRect)frame palette:(SLThemePalette *)pal {
    UILabel *l = [[[SLLabel alloc] initWithFrame:frame] autorelease];
    l.text = title;
    l.font = [UIFont boldSystemFontOfSize:13.5];
    l.textColor = pal.textSecondary;
    return l;
}

+ (UIButton *)manageActionCardWithFrame:(CGRect)frame
                                  title:(NSString *)title
                               subtitle:(NSString *)subtitle
                                   icon:(UIImage *)icon
                                palette:(SLThemePalette *)pal
                                 target:(id)target
                                 action:(SEL)action {
    UIButton *card = [UIButton buttonWithType:UIButtonTypeCustom];
    card.frame = frame;
    card.backgroundColor = pal.surfaceContainer;
    // Android FlClashGlassShape(26f) for the liquid-glass management cards.
    card.layer.cornerRadius = 26.0;
    card.layer.masksToBounds = YES;
    [card addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];

    // 安卓 1.0.69 的管理动作卡直接绘制 24dp 主题色图标，没有浅色底块。
    UIImageView *iv = [[[UIImageView alloc] initWithImage:[SLIcons sl_tintedImage:icon color:pal.primary]] autorelease];
    iv.frame = CGRectMake(16, (frame.size.height - 24) / 2.0, 24, 24);
    iv.userInteractionEnabled = NO;
    [card addSubview:iv];

    UILabel *tLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(54, 14, frame.size.width - 84, 19)] autorelease];
    tLbl.text = title;
    // Android ManageCard: titleSmall 14sp / SemiBold, subtitle bodySmall 12sp.
    tLbl.font = [UIFont boldSystemFontOfSize:14.0];
    tLbl.textColor = pal.textPrimary;
    tLbl.userInteractionEnabled = NO;
    [card addSubview:tLbl];

    UILabel *sLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(54, 35, frame.size.width - 84, 16)] autorelease];
    sLbl.text = subtitle;
    sLbl.font = [UIFont systemFontOfSize:12.0];
    sLbl.textColor = pal.textSecondary;
    sLbl.userInteractionEnabled = NO;
    [card addSubview:sLbl];

    // Android: 20dp KeyboardArrowRight icon, onSurfaceVariant at 55% alpha.
    UIImageView *chev = [[[UIImageView alloc] initWithImage:
        [SLIcons materialIcon:@"chevron_right" color:[pal.textSecondary colorWithAlphaComponent:0.55]]] autorelease];
    chev.frame = CGRectMake(frame.size.width - 16 - 20, (frame.size.height - 20) / 2.0, 20, 20);
    chev.userInteractionEnabled = NO;
    [card addSubview:chev];

    return card;
}

@end
