#import "SLScheduleViewController.h"
#import "SLLabel.h"
#import "SLDatabase.h"
#import "SLAppPrefs.h"
#import "SLDateUtils.h"
#import "SLTimeTableUtils.h"
#import "SLCourseColorUtil.h"
#import "SLConflictLayoutEngine.h"
#import "SLHolidayManager.h"
#import "SLUndoManager.h"
#import "SLIcons.h"
#import "SLCourseEditViewController.h"
#import "SLImportExportViewControllers.h"
#import "SLSettingsViewControllers.h"
#import "SLCardUI.h"
#import "SLLocalize.h"

@interface SLScheduleViewController () <UITableViewDataSource, UITableViewDelegate, UIScrollViewDelegate, UIActionSheetDelegate>
@property (nonatomic, retain) SLTimeTable *activeTable;
@property (nonatomic, assign) NSInteger selectedWeek;
@property (nonatomic, assign) BOOL cardMode;
@property (nonatomic, retain) UISegmentedControl *modeSwitch;
@property (nonatomic, retain) UIView *modeSwitcher;
@property (nonatomic, retain) UIView *modeThumb;
@property (nonatomic, retain) UIButton *gridModeBtn;
@property (nonatomic, retain) UIButton *weekModeBtn;
@property (nonatomic, retain) UIView *weekBar;
@property (nonatomic, retain) UIButton *tablePillBtn;
@property (nonatomic, retain) UIButton *weekTitleBtn;
@property (nonatomic, retain) UIButton *backToCurrentBtn;
@property (nonatomic, retain) UIScrollView *weekPager;
@property (nonatomic, retain) UIScrollView *gridScroll;
@property (nonatomic, retain) UIScrollView *weekScroll;
@property (nonatomic, retain) UIView *weekJumpOverlay;
@property (nonatomic, retain) UIView *emptyOverlay;
@property (nonatomic, retain) NSArray *weekCourses;
@property (nonatomic, retain) NSArray *clusters;
@property (nonatomic, retain) NSArray *pendingClusterCourses;
@property (nonatomic, retain) NSArray *allTables;
@property (nonatomic, assign) NSInteger activeSheetTag;
@property (nonatomic, retain) UIView *toolbar;
@property (nonatomic, retain) UIView *undoCapsule;
@property (nonatomic, retain) UIView *undoDivider;
@property (nonatomic, retain) UIButton *prevWeekBtn;
@property (nonatomic, retain) UIButton *nextWeekBtn;
@property (nonatomic, retain) UIButton *undoBtn;
@property (nonatomic, retain) UIButton *redoBtn;
@property (nonatomic, retain) UIButton *addBtn;
@property (nonatomic, retain) UIButton *shareBtn;
@property (nonatomic, assign) BOOL activeVCReloaded;
@property (nonatomic, assign) BOOL slNeedsReload;
@end

@implementation SLScheduleViewController

- (BOOL)slIsLegacyNavLayout {
    NSArray *versionParts = [[[UIDevice currentDevice] systemVersion] componentsSeparatedByString:@"."];
    NSUInteger major = [(NSString *)versionParts.firstObject integerValue];
    return major < 7;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_activeTable release];
    [_modeSwitch release];
    [_modeSwitcher release];
    [_modeThumb release];
    [_gridModeBtn release];
    [_weekModeBtn release];
    [_weekBar release];
    [_tablePillBtn release];
    [_weekTitleBtn release];
    [_backToCurrentBtn release];
    [_weekPager release];
    [_gridScroll release];
    [_weekScroll release];
    [_weekJumpOverlay release];
    [_emptyOverlay release];
    [_weekCourses release];
    [_clusters release];
    [_pendingClusterCourses release];
    [_allTables release];
    [_toolbar release];
    [_undoCapsule release];
    [_undoDivider release];
    [_prevWeekBtn release];
    [_nextWeekBtn release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.cardMode = NO;

    if (self.navigationController) {
        [self.navigationController setNavigationBarHidden:YES animated:NO];
    }
    self.cardMode = ([[[SLAppPrefs shared] valueForKey:@"startView"] isEqualToString:@"cards"]);

    // iOS 6 treats UIButtonTypeSystem as the legacy rounded-rect button and
    // paints a white capsule behind the glyph. Android's top bar has flat,
    // transparent icon buttons, so use Custom everywhere on this screen.
    self.undoBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.undoBtn setImage:SLIconImage(@"undo", SLIconColorCurrent) forState:UIControlStateNormal];
    [self.undoBtn addTarget:self action:@selector(undoTapped) forControlEvents:UIControlEventTouchUpInside];

    self.redoBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.redoBtn setImage:SLIconImage(@"redo", SLIconColorCurrent) forState:UIControlStateNormal];
    [self.redoBtn addTarget:self action:@selector(redoTapped) forControlEvents:UIControlEventTouchUpInside];

    self.addBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.addBtn setImage:SLIconImage(@"plus", SLIconColorCurrent) forState:UIControlStateNormal];
    [self.addBtn addTarget:self action:@selector(addTapped) forControlEvents:UIControlEventTouchUpInside];

    self.shareBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.shareBtn setImage:SLIconImage(@"share", SLIconColorCurrent) forState:UIControlStateNormal];
    [self.shareBtn addTarget:self action:@selector(shareTapped) forControlEvents:UIControlEventTouchUpInside];

    self.toolbar = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    [self buildUndoCapsule];
    [self.toolbar addSubview:self.addBtn];
    [self.toolbar addSubview:self.shareBtn];
    [self.view addSubview:self.toolbar];

    [self buildModeSwitcher];

    self.weekBar = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.tablePillBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.tablePillBtn.titleLabel.font = [UIFont systemFontOfSize:12.0];
    self.tablePillBtn.layer.cornerRadius = 10.0;
    self.tablePillBtn.layer.borderWidth = 0.7;
    [self.tablePillBtn addTarget:self action:@selector(switchTableTapped) forControlEvents:UIControlEventTouchUpInside];

    self.weekTitleBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.weekTitleBtn.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
    [self.weekTitleBtn addTarget:self action:@selector(toggleWeekJumpMenu) forControlEvents:UIControlEventTouchUpInside];

    self.prevWeekBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.prevWeekBtn addTarget:self action:@selector(prevWeekTapped) forControlEvents:UIControlEventTouchUpInside];
    self.nextWeekBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.nextWeekBtn addTarget:self action:@selector(nextWeekTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.toolbar addSubview:self.tablePillBtn];
    [self.toolbar addSubview:self.prevWeekBtn];
    [self.toolbar addSubview:self.weekTitleBtn];
    [self.toolbar addSubview:self.nextWeekBtn];

    self.backToCurrentBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.backToCurrentBtn.titleLabel.font = [UIFont boldSystemFontOfSize:11.0];
    self.backToCurrentBtn.layer.cornerRadius = 10.0;
    [self.backToCurrentBtn setTitle:SLL(@"回本周") forState:UIControlStateNormal];
    [self.backToCurrentBtn addTarget:self action:@selector(jumpToCurrentWeek) forControlEvents:UIControlEventTouchUpInside];

    // weekBar is not part of the Android layout (the top bar is a single row),
    // so never attach the shared controls to it; doing so yanked them out of
    // the visible toolbar and left the top row blank.
    self.weekBar.hidden = YES;

    [self.view addSubview:self.toolbar];
    [self.view addSubview:self.weekBar];
    [self.view addSubview:self.backToCurrentBtn];

    self.weekPager = [[[UIScrollView alloc] initWithFrame:CGRectZero] autorelease];
    self.weekPager.pagingEnabled = YES;
    self.weekPager.showsHorizontalScrollIndicator = NO;
    self.weekPager.delegate = self;
    [self.view addSubview:self.weekPager];

    self.gridScroll = [[[UIScrollView alloc] initWithFrame:CGRectZero] autorelease];
    UIPinchGestureRecognizer *pinch = [[[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handlePinch:)] autorelease];
    pinch.cancelsTouchesInView = NO;
    [self.gridScroll addGestureRecognizer:pinch];
    [self.weekPager addSubview:self.gridScroll];

    self.weekScroll = [[[UIScrollView alloc] initWithFrame:CGRectZero] autorelease];
    self.weekScroll.showsVerticalScrollIndicator = NO;
    [self.view addSubview:self.weekScroll];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadSchedule) name:SLPrefsChangedNotification object:nil];
}

- (void)buildUndoCapsule {
    self.undoCapsule = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.undoCapsule.layer.cornerRadius = 16.0;
    self.undoCapsule.layer.masksToBounds = YES;
    self.undoDivider = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    [self.undoCapsule addSubview:self.undoDivider];
    [self.undoCapsule addSubview:self.undoBtn];
    [self.undoCapsule addSubview:self.redoBtn];
    [self.toolbar addSubview:self.undoCapsule];
}

- (void)buildModeSwitcher {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.modeSwitcher = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.modeSwitcher.layer.cornerRadius = 14.0;
    self.modeSwitcher.layer.masksToBounds = YES;
    self.modeThumb = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.modeThumb.layer.cornerRadius = 12.0;
    [self.modeSwitcher addSubview:self.modeThumb];

    self.weekModeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.weekModeBtn setTitle:SLL(@"周视图") forState:UIControlStateNormal];
    [self.weekModeBtn addTarget:self action:@selector(modeChanged:) forControlEvents:UIControlEventTouchUpInside];
    [self.modeSwitcher addSubview:self.weekModeBtn];

    self.gridModeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.gridModeBtn setTitle:SLL(@"网格") forState:UIControlStateNormal];
    [self.gridModeBtn addTarget:self action:@selector(modeChanged:) forControlEvents:UIControlEventTouchUpInside];
    [self.modeSwitcher addSubview:self.gridModeBtn];

    [self.view addSubview:self.modeSwitcher];
}

