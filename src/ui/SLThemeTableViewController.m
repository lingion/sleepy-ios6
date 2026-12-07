#import "SLThemeTableViewController.h"
#import "SLCourseColorUtil.h"
#import "SLNavAppearance.h"
#import "SLLabel.h"
#import "SLLocalize.h"
#import "SLCardUI.h"

@implementation SLThemeTableViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    [self sl_applyTheme];
}

- (BOOL)slUsesOwnAndroidHeader { return NO; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    [self sl_applyTheme];
    [self.tableView reloadData];
    if (![self slUsesOwnAndroidHeader] && self.navigationController.viewControllers.count > 1) {
        SLInstallAndroidHeader(self, self.title ?: @"", nil, nil, nil);
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    UIView *host = self.navigationController ? self.navigationController.view : self.view;
    [[host viewWithTag:0x5A11] removeFromSuperview];
    [[self.view viewWithTag:0x5A11] removeFromSuperview];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.navigationController.viewControllers.count > 1) {
        [self.navigationController setNavigationBarHidden:YES animated:NO];
        UIView *header = [self.view viewWithTag:0x5A11];
        if (header) {
            CGFloat sb = [[UIApplication sharedApplication] statusBarFrame].size.height;
            CGRect inWindow = [self.view convertRect:self.view.bounds toView:nil];
            header.frame = CGRectMake(0, sb - inWindow.origin.y,
                                      self.view.bounds.size.width, 52.0);
            UITableView *tv = self.tableView;
            CGRect tvInWindow = [tv convertRect:tv.bounds toView:nil];
            UIEdgeInsets in = tv.contentInset;
            in.top = sb + 52.0 - tvInWindow.origin.y;
            tv.contentInset = in;
            tv.scrollIndicatorInsets = in;
        }
    }
}

// iOS 6 never honored titleTextAttributes on the system back button, so any
// pushed page rendered a washed-out grey「返回」. Replace the *appearance* of
// the button while keeping a real back item so the swipe-to-go-back gesture
// and the automatic pop behavior stay intact.
- (void)sl_installCustomBackIfNeeded {
    if (!self.navigationController || self.navigationController.viewControllers.count <= 1) return;
    UIViewController *parent = self.navigationController.viewControllers[self.navigationController.viewControllers.count - 2];
    NSString *title = parent.navigationItem.backBarButtonItem.title ?: parent.title ?: SLL(@"返回");
    if (title.length == 0) title = SLL(@"返回");
    UIBarButtonItem *custom = [SLNavAppearance backButtonWithTitle:title target:self action:@selector(sl_popBack)];
    if (!self.navigationItem.hidesBackButton && !self.navigationItem.leftBarButtonItem) {
        self.navigationItem.leftBarButtonItem = custom;
    }
}

- (void)sl_popBack {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)sl_applyTheme {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.tableView.backgroundColor = pal.background;
    if ([self.tableView respondsToSelector:@selector(setSeparatorColor:)]) {
        self.tableView.separatorColor = pal.surfaceContainerHigh;
    }
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    // Plain-style tables repeat the separator for empty rows below the last
    // section; Android shows one continuous surface, so hide the leftovers.
    // Pages with a save CTA already own this slot, so never overwrite it.
    if (!self.tableView.tableFooterView) {
        self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    }
    // Grouped style on iOS 6 paints its own pinstripe texture behind the
    // cells. A themed 1x1 image is the only reliable replacement: setting a
    // plain UIView#backgroundColor kept the pinstripes on 6.1.
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(1.0, 1.0), YES, 0.0);
    [pal.background setFill];
    UIRectFill(CGRectMake(0, 0, 1.0, 1.0));
    UIImage *bgImage = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    UIImageView *bgView = [[[UIImageView alloc] initWithImage:bgImage] autorelease];
    bgView.frame = self.tableView.bounds;
    bgView.contentMode = UIViewContentModeScaleToFill;
    self.tableView.backgroundView = bgView;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    cell.backgroundColor = pal.surface;
    cell.textLabel.textColor = pal.textPrimary;
    cell.detailTextLabel.textColor = pal.textSecondary;
    if (cell.backgroundView) cell.backgroundView.backgroundColor = pal.surface;
    if (cell.contentView.backgroundColor && CGColorGetAlpha(cell.contentView.backgroundColor.CGColor) > 0.01) {
        // 保留页面自己设置过的强调底色（例如主色 CTA 行），不覆盖。
        cell.contentView.backgroundColor = cell.contentView.backgroundColor;
    }
}

@end
