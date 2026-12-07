#import "SLPillTabBarController.h"
#import "SLLabel.h"
#import "SLCourseColorUtil.h"
#import "SLAppPrefs.h"
#import "SLNavAppearance.h"
#import "SLLocalize.h"

@interface SLPillTabBarController () <UINavigationControllerDelegate>
@property (nonatomic, retain) UIView *contentContainer;
@property (nonatomic, retain) UIView *barContainer;
@property (nonatomic, retain) UIView *barBackground;
@property (nonatomic, retain) UIView *pillThumb;
@property (nonatomic, retain) NSMutableArray *itemButtons;
@property (nonatomic, retain) UIViewController *activeVC;
@property (nonatomic, assign) BOOL barHidden;
@property (nonatomic, assign) BOOL applyingLayout;
- (void)slWireViewControllers;
@end

@implementation SLPillTabBarController

static UIImage *SLTintedTabImage(UIImage *image, UIColor *color) {
    if (!image) return nil;
    UIGraphicsBeginImageContextWithOptions(image.size, NO, image.scale);
    [image drawAtPoint:CGPointZero];
    [color setFill];
    UIRectFillUsingBlendMode(CGRectMake(0, 0, image.size.width, image.size.height), kCGBlendModeSourceIn);
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _itemButtons = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_viewControllers release];
    [_contentContainer release];
    [_barContainer release];
    [_barBackground release];
    [_pillThumb release];
    [_itemButtons release];
    [_activeVC release];
    [super dealloc];
}

- (UIViewController *)selectedViewController {
    NSArray *vcs = self.viewControllers;
    if (vcs.count > 0 && self.selectedIndex < vcs.count) return vcs[self.selectedIndex];
    return nil;
}

- (CGFloat)bottomBarInset {
    if (self.barHidden) return 0.0;
    // Android 1.0.69: 贴底液态玻璃条 80dp;悬浮 Dock 64dp 高 + 底部 12dp 悬浮距离。
    return [SLAppPrefs shared].navDock ? 76.0 : 80.0;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.contentContainer = [[[UIView alloc] initWithFrame:self.view.bounds] autorelease];
    self.contentContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.contentContainer];

    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    self.barContainer = [[[UIView alloc] initWithFrame:CGRectMake(0, h - 80.0, w, 80.0)] autorelease];
    self.barContainer.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleWidth;
    [self.view addSubview:self.barContainer];

    self.barBackground = [[[UIView alloc] initWithFrame:self.barContainer.bounds] autorelease];
    self.barBackground.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.barContainer addSubview:self.barBackground];

    self.pillThumb = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    [self.barContainer addSubview:self.pillThumb];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyThemeAndLayout) name:SLPrefsChangedNotification object:nil];

    // Unconditional bootstrap: never rely on -setViewControllers: detecting a
    // pointer/count change, otherwise a controller array assigned before the
    // view loads leaves the app with no installed root page, no tab buttons and
    // an empty content area (reported as "home is blank" / "bottom bar gone").
    NSArray *vcs = self.viewControllers;
    if (vcs.count > 0 && self.selectedIndex >= vcs.count) _selectedIndex = 0;
    [self slWireViewControllers];
    [self installCurrentTab];
    [self rebuildTabs];
    [self applyThemeAndLayout];
}

- (void)setViewControllers:(NSArray *)viewControllers {
    NSArray *next = viewControllers ?: @[];
    BOOL changed = (_viewControllers != next && ![_viewControllers isEqualToArray:next]);
    if (changed) {
        [_viewControllers release];
        _viewControllers = [next copy];
    }
    // Always re-wire and re-install, even when the array instance is unchanged.
    [self slWireViewControllers];
    if ([self isViewLoaded]) {
        [self installCurrentTab];
        [self rebuildTabs];
        [self applyThemeAndLayout];
    }
}

- (void)slWireViewControllers {
    for (UIViewController *vc in _viewControllers) {
        if (![vc isKindOfClass:[UINavigationController class]]) continue;
        UINavigationController *nav = (UINavigationController *)vc;
        [nav setNavigationBarHidden:YES animated:NO];
        nav.wantsFullScreenLayout = YES;
        [SLNavAppearance applyToNavigationController:nav];
        nav.delegate = self;
    }
}