- (CGFloat)slTopLayoutHeight {
    if ([self slIsLegacyNavLayout]) {
        // iOS 6 tab container: the navigation controller already starts the
        // page below the status bar, so the status bar height must not be
        // added again here. Checking tabBarController is reliable even when
        // this runs before viewDidAppear (window is nil), which previously
        // pushed the empty-state card down by a full 20pt.
        UIViewController *container = self.navigationController
            ? self.navigationController.parentViewController
            : self.parentViewController;
        if (container) return 0.0;
        // The tab container already lays its content below the status bar, so
        // adding statusBarFrame.height here produced a 20pt band of empty space
        // above the toolbar and the empty-state card. Only add the inset when
        // this view really starts at the top of the window (modal/fullscreen).
        UIView *windowView = self.view.window;
        if (windowView) {
            CGRect inWindow = [self.view convertRect:self.view.bounds toView:windowView];
            if (inWindow.origin.y > 0.5) return 0.0;
        }
        return [[UIApplication sharedApplication] statusBarFrame].size.height;
    }
    if ([self respondsToSelector:@selector(topLayoutGuide)]) {
        return [(id<UILayoutSupport>)self.topLayoutGuide length];
    }
    return self.navigationController.navigationBarHidden ? 0.0 : self.navigationController.navigationBar.frame.size.height + [[UIApplication sharedApplication] statusBarFrame].size.height;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.activeVCReloaded) {
        [self reloadSchedule];
        self.activeVCReloaded = YES;
    } else {
        self.slNeedsReload = YES;
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.slNeedsReload) {
        self.slNeedsReload = NO;
        [self reloadSchedule];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat statusY = [self slTopLayoutHeight];
    CGFloat toolbarH = 44.0;
    CGFloat switcherY = statusY + toolbarH;
    CGFloat switcherH = [SLAppPrefs shared].showViewSwitcher ? 42.0 : 0.0;
    CGFloat topY = switcherY + switcherH + ([SLAppPrefs shared].showViewSwitcher ? 8.0 : 0.0);
    CGFloat botH = [SLAppPrefs shared].navDock ? 82.0 : 76.0;
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;

    self.toolbar.frame = CGRectMake(0.0, statusY, w, toolbarH);
    BOOL hasHistory = [[SLUndoManager shared] canUndo] || [[SLUndoManager shared] canRedo];
    self.undoCapsule.hidden = !hasHistory;
    self.undoBtn.frame = CGRectMake(0.0, 0.0, 32.0, 32.0);
    self.undoDivider.frame = CGRectMake(33.5, 9.0, 1.0, 14.0);
    self.redoBtn.frame = CGRectMake(34.0, 0.0, 32.0, 32.0);

    // Android 1.0.69 (ScheduleToolbarLayout): the week navigator is centered,
    // both sides reserve max(startWidth, endWidth), and when the row does not
    // fit the whole toolbar scales down uniformly instead of letting controls
    // overlap. Port that here so "+" never sits on the next-week circle.
    CGFloat inset = 12.0;
    CGFloat action = 36.0;
    CGFloat gap = 8.0;
    CGFloat undoW = hasHistory ? 68.0 : 0.0;
    CGFloat startW = action + (hasHistory ? gap + undoW : 0.0);
    CGFloat endW = action * 2.0 + gap;
    CGFloat weekTitleW = MAX(44.0, MIN(96.0, [self weekTitleButtonWidth]));
    CGFloat trioW = action + gap + weekTitleW + gap + action;
    CGFloat required = trioW + 2.0 * MAX(startW, endW) + 2.0 * gap + 2.0;
    CGFloat scale = MIN(1.0, (w - 2.0 * inset) / MAX(1.0, required));
    CGFloat sa = action * scale;
    CGFloat sg = gap * scale;
    CGFloat swo = weekTitleW * scale;
    CGFloat suw = undoW * scale;
    CGFloat centerY = 4.0 + action / 2.0;

    // Left side: table switch, then undo/redo capsule.
    CGPoint p = CGPointMake(inset + sa / 2.0, centerY);
    self.tablePillBtn.transform = CGAffineTransformMakeScale(scale, scale);
    self.tablePillBtn.bounds = CGRectMake(0, 0, action, action);
    self.tablePillBtn.center = p;
    if (hasHistory) {
        CGPoint uc = CGPointMake(inset + sa + sg + suw / 2.0, centerY);
        self.undoCapsule.transform = CGAffineTransformMakeScale(scale, scale);
        self.undoCapsule.bounds = CGRectMake(0, 0, undoW, 32.0);
        self.undoCapsule.center = uc;
    }

    // Center: prev, week pill, next.
    CGFloat trioX = (w - trioW * scale) / 2.0;
    self.prevWeekBtn.transform = CGAffineTransformMakeScale(scale, scale);
    self.prevWeekBtn.bounds = CGRectMake(0, 0, action, action);
    self.prevWeekBtn.center = CGPointMake(trioX + sa / 2.0, centerY);
    self.weekTitleBtn.transform = CGAffineTransformMakeScale(scale, scale);
    self.weekTitleBtn.bounds = CGRectMake(0, 0, weekTitleW, action);
    self.weekTitleBtn.center = CGPointMake(trioX + sa + sg + swo / 2.0, centerY);
    self.nextWeekBtn.transform = CGAffineTransformMakeScale(scale, scale);
    self.nextWeekBtn.bounds = CGRectMake(0, 0, action, action);
    self.nextWeekBtn.center = CGPointMake(trioX + sa + sg + swo + sg + sa / 2.0, centerY);

    // Right side: add, then share, right-aligned.
    self.shareBtn.transform = CGAffineTransformMakeScale(scale, scale);
    self.shareBtn.bounds = CGRectMake(0, 0, action, action);
    self.shareBtn.center = CGPointMake(w - inset - sa / 2.0, centerY);
    self.addBtn.transform = CGAffineTransformMakeScale(scale, scale);
    self.addBtn.bounds = CGRectMake(0, 0, action, action);
    self.addBtn.center = CGPointMake(w - inset - sa - sg - sa / 2.0, centerY);

    self.modeSwitcher.frame = CGRectMake(16.0, switcherY, w - 32.0, switcherH);
    self.modeThumb.frame = CGRectMake(4.0, 4.0, (w - 40.0) / 2.0, 34.0);
    self.weekModeBtn.frame = CGRectMake(4.0, 0.0, (w - 40.0) / 2.0, 42.0);
    self.gridModeBtn.frame = CGRectMake(4.0 + (w - 40.0) / 2.0, 0.0, (w - 40.0) / 2.0, 42.0);
    self.modeSwitcher.hidden = (switcherH <= 0.0);

    self.weekBar.frame = CGRectMake(0, topY, w, 44.0);
    self.backToCurrentBtn.frame = CGRectMake(w - 70.0, topY + 7.0, 58.0, 26.0);
    [self.view bringSubviewToFront:self.backToCurrentBtn];

    CGRect bodyFrame = CGRectMake(0, topY, w, h - topY - botH);
    self.weekPager.frame = bodyFrame;
    self.weekScroll.frame = bodyFrame;
    [self layoutWeekPager];
    if (!self.cardMode) [self renderWeekView];
}

// Android pads the week label 14dp left and right; 28pt of padding at the
// iPod's scale is the closest match. Measuring the current title keeps the
// pill wide enough for长文案 including "学期未开始 · 第 3 周".
- (CGFloat)weekTitleButtonWidth {
    NSString *title = [self.weekTitleBtn titleForState:UIControlStateNormal];
    if (title.length == 0) title = [NSString stringWithFormat:SLL(@"第 %ld 周"), (long)MAX(1, self.selectedWeek)];
    UIFont *font = self.weekTitleBtn.titleLabel.font ?: [UIFont boldSystemFontOfSize:15.0];
    CGSize textSize = [title sizeWithFont:font];
    return ceil(textSize.width) + 28.0;
}

- (void)layoutWeekPager {
    if (!self.activeTable || self.weekPager.bounds.size.width <= 0) return;
    CGFloat w = self.weekPager.bounds.size.width;
    CGFloat h = self.weekPager.bounds.size.height;
    NSInteger pages = MAX(1, self.activeTable.maxWeek);
    self.weekPager.contentSize = CGSizeMake(w * pages, h);
    CGFloat targetX = (self.selectedWeek - 1) * w;
    self.gridScroll.frame = CGRectMake(targetX, 0, w, h);
    if (fabs(self.weekPager.contentOffset.x - targetX) > 1.0 && !self.weekPager.isDragging && !self.weekPager.isDecelerating) {
        self.weekPager.contentOffset = CGPointMake(targetX, 0);
    }
    [self renderGrid];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView == self.weekPager && self.weekPager.bounds.size.width > 0) {
        NSInteger page = (NSInteger)round(scrollView.contentOffset.x / self.weekPager.bounds.size.width) + 1;
        page = MAX(1, MIN(self.activeTable.maxWeek, page));
        if (page != self.selectedWeek) {
            self.selectedWeek = page;
            [self reloadSchedule];
        }
    }
}

- (void)handlePinch:(UIPinchGestureRecognizer *)gr {
    if (gr.state == UIGestureRecognizerStateChanged) {
        SLAppPrefs *p = [SLAppPrefs shared];
        if (!p.gridPinchZoom) return;
        double next = MAX(0.7, MIN(1.4, p.gridScale * gr.scale));
        p.gridScale = round(next * 20.0) / 20.0;
        gr.scale = 1.0;
        [self renderGrid];
    }
}

- (void)applyToolbarThemeWithPalette:(SLThemePalette *)pal {
    self.toolbar.backgroundColor = pal.surface;
    self.modeSwitcher.backgroundColor = pal.surfaceContainer;
    self.modeThumb.backgroundColor = pal.secondaryContainer;
    [self.gridModeBtn setTitleColor:(self.cardMode ? pal.onSecondaryContainer : pal.textSecondary) forState:UIControlStateNormal];
    [self.weekModeBtn setTitleColor:(self.cardMode ? pal.textSecondary : pal.onSecondaryContainer) forState:UIControlStateNormal];
    self.gridModeBtn.titleLabel.font = self.cardMode ? [UIFont boldSystemFontOfSize:14.0] : [UIFont systemFontOfSize:14.0];
    self.weekModeBtn.titleLabel.font = self.cardMode ? [UIFont systemFontOfSize:14.0] : [UIFont boldSystemFontOfSize:14.0];
    CGFloat segW = (self.view.bounds.size.width - 40.0) / 2.0;
    self.modeThumb.frame = CGRectMake(self.cardMode ? 4.0 + segW : 4.0, 4.0, segW, 34.0);
    self.weekBar.backgroundColor = pal.surface;
    self.undoCapsule.backgroundColor = pal.surfaceContainerHigh;
    self.undoDivider.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.30];
    self.tablePillBtn.backgroundColor = pal.surfaceContainerHigh;
    self.tablePillBtn.layer.cornerRadius = 16.0;
    self.tablePillBtn.layer.borderWidth = 0.0;
    [self.tablePillBtn setTitleColor:pal.textSecondary forState:UIControlStateNormal];
    self.prevWeekBtn.backgroundColor = pal.surface;
    self.prevWeekBtn.layer.cornerRadius = 18.0;
    self.prevWeekBtn.layer.borderWidth = 0.5;
    self.prevWeekBtn.layer.borderColor = [pal.textSecondary colorWithAlphaComponent:0.35].CGColor;
    [self.prevWeekBtn setTitle:SLL(@"‹") forState:UIControlStateNormal];
    [self.prevWeekBtn setTitleColor:pal.textPrimary forState:UIControlStateNormal];
    self.prevWeekBtn.titleLabel.font = [UIFont systemFontOfSize:20.0];
    self.nextWeekBtn.backgroundColor = pal.surface;
    self.nextWeekBtn.layer.cornerRadius = 18.0;
    self.nextWeekBtn.layer.borderWidth = 0.5;
    self.nextWeekBtn.layer.borderColor = [pal.textSecondary colorWithAlphaComponent:0.35].CGColor;
    [self.nextWeekBtn setTitle:SLL(@"›") forState:UIControlStateNormal];
    [self.nextWeekBtn setTitleColor:pal.textPrimary forState:UIControlStateNormal];
    self.nextWeekBtn.titleLabel.font = [UIFont systemFontOfSize:20.0];
    self.tablePillBtn.backgroundColor = pal.surface;
    self.tablePillBtn.layer.cornerRadius = 18.0;
    self.tablePillBtn.layer.borderWidth = 0.5;
    self.tablePillBtn.layer.borderColor = [pal.textSecondary colorWithAlphaComponent:0.35].CGColor;
    [self.tablePillBtn setTitle:@"" forState:UIControlStateNormal];
    [self.tablePillBtn setImage:[SLIcons tabScheduleIcon] forState:UIControlStateNormal];
    self.tablePillBtn.tintColor = pal.textPrimary;
    for (UIButton *b in @[self.addBtn, self.shareBtn]) {
        b.backgroundColor = pal.surface;
        b.layer.cornerRadius = 18.0;
        b.layer.borderWidth = 0.5;
        b.layer.borderColor = [pal.textSecondary colorWithAlphaComponent:0.35].CGColor;
        b.tintColor = pal.textPrimary;
    }
    [self.addBtn setImage:[self sl_renderedIconNamed:@"plus" color:pal.textPrimary] forState:UIControlStateNormal];
    [self.shareBtn setImage:[self sl_renderedIconNamed:@"share" color:pal.textPrimary] forState:UIControlStateNormal];
    [self.tablePillBtn setImage:[self sl_tintedIcon:[SLIcons tabScheduleIcon] color:pal.textPrimary] forState:UIControlStateNormal];
}

- (UIImage *)sl_tintedIcon:(UIImage *)image color:(UIColor *)color {
    UIGraphicsBeginImageContextWithOptions(image.size, NO, image.scale);
    [image drawAtPoint:CGPointZero];
    [color set];
    UIRectFillUsingBlendMode(CGRectMake(0, 0, image.size.width, image.size.height), kCGBlendModeSourceIn);
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

- (UIImage *)sl_renderedIconNamed:(NSString *)name color:(UIColor *)color {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0.0);
    [color setStroke];
    UIBezierPath *p = [UIBezierPath bezierPath];
    p.lineWidth = 1.8;
    p.lineCapStyle = kCGLineCapRound;
    p.lineJoinStyle = kCGLineJoinRound;
    if ([name isEqualToString:@"plus"]) {
        [p moveToPoint:CGPointMake(12, 5)];
        [p addLineToPoint:CGPointMake(12, 19)];
        [p moveToPoint:CGPointMake(5, 12)];
        [p addLineToPoint:CGPointMake(19, 12)];
    } else if ([name isEqualToString:@"share"]) {
        [p moveToPoint:CGPointMake(6, 10)];
        [p addLineToPoint:CGPointMake(6, 19)];
        [p addLineToPoint:CGPointMake(18, 19)];
        [p addLineToPoint:CGPointMake(18, 10)];
        [p moveToPoint:CGPointMake(12, 4)];
        [p addLineToPoint:CGPointMake(12, 14)];
        [p moveToPoint:CGPointMake(8.5, 7.5)];
        [p addLineToPoint:CGPointMake(12, 4)];
        [p addLineToPoint:CGPointMake(15.5, 7.5)];
    }
    [p stroke];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (void)reloadSchedule {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    SLTimeTable *t = [[SLDatabase shared] defaultTimeTable];
    if (!t || [[SLDatabase shared] coursesForTableId:t.tableId].count == 0) {
    // 空课表页与安卓一致：顶部栏、视图切换器、星期表头全部隐藏，只显示居中提示卡。
        [self applyToolbarThemeWithPalette:pal];
        [self showEmptyStateForTable:t];
        return;
    }
    if (self.emptyOverlay) {
        [self.emptyOverlay removeFromSuperview];
        self.emptyOverlay = nil;
    }
    BOOL tableChanged = (self.activeTable.tableId != t.tableId);
    self.activeTable = t;
    NSInteger curWeek = MIN(t.maxWeek, [SLDateUtils currentWeekForStartDate:t.startDate today:[NSDate date]]);
    if (self.selectedWeek <= 0 || tableChanged) self.selectedWeek = curWeek;
    self.selectedWeek = MAX(1, MIN(t.maxWeek, self.selectedWeek));

    [self applyToolbarThemeWithPalette:pal];

    self.backToCurrentBtn.backgroundColor = [pal.primary colorWithAlphaComponent:0.12];
    [self.backToCurrentBtn setTitleColor:pal.primary forState:UIControlStateNormal];
    self.backToCurrentBtn.hidden = (self.selectedWeek == curWeek);

    [self.weekTitleBtn setTitle:[NSString stringWithFormat:SLL(@"第 %ld 周"), (long)self.selectedWeek] forState:UIControlStateNormal];
    // Android 1.0.69 renders the current-week chip as a solid primary capsule
    // with white semibold text; non-current weeks use the primary tint.
    [self.weekTitleBtn setTitleColor:(self.selectedWeek == curWeek ? [UIColor whiteColor] : pal.primary) forState:UIControlStateNormal];
    self.weekTitleBtn.backgroundColor = (self.selectedWeek == curWeek)
        ? pal.primary
        : [pal.primary colorWithAlphaComponent:0.10];
    self.weekTitleBtn.layer.cornerRadius = 18.0;
    self.weekTitleBtn.layer.masksToBounds = YES;
    // The localized title may be wider than the previous one ("第 12 周" vs
    // "第 3 周"), so re-layout after every text/theme update.
    [self.view setNeedsLayout];

    self.undoBtn.enabled = [[SLUndoManager shared] canUndo];
    self.redoBtn.enabled = [[SLUndoManager shared] canRedo];

    self.weekCourses = [[SLDatabase shared] coursesForTableId:t.tableId week:self.selectedWeek startDate:t.startDate];
    self.clusters = [SLConflictLayoutEngine clustersForCourses:self.weekCourses];

    self.toolbar.hidden = NO;
    self.modeSwitcher.hidden = ![SLAppPrefs shared].showViewSwitcher;
    // Android: 网格(CardsGridView) displays the timetable grid; 周视图(FullWeekView)
    // displays the per-day strip + detail list.  weekPager owns the grid.
    self.weekPager.hidden = !self.cardMode;
    self.weekScroll.hidden = self.cardMode;
    [self layoutWeekPager];
    [self renderWeekView];
}

- (void)showEmptyStateForTable:(SLTimeTable *)t {
    for (UIView *v in self.emptyOverlay.subviews) [v removeFromSuperview];
    [self.emptyOverlay removeFromSuperview];
    self.emptyOverlay = nil;
    // 空课表也要把当前表固定下来，否则后续「手动添加课程」会退回到默认表，
    // 在用户刚切过来的空表上显示课程。
    if (t) self.activeTable = t;

    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat botH = [SLAppPrefs shared].navDock ? 82.0 : 76.0;
    // Android keeps the bottom navigation; only the schedule top bar, view
    // switcher and weekday header disappear while the current table is empty.
    CGFloat topY = [self slTopLayoutHeight];
    CGFloat overlayH = MAX(0.0, h - topY - botH);
    UIView *overlay = [[[UIView alloc] initWithFrame:CGRectMake(0, topY, w, overlayH)] autorelease];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.backgroundColor = pal.background;

    // Android：无表时 EmptyState 用 align(Center) 居中；有表无课时 NoCourseState
    // 不带 align，卡片贴在 Box 顶部（padding h16/v12）。卡内 24dp 内边距、
    // groupShape 26dp 圆角、元素间距 12dp、按钮 56dp 高。
    CGFloat cardW = w - 32.0;
    // Android NoCourseState: padding(horizontal = lg 24dp, vertical = lg 24dp).
    CGFloat innerW = cardW - 48.0;
    UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16.0, 0, cardW, 0)] autorelease];
    card.backgroundColor = pal.surfaceContainer;
    card.layer.cornerRadius = 26.0;
    card.layer.masksToBounds = YES;

    NSString *titleText = t ? [NSString stringWithFormat:SLL(@"「%@」还是空的"), t.name] : SLL(@"还没有课表");
    // Android titleLarge = 22sp / SemiBold.
    UIFont *titleFont = [UIFont boldSystemFontOfSize:22.0];
    CGFloat titleH = [titleText sizeWithFont:titleFont constrainedToSize:CGSizeMake(innerW, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping].height;
    // Android titleLarge 22sp 的实际排版框约 31dp；UILabel 会垂直居中，保留同高。
    if (titleH < 31.0) titleH = 31.0;
    CGFloat y = 24.0;
    UILabel *title = [[[SLLabel alloc] initWithFrame:CGRectMake(24.0, y, innerW, titleH)] autorelease];
    title.font = titleFont;
    title.textColor = pal.textPrimary;
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 2;
    title.backgroundColor = [UIColor clearColor];
    title.text = titleText;
    [card addSubview:title];
    y += titleH + 12.0;

    UILabel *hint = [[[SLLabel alloc] initWithFrame:CGRectMake(24.0, y, innerW, 20.0)] autorelease];
    hint.font = [UIFont systemFontOfSize:14.0];
    hint.textColor = pal.textSecondary;
    hint.textAlignment = NSTextAlignmentCenter;
    hint.numberOfLines = 2;
    hint.backgroundColor = [UIColor clearColor];
    hint.text = t ? SLL(@"往这张课表里加课，或导入新的课表") : SLL(@"前往「课表管理」导入，或手动创建第一张课表。");
    [card addSubview:hint];
    y += 20.0 + 12.0;

    // Android CTA: 56dp tall, full-width pill.
    UIButton *primary = [UIButton buttonWithType:UIButtonTypeCustom];
    primary.frame = CGRectMake(24.0, y, innerW, 50.0);
    primary.backgroundColor = pal.primary;
    primary.layer.cornerRadius = 25.0;
    primary.showsTouchWhenHighlighted = NO;
    primary.adjustsImageWhenDisabled = NO;
    [primary setTitle:(t ? SLL(@"手动添加课程") : SLL(@"导入第一张课表")) forState:UIControlStateNormal];
    [primary setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    primary.titleLabel.font = [UIFont systemFontOfSize:16.0];
    primary.tag = t ? 1 : 2;
    [primary addTarget:self action:@selector(emptyPrimaryTapped:) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:primary];
    y += 50.0 + 12.0;

    // 安卓 Regular emphasis 按钮：白底 + 细描边 + onSurface 文字。
    UIButton *secondary = [UIButton buttonWithType:UIButtonTypeCustom];
    secondary.frame = CGRectMake(24.0, y, innerW, 50.0);
    secondary.backgroundColor = pal.surface;
    secondary.layer.cornerRadius = 25.0;
    secondary.layer.borderWidth = 1.0;
    secondary.layer.borderColor = [pal.surfaceVariant CGColor];
    secondary.showsTouchWhenHighlighted = NO;
    secondary.adjustsImageWhenDisabled = NO;
    [secondary setTitle:(t ? SLL(@"前往课表管理") : SLL(@"手动创建第一张课表")) forState:UIControlStateNormal];
    [secondary setTitleColor:pal.textPrimary forState:UIControlStateNormal];
    secondary.titleLabel.font = [UIFont systemFontOfSize:16.0];
    secondary.tag = t ? 3 : 4;
    [secondary addTarget:self action:@selector(emptySecondaryTapped:) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:secondary];
    y += 50.0 + 24.0;

    CGFloat cardH = y;
    CGFloat cardY = 12.0;
    if (!t) {
        CGFloat maxCardY = MAX(12.0, overlayH - cardH - 12.0);
        cardY = MAX(12.0, (overlayH - cardH) / 2.0);
        cardY = MIN(cardY, maxCardY);
    }
    card.frame = CGRectMake(16.0, cardY, cardW, cardH);
    [overlay addSubview:card];
    [self.view addSubview:overlay];
    self.emptyOverlay = overlay;

    self.weekPager.hidden = YES;
    self.weekScroll.hidden = YES;
    self.toolbar.hidden = YES;
    self.modeSwitcher.hidden = YES;
    self.backToCurrentBtn.hidden = YES;
}

- (void)emptyPrimaryTapped:(UIButton *)sender {
    if (sender.tag == 1) {
        if (!self.activeTable) self.activeTable = [[SLDatabase shared] defaultTimeTable];
        if (!self.activeTable) {
            [self performSelector:@selector(emptySecondaryTapped:) withObject:nil];
            self.activeTable = [[SLDatabase shared] defaultTimeTable];
            if (!self.activeTable) return;
        }
        SLCourse *c = [[[SLCourse alloc] init] autorelease];
        c.tableId = self.activeTable.tableId;
        c.endWeek = self.activeTable.maxWeek;
        SLCourseEditViewController *vc = [[[SLCourseEditViewController alloc] initWithCourse:c table:self.activeTable] autorelease];
        [self.navigationController pushViewController:vc animated:YES];
    } else {
        SLImportViewController *vc = [[[SLImportViewController alloc] init] autorelease];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

- (void)emptySecondaryTapped:(UIButton *)sender {
    if (sender && sender.tag == 3) {
        // 安卓：空课表卡第二按钮切到「课表管理」tab 根页，而不是把管理页压进
        // 课表 tab 的导航栈（那会因为 push 隐藏底栏，用户回不到一级页）。
        UIViewController *root = self.tabBarController ?: self.parentViewController.tabBarController;
        if ([root isKindOfClass:[UITabBarController class]]) {
            UITabBarController *tabs = (UITabBarController *)root;
            if (tabs.viewControllers.count > 2) {
                tabs.selectedIndex = 2;
                return;
            }
        }
        SLManagePageViewController *vc = [[[SLManagePageViewController alloc] init] autorelease];
        [self.navigationController pushViewController:vc animated:YES];
    } else {
        SLTimeTable *table = [[[SLTimeTable alloc] init] autorelease];
        table.name = SLL(@"我的课表");
        table.startDate = [SLDateUtils formatDate:[NSDate date]];
        table.maxWeek = 20;
        table.nodesPerDay = 12;
        table.timeJson = [SLTimeTableUtils defaultTimeJson];
        table.color = @"#FF6750A4";
        table.isDefault = YES;
        table.createdAt = (long long)[[NSDate date] timeIntervalSince1970] * 1000.0;
        table.reminderEnabled = YES;
        [[SLDatabase shared] saveTimeTable:table];
        [self viewWillAppear:NO];
    }
}

- (void)modeChanged:(UIButton *)sender {
    // Android mapping: 网格 -> CardsGridView, 周视图 -> FullWeekView.
    BOOL nextCardMode = (sender == self.gridModeBtn);
    if (nextCardMode == self.cardMode) return;
    self.cardMode = nextCardMode;
    self.weekPager.hidden = !self.cardMode;
    self.weekScroll.hidden = self.cardMode;
    [[SLAppPrefs shared] setStartView:self.cardMode ? @"cards" : @"grid"];
    [self reloadSchedule];
}

- (void)undoTapped {
    if ([[SLUndoManager shared] undoForTableId:self.activeTable.tableId]) [self reloadSchedule];
}

- (void)prevWeekTapped {
    self.selectedWeek = MAX(1, self.selectedWeek - 1);
    [self reloadSchedule];
}

- (void)nextWeekTapped {
    self.selectedWeek = MIN(self.activeTable.maxWeek, self.selectedWeek + 1);
    [self reloadSchedule];
}

- (void)redoTapped {
    if ([[SLUndoManager shared] redoForTableId:self.activeTable.tableId]) [self reloadSchedule];
}

- (void)jumpToCurrentWeek {
    self.selectedWeek = MIN(self.activeTable.maxWeek, [SLDateUtils currentWeekForStartDate:self.activeTable.startDate today:[NSDate date]]);
    [self reloadSchedule];
}

- (void)switchTableTapped {
    self.activeSheetTag = 1;
    self.allTables = [[SLDatabase shared] allTimeTables];
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:SLL(@"切换当前课表") delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
    for (SLTimeTable *t in self.allTables) {
        [sheet addButtonWithTitle:(t.isDefault ? [NSString stringWithFormat:@"✓ %@", t.name] : t.name)];
    }
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:SLL(@"取消")];
    [sheet showInView:self.view];
}

- (void)toggleWeekJumpMenu {
    if (self.weekJumpOverlay) {
        [self.weekJumpOverlay removeFromSuperview];
        self.weekJumpOverlay = nil;
        return;
    }
    CGFloat w = self.view.bounds.size.width;
    CGFloat topY = [self slTopLayoutHeight] + 40.0;
    UIView *overlay = [[[UIView alloc] initWithFrame:CGRectMake(0, topY, w, self.view.bounds.size.height - topY)] autorelease];
    overlay.backgroundColor = [UIColor colorWithWhite:0 alpha:0.25];
    [overlay addGestureRecognizer:[[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleWeekJumpMenu)] autorelease]];

    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    NSInteger rows = (MAX(1, self.activeTable.maxWeek) + 4) / 5;
    CGFloat cardH = 16.0 + rows * 38.0;
    UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16, 8, w - 32, cardH)] autorelease];
    card.backgroundColor = pal.surface;
    card.layer.cornerRadius = 14.0;
    card.layer.shadowColor = [UIColor blackColor].CGColor;
    card.layer.shadowOpacity = 0.18;
    card.layer.shadowRadius = 8.0;

    CGFloat cw = (card.bounds.size.width - 40.0) / 5.0;
    for (NSInteger wk = 1; wk <= self.activeTable.maxWeek; wk++) {
        NSInteger r = (wk - 1) / 5;
        NSInteger c = (wk - 1) % 5;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(10 + c * (cw + 5.0), 10 + r * 38.0, cw, 32);
        b.tag = wk;
        b.layer.cornerRadius = 8.0;
        BOOL sel = (wk == self.selectedWeek);
        b.backgroundColor = sel ? pal.primary : pal.surfaceVariant;
        [b setTitle:[NSString stringWithFormat:@"%ld", (long)wk] forState:UIControlStateNormal];
        [b setTitleColor:(sel ? [UIColor whiteColor] : pal.textPrimary) forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:13.0];
        [b addTarget:self action:@selector(jumpWeekChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:b];
    }
    [overlay addSubview:card];
    [self.view addSubview:overlay];
    self.weekJumpOverlay = overlay;
}