- (void)installCurrentTab {
    NSArray *vcs = self.viewControllers;
    UIViewController *next = (vcs.count > 0 && self.selectedIndex < vcs.count) ? vcs[self.selectedIndex] : nil;
    if (!next) {
        if (self.activeVC) {
            [self.activeVC willMoveToParentViewController:nil];
            [self.activeVC.view removeFromSuperview];
            [self.activeVC removeFromParentViewController];
            self.activeVC = nil;
        }
        return;
    }
    if (self.activeVC != next) {
        if (self.activeVC) {
            [self.activeVC willMoveToParentViewController:nil];
            [self.activeVC.view removeFromSuperview];
            [self.activeVC removeFromParentViewController];
        }
        [self addChildViewController:next];
        next.view.frame = self.contentContainer ? self.contentContainer.bounds : self.view.bounds;
        next.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.contentContainer addSubview:next.view];
        [next didMoveToParentViewController:self];
        self.activeVC = next;
    }
    next.view.frame = self.contentContainer ? self.contentContainer.bounds : self.view.bounds;
}

- (void)rebuildTabs {
    if (![self isViewLoaded] || !self.barContainer) return;
    for (UIButton *b in self.itemButtons) [b removeFromSuperview];
    [self.itemButtons removeAllObjects];

    NSArray *vcs = self.viewControllers;
    // 固定短标签，避免任何子页改 self.title 后污染底栏文案。
    NSArray *fixedTitles = (vcs.count == 4) ? @[SLL(@"课表"), SLL(@"今日"), SLL(@"课表管理"), SLL(@"我的")] : nil;
    for (NSUInteger i = 0; i < vcs.count; i++) {
        UIViewController *vc = vcs[i];
        UITabBarItem *item = vc.tabBarItem;
        if (fixedTitles) {
            item.title = fixedTitles[i];
        }
        UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
        btn.tag = i;
        btn.backgroundColor = [UIColor clearColor];
        [btn addTarget:self action:@selector(tabButtonTapped:) forControlEvents:UIControlEventTouchUpInside];

        UIImageView *iv = [[[UIImageView alloc] initWithImage:item.image] autorelease];
        iv.tag = 101;
        iv.contentMode = UIViewContentModeScaleAspectFit;
        [btn addSubview:iv];

        UILabel *lbl = [[[SLLabel alloc] init] autorelease];
        lbl.tag = 102;
        // Tab 文案必须是固定的一级页名称。今日页会把自己的 self.title 改成
        // 「今天」，旧实现每次 rebuildTabs 都重读 item.title，导致同一底栏在
        // 不同 tab 上显示「今日」/「今天」。安卓底栏短标签恒为：课表/今日/
        // 课表管理/我的。
        lbl.text = item.title ?: @"";
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.font = [UIFont systemFontOfSize:11.0];
        // UILabel on iOS 6 defaults to an opaque white background; without this
        // every tab label rendered as a white slab over the bar.
        lbl.backgroundColor = [UIColor clearColor];
        [btn addSubview:lbl];

        [self.barContainer addSubview:btn];
        [self.itemButtons addObject:btn];
    }
    [self applyThemeAndLayout];
}

- (void)tabButtonTapped:(UIButton *)sender {
    [self showTabAtIndex:(NSUInteger)sender.tag animated:YES];
}

- (void)setSelectedIndex:(NSUInteger)selectedIndex {
    [self showTabAtIndex:selectedIndex animated:NO];
}

- (void)showTabAtIndex:(NSUInteger)idx animated:(BOOL)animated {
    NSArray *vcs = self.viewControllers;
    if (vcs.count == 0 || idx >= vcs.count) return;
    _selectedIndex = idx;
    UIViewController *next = vcs[idx];
    // A root tab must always land on its root page with the bottom bar visible:
    // drop any leftover secondary page before installing this tab.
    if ([next isKindOfClass:[UINavigationController class]]) {
        UINavigationController *nextNav = (UINavigationController *)next;
        if (nextNav.viewControllers.count > 1) [nextNav popToRootViewControllerAnimated:NO];
        [nextNav setNavigationBarHidden:YES animated:NO];
    }
    [self installCurrentTab];
    [self setBottomBarHidden:NO animated:animated];
    next.view.frame = self.contentContainer ? self.contentContainer.bounds : self.view.bounds;
    [next.view setNeedsLayout];
    [self rebuildTabs];
    [self updateThumbAnimated:animated];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    if (self.contentContainer && !CGRectEqualToRect(self.contentContainer.frame, bounds)) {
        self.contentContainer.frame = bounds;
    }
    if (self.activeVC) {
        self.activeVC.view.frame = self.contentContainer ? self.contentContainer.bounds : bounds;
    }
    [self applyThemeAndLayout];
}