- (void)jumpWeekChipTapped:(UIButton *)sender {
    self.selectedWeek = sender.tag;
    [self toggleWeekJumpMenu];
    [self reloadSchedule];
}

- (void)addTapped {
    self.activeSheetTag = 2;
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:SLL(@"添加课程")
                                                        delegate:self
                                               cancelButtonTitle:SLL(@"取消")
                                          destructiveButtonTitle:nil
                                               otherButtonTitles:SLL(@"手动添加课程"), SLL(@"导入课表 (WakeUp / JSON / ICS)"), nil] autorelease];
    [sheet showInView:self.view];
}

- (void)shareTapped {
    SLExportViewController *vc = [[[SLExportViewController alloc] init] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)renderGrid {
    for (UIView *v in self.gridScroll.subviews) [v removeFromSuperview];
    if (!self.activeTable || self.gridScroll.bounds.size.width <= 0) return;

    SLAppPrefs *prefs = [SLAppPrefs shared];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    NSArray *days = [prefs visibleDayNumbers];
    NSArray *slots = [SLTimeTableUtils timeSlotsForTable:self.activeTable];

    CGFloat w = self.gridScroll.bounds.size.width;
    // 1.0.69 CourseTableView: 容器 surfaceContainerHigh 圆角、内边距 8、表头 52、
    // 横向间距 5、纵向间距 4，星期表头与节次列都是独立小圆角卡。
    CGFloat pad = 8.0;
    CGFloat leftW = 40.0;
    CGFloat headerH = 52.0;
    CGFloat gapW = 5.0;
    CGFloat gapH = 4.0;
    CGFloat rowH = 52.0 * MAX(0.7, MIN(1.4, prefs.gridScale));
    CGFloat innerW = w - pad * 2.0;
    CGFloat colW = (innerW - leftW - gapW * MAX(0, (NSInteger)days.count - 1)) / MAX(1, days.count);
    CGFloat cardRadius = 7.0 * MAX(0.0, MIN(2.0, prefs.gridCornerRatio));
    CGFloat x0 = pad + leftW + gapW;

    UIView *bg = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    bg.backgroundColor = pal.surfaceContainerHigh;
    bg.layer.cornerRadius = 16.0;
    bg.layer.masksToBounds = YES;
    [self.gridScroll addSubview:bg];

    for (NSUInteger i = 0; i < days.count; i++) {
        NSInteger d = [days[i] integerValue];
        NSDate *dt = [SLDateUtils dateForWeek:self.selectedWeek dayOfWeek:d startDate:self.activeTable.startDate];
        BOOL grey = [SLHolidayManager shouldGreyDate:dt];
        UIView *head = [[[UIView alloc] initWithFrame:CGRectMake(x0 + i * (colW + gapW), pad, colW, headerH)] autorelease];
        head.backgroundColor = pal.surface;
        head.layer.cornerRadius = 10.0;
        head.layer.masksToBounds = YES;
        UIColor *nameColor = grey ? pal.textSecondary : pal.textPrimary;
        UIColor *dateColor = grey ? pal.textSecondary : pal.textSecondary;
        NSString *dayStr = [SLDateUtils dayNameForDay:d];
        BOOL showDate = prefs.showDate && dt != nil;
        UILabel *nameLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(0, showDate ? 8.0 : 15.0, colW, 20)] autorelease];
        nameLbl.textAlignment = NSTextAlignmentCenter;
        nameLbl.font = [UIFont boldSystemFontOfSize:14.0];
        nameLbl.textColor = nameColor;
        nameLbl.backgroundColor = [UIColor clearColor];
        nameLbl.text = dayStr;
        [head addSubview:nameLbl];
        if (showDate) {
            UILabel *dateLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 28.0, colW, 14)] autorelease];
            dateLbl.textAlignment = NSTextAlignmentCenter;
            dateLbl.font = [UIFont systemFontOfSize:10.0];
            dateLbl.textColor = dateColor;
            dateLbl.backgroundColor = [UIColor clearColor];
            dateLbl.text = [SLDateUtils formatMonthDay:dt];
            [head addSubview:dateLbl];
        }
        [self.gridScroll addSubview:head];
    }

    for (NSUInteger r = 0; r < slots.count; r++) {
        SLNodeTime *nt = slots[r];
        CGFloat y = pad + headerH + gapH + r * (rowH + gapH);

        UIView *pCard = [[[UIView alloc] initWithFrame:CGRectMake(pad, y, leftW, rowH)] autorelease];
        pCard.backgroundColor = pal.surfaceContainerLow;
        pCard.layer.cornerRadius = 8.0;
        pCard.layer.masksToBounds = YES;
        [self.gridScroll addSubview:pCard];

        UILabel *pLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(2, 0, leftW - 4, rowH)] autorelease];
        pLbl.numberOfLines = 3;
        pLbl.textAlignment = NSTextAlignmentCenter;
        pLbl.font = [UIFont systemFontOfSize:10.0];
        pLbl.textColor = pal.textSecondary;
        NSString *nText = [SLTimeTableUtils periodHeaderTextForNode:nt.node style:prefs.periodHeaderStyle];
        pLbl.text = prefs.periodHeaderHideTime ? nText : [NSString stringWithFormat:@"%@\n%@\n%@", nText, nt.start, nt.end];
        pLbl.backgroundColor = [UIColor clearColor];
        [pCard addSubview:pLbl];

        if (prefs.gridShowSeparators) {
            UIView *line = [[[UIView alloc] initWithFrame:CGRectMake(x0, y - gapH / 2.0, w - pad - x0, 0.7)] autorelease];
            line.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.42 * 0.45];
            [self.gridScroll addSubview:line];
        }

        for (NSUInteger i = 0; i < days.count; i++) {
            NSInteger d = [days[i] integerValue];
            UIButton *slotBtn = [UIButton buttonWithType:UIButtonTypeCustom];
            slotBtn.frame = CGRectMake(x0 + i * (colW + gapW), y, colW, rowH);
            slotBtn.tag = d * 100 + nt.node;
            [slotBtn addTarget:self action:@selector(emptySlotTapped:) forControlEvents:UIControlEventTouchUpInside];
            [self.gridScroll addSubview:slotBtn];
        }
    }

    for (NSUInteger idx = 0; idx < self.clusters.count; idx++) {
        SLConflictCluster *cl = self.clusters[idx];
        NSUInteger dayIdx = [days indexOfObject:@(cl.day)];
        if (dayIdx == NSNotFound) continue;

        NSArray *layers = [SLConflictLayoutEngine chainGroupsForCluster:cl.courses];
        NSString *clusterKey = [NSString stringWithFormat:@"day:%ld:%ld:%ld", (long)cl.day, (long)cl.startNode, (long)(cl.endNode - cl.startNode + 1)];
        NSData *savedData = [[SLAppPrefs shared].conflictDefaultTopJson dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *savedTop = [NSJSONSerialization JSONObjectWithData:savedData options:0 error:nil] ?: @{};
        NSString *savedId = savedTop[clusterKey];
        SLCourse *topCourse = cl.courses[0];
        for (NSArray *layer in layers) {
            for (SLCourse *candidate in layer) {
                if (savedId && [@(candidate.courseId) stringValue] == savedId) topCourse = candidate;
            }
        }
        CGFloat x = x0 + dayIdx * (colW + gapW);
        CGFloat y = pad + headerH + gapH + (cl.startNode - 1) * (rowH + gapH);
        CGFloat bw = colW;
        CGFloat bh = (cl.endNode - cl.startNode + 1) * rowH + (cl.endNode - cl.startNode) * gapH;

        UIButton *card = [UIButton buttonWithType:UIButtonTypeCustom];
        card.frame = CGRectMake(x, y, bw, MAX(24.0, bh));
        card.backgroundColor = [SLCourseColorUtil colorForCourse:topCourse dark:pal.isDark colorless:prefs.courseColorless];
        card.layer.cornerRadius = cardRadius;
        card.layer.masksToBounds = YES;
        card.tag = idx;
        [card addTarget:self action:@selector(clusterTapped:) forControlEvents:UIControlEventTouchUpInside];

        if (cl.courses.count > 1) {
            NSString *cStyle = prefs.conflictStyle;
            if ([cStyle isEqualToString:@"fold"]) {
                UILabel *fold = [[[SLLabel alloc] initWithFrame:CGRectMake(bw - 18.0, 0, 18.0, 16.0)] autorelease];
                CGFloat foldSize = MAX(8.0, MIN(28.0, prefs.conflictFoldSize));
                fold.frame = CGRectMake(bw - foldSize, 0, foldSize, foldSize);
                fold.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.25];
                fold.text = [NSString stringWithFormat:@"%lu", (unsigned long)cl.courses.count];
                fold.textColor = [UIColor whiteColor];
                fold.font = [UIFont boldSystemFontOfSize:9.0];
                fold.textAlignment = NSTextAlignmentCenter;
                [card addSubview:fold];
            } else if ([cStyle isEqualToString:@"stack"]) {
                CGFloat inset = MAX(4.0, MIN(20.0, prefs.conflictStackInset));
                UIView *stackBack = [[[UIView alloc] initWithFrame:CGRectMake(x + inset, y + inset, bw, MAX(24.0, bh))] autorelease];
                stackBack.backgroundColor = [card.backgroundColor colorWithAlphaComponent:0.45];
                stackBack.layer.cornerRadius = cardRadius;
                [self.gridScroll addSubview:stackBack];
            } else {
                CGFloat railInset = MAX(4.0, MIN(20.0, prefs.conflictRailInset));
                UIView *rail = [[[UIView alloc] initWithFrame:CGRectMake(bw - railInset, 0, 4.0, card.frame.size.height)] autorelease];
                rail.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.65];
                [card addSubview:rail];
            }
        }

        UILabel *txt = [[[SLLabel alloc] initWithFrame:CGRectMake(4, 3, bw - 8, MAX(18.0, bh - 6))] autorelease];
        txt.numberOfLines = 0;
        txt.font = [UIFont systemFontOfSize:10.5];
        txt.textColor = [SLCourseColorUtil contrastTextColorForBackground:card.backgroundColor];
        NSString *cname = [topCourse displayNameUseAlias:prefs.gridUseAlias];
        NSString *sub = @"";
        if ([prefs.gridSubInfo isEqualToString:@"room"] && topCourse.room.length > 0) sub = [NSString stringWithFormat:@"\n@%@", topCourse.room];
        else if ([prefs.gridSubInfo isEqualToString:@"teacher"] && topCourse.teacher.length > 0) sub = [NSString stringWithFormat:@"\n%@", topCourse.teacher];
        NSString *conflictTag = cl.courses.count > 1 ? [NSString stringWithFormat:SLL(@"\n+%lu冲突"), (unsigned long)(cl.courses.count - 1)] : @"";
        txt.text = [NSString stringWithFormat:@"%@%@%@", cname, sub, conflictTag];
        [card addSubview:txt];

        [self.gridScroll addSubview:card];
    }

    CGFloat contentH = pad + headerH + gapH + slots.count * (rowH + gapH) + pad;
    bg.frame = CGRectMake(pad, 0, innerW, contentH);
    self.gridScroll.contentSize = CGSizeMake(w, contentH + pad);
}

- (void)emptySlotTapped:(UIButton *)sender {
    NSInteger d = sender.tag / 100;
    NSInteger n = sender.tag % 100;
    if (!self.activeTable) self.activeTable = [[SLDatabase shared] defaultTimeTable];
    if (!self.activeTable) {
        [self performSelector:@selector(emptySecondaryTapped:) withObject:nil];
        self.activeTable = [[SLDatabase shared] defaultTimeTable];
        if (!self.activeTable) return;
    }
    SLCourse *c = [[[SLCourse alloc] init] autorelease];
    c.tableId = self.activeTable.tableId;
    c.day = d;
    c.startNode = n;
    c.step = 2;
    c.startWeek = 1;
    c.endWeek = self.activeTable.maxWeek;
    SLCourseEditViewController *vc = [[[SLCourseEditViewController alloc] initWithCourse:c table:self.activeTable] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)clusterTapped:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.clusters.count) return;
    SLConflictCluster *cl = self.clusters[sender.tag];
    if (cl.courses.count == 1) {
        SLCourseDetailViewController *vc = [[[SLCourseDetailViewController alloc] initWithCourse:cl.courses[0] table:self.activeTable] autorelease];
        [self.navigationController pushViewController:vc animated:YES];
    } else {
        self.activeSheetTag = 3;
        self.pendingClusterCourses = cl.courses;
        UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:SLL(@"冲突课程（选择查看详情）") delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
        for (SLCourse *c in cl.courses) {
            [sheet addButtonWithTitle:[NSString stringWithFormat:@"%@ (%@)", c.courseName, c.room ?: @""]];
        }
        sheet.cancelButtonIndex = [sheet addButtonWithTitle:SLL(@"取消")];
        [sheet showInView:self.view];
    }
}