- (void)applyThemeAndLayout {
    if (![self isViewLoaded] || self.applyingLayout) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    BOOL floating = [SLAppPrefs shared].navDock;
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;

    self.applyingLayout = YES;
    self.view.backgroundColor = pal.background;
    self.barContainer.hidden = self.barHidden;
    // Android 1.0.69 液态玻璃底栏：
    //  - 贴底: 80dp 高的 attached glass sheet，左右各留 8dp（Android
    //    GlassAttachedNavigationBar 的 horizontal padding），顶部 28dp 圆角，
    //    Material NavigationBarItem: 64x32 选中胶囊 + 24dp 图标 + 12sp 文字。
    //  - 悬浮 Dock: 252x64dp 胶囊（56dp 座位 x4 + 4dp 间距 + 8dp 内边距），
    //    图标+文字整体被 56x52dp 选中色块包住。
    // Android GlassAttachedNavigationBar: 左右各留 8dp，顶部 28dp 圆角。
    CGFloat barW = floating ? 252.0 : w;
    CGFloat barH = floating ? 64.0 : 80.0;
    CGFloat barX = floating ? (w - barW) / 2.0 : 0.0;
    CGFloat barY = floating ? (h - barH - 12.0) : (h - barH);
    self.barContainer.frame = CGRectMake(barX, barY, barW, barH);
    // iOS 6 没有毛玻璃；贴底栏用高不透明度模拟 Android 的磨砂玻璃，避免下层
    // 文字透出来像残影。
    // Android 1.0.69 液态玻璃贴底栏：玻璃面在浅色主题下就是页面底色（实测
    // #FFF6FF vs 背景 #FEF7FF），不能再用 surfaceContainer 的灰紫实色，否则
    // 底栏和页面之间出现一条明显色带。iOS 6 没有实时毛玻璃，用不透明页面色。
    self.barContainer.backgroundColor = [UIColor clearColor];
    self.barContainer.layer.shadowOpacity = 0.0;
    self.barContainer.layer.mask = nil;
    // Android 的玻璃背板只内缩 8dp，NavigationBar 本身仍占满整屏宽度。
    // 若把 barContainer 也内缩，会连带把四个 item 的中心挤到 43/117/…
    // 而安卓实际中心是 37/119/201/283dp。
    self.barBackground.frame = floating ? self.barContainer.bounds
                                        : CGRectMake(8.0, 0, barW - 16.0, barH);
    self.barBackground.backgroundColor = floating ? [pal.surfaceContainer colorWithAlphaComponent:0.96]
                                                  : pal.background;
    self.barBackground.layer.cornerRadius = floating ? 32.0 : 0.0;
    self.barBackground.layer.shadowColor = [UIColor blackColor].CGColor;
    self.barBackground.layer.shadowOpacity = floating ? 0.16 : 0.0;
    self.barBackground.layer.shadowRadius = floating ? 12.0 : 0.0;
    self.barBackground.layer.shadowOffset = CGSizeMake(0, floating ? 4.0 : 0.0);
    self.barBackground.layer.masksToBounds = NO;
    self.barBackground.layer.mask = nil;
    if (!floating) {
        UIBezierPath *maskPath = [UIBezierPath bezierPathWithRoundedRect:self.barBackground.bounds
                                                       byRoundingCorners:(UIRectCornerTopLeft | UIRectCornerTopRight)
                                                             cornerRadii:CGSizeMake(28.0, 28.0)];
        CAShapeLayer *maskLayer = [CAShapeLayer layer];
        maskLayer.path = maskPath.CGPath;
        self.barBackground.layer.mask = maskLayer;
    }

    NSUInteger count = MAX(1, self.itemButtons.count);
    for (NSUInteger i = 0; i < self.itemButtons.count; i++) {
        UIButton *btn = self.itemButtons[i];
        UIImageView *iv = (UIImageView *)[btn viewWithTag:101];
        UILabel *lbl = (UILabel *)[btn viewWithTag:102];
        if (floating) {
            CGFloat seatW = 56.0;
            btn.frame = CGRectMake(8.0 + i * (seatW + 4.0), 0, seatW, barH);
            iv.frame = CGRectMake((seatW - 24.0) / 2.0, 12.0, 24.0, 24.0);
            lbl.frame = CGRectMake(0, 38.0, seatW, 14.0);
        } else {
            // Compose NavigationBar 在 320dp 屏上是：左右 0、item 间距 8dp、
            // 四个 item 等宽（74dp），中心正好 37/119/201/283dp。玻璃背板
            // 只内缩 8dp，不能把 item 再套进内缩后的矩形里。
            CGFloat gap = 8.0;
            CGFloat seatW = (barW - gap * (count - 1)) / count;
            CGFloat totalW = seatW * count + gap * (count - 1);
            CGFloat originX = (barW - totalW) / 2.0;
            btn.frame = CGRectMake(originX + i * (seatW + gap), 0, seatW, barH);
            iv.frame = CGRectMake((seatW - 24.0) / 2.0, 15.0, 24.0, 24.0);
            lbl.frame = CGRectMake(0, 49.0, seatW, 15.0);
        }
        lbl.font = [UIFont systemFontOfSize:12.0];
    }

    self.pillThumb.backgroundColor = pal.secondaryContainer;
    [self updateThumbAnimated:NO];
    self.applyingLayout = NO;
}

- (void)updateThumbAnimated:(BOOL)animated {
    if (self.itemButtons.count == 0 || self.selectedIndex >= self.itemButtons.count) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    BOOL floating = [SLAppPrefs shared].navDock;
    UIButton *selBtn = self.itemButtons[self.selectedIndex];
    CGPoint center = selBtn.center;

    // 贴底: Material NavigationBarItem 的 64x32 胶囊只包图标。
    // 悬浮 Dock: 56x52 色块包住图标+文字（NavDockSpec: y=6dp 起）。
    CGRect targetFrame = floating ? CGRectMake(center.x - 28.0, 6.0, 56.0, 52.0)
                                  : CGRectMake(center.x - 28.0, 11.0, 56.0, 32.0);
    CGFloat radius = floating ? 26.0 : 16.0;

    void (^apply)(void) = ^{
        self.pillThumb.frame = targetFrame;
        self.pillThumb.layer.cornerRadius = radius;
    };
    if (animated) {
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:apply completion:nil];
    } else {
        apply();
    }

    for (NSUInteger i = 0; i < self.itemButtons.count; i++) {
        BOOL sel = (i == self.selectedIndex);
        UIButton *btn = self.itemButtons[i];
        UILabel *lbl = (UILabel *)[btn viewWithTag:102];
        UIImageView *iv = (UIImageView *)[btn viewWithTag:101];
        // 1.0.69 贴底底栏：选中项图标与文字都是 onSurface，未选中为 onSurfaceVariant。
        UIColor *c = sel ? pal.textPrimary : pal.textSecondary;
        lbl.textColor = c;
        // Android labelSmall = 11sp/500，NavigationBarItem 实际用 labelMedium 12sp；
        // 选中态 Medium/SemiBold。
        lbl.font = sel ? [UIFont boldSystemFontOfSize:12.0] : [UIFont systemFontOfSize:12.0];
        UIImage *base = [self.viewControllers[i] tabBarItem].image;
        iv.image = SLTintedTabImage(base, c);
    }
}

- (void)navigationController:(UINavigationController *)navigationController willShowViewController:(UIViewController *)viewController animated:(BOOL)animated {
    UIViewController *sel = self.selectedViewController;
    if (!sel || navigationController != sel) return;
    BOOL pushed = (navigationController.viewControllers.count > 1);
    // 所有二级页都用自绘的安卓式大标题顶栏；系统导航栏一律隐藏。
    // 导入/导出页会在自己的 viewWillAppear 里重新打开系统导航栏，顺序在后，
    // 因此不受这里影响。
    [navigationController setNavigationBarHidden:YES animated:animated];
    [self setBottomBarHidden:pushed animated:animated];
}

- (void)setBarHidden:(BOOL)barHidden {
    _barHidden = barHidden;
    [self applyThemeAndLayout];
}

- (void)setBottomBarHidden:(BOOL)hidden animated:(BOOL)animated {
    if (self.barHidden == hidden) {
        [self applyThemeAndLayout];
        return;
    }
    self.barHidden = hidden;
    if (animated) {
        [UIView animateWithDuration:0.18 animations:^{
            [self applyThemeAndLayout];
        }];
        return;
    }
    [self applyThemeAndLayout];
}

@end