- (BOOL)slCourse:(SLCourse *)a overlaps:(SLCourse *)b {
    return a.startNode <= b.startNode + b.step - 1 && b.startNode <= a.startNode + a.step - 1;
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex || buttonIndex < 0) return;
    if (self.activeSheetTag == 1 && buttonIndex < (NSInteger)self.allTables.count) {
        SLTimeTable *t = self.allTables[buttonIndex];
        [[SLDatabase shared] setDefaultTimeTableId:t.tableId];
        [self reloadSchedule];
    } else if (self.activeSheetTag == 2) {
        if (buttonIndex == 0) {
            if (!self.activeTable) {
                self.activeTable = [[SLDatabase shared] defaultTimeTable];
                if (!self.activeTable) {
                    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
                    t.name = SLL(@"我的课表");
                    t.startDate = [SLDateUtils formatDate:[NSDate date]];
                    t.maxWeek = 20;
                    t.nodesPerDay = 12;
                    t.isDefault = YES;
                    [[SLDatabase shared] saveTimeTable:t];
                    [[SLDatabase shared] setDefaultTimeTableId:t.tableId];
                    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
                    self.activeTable = t;
                }
            }
            SLCourse *c = [[[SLCourse alloc] init] autorelease];
            c.tableId = self.activeTable.tableId;
            c.endWeek = self.activeTable.maxWeek;
            SLCourseEditViewController *vc = [[[SLCourseEditViewController alloc] initWithCourse:c table:self.activeTable] autorelease];
            [self.navigationController pushViewController:vc animated:YES];
        } else if (buttonIndex == 1) {
            SLImportViewController *vc = [[[SLImportViewController alloc] init] autorelease];
            [self.navigationController pushViewController:vc animated:YES];
        }
    } else if (self.activeSheetTag == 3 && buttonIndex < (NSInteger)self.pendingClusterCourses.count) {
        SLCourse *c = self.pendingClusterCourses[buttonIndex];
        SLCourseDetailViewController *vc = [[[SLCourseDetailViewController alloc] initWithCourse:c table:self.activeTable] autorelease];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

#pragma mark - Week View (Android FullWeekView)

- (NSArray *)slCoursesForDay:(NSInteger)day {
    NSMutableArray *arr = [NSMutableArray array];
    for (SLCourse *c in self.weekCourses) if (c.day == day) [arr addObject:c];
    [arr sortUsingComparator:^NSComparisonResult(SLCourse *a, SLCourse *b) {
        if (a.startNode == b.startNode) return NSOrderedSame;
        return a.startNode < b.startNode ? NSOrderedAscending : NSOrderedDescending;
    }];
    return arr;
}

- (CGFloat)slHeightForText:(NSString *)text font:(UIFont *)font width:(CGFloat)width maxLines:(NSInteger)maxLines {
    if (text.length == 0 || width <= 0) return 0.0;
    CGSize size = [text sizeWithFont:font constrainedToSize:CGSizeMake(width, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    CGFloat h = ceil(size.height);
    if (maxLines > 0) h = MIN(h, ceil(font.lineHeight * maxLines));
    return h;
}

- (UILabel *)slWeekLabelWithFrame:(CGRect)frame text:(NSString *)text font:(UIFont *)font color:(UIColor *)color lines:(NSInteger)lines {
    UILabel *lbl = [[[SLLabel alloc] initWithFrame:frame] autorelease];
    lbl.backgroundColor = [UIColor clearColor];
    lbl.text = text;
    lbl.font = font;
    lbl.textColor = color;
    lbl.numberOfLines = lines;
    lbl.lineBreakMode = NSLineBreakByWordWrapping;
    return lbl;
}

- (void)renderWeekView {
    for (UIView *v in self.weekScroll.subviews) [v removeFromSuperview];
    if (!self.activeTable || self.weekScroll.bounds.size.width <= 0) {
        self.weekScroll.contentSize = CGSizeZero;
        return;
    }
    SLAppPrefs *prefs = [SLAppPrefs shared];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat w = self.weekScroll.bounds.size.width;
    CGFloat scale = MAX(0.7, MIN(1.3, prefs.weekScale));
    NSArray *days = [prefs visibleDayNumbers];
    NSInteger n = MAX(1, (NSInteger)days.count);
    CGFloat padX = 16.0;
    CGFloat gap = 6.0 * scale;
    CGFloat cellW = (w - padX * 2.0 - gap * (n - 1)) / n;
    CGFloat innerW = MAX(1.0, cellW - 12.0 * scale);
    CGFloat y = 6.0 * scale;

    UIFont *dayFont = [UIFont boldSystemFontOfSize:13.0 * scale];
    UIFont *chipFont = [UIFont boldSystemFontOfSize:10.0 * scale];
    UIFont *miniFont = [UIFont systemFontOfSize:9.0 * scale];
    CGFloat chipH = ceil(chipFont.lineHeight) + 4.0 * scale;
    CGFloat dayLabelH = [self slHeightForText:SLL(@"周一") font:dayFont width:innerW maxLines:2];
    if (dayLabelH < 18.0 * scale) dayLabelH = 18.0 * scale;

    // Pass 1: natural height per day, exactly like Android's equal-height strip.
    CGFloat stripH = 132.0 * scale;
    NSMutableArray *heights = [NSMutableArray array];
    for (NSNumber *dnum in days) {
        NSArray *cs = [self slCoursesForDay:[dnum integerValue]];
        CGFloat h = 8.0 * scale + dayLabelH + 6.0 * scale;
        if (cs.count == 0) {
            h += 14.0 * scale;
        } else {
            h += chipH + 4.0 * scale;
            NSInteger shown = MIN(5, (NSInteger)cs.count);
            for (NSInteger i = 0; i < shown; i++) {
                SLCourse *c = cs[i];
                NSString *name = [c displayNameUseAlias:prefs.weekUseAlias];
                h += [self slHeightForText:name font:miniFont width:innerW maxLines:2] + 2.0 * scale;
            }
        }
        h += 8.0 * scale;
        [heights addObject:@(h)];
        stripH = MAX(stripH, h);
    }

    // Week strip: 7 equal-width capsules.
    for (NSUInteger i = 0; i < days.count; i++) {
        NSInteger d = [days[i] integerValue];
        NSArray *cs = [self slCoursesForDay:d];
        NSDate *dt = [SLDateUtils dateForWeek:self.selectedWeek dayOfWeek:d startDate:self.activeTable.startDate];
        BOOL isToday = dt && [[SLDateUtils formatDate:dt] isEqualToString:[SLDateUtils formatDate:[NSDate date]]];
        BOOL grey = dt && [SLHolidayManager shouldGreyDate:dt];

        UIView *cell = [[[UIView alloc] initWithFrame:CGRectMake(padX + i * (cellW + gap), y, cellW, stripH)] autorelease];
        cell.backgroundColor = isToday ? pal.primaryContainer : pal.surfaceContainer;
        cell.layer.cornerRadius = 12.0 * scale;
        cell.layer.masksToBounds = YES;
        [self.weekScroll addSubview:cell];

        UIColor *fg = grey ? [pal.textSecondary colorWithAlphaComponent:0.45]
                           : (isToday ? pal.onPrimaryContainer : pal.textPrimary);
        CGFloat cy = 8.0 * scale;
        UILabel *dayLbl = [self slWeekLabelWithFrame:CGRectMake(6.0 * scale, cy, innerW, dayLabelH)
                                               text:[SLDateUtils dayNameForDay:d]
                                               font:dayFont color:fg lines:2];
        dayLbl.textAlignment = NSTextAlignmentCenter;
        [cell addSubview:dayLbl];
        cy += dayLabelH + 6.0 * scale;

        if (cs.count > 0) {
            NSString *full = [NSString stringWithFormat:SLL(@"%ld 门"), (long)cs.count];
            CGFloat fullW = ceil([full sizeWithFont:chipFont].width) + 14.0 * scale;
            NSString *chipText = (fullW > innerW) ? [NSString stringWithFormat:@"%ld", (long)cs.count] : full;
            CGFloat chipW = MIN(innerW, ceil([chipText sizeWithFont:chipFont].width) + 14.0 * scale);
            UIView *chip = [[[UIView alloc] initWithFrame:CGRectMake((cellW - chipW) / 2.0, cy, chipW, chipH)] autorelease];
            chip.backgroundColor = pal.surfaceVariant;
            chip.layer.cornerRadius = chipH / 2.0;
            [cell addSubview:chip];
            UILabel *chipLbl = [self slWeekLabelWithFrame:CGRectMake(0, 0, chipW, chipH)
                                                    text:chipText font:chipFont
                                                   color:[pal.textSecondary colorWithAlphaComponent:(grey ? 0.45 : 1.0)] lines:1];
            chipLbl.textAlignment = NSTextAlignmentCenter;
            [chip addSubview:chipLbl];
            cy += chipH + 4.0 * scale;

            NSInteger shown = MIN(5, (NSInteger)cs.count);
            for (NSInteger k = 0; k < shown; k++) {
                SLCourse *c = cs[k];
                CGFloat th = [self slHeightForText:[c displayNameUseAlias:prefs.weekUseAlias] font:miniFont width:innerW maxLines:2];
                UILabel *nameLbl = [self slWeekLabelWithFrame:CGRectMake(6.0 * scale, cy, innerW, th)
                                                         text:[c displayNameUseAlias:prefs.weekUseAlias]
                                                         font:miniFont
                                                        color:(isToday ? [pal.onPrimaryContainer colorWithAlphaComponent:0.8] : pal.textSecondary)
                                                        lines:2];
                [cell addSubview:nameLbl];
                UIButton *tap = [UIButton buttonWithType:UIButtonTypeCustom];
                tap.frame = nameLbl.frame;
                tap.tag = c.courseId;
                [tap addTarget:self action:@selector(weekCourseTapped:) forControlEvents:UIControlEventTouchUpInside];
                [cell addSubview:tap];
                cy += th + 2.0 * scale;
            }
        }
    }

    // Detail panel: full-width surfaceContainerHigh, 12pt inner padding.
    CGFloat panelY = y + stripH + 6.0 * scale;
    CGFloat panelPad = 12.0 * scale;
    CGFloat panelW = w;
    CGFloat contentX = panelPad;
    CGFloat cardW = panelW - panelPad * 2.0;
    CGFloat cardPad = 10.0 * scale;
    UIFont *headFont = [UIFont boldSystemFontOfSize:14.0 * scale];
    UIFont *bodyFont = [UIFont systemFontOfSize:12.0 * scale];
    UIFont *metaFont = [UIFont systemFontOfSize:11.0 * scale];
    UIFont *sideFont = [UIFont boldSystemFontOfSize:12.0 * scale];

    NSMutableArray *panelDays = [NSMutableArray array];
    for (NSNumber *dnum in days) {
        NSArray *cs = [self slCoursesForDay:[dnum integerValue]];
        if (prefs.weekHideEmptyDays && cs.count == 0) continue;
        [panelDays addObject:dnum];
    }

    CGFloat py = 0.0;
    NSMutableArray *cardFrames = [NSMutableArray array];
    for (NSNumber *dnum in panelDays) {
        NSInteger d = [dnum integerValue];
        NSArray *cs = [self slCoursesForDay:d];
        NSDate *dt = [SLDateUtils dateForWeek:self.selectedWeek dayOfWeek:d startDate:self.activeTable.startDate];
        BOOL isToday = dt && [[SLDateUtils formatDate:dt] isEqualToString:[SLDateUtils formatDate:[NSDate date]]];
        NSString *dateStr = dt ? [SLDateUtils formatLongMonthDay:dt] : @"";
        NSString *headText = [NSString stringWithFormat:@"%@%@·%@", [SLDateUtils dayNameForDay:d], (isToday ? SLL(@" · 今天") : @""), dateStr];
        CGFloat headH = [self slHeightForText:headText font:headFont width:cardW - cardPad * 2.0 maxLines:1];
        CGFloat ch = cardPad * 2.0 + headH;
        if (cs.count == 0) {
            ch += 8.0 * scale + [self slHeightForText:SLL(@"无课程") font:bodyFont width:cardW - cardPad * 2.0 maxLines:1];
        } else {
            ch += 8.0 * scale;
            for (NSInteger k = 0; k < (NSInteger)cs.count; k++) {
                SLCourse *c = cs[k];
                NSString *side = [self slWeekSideTextForCourse:c];
                NSString *name = [c displayNameUseAlias:prefs.weekUseAlias];
                NSString *meta = [self slWeekMetaTextForCourse:c];
                CGFloat rightW = cardW - cardPad * 2.0 - 42.0 * scale - 8.0 * scale;
                CGFloat sideH = [self slHeightForText:side font:sideFont width:42.0 * scale maxLines:2];
                CGFloat nameH = [self slHeightForText:name font:bodyFont width:rightW maxLines:2];
                CGFloat metaH = meta.length > 0 ? [self slHeightForText:meta font:metaFont width:rightW maxLines:2] : 0.0;
                CGFloat rowH = MAX(sideH, nameH + metaH) + 18.0 * scale;
                ch += rowH + (k == 0 ? 0.0 : 7.0 * scale);
            }
        }
        [cardFrames addObject:@[@(ch), @(d)]];
        py += ch;
    }
    CGFloat panelH = panelPad * 2.0 + py + MAX(0, (NSInteger)panelDays.count - 1) * 10.0 * scale;
    UIView *panel = [[[UIView alloc] initWithFrame:CGRectMake(0, panelY, panelW, panelH)] autorelease];
    panel.backgroundColor = pal.surfaceContainerHigh;
    panel.layer.cornerRadius = 16.0 * scale;
    panel.layer.masksToBounds = YES;
    [self.weekScroll addSubview:panel];

    CGFloat cardY = 0.0;
    for (NSUInteger idx = 0; idx < cardFrames.count; idx++) {
        NSArray *info = cardFrames[idx];
        CGFloat ch = [info[0] doubleValue];
        NSInteger d = [info[1] integerValue];
        NSArray *cs = [self slCoursesForDay:d];
        UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(contentX, panelPad + cardY, cardW, ch)] autorelease];
        card.backgroundColor = cs.count == 0 ? pal.surfaceContainerLow : pal.surface;
        card.layer.cornerRadius = 12.0 * scale;
        card.layer.masksToBounds = YES;
        [panel addSubview:card];

        NSDate *dt = [SLDateUtils dateForWeek:self.selectedWeek dayOfWeek:d startDate:self.activeTable.startDate];
        BOOL isToday = dt && [[SLDateUtils formatDate:dt] isEqualToString:[SLDateUtils formatDate:[NSDate date]]];
        NSString *dateStr = dt ? [SLDateUtils formatLongMonthDay:dt] : @"";
        NSString *headText = [NSString stringWithFormat:@"%@%@·%@", [SLDateUtils dayNameForDay:d], (isToday ? SLL(@" · 今天") : @""), dateStr];
        CGFloat headH = [self slHeightForText:headText font:headFont width:cardW - cardPad * 2.0 maxLines:1];
        UILabel *head = [self slWeekLabelWithFrame:CGRectMake(cardPad, cardPad, cardW - cardPad * 2.0, headH)
                                              text:headText font:headFont color:pal.textPrimary lines:1];
        [card addSubview:head];
        CGFloat ry = cardPad + headH + 8.0 * scale;

        if (cs.count == 0) {
            UILabel *empty = [self slWeekLabelWithFrame:CGRectMake(cardPad, ry, cardW - cardPad * 2.0, [self slHeightForText:SLL(@"无课程") font:bodyFont width:cardW - cardPad * 2.0 maxLines:1])
                                                   text:SLL(@"无课程") font:bodyFont color:pal.textSecondary lines:1];
            [card addSubview:empty];
        } else {
            for (NSInteger k = 0; k < (NSInteger)cs.count; k++) {
                SLCourse *c = cs[k];
                NSString *side = [self slWeekSideTextForCourse:c];
                NSString *name = [c displayNameUseAlias:prefs.weekUseAlias];
                NSString *meta = [self slWeekMetaTextForCourse:c];
                CGFloat rightW = cardW - cardPad * 2.0 - 42.0 * scale - 8.0 * scale;
                CGFloat sideH = [self slHeightForText:side font:sideFont width:42.0 * scale maxLines:2];
                CGFloat nameH = [self slHeightForText:name font:bodyFont width:rightW maxLines:2];
                CGFloat metaH = meta.length > 0 ? [self slHeightForText:meta font:metaFont width:rightW maxLines:2] : 0.0;
                CGFloat rowH = MAX(sideH, nameH + metaH) + 18.0 * scale;

                UIColor *bg = [SLCourseColorUtil colorForCourse:c dark:pal.isDark colorless:prefs.courseColorless];
                UIColor *fg = [SLCourseColorUtil contrastTextColorForBackground:bg];
                UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
                row.frame = CGRectMake(cardPad, ry, cardW - cardPad * 2.0, rowH);
                row.backgroundColor = bg;
                row.layer.cornerRadius = 12.0 * scale;
                row.layer.masksToBounds = YES;
                row.tag = c.courseId;
                [row addTarget:self action:@selector(weekCourseTapped:) forControlEvents:UIControlEventTouchUpInside];
                [card addSubview:row];

                UILabel *sideLbl = [self slWeekLabelWithFrame:CGRectMake(9.0 * scale, 9.0 * scale, 42.0 * scale, sideH)
                                                          text:side font:sideFont color:fg lines:2];
                [row addSubview:sideLbl];
                CGFloat tx = 9.0 * scale + 42.0 * scale + 8.0 * scale;
                UILabel *nameLbl = [self slWeekLabelWithFrame:CGRectMake(tx, 9.0 * scale, rightW, nameH)
                                                         text:name font:bodyFont color:fg lines:2];
                [row addSubview:nameLbl];
                if (meta.length > 0) {
                    UILabel *metaLbl = [self slWeekLabelWithFrame:CGRectMake(tx, 9.0 * scale + nameH, rightW, metaH)
                                                             text:meta font:metaFont
                                                            color:[fg colorWithAlphaComponent:0.78] lines:2];
                    [row addSubview:metaLbl];
                }
                ry += rowH + 7.0 * scale;
            }
            ry -= 7.0 * scale;
        }
        cardY += ch + 10.0 * scale;
    }
    self.weekScroll.contentSize = CGSizeMake(w, panelY + panelH + 12.0);
}

- (NSString *)slWeekSideTextForCourse:(SLCourse *)c {
    if ([SLAppPrefs shared].displayMode && [[SLAppPrefs shared].displayMode isEqualToString:@"time"]) {
        NSString *range = [SLTimeTableUtils timeRangeTextForCourse:c inTable:self.activeTable];
        NSArray *parts = [range componentsSeparatedByString:@"-"];
        if (parts.count >= 2) return [NSString stringWithFormat:@"%@-\n%@", parts[0], parts[1]];
        return range;
    }
    NSInteger endNode = c.startNode + MAX(1, c.step) - 1;
    if (c.startNode == endNode) return [NSString stringWithFormat:@"%ld节", (long)c.startNode];
    return [NSString stringWithFormat:@"%ld-%ld节", (long)c.startNode, (long)endNode];
}

- (NSString *)slWeekMetaTextForCourse:(SLCourse *)c {
    NSMutableArray *parts = [NSMutableArray array];
    if (c.teacher.length > 0) [parts addObject:c.teacher];
    if (c.room.length > 0) [parts addObject:c.room];
    return [parts componentsJoinedByString:@" · "];
}

- (void)weekCourseTapped:(UIButton *)sender {
    for (SLCourse *c in self.weekCourses) {
        if (c.courseId == sender.tag) {
            SLCourseDetailViewController *vc = [[[SLCourseDetailViewController alloc] initWithCourse:c table:self.activeTable] autorelease];
            [self.navigationController pushViewController:vc animated:YES];
            return;
        }
    }
}

@end

#pragma mark - SLTodayViewController

@interface SLTodayViewController ()
@property (nonatomic, retain) UIScrollView *scrollView;
@property (nonatomic, retain) SLTimeTable *activeTable;
@property (nonatomic, retain) NSArray *todayCourses;
@property (nonatomic, retain) NSArray *tomorrowCourses;
@property (nonatomic, assign) BOOL showingNearestDay;
@property (nonatomic, retain) NSDate *displayDate;
@property (nonatomic, retain) NSDate *nearestDate;
@property (nonatomic, assign) BOOL slDidInitialReload;
@property (nonatomic, assign) BOOL slNeedsReload;
@end

@implementation SLTodayViewController

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_scrollView release];
    [_activeTable release];
    [_todayCourses release];
    [_tomorrowCourses release];
    [_displayDate release];
    [_nearestDate release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"今天");
    self.scrollView = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scrollView];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadToday) name:SLPrefsChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.slDidInitialReload) {
        [self reloadToday];
        self.slDidInitialReload = YES;
    } else {
        self.slNeedsReload = YES;
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.slNeedsReload) {
        self.slNeedsReload = NO;
        [self reloadToday];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scrollView.frame = self.view.bounds;
}

- (void)reloadToday {
    for (UIView *v in self.scrollView.subviews) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scrollView.backgroundColor = pal.background;

    self.activeTable = [[SLDatabase shared] defaultTimeTable];
    if (!self.activeTable) {
        CGFloat w = MAX(320.0, self.view.bounds.size.width);
        CGFloat cw = w - 32.0;
        UIView *card = [SLCardUI cardWithFrame:CGRectMake(16.0, 14.0, cw, 148.0) palette:pal];
        UILabel *title = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 30.0, cw - 32.0, 24.0)] autorelease];
        title.font = [UIFont boldSystemFontOfSize:17.0];
        title.textColor = pal.textPrimary;
        title.textAlignment = NSTextAlignmentCenter;
        title.text = SLL(@"暂无课表");
        [card addSubview:title];
        UILabel *hint = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 64.0, cw - 32.0, 40.0)] autorelease];
        hint.font = [UIFont systemFontOfSize:14.0];
        hint.textColor = pal.textSecondary;
        hint.textAlignment = NSTextAlignmentCenter;
        hint.numberOfLines = 2;
        hint.text = SLL(@"前往「管理」导入或创建课表");
        [card addSubview:hint];
        [self.scrollView addSubview:card];
        self.scrollView.contentSize = CGSizeMake(w, 260.0);
        return;
    }
    NSDate *now = [NSDate date];
    NSDate *todayForTrigger = [SLDateUtils parseDate:[SLDateUtils formatDate:now]];
    NSArray *realTodayCourses = [[SLDatabase shared] coursesForTableId:self.activeTable.tableId date:todayForTrigger startDate:self.activeTable.startDate];
    SLSemesterStatus todaySemester = [SLDateUtils semesterStatusForStartDate:self.activeTable.startDate maxWeek:self.activeTable.maxWeek today:todayForTrigger];
    BOOL todayHasRemaining = NO;
    NSInteger nowMinutes = 0;
    {
        NSDateComponents *parts = [[NSCalendar currentCalendar] components:NSHourCalendarUnit | NSMinuteCalendarUnit fromDate:now];
        nowMinutes = parts.hour * 60 + parts.minute;
        NSInteger todayDow = [SLDateUtils dayOfWeekForDate:todayForTrigger];
        for (SLCourse *c in realTodayCourses) {
            if (c.day != todayDow) continue;
            NSString *range = [SLTimeTableUtils timeRangeTextForCourse:c inTable:self.activeTable];
            NSArray *rangeParts = [range componentsSeparatedByString:@"-"];
            NSInteger endMinutes = rangeParts.count == 2 ? [SLTimeTableUtils parseMinutes:rangeParts[1]] : -1;
            if (endMinutes < 0 || endMinutes > nowMinutes) {
                todayHasRemaining = YES;
                break;
            }
        }
    }
    NSDate *nearest = [self nearestBusyDateAfter:todayForTrigger];
    // Android gates the feature with a global switch AND the per-page switch.
    // nearestBusyDay defaults to NO, so a table whose today is empty must stay
    // on today and show the empty card instead of jumping to the next busy day.
    BOOL nearestEnabled = [SLAppPrefs shared].nearestBusyDay && [SLAppPrefs shared].nearestBusyDayToday;
    BOOL emptyDayTrigger = [[SLAppPrefs shared].nearestBusyDayTrigger isEqualToString:@"empty_day"];
    if (emptyDayTrigger) todayHasRemaining = (realTodayCourses.count > 0);
    BOOL shouldShowNearest = nearestEnabled &&
        todaySemester == SLSemesterStatusInRange &&
        !todayHasRemaining &&
        nearest != nil;
    self.showingNearestDay = shouldShowNearest;
    self.nearestDate = shouldShowNearest ? nearest : nil;
    self.todayCourses = [[SLDatabase shared] coursesForTableId:self.activeTable.tableId date:now startDate:self.activeTable.startDate];
    self.displayDate = (self.showingNearestDay && self.nearestDate) ? self.nearestDate : todayForTrigger;
    NSDate *date = self.displayDate;
    NSDate *tmr = [date dateByAddingTimeInterval:86400];
    self.todayCourses = [[SLDatabase shared] coursesForTableId:self.activeTable.tableId date:date startDate:self.activeTable.startDate];
    self.tomorrowCourses = [[SLDatabase shared] coursesForTableId:self.activeTable.tableId date:tmr startDate:self.activeTable.startDate];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - 32.0;
    CGFloat y = 14.0;

    // TodayHeader Card（安卓 TodayScreen：小字「今天」+ 大字日期+星期 + 双胶囊）
    NSInteger wk = [SLDateUtils currentWeekForStartDate:self.activeTable.startDate today:now];
    NSString *displayHol = [SLHolidayManager holidayNameForDateString:[SLDateUtils formatDate:date]];
    SLSemesterStatus semester = [SLDateUtils semesterStatusForStartDate:self.activeTable.startDate maxWeek:self.activeTable.maxWeek today:date];
    UIView *hdrCard = [SLCardUI cardWithFrame:CGRectMake(16, y, cw, 124) palette:pal];

    UILabel *todayLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(20, 16, cw - 130, 18)] autorelease];
    todayLbl.backgroundColor = [UIColor clearColor];
    todayLbl.font = [UIFont systemFontOfSize:14.0];
    todayLbl.textColor = self.showingNearestDay ? pal.primary : pal.textSecondary;
    if (self.showingNearestDay) {
        NSDateComponents *dc = [[NSCalendar currentCalendar] components:NSMonthCalendarUnit | NSDayCalendarUnit fromDate:date];
        todayLbl.text = [NSString stringWithFormat:SLL(@"最近有课的一天 · %ld月%ld日"), (long)dc.month, (long)dc.day];
    } else {
        todayLbl.text = SLL(@"今天");
    }
    [hdrCard addSubview:todayLbl];

    if (self.showingNearestDay) {
        UIButton *backToday = [UIButton buttonWithType:UIButtonTypeCustom];
        backToday.frame = CGRectMake(cw - 106, 10, 86, 26);
        backToday.backgroundColor = pal.primaryContainer;
        backToday.layer.cornerRadius = 13.0;
        [backToday setTitle:SLL(@"回到今天") forState:UIControlStateNormal];
        [backToday setTitleColor:pal.onPrimaryContainer forState:UIControlStateNormal];
        backToday.titleLabel.font = [UIFont boldSystemFontOfSize:11.0];
        [backToday addTarget:self action:@selector(backToTodayTapped) forControlEvents:UIControlEventTouchUpInside];
        [hdrCard addSubview:backToday];
    }

    UILabel *dateLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(20, 36, cw - 40, 34)] autorelease];
    dateLbl.backgroundColor = [UIColor clearColor];
    dateLbl.font = [UIFont boldSystemFontOfSize:28.0];
    dateLbl.textColor = pal.textPrimary;
    dateLbl.text = [SLDateUtils formatLongMonthDay:date];
    [hdrCard addSubview:dateLbl];

    CGSize dateSize = [dateLbl.text sizeWithFont:dateLbl.font];
    UILabel *weekdayLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(20 + dateSize.width + 10, 48, cw - 40 - dateSize.width - 10, 18)] autorelease];
    weekdayLbl.backgroundColor = [UIColor clearColor];
    weekdayLbl.font = [UIFont systemFontOfSize:16.0];
    weekdayLbl.textColor = pal.textSecondary;
    weekdayLbl.text = [SLDateUtils dayNameForDay:[SLDateUtils dayOfWeekForDate:date]];
    [hdrCard addSubview:weekdayLbl];

    NSString *weekChipText = (semester == SLSemesterStatusBeforeStart ? SLL(@"学期未开始") : semester == SLSemesterStatusAfterEnd ? SLL(@"学期已结束") : [NSString stringWithFormat:SLL(@"第 %ld 周"), (long)wk]);
    UIView *chip1 = [self statChipWithText:weekChipText bg:pal.primaryContainer fg:pal.onPrimaryContainer];
    NSString *statusChipText = self.todayCourses.count ? [NSString stringWithFormat:SLL(@"%lu 节课"), (unsigned long)self.todayCourses.count] : SLL(@"无课");
    UIView *chip2 = [self statChipWithText:statusChipText bg:[UIColor colorWithRed:0.98 green:0.88 blue:0.92 alpha:1.0] fg:[UIColor colorWithRed:0.45 green:0.16 blue:0.24 alpha:1.0]];
    chip1.frame = CGRectMake(20, 86, chip1.frame.size.width, 28);
    chip2.frame = CGRectMake(20 + chip1.frame.size.width + 12, 86, chip2.frame.size.width, 28);
    [hdrCard addSubview:chip1];
    [hdrCard addSubview:chip2];

    [self.scrollView addSubview:hdrCard];
    y += 140.0;

    // 安卓 SectionHead：今日课程 / 最近有课的一天 + 「N 节课」。
    if (self.todayCourses.count > 0) {
        UILabel *sec = [[[SLLabel alloc] initWithFrame:CGRectMake(16, y, cw - 120, 26)] autorelease];
        sec.font = [UIFont boldSystemFontOfSize:18.0];
        sec.textColor = pal.textPrimary;
        sec.text = self.showingNearestDay ? SLL(@"最近有课的一天") : SLL(@"今日课程");
        [self.scrollView addSubview:sec];
        UILabel *cnt = [[[SLLabel alloc] initWithFrame:CGRectMake(cw - 100, y + 4, 116, 18)] autorelease];
        cnt.font = [UIFont systemFontOfSize:12.0];
        cnt.textColor = pal.textSecondary;
        cnt.textAlignment = NSTextAlignmentRight;
        cnt.text = [NSString stringWithFormat:SLL(@"%lu 节课"), (unsigned long)self.todayCourses.count];
        [self.scrollView addSubview:cnt];
        y += 38.0;
    }

    if (self.todayCourses.count == 0) {
        UIView *empty = [SLCardUI cardWithFrame:CGRectMake(16, y, cw, 158) palette:pal];
        UIImageView *iv = [[[UIImageView alloc] initWithImage:[SLIcons clockEmptyIconWithColor:pal.textSecondary]] autorelease];
        iv.frame = CGRectMake((cw - 48) / 2.0, 32, 48, 48);
        [empty addSubview:iv];
        UILabel *el = [[[SLLabel alloc] initWithFrame:CGRectMake(16, 92, cw - 32, 24)] autorelease];
        el.textAlignment = NSTextAlignmentCenter;
        el.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:16.0] ?: [UIFont boldSystemFontOfSize:16.0];
        el.textColor = pal.textPrimary;
        el.text = semester == SLSemesterStatusBeforeStart ? SLL(@"学期未开始") : semester == SLSemesterStatusAfterEnd ? SLL(@"学期已结束") : SLL(@"今天没有课哦");
        [empty addSubview:el];
        UILabel *eh = [[[SLLabel alloc] initWithFrame:CGRectMake(20, 120, cw - 40, 22)] autorelease];
        eh.textAlignment = NSTextAlignmentCenter;
        eh.font = [UIFont systemFontOfSize:14.0];
        eh.textColor = pal.textSecondary;
        eh.text = semester == SLSemesterStatusInRange ? SLL(@"今日无课程") : SLL(@"当前日期不在学期范围内");
        [empty addSubview:eh];
        [self.scrollView addSubview:empty];
        y += 172.0;
    } else {
        NSArray *laneRows = [SLConflictLayoutEngine laneRowsForCourses:self.todayCourses timeJson:self.activeTable.timeJson];
        NSInteger courseTag = 0;
        for (NSArray *row in laneRows) {
            NSArray *courses = row[0];
            NSInteger laneCount = [(NSNumber *)row[2] integerValue];
            CGFloat rowH = 68.0;
            CGFloat laneW = (cw - MAX(0, laneCount - 1) * 6.0) / MAX(1, laneCount);
            NSMutableDictionary *laneIndex = [[NSMutableDictionary alloc] init];
            for (SLCourse *c in courses) {
                NSInteger lane = laneCount > 1 ? [row[1][@(c.courseId)] integerValue] : 0;
                laneIndex[@(c.courseId)] = @(lane);
                CGRect frame = CGRectMake(16.0 + lane * (laneW + 6.0), y, laneW, rowH);
                [self.scrollView addSubview:[self cardForCourse:c frame:frame palette:pal tag:courseTag]];
                courseTag++;
            }
            [laneIndex release];
            y += rowH + 10.0;
        }
    }

    if (self.tomorrowCourses.count > 0) {
        y += 6.0;
        [self.scrollView addSubview:[SLCardUI sectionHeaderWithTitle:SLL(@"明日预告") frame:CGRectMake(16, y, cw, 20) palette:pal]];
        y += 28.0;
        for (NSUInteger i = 0; i < self.tomorrowCourses.count; i++) {
            SLCourse *c = self.tomorrowCourses[i];
            [self.scrollView addSubview:[self cardForCourse:c frame:CGRectMake(16, y, cw, 68) palette:pal tag:(1000 + (NSInteger)i)]];
            y += 78.0;
        }
    }

    self.scrollView.contentSize = CGSizeMake(w, y + 84.0);
}

- (void)backToTodayTapped {
    self.showingNearestDay = NO;
    self.nearestDate = nil;
    self.displayDate = [NSDate date];
    [self reloadToday];
}

- (UIButton *)cardForCourse:(SLCourse *)c frame:(CGRect)frame palette:(SLThemePalette *)pal tag:(NSInteger)tag {
    UIButton *card = [UIButton buttonWithType:UIButtonTypeCustom];
    card.frame = frame;
    UIColor *bg = [SLCourseColorUtil colorForCourse:c dark:pal.isDark colorless:[SLAppPrefs shared].courseColorless];
    UIColor *fg = [SLCourseColorUtil contrastTextColorForBackground:bg];
    card.backgroundColor = bg;
    card.layer.cornerRadius = 16.0;
    card.tag = tag;
    [card addTarget:self action:@selector(todayCourseTapped:) forControlEvents:UIControlEventTouchUpInside];

    NSString *range = [SLTimeTableUtils timeRangeTextForCourse:c inTable:self.activeTable];
    NSArray *parts = [range componentsSeparatedByString:@"-"];

    UILabel *nodeLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(12, 10, 76, 22)] autorelease];
    nodeLbl.font = [UIFont boldSystemFontOfSize:16.0];
    nodeLbl.textColor = fg;
    nodeLbl.text = [NSString stringWithFormat:SLL(@"%ld-%ld节"), (long)c.startNode, (long)(c.startNode + c.step - 1)];
    [card addSubview:nodeLbl];

    UILabel *timeLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(12, 32, 76, 16)] autorelease];
    timeLbl.font = [UIFont systemFontOfSize:11.0];
    timeLbl.textColor = [fg colorWithAlphaComponent:0.75];
    timeLbl.text = range;
    [card addSubview:timeLbl];

    UILabel *nameLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(100, 9, frame.size.width - 112, 40)] autorelease];
    nameLbl.numberOfLines = 2;
    nameLbl.font = [UIFont boldSystemFontOfSize:16.0];
    nameLbl.textColor = fg;
    nameLbl.text = c.courseName;
    [card addSubview:nameLbl];

    NSString *meta = @"";
    if (c.teacher.length > 0 && c.room.length > 0) meta = [NSString stringWithFormat:@"%@ · %@", c.teacher, c.room];
    else meta = c.teacher.length > 0 ? c.teacher : (c.room.length > 0 ? c.room : @"");
    if (meta.length > 0) {
        UILabel *subLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(100, 47, frame.size.width - 112, 16)] autorelease];
        subLbl.font = [UIFont systemFontOfSize:12.0];
        subLbl.textColor = [fg colorWithAlphaComponent:0.80];
        subLbl.text = meta;
        [card addSubview:subLbl];
    }

    return card;
}

- (UIView *)statChipWithText:(NSString *)text bg:(UIColor *)bg fg:(UIColor *)fg {
    // Android Stat = labelMedium(12sp/500) + padding(h12, v6)，胶囊高 28dp。
    UIFont *chipFont = [UIFont fontWithName:@"HelveticaNeue-Medium" size:12.0] ?: [UIFont boldSystemFontOfSize:12.0];
    CGSize sz = [text sizeWithFont:chipFont constrainedToSize:CGSizeMake(220.0, 24.0) lineBreakMode:NSLineBreakByWordWrapping];
    CGFloat width = MAX(52.0, ceil(sz.width) + 24.0);
    UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 0, width, 28)] autorelease];
    l.text = text;
    l.font = chipFont;
    l.textColor = fg;
    l.backgroundColor = bg;
    l.layer.cornerRadius = 7.0;
    l.layer.masksToBounds = YES;
    l.textAlignment = NSTextAlignmentCenter;
    return l;
}

- (void)todayCourseTapped:(UIButton *)sender {
    SLCourse *c = nil;
    if (sender.tag >= 1000) {
        NSInteger idx = sender.tag - 1000;
        if (idx < (NSInteger)self.tomorrowCourses.count) c = self.tomorrowCourses[idx];
    } else if (sender.tag < (NSInteger)self.todayCourses.count) {
        c = self.todayCourses[sender.tag];
    }
    if (c) {
        SLCourseDetailViewController *vc = [[[SLCourseDetailViewController alloc] initWithCourse:c table:self.activeTable] autorelease];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

- (NSDate *)nearestBusyDateAfter:(NSDate *)startDate {
    NSDate *end = [SLDateUtils dateForWeek:self.activeTable.maxWeek dayOfWeek:7 startDate:self.activeTable.startDate];
    NSDate *cursor = [startDate dateByAddingTimeInterval:86400.0];
    while ([cursor timeIntervalSinceDate:end] <= 0.0) {
        NSArray *courses = [[SLDatabase shared] coursesForTableId:self.activeTable.tableId date:cursor startDate:self.activeTable.startDate];
        if (courses.count > 0) return cursor;
        cursor = [cursor dateByAddingTimeInterval:86400.0];
    }
    return nil;
}

@end
