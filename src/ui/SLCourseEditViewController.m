#import "SLThemeTableViewController.h"
#import "SLCourseEditViewController.h"
#import "SLLabel.h"
#import "SLDatabase.h"
#import "SLDateUtils.h"
#import "SLTimeTableUtils.h"
#import "SLCourseColorUtil.h"
#import "SLNotificationScheduler.h"
#import "SLUndoManager.h"
#import "SLConflictLayoutEngine.h"
#import "SLAppPrefs.h"
#import "SLLocalize.h"

#pragma mark - 时段草稿（对应安卓 MeetingBlockDraft）

@interface SLCourseDraftBlock : NSObject
@property (nonatomic, retain) NSMutableSet *days;      // NSNumber 1..7
@property (nonatomic, assign) NSInteger startNode;
@property (nonatomic, assign) NSInteger step;
@property (nonatomic, assign) NSInteger startWeek;
@property (nonatomic, assign) NSInteger endWeek;
@property (nonatomic, assign) NSInteger weekType;      // 0 每周 1 单周 2 双周 3 按周次
@property (nonatomic, copy) NSString *selectedWeeks;   // 如 3,5,7；改动起止周后清空
@property (nonatomic, copy) NSString *fixedDate;       // 单次日期；改动起止周后清空
@property (nonatomic, copy) NSString *teacher;
@property (nonatomic, copy) NSString *room;
@property (nonatomic, copy) NSString *note;
@property (nonatomic, assign) BOOL ownTime;
@property (nonatomic, copy) NSString *startTime;
@property (nonatomic, copy) NSString *endTime;
@end

@implementation SLCourseDraftBlock
- (instancetype)init {
    self = [super init];
    if (self) {
        _days = [[NSMutableSet alloc] init];
        _startNode = 1;
        _step = 2;
        _startWeek = 1;
        _endWeek = 16;
        _weekType = 0;
        _teacher = [@"" copy];
        _room = [@"" copy];
        _note = [@"" copy];
        _startTime = [@"08:00" copy];
        _endTime = [@"09:40" copy];
    }
    return self;
}
- (void)dealloc {
    [_days release];
    [_selectedWeeks release];
    [_fixedDate release];
    [_teacher release];
    [_room release];
    [_note release];
    [_startTime release];
    [_endTime release];
    [super dealloc];
}
@end

#pragma mark - 编辑页

enum {
    kSLTagName = 9001,
    kSLTagAlias = 9002,
    kSLTagRangeStart = 9003,
    kSLTagRangeEnd = 9004,
    kSLTagColorRow = 9200
};

static NSInteger const kSLBlockTagBase = 10000;

// 时段字段 kind：1 开始节 2 持续节 3 起始周 4 结束周 5 老师 6 地点 7 备注 8 开始时间 9 结束时间
static NSInteger SLBlockTag(NSInteger index, NSInteger kind) {
    return kSLBlockTagBase + index * 100 + kind;
}

@interface SLCourseEditViewController () <UITextFieldDelegate, UIActionSheetDelegate, UIAlertViewDelegate>
@property (nonatomic, retain) SLCourse *course;
@property (nonatomic, retain) SLTimeTable *table;
@property (nonatomic, retain) UIScrollView *formScroll;
@property (nonatomic, retain) UITextField *nameField;
@property (nonatomic, retain) UITextField *aliasField;
@property (nonatomic, retain) UITextField *rangeStartField;
@property (nonatomic, retain) UITextField *rangeEndField;
@property (nonatomic, copy) NSString *rangeStartText;
@property (nonatomic, copy) NSString *rangeEndText;
@property (nonatomic, retain) NSMutableArray *blocks;   // SLCourseDraftBlock
@property (nonatomic, retain) NSString *draftColor;
@property (nonatomic, assign) SLCourseColorMode draftColorMode;
@property (nonatomic, retain) NSArray *pendingRows;
@property (nonatomic, retain) NSArray *pendingConflicts;
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@property (nonatomic, retain) UIButton *slLocalBackButton;
@property (nonatomic, retain) UIButton *slLocalSaveButton;
@property (nonatomic, retain) UIView *slLocalNavBar;
@end

@implementation SLCourseEditViewController

- (instancetype)initWithCourse:(SLCourse *)course table:(SLTimeTable *)table {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _course = [course ? [course copy] : [[SLCourse alloc] init] retain];
        _table = [table retain];
        if (_course.tableId == 0) _course.tableId = table.tableId;
        _draftColor = [(_course.color.length > 0 ? _course.color : @"#FF6750A4") copy];
        _draftColorMode = _course.colorMode;
        _rangeStartText = [[@(MAX(1, _course.startWeek)) stringValue] copy];
        _rangeEndText = [[@(MAX(1, _course.endWeek)) stringValue] copy];
        _blocks = [[NSMutableArray alloc] init];
        [self loadBlocksFromCourse];
    }
    return self;
}

- (void)loadBlocksFromCourse {
    NSArray *existing = nil;
    if (self.course.courseId > 0 && self.course.tableId > 0) {
        NSMutableArray *sameGroup = [NSMutableArray array];
        for (SLCourse *c in [[SLDatabase shared] coursesForTableId:self.course.tableId]) {
            if (self.course.groupId.length > 0 && [c.groupId isEqualToString:self.course.groupId]) {
                [sameGroup addObject:c];
            }
        }
        existing = sameGroup.count > 0 ? sameGroup : @[self.course];
    }
    if (existing.count == 0) {
        SLCourseDraftBlock *b = [[[SLCourseDraftBlock alloc] init] autorelease];
        [b.days addObject:@(MAX(1, MIN(7, self.course.day)))];
        b.startNode = MAX(1, self.course.startNode);
        b.step = MAX(1, self.course.step);
        b.startWeek = MAX(1, self.course.startWeek);
        b.endWeek = MAX(b.startWeek, self.course.endWeek);
        b.weekType = self.course.type;
        b.selectedWeeks = self.course.selectedWeeks;
        b.fixedDate = self.course.fixedDate;
        b.teacher = self.course.teacher ?: @"";
        b.room = self.course.room ?: @"";
        b.note = self.course.note ?: @"";
        b.ownTime = self.course.ownTime || self.course.isIrregularTime;
        if (self.course.startTime.length > 0) b.startTime = self.course.startTime;
        if (self.course.endTime.length > 0) b.endTime = self.course.endTime;
        [self.blocks addObject:b];
        return;
    }
    // 与安卓 groupSlotsForEdit 一致：按星期/节次/周次/周类型/老师/地点/时间分组
    NSMutableArray *groups = [NSMutableArray array];
    for (SLCourse *c in existing) {
        NSString *key = [NSString stringWithFormat:@"%@|%ld|%ld|%ld|%ld|%ld|%ld|%@|%d|%@|%@|%@|%@", c.fixedDate ?: @"",
                         (long)c.day, (long)c.startNode, (long)c.step, (long)c.startWeek, (long)c.endWeek,
                         (long)c.type, c.selectedWeeks ?: @"", c.ownTime ? 1 : 0, c.startTime ?: @"", c.endTime ?: @"",
                         c.teacher ?: @"", c.room ?: @""];
        SLCourseDraftBlock *found = nil;
        for (NSDictionary *g in groups) {
            if ([g[@"key"] isEqualToString:key]) { found = g[@"block"]; break; }
        }
        if (!found) {
            found = [[[SLCourseDraftBlock alloc] init] autorelease];
            found.startNode = MAX(1, c.startNode);
            found.step = MAX(1, c.step);
            found.startWeek = MAX(1, c.startWeek);
            found.endWeek = MAX(found.startWeek, c.endWeek);
            found.weekType = c.type;
            found.selectedWeeks = c.selectedWeeks;
            found.fixedDate = c.fixedDate;
            found.teacher = c.teacher ?: @"";
            found.room = c.room ?: @"";
            found.note = c.note ?: @"";
            found.ownTime = c.ownTime || c.isIrregularTime;
            if (c.startTime.length > 0) found.startTime = c.startTime;
            if (c.endTime.length > 0) found.endTime = c.endTime;
            [groups addObject:@{@"key": key, @"block": found}];
        }
        [found.days addObject:@(MAX(1, MIN(7, c.day)))];
    }
    for (NSDictionary *g in groups) [self.blocks addObject:g[@"block"]];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_course release];
    [_table release];
    [_formScroll release];
    [_nameField release];
    [_aliasField release];
    [_rangeStartField release];
    [_rangeEndField release];
    [_rangeStartText release];
    [_rangeEndText release];
    [_blocks release];
    [_draftColor release];
    [_pendingRows release];
    [_pendingConflicts release];
    [_slLocalBackButton release];
    [_slLocalSaveButton release];
    [_slLocalNavBar release];
    [super dealloc];
}

#pragma mark - 导航

- (BOOL)slHasVisibleNavigationBar {
    UINavigationController *nav = self.navigationController;
    return nav && nav.isViewLoaded && !nav.navigationBarHidden && !nav.navigationBar.isHidden;
}

- (void)ensureLocalNavControlsIfNeeded {
    if ([self slHasVisibleNavigationBar]) {
        [self removeLocalNavControlsIfNeeded];
        return;
    }
    if (!self.slLocalNavBar) {
        UIView *bar = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 50.0)] autorelease];
        bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        bar.backgroundColor = [SLCourseColorUtil currentPalette].surfaceContainer;
        bar.tag = 9101;
        self.slLocalNavBar = bar;
        [self.view addSubview:bar];
    }
    self.slLocalNavBar.frame = CGRectMake(0, 0, self.view.bounds.size.width, 50.0);
    [self.view bringSubviewToFront:self.slLocalNavBar];
    if (!self.slLocalBackButton) {
        UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
        back.frame = CGRectMake(0, 3, 74, 44);
        back.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        back.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 0);
        [back setTitle:SLL(@"返回") forState:UIControlStateNormal];
        [back setTitleColor:[SLCourseColorUtil currentPalette].primary forState:UIControlStateNormal];
        back.titleLabel.font = [UIFont boldSystemFontOfSize:16.0];
        [back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
        self.slLocalBackButton = back;
    }
    if (self.slLocalBackButton.superview != self.slLocalNavBar) [self.slLocalNavBar addSubview:self.slLocalBackButton];
}

- (void)removeLocalNavControlsIfNeeded {
    if (![self slHasVisibleNavigationBar]) return;
    [self.slLocalBackButton removeFromSuperview];
    [self.slLocalSaveButton removeFromSuperview];
    [self.slLocalNavBar removeFromSuperview];
    self.slLocalNavBar = nil;
    self.slLocalBackButton = nil;
    self.slLocalSaveButton = nil;
}

- (void)backTapped {
    [self leavePage];
}

- (void)leavePage {
    UINavigationController *nav = self.navigationController;
    if (nav && nav.viewControllers.count > 1) {
        [nav popViewControllerAnimated:YES];
        return;
    }
    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    UIViewController *parent = self.parentViewController;
    while (parent) {
        if ([parent isKindOfClass:[UINavigationController class]]) {
            UINavigationController *parentNav = (UINavigationController *)parent;
            if (parentNav.viewControllers.count > 1) {
                [parentNav popViewControllerAnimated:YES];
                return;
            }
        }
        parent = parent.parentViewController;
    }
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"提示")
                                                 message:SLL(@"当前页面没有可返回的上一级")
                                                delegate:nil
                                       cancelButtonTitle:SLL(@"确定")
                                       otherButtonTitles:nil] autorelease];
    [av show];
}

#pragma mark - 生命周期

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SLCourseColorUtil currentPalette].background;
    self.title = self.course.courseId > 0 ? SLL(@"编辑课程") : SLL(@"添加课程");
    self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:SLL(@"返回") style:UIBarButtonItemStylePlain target:self action:@selector(backTapped)] autorelease];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    NSDictionary *barTitle = @{
        UITextAttributeTextColor: pal.primary,
        UITextAttributeTextShadowColor: [UIColor clearColor],
        UITextAttributeFont: [UIFont boldSystemFontOfSize:16.0]
    };
    [self.navigationItem.leftBarButtonItem setTitleTextAttributes:barTitle forState:UIControlStateNormal];
    [self.navigationItem.rightBarButtonItem setTitleTextAttributes:barTitle forState:UIControlStateNormal];

    self.formScroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.formScroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.formScroll.alwaysBounceVertical = YES;
    self.formScroll.backgroundColor = pal.background;
    [self.view addSubview:self.formScroll];

    self.nameField = [self slTextFieldWithText:self.course.courseName tag:kSLTagName keyboard:UIKeyboardTypeDefault];
    self.aliasField = [self slTextFieldWithText:self.course.alias tag:kSLTagAlias keyboard:UIKeyboardTypeDefault];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillChange:) name:UIKeyboardWillShowNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillChange:) name:UIKeyboardWillHideNotification object:nil];
    [self reloadForm];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self ensureLocalNavControlsIfNeeded];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self ensureLocalNavControlsIfNeeded];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat top = 0;
    if (self.slLocalNavBar) {
        self.slLocalNavBar.frame = CGRectMake(0, 0, self.view.bounds.size.width, 50.0);
        self.slLocalBackButton.frame = CGRectMake(0, 3, 74, 44);
        self.slLocalSaveButton.frame = CGRectMake(self.view.bounds.size.width - 74.0, 3, 74.0, 44.0);
        top = 50.0;
    }
    self.formScroll.frame = CGRectMake(0, top, self.view.bounds.size.width, self.view.bounds.size.height - top);
    if (fabs(self.view.bounds.size.width - self.lastLayoutWidth) > 0.5) {
        [self reloadForm];
    }
}

- (void)keyboardWillChange:(NSNotification *)note {
    CGRect kb = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    BOOL showing = [note.name isEqualToString:UIKeyboardWillShowNotification];
    UIEdgeInsets inset = UIEdgeInsetsMake(0, 0, showing ? kb.size.height : 0, 0);
    [UIView animateWithDuration:duration animations:^{
        self.formScroll.contentInset = inset;
        self.formScroll.scrollIndicatorInsets = inset;
    }];
}

#pragma mark - 构建表单

- (UITextField *)slTextFieldWithText:(NSString *)text tag:(NSInteger)tag keyboard:(UIKeyboardType)kb {
    UITextField *tf = [[[UITextField alloc] initWithFrame:CGRectZero] autorelease];
    tf.text = text ?: @"";
    tf.tag = tag;
    tf.delegate = self;
    tf.keyboardType = kb;
    tf.returnKeyType = UIReturnKeyDone;
    tf.font = [UIFont systemFontOfSize:15.0];
    tf.textColor = [SLCourseColorUtil currentPalette].textPrimary;
    tf.backgroundColor = [SLCourseColorUtil currentPalette].surfaceContainerHigh;
    tf.layer.cornerRadius = 9.0;
    tf.leftView = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 40)] autorelease];
    tf.leftViewMode = UITextFieldViewModeAlways;
    [tf addTarget:self action:@selector(fieldChanged:) forControlEvents:UIControlEventEditingChanged];
    return tf;
}

- (UIView *)slCardAtY:(CGFloat)y width:(CGFloat)w {
    UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16, y, w - 32.0, 0)] autorelease];
    card.backgroundColor = [SLCourseColorUtil currentPalette].surface;
    card.layer.cornerRadius = 16.0;
    [self.formScroll addSubview:card];
    return card;
}

- (CGFloat)slAddCardHeader:(NSString *)title subtitle:(NSString *)subtitle toCard:(UIView *)card width:(CGFloat)cw {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(14, 14, cw - 28.0, 20)] autorelease];
    t.text = title;
    t.font = [UIFont boldSystemFontOfSize:15.5];
    t.textColor = pal.textPrimary;
    [card addSubview:t];
    CGFloat cy = 36.0;
    if (subtitle.length > 0) {
        UILabel *s = [[[SLLabel alloc] initWithFrame:CGRectMake(14, cy, cw - 28.0, 30)] autorelease];
        s.text = subtitle;
        s.font = [UIFont systemFontOfSize:11.5];
        s.textColor = pal.textSecondary;
        s.numberOfLines = 2;
        [card addSubview:s];
        cy += 32.0;
    }
    return cy + 4.0;
}

- (CGFloat)slAddFieldCaption:(NSString *)caption
                 placeholder:(NSString *)placeholder
                        text:(NSString *)text
                         tag:(NSInteger)tag
                    keyboard:(UIKeyboardType)kb
                      toCard:(UIView *)card
                           x:(CGFloat)x
                           y:(CGFloat)cy
                       width:(CGFloat)fw {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UILabel *cap = [[[SLLabel alloc] initWithFrame:CGRectMake(x, cy, fw, 16)] autorelease];
    cap.text = caption;
    cap.font = [UIFont systemFontOfSize:11.5];
    cap.textColor = pal.textSecondary;
    [card addSubview:cap];
    UITextField *tf = [self slTextFieldWithText:text tag:tag keyboard:kb];
    tf.frame = CGRectMake(x, cy + 18.0, fw, 40.0);
    tf.placeholder = placeholder;
    [card addSubview:tf];
    return cy + 18.0 + 40.0 + 12.0;
}

- (CGFloat)slAddDayPicker:(SLCourseDraftBlock *)block index:(NSInteger)index toCard:(UIView *)card x:(CGFloat)x y:(CGFloat)cy width:(CGFloat)fw {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat gap = 8.0;
    CGFloat bw = (fw - gap * 3.0) / 4.0;
    NSArray *names = @[SLL(@"一"), SLL(@"二"), SLL(@"三"), SLL(@"四"), SLL(@"五"), SLL(@"六"), SLL(@"日")];
    for (NSInteger day = 1; day <= 7; day++) {
        NSInteger row = (day - 1) / 4;
        NSInteger col = (day - 1) % 4;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(x + col * (bw + gap), cy + row * 42.0, bw, 36.0);
        b.tag = index * 10 + day;
        BOOL sel = [block.days containsObject:@(day)];
        b.backgroundColor = sel ? pal.primary : pal.surfaceContainerHigh;
        [b setTitle:names[day - 1] forState:UIControlStateNormal];
        [b setTitleColor:(sel ? [UIColor whiteColor] : pal.textPrimary) forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13.5];
        b.layer.cornerRadius = 8.0;
        [b addTarget:self action:@selector(dayChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:b];
    }
    return cy + 42.0 * 2.0 + 6.0;
}

- (CGFloat)slAddWeekTypeSwitcher:(SLCourseDraftBlock *)block index:(NSInteger)index toCard:(UIView *)card x:(CGFloat)x y:(CGFloat)cy width:(CGFloat)fw {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UIView *box = [[[UIView alloc] initWithFrame:CGRectMake(x, cy, fw, 34.0)] autorelease];
    box.backgroundColor = pal.surfaceContainerHigh;
    box.layer.cornerRadius = 9.0;
    box.layer.masksToBounds = YES;
    [card addSubview:box];
    NSArray *titles = @[SLL(@"每周"), SLL(@"单周"), SLL(@"双周"), SLL(@"按周次")];
    CGFloat bw = fw / 4.0;
    for (NSInteger i = 0; i < 4; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(i * bw, 0, bw, 34.0);
        b.tag = index * 10 + i;
        BOOL sel = (block.weekType == i);
        b.backgroundColor = sel ? pal.primary : [UIColor clearColor];
        [b setTitle:titles[i] forState:UIControlStateNormal];
        [b setTitleColor:(sel ? [UIColor whiteColor] : pal.textPrimary) forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12.0];
        [b addTarget:self action:@selector(weekTypeTapped:) forControlEvents:UIControlEventTouchUpInside];
        [box addSubview:b];
    }
    return cy + 34.0 + 12.0;
}

- (CGFloat)slAddToggle:(NSString *)title on:(BOOL)on tag:(NSInteger)tag toCard:(UIView *)card x:(CGFloat)x y:(CGFloat)cy width:(CGFloat)fw {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(x, cy + 4, fw - 70.0, 30)] autorelease];
    l.text = title;
    l.font = [UIFont systemFontOfSize:14.0];
    l.textColor = pal.textPrimary;
    [card addSubview:l];
    UISwitch *sw = [[[UISwitch alloc] initWithFrame:CGRectMake(x + fw - 52.0, cy, 52.0, 31.0)] autorelease];
    sw.tag = tag;
    sw.on = on;
    [sw addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
    [card addSubview:sw];
    return cy + 43.0;
}

- (void)reloadForm {
    [self.view endEditing:YES];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.lastLayoutWidth = self.view.bounds.size.width;
    for (UIView *v in [self.formScroll.subviews copy]) [v removeFromSuperview];
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - 32.0;
    CGFloat y = 10.0;

    // 基础信息
    UIView *basic = [self slCardAtY:y width:w];
    CGFloat cy = [self slAddCardHeader:SLL(@"课程基础信息")
                             subtitle:SLL(@"一门课可以挂任意多个上课时段，每个时段可多选星期")
                               toCard:basic
                                width:cw];
    cy = [self slAddFieldCaption:SLL(@"课程名") placeholder:SLL(@"必填，如 高等数学") text:self.course.courseName tag:kSLTagName keyboard:UIKeyboardTypeDefault toCard:basic x:14 y:cy width:cw - 28.0];
    cy = [self slAddFieldCaption:SLL(@"别名") placeholder:SLL(@"可选简称，仅展示用") text:self.course.alias tag:kSLTagAlias keyboard:UIKeyboardTypeDefault toCard:basic x:14 y:cy width:cw - 28.0];
    self.nameField = (UITextField *)[basic viewWithTag:kSLTagName];
    self.aliasField = (UITextField *)[basic viewWithTag:kSLTagAlias];

    UIButton *colorRow = [UIButton buttonWithType:UIButtonTypeCustom];
    colorRow.frame = CGRectMake(14, cy, cw - 28.0, 40.0);
    colorRow.tag = kSLTagColorRow;
    colorRow.backgroundColor = pal.surfaceContainerHigh;
    colorRow.layer.cornerRadius = 9.0;
    colorRow.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    colorRow.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);
    [colorRow setTitle:[NSString stringWithFormat:@"%@  %@", SLL(@"课程配色"), self.draftColor ?: SLL(@"自动")] forState:UIControlStateNormal];
    [colorRow setTitleColor:pal.textPrimary forState:UIControlStateNormal];
    colorRow.titleLabel.font = [UIFont systemFontOfSize:14.0];
    [colorRow addTarget:self action:@selector(colorRowTapped) forControlEvents:UIControlEventTouchUpInside];
    [basic addSubview:colorRow];
    cy += 40.0 + 14.0;
    basic.frame = CGRectMake(16, y, cw, cy);
    y = CGRectGetMaxY(basic.frame) + 14.0;

    // 周次范围
    UIView *rangeCard = [self slCardAtY:y width:w];
    cy = [self slAddCardHeader:SLL(@"周次范围")
                     subtitle:SLL(@"整门课的默认周次；用「应用到所有时段」批量覆盖")
                       toCard:rangeCard
                        width:cw];
    CGFloat halfW = (cw - 28.0 - 12.0) / 2.0;
    cy = [self slAddFieldCaption:SLL(@"起始周") placeholder:@"1" text:self.rangeStartText tag:kSLTagRangeStart keyboard:UIKeyboardTypeNumberPad toCard:rangeCard x:14 y:cy width:halfW];
    [self slAddFieldCaption:SLL(@"结束周") placeholder:@"16" text:self.rangeEndText tag:kSLTagRangeEnd keyboard:UIKeyboardTypeNumberPad toCard:rangeCard x:14 + halfW + 12.0 y:cy - 70.0 width:halfW];
    self.rangeStartField = (UITextField *)[rangeCard viewWithTag:kSLTagRangeStart];
    self.rangeEndField = (UITextField *)[rangeCard viewWithTag:kSLTagRangeEnd];
    UIButton *applyAll = [UIButton buttonWithType:UIButtonTypeCustom];
    applyAll.frame = CGRectMake(14, cy, cw - 28.0, 42.0);
    applyAll.backgroundColor = pal.primaryContainer;
    applyAll.layer.cornerRadius = 10.0;
    [applyAll setTitle:SLL(@"应用到所有时段") forState:UIControlStateNormal];
    [applyAll setTitleColor:pal.onPrimaryContainer forState:UIControlStateNormal];
    applyAll.titleLabel.font = [UIFont boldSystemFontOfSize:14.0];
    [applyAll addTarget:self action:@selector(applyRangeToAll) forControlEvents:UIControlEventTouchUpInside];
    [rangeCard addSubview:applyAll];
    cy += 42.0 + 14.0;
    rangeCard.frame = CGRectMake(16, y, cw, cy);
    y = CGRectGetMaxY(rangeCard.frame) + 14.0;

    // 上课时段标题
    UILabel *slotsTitle = [[[SLLabel alloc] initWithFrame:CGRectMake(20, y, cw - 8.0, 22)] autorelease];
    slotsTitle.text = SLL(@"上课时段");
    slotsTitle.font = [UIFont boldSystemFontOfSize:16.0];
    slotsTitle.textColor = pal.textPrimary;
    [self.formScroll addSubview:slotsTitle];
    y += 24.0;
    UILabel *slotsSub = [[[SLLabel alloc] initWithFrame:CGRectMake(20, y, cw - 8.0, 30)] autorelease];
    slotsSub.text = SLL(@"每个时段可多选星期，并按节次或自定义时间录入");
    slotsSub.font = [UIFont systemFontOfSize:11.5];
    slotsSub.textColor = pal.textSecondary;
    slotsSub.numberOfLines = 2;
    [self.formScroll addSubview:slotsSub];
    y += 34.0;

    for (NSInteger i = 0; i < (NSInteger)self.blocks.count; i++) {
        y = [self slBuildSlotCardAtIndex:i atY:y width:w];
        y += 14.0;
    }

    // 新增时段
    UIButton *addSlot = [UIButton buttonWithType:UIButtonTypeCustom];
    addSlot.frame = CGRectMake(16, y, cw, 44.0);
    addSlot.backgroundColor = pal.primaryContainer;
    addSlot.layer.cornerRadius = 12.0;
    [addSlot setTitle:[NSString stringWithFormat:@"＋  %@", SLL(@"新增一个上课时段")] forState:UIControlStateNormal];
    [addSlot setTitleColor:pal.onPrimaryContainer forState:UIControlStateNormal];
    addSlot.titleLabel.font = [UIFont boldSystemFontOfSize:14.5];
    [addSlot addTarget:self action:@selector(addSlotTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.formScroll addSubview:addSlot];
    y += 44.0 + 16.0;

    // 保存
    UIButton *save = [UIButton buttonWithType:UIButtonTypeCustom];
    save.frame = CGRectMake(16, y, cw, 48.0);
    save.backgroundColor = pal.primary;
    save.layer.cornerRadius = 14.0;
    [save setTitle:(self.course.courseId > 0 ? SLL(@"保存课程") : SLL(@"创建课程")) forState:UIControlStateNormal];
    [save setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    save.titleLabel.font = [UIFont boldSystemFontOfSize:16.5];
    [save addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.formScroll addSubview:save];
    y += 48.0 + 16.0;

    if (self.course.courseId > 0) {
        UIButton *del = [UIButton buttonWithType:UIButtonTypeCustom];
        del.frame = CGRectMake(16, y, cw, 44.0);
        del.backgroundColor = [UIColor colorWithRed:0.98 green:0.90 blue:0.90 alpha:1.0];
        del.layer.cornerRadius = 12.0;
        [del setTitle:SLL(@"删除课程") forState:UIControlStateNormal];
        [del setTitleColor:[UIColor colorWithRed:0.72 green:0.12 blue:0.12 alpha:1.0] forState:UIControlStateNormal];
        del.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
        [del addTarget:self action:@selector(deleteTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.formScroll addSubview:del];
        y += 44.0 + 16.0;
    }

    self.formScroll.contentSize = CGSizeMake(w, y + 40.0);
}

- (CGFloat)slBuildSlotCardAtIndex:(NSInteger)index atY:(CGFloat)y width:(CGFloat)w {
    SLCourseDraftBlock *block = self.blocks[index];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat cw = w - 32.0;
    UIView *card = [self slCardAtY:y width:w];
    card.backgroundColor = pal.surfaceContainer;
    CGFloat cy = 12.0;

    UILabel *title = [[[SLLabel alloc] initWithFrame:CGRectMake(14, cy, cw - 90.0, 20)] autorelease];
    title.text = [NSString stringWithFormat:SLL(@"时段 %ld"), (long)(index + 1)];
    title.font = [UIFont boldSystemFontOfSize:14.5];
    title.textColor = pal.textPrimary;
    [card addSubview:title];

    UILabel *summary = [[[SLLabel alloc] initWithFrame:CGRectMake(14, cy + 22.0, cw - 60.0, 18)] autorelease];
    NSMutableArray *dayNames = [NSMutableArray array];
    for (NSNumber *n in [[block.days allObjects] sortedArrayUsingSelector:@selector(compare:)]) {
        [dayNames addObject:[SLDateUtils dayNameForDay:n.integerValue]];
    }
    NSArray *typeNames = @[SLL(@"每周"), SLL(@"单周"), SLL(@"双周"), SLL(@"按周次")];
    NSString *rangeText = (block.startWeek == block.endWeek)
        ? [NSString stringWithFormat:SLL(@"第 %ld 周"), (long)block.startWeek]
        : [NSString stringWithFormat:SLL(@"第 %ld–%ld 周"), (long)block.startWeek, (long)block.endWeek];
    if (block.weekType == SLCourseWeekTypeSelected && block.selectedWeeks.length > 0) {
        SLCourse *probe = [[[SLCourse alloc] init] autorelease];
        probe.type = SLCourseWeekTypeSelected;
        probe.selectedWeeks = block.selectedWeeks;
        rangeText = [NSString stringWithFormat:SLL(@"第 %@ 周"), [probe weekRangeText]];
    }
    if (block.fixedDate.length > 0) rangeText = block.fixedDate;
    summary.text = [NSString stringWithFormat:@"%@ · %@ · %@",
                    dayNames.count ? [dayNames componentsJoinedByString:@" "] : SLL(@"未选星期"),
                    rangeText, typeNames[MIN(3, MAX(0, block.weekType))]];
    summary.font = [UIFont systemFontOfSize:11.5];
    summary.textColor = pal.textSecondary;
    [card addSubview:summary];

    if (self.blocks.count > 1) {
        UIButton *remove = [UIButton buttonWithType:UIButtonTypeCustom];
        remove.frame = CGRectMake(cw - 44.0, 6.0, 38.0, 38.0);
        remove.tag = index;
        [remove setTitle:@"✕" forState:UIControlStateNormal];
        [remove setTitleColor:pal.textSecondary forState:UIControlStateNormal];
        remove.titleLabel.font = [UIFont systemFontOfSize:16.0];
        [remove addTarget:self action:@selector(removeSlotTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:remove];
    }
    cy += 50.0;

    cy = [self slAddDayPicker:block index:index toCard:card x:14 y:cy width:cw - 28.0];

    CGFloat halfW = (cw - 28.0 - 12.0) / 2.0;
    cy = [self slAddFieldCaption:SLL(@"开始第几节") placeholder:@"1" text:[@(block.startNode) stringValue] tag:SLBlockTag(index, 1) keyboard:UIKeyboardTypeNumberPad toCard:card x:14 y:cy width:halfW];
    [self slAddFieldCaption:SLL(@"连上几节") placeholder:@"2" text:[@(block.step) stringValue] tag:SLBlockTag(index, 2) keyboard:UIKeyboardTypeNumberPad toCard:card x:14 + halfW + 12.0 y:cy - 70.0 width:halfW];
    cy = [self slAddFieldCaption:SLL(@"起始周") placeholder:@"1" text:[@(block.startWeek) stringValue] tag:SLBlockTag(index, 3) keyboard:UIKeyboardTypeNumberPad toCard:card x:14 y:cy width:halfW];
    [self slAddFieldCaption:SLL(@"结束周") placeholder:@"16" text:[@(block.endWeek) stringValue] tag:SLBlockTag(index, 4) keyboard:UIKeyboardTypeNumberPad toCard:card x:14 + halfW + 12.0 y:cy - 70.0 width:halfW];

    cy = [self slAddWeekTypeSwitcher:block index:index toCard:card x:14 y:cy width:cw - 28.0];

    cy = [self slAddFieldCaption:SLL(@"老师") placeholder:SLL(@"授课教师") text:block.teacher tag:SLBlockTag(index, 5) keyboard:UIKeyboardTypeDefault toCard:card x:14 y:cy width:cw - 28.0];
    cy = [self slAddFieldCaption:SLL(@"地点") placeholder:SLL(@"上课教室，如 A101") text:block.room tag:SLBlockTag(index, 6) keyboard:UIKeyboardTypeDefault toCard:card x:14 y:cy width:cw - 28.0];
    cy = [self slAddFieldCaption:SLL(@"备注") placeholder:SLL(@"备注") text:block.note tag:SLBlockTag(index, 7) keyboard:UIKeyboardTypeDefault toCard:card x:14 y:cy width:cw - 28.0];

    cy = [self slAddToggle:SLL(@"自定义起止时间") on:block.ownTime tag:index toCard:card x:14 y:cy width:cw - 28.0];
    if (block.ownTime) {
        cy = [self slAddFieldCaption:SLL(@"开始时间") placeholder:@"08:00" text:block.startTime tag:SLBlockTag(index, 8) keyboard:UIKeyboardTypeNumbersAndPunctuation toCard:card x:14 y:cy width:halfW];
        [self slAddFieldCaption:SLL(@"结束时间") placeholder:@"09:40" text:block.endTime tag:SLBlockTag(index, 9) keyboard:UIKeyboardTypeNumbersAndPunctuation toCard:card x:14 + halfW + 12.0 y:cy - 70.0 width:halfW];
    }

    card.frame = CGRectMake(16, y, cw, cy + 4.0);
    return CGRectGetMaxY(card.frame);
}

#pragma mark - 输入处理

- (void)fieldChanged:(UITextField *)tf {
    NSInteger tag = tf.tag;
    if (tag == kSLTagName) {
        self.course.courseName = tf.text ?: @"";
        return;
    }
    if (tag == kSLTagAlias) {
        self.course.alias = tf.text ?: @"";
        return;
    }
    if (tag == kSLTagRangeStart || tag == kSLTagRangeEnd) {
        if (tag == kSLTagRangeStart) self.rangeStartText = tf.text ?: @"";
        else self.rangeEndText = tf.text ?: @"";
        return;
    }
    if (tag < kSLBlockTagBase) return;
    NSInteger rel = tag - kSLBlockTagBase;
    NSInteger index = rel / 100;
    NSInteger kind = rel % 100;
    if (index < 0 || index >= (NSInteger)self.blocks.count) return;
    SLCourseDraftBlock *b = self.blocks[index];
    NSString *txt = tf.text ?: @"";
    switch (kind) {
        case 1: b.startNode = MAX(1, txt.integerValue); break;
        case 2: b.step = MAX(1, txt.integerValue); break;
        case 3:
        case 4: {
            // 结束编辑时也会走到这里，数值没变就保留周次列表
            NSInteger week = MAX(1, txt.integerValue);
            if (week != (kind == 3 ? b.startWeek : b.endWeek)) { b.selectedWeeks = @""; b.fixedDate = nil; }
            if (kind == 3) b.startWeek = week; else b.endWeek = week;
            break;
        }
        case 5: b.teacher = txt; break;
        case 6: b.room = txt; break;
        case 7: b.note = txt; break;
        case 8: b.startTime = txt; break;
        case 9: b.endTime = txt; break;
        default: break;
    }
}

- (void)textFieldDidEndEditing:(UITextField *)tf {
    if (tf.tag == kSLTagRangeStart || tf.tag == kSLTagRangeEnd) {
        NSInteger v = MAX(1, MIN(30, tf.text.integerValue));
        tf.text = [@(v) stringValue];
        return;
    }
    if (tf.tag >= kSLBlockTagBase) {
        NSInteger rel = tf.tag - kSLBlockTagBase;
        NSInteger kind = rel % 100;
        if (kind >= 1 && kind <= 4) {
            NSInteger maxV = (kind == 3 || kind == 4) ? 30 : MAX(1, self.table.nodesPerDay);
            NSInteger v = MAX(1, MIN(maxV, tf.text.integerValue));
            tf.text = [@(v) stringValue];
            [self fieldChanged:tf];
        }
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    return YES;
}

- (void)dayChipTapped:(UIButton *)sender {
    NSInteger index = sender.tag / 10;
    NSInteger day = sender.tag % 10;
    if (index < 0 || index >= (NSInteger)self.blocks.count) return;
    SLCourseDraftBlock *b = self.blocks[index];
    NSNumber *n = @(day);
    if ([b.days containsObject:n]) [b.days removeObject:n]; else [b.days addObject:n];
    [self reloadForm];
}

- (void)weekTypeTapped:(UIButton *)sender {
    NSInteger index = sender.tag / 10;
    NSInteger type = sender.tag % 10;
    if (index < 0 || index >= (NSInteger)self.blocks.count) return;
    ((SLCourseDraftBlock *)self.blocks[index]).weekType = type;
    [self reloadForm];
}

- (void)toggleChanged:(UISwitch *)sw {
    NSInteger index = sw.tag;
    if (index < 0 || index >= (NSInteger)self.blocks.count) return;
    ((SLCourseDraftBlock *)self.blocks[index]).ownTime = sw.on;
    [self reloadForm];
}

- (void)removeSlotTapped:(UIButton *)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)self.blocks.count || self.blocks.count <= 1) return;
    [self.blocks removeObjectAtIndex:index];
    [self reloadForm];
}

- (void)addSlotTapped {
    SLCourseDraftBlock *prev = [self.blocks lastObject];
    SLCourseDraftBlock *b = [[[SLCourseDraftBlock alloc] init] autorelease];
    [b.days addObject:@2];
    b.startNode = 3;
    b.step = 2;
    b.startWeek = prev ? prev.startWeek : 1;
    b.endWeek = prev ? prev.endWeek : 16;
    b.weekType = 0;
    b.teacher = prev.teacher;
    b.room = prev.room;
    [self.blocks addObject:b];
    [self reloadForm];
    self.formScroll.contentOffset = CGPointMake(0, MAX(0, self.formScroll.contentSize.height - self.formScroll.bounds.size.height));
}

- (void)applyRangeToAll {
    [self.view endEditing:YES];
    NSInteger s = MAX(1, MIN(30, self.rangeStartField.text.integerValue));
    NSInteger e = MAX(1, MIN(30, self.rangeEndField.text.integerValue));
    if (e < s) { NSInteger t = s; s = e; e = t; }
    self.rangeStartField.text = [@(s) stringValue];
    self.rangeEndField.text = [@(e) stringValue];
    for (SLCourseDraftBlock *b in self.blocks) { b.startWeek = s; b.endWeek = e; b.selectedWeeks = @""; b.fixedDate = nil; }
    [self reloadForm];
}

- (void)colorRowTapped {
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:SLL(@"选择配色") delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
    for (NSDictionary *opt in [self colorPaletteOptions]) [sheet addButtonWithTitle:opt[@"name"]];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:SLL(@"取消")];
    [sheet showInView:self.view];
}

- (NSArray *)colorPaletteOptions {
    return @[
        @{@"name": SLL(@"自动黄金角"), @"hex": @"#FF6750A4"},
        @{@"name": SLL(@"海盐蓝"), @"hex": @"#FF42A5F5"},
        @{@"name": SLL(@"薄荷绿"), @"hex": @"#FF66BB6A"},
        @{@"name": SLL(@"珊瑚粉"), @"hex": @"#FFEC407A"},
        @{@"name": SLL(@"琥珀橙"), @"hex": @"#FFFFA726"},
        @{@"name": SLL(@"薰衣草"), @"hex": @"#FFAB47BC"},
        @{@"name": SLL(@"青瓷色"), @"hex": @"#FF26A69A"}
    ];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    NSArray *opts = [self colorPaletteOptions];
    if (buttonIndex >= 0 && buttonIndex < (NSInteger)opts.count) {
        self.draftColor = opts[buttonIndex][@"hex"];
        self.draftColorMode = (buttonIndex == 0) ? SLCourseColorModeAuto : SLCourseColorModeCustom;
        [self reloadForm];
    }
}

#pragma mark - 保存

- (void)showAlert:(NSString *)msg {
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"提示") message:msg delegate:nil cancelButtonTitle:SLL(@"确定") otherButtonTitles:nil] autorelease];
    [av show];
}

- (NSArray *)buildRows {
    NSString *name = [self.nameField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *gid = self.course.groupId;
    if (gid.length == 0) gid = [[NSUUID UUID] UUIDString];
    NSMutableArray *rows = [NSMutableArray array];
    for (SLCourseDraftBlock *b in self.blocks) {
        for (NSNumber *dayNum in b.days) {
            SLCourse *c = [[[SLCourse alloc] init] autorelease];
            c.courseId = 0;
            c.groupId = gid;
            c.tableId = self.table.tableId;
            c.courseName = name;
            c.alias = self.aliasField.text ?: @"";
            c.teacher = b.teacher ?: @"";
            c.room = b.room ?: @"";
            c.note = b.note ?: @"";
            c.day = dayNum.integerValue;
            c.startNode = b.startNode;
            c.step = b.step;
            c.startWeek = b.startWeek;
            c.endWeek = b.endWeek;
            c.type = b.weekType;
            c.color = self.draftColor ?: @"#FF6750A4";
            c.colorMode = self.draftColorMode;
            c.ownTime = b.ownTime;
            c.isIrregularTime = b.ownTime;
            c.startTime = b.ownTime ? (b.startTime ?: @"") : @"";
            c.endTime = b.ownTime ? (b.endTime ?: @"") : @"";
            c.selectedWeeks = b.weekType == SLCourseWeekTypeSelected ? (b.selectedWeeks ?: @"") : @"";
            // 改了星期时，日期移到同一周的对应那天
            NSDate *fixed = [SLDateUtils parseDate:b.fixedDate];
            if (fixed) c.fixedDate = [SLDateUtils formatDate:[SLDateUtils dateForWeek:1 dayOfWeek:c.day startDate:[SLDateUtils normalizeStartDate:b.fixedDate]]];
            [rows addObject:c];
        }
    }
    return rows;
}

- (NSString *)rowKey:(SLCourse *)c {
    return [NSString stringWithFormat:@"%@|%ld|%ld|%ld|%ld|%ld|%ld|%@|%d|%@|%@|%@|%@", c.fixedDate ?: @"",
            (long)c.day, (long)c.startNode, (long)c.step, (long)c.startWeek, (long)c.endWeek,
            (long)c.type, c.selectedWeeks ?: @"", c.ownTime ? 1 : 0, c.startTime ?: @"", c.endTime ?: @"", c.teacher ?: @"", c.room ?: @""];
}

- (BOOL)weeksOverlap:(SLCourse *)a other:(SLCourse *)b {
    for (NSInteger w = MAX(a.startWeek, b.startWeek); w <= MIN(a.endWeek, b.endWeek); w++) {
        if ([a matchesWeek:w] && [b matchesWeek:w]) return YES;
    }
    return NO;
}

- (NSArray *)validateAndCollectConflicts {
    NSString *name = [self.nameField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length == 0) {
        [self showAlert:SLL(@"课程名不能为空")];
        return nil;
    }
    NSInteger maxNode = MAX(1, self.table.nodesPerDay);
    for (NSUInteger i = 0; i < self.blocks.count; i++) {
        SLCourseDraftBlock *b = self.blocks[i];
        if (b.days.count == 0) {
            [self showAlert:[NSString stringWithFormat:SLL(@"时段 %ld 至少选择一天"), (long)(i + 1)]];
            return nil;
        }
        if (b.startNode < 1 || b.step < 1 || b.startNode + b.step - 1 > maxNode) {
            [self showAlert:[NSString stringWithFormat:SLL(@"时段 %ld 的节次超出范围（1–%ld 节）"), (long)(i + 1), (long)maxNode]];
            return nil;
        }
        if (b.startWeek > b.endWeek) {
            [self showAlert:[NSString stringWithFormat:SLL(@"时段 %ld 的起始周不能大于结束周"), (long)(i + 1)]];
            return nil;
        }
        if (b.ownTime) {
            NSInteger sm = [SLTimeTableUtils parseMinutes:b.startTime];
            NSInteger em = [SLTimeTableUtils parseMinutes:b.endTime];
            if (sm < 0 || em < 0) {
                [self showAlert:SLL(@"自定义时间格式应为 HH:mm")];
                return nil;
            }
            if (sm >= em) {
                [self showAlert:SLL(@"自定义结束时间必须晚于开始时间")];
                return nil;
            }
        }
    }

    NSArray *rows = [self buildRows];
    NSMutableArray *messages = [NSMutableArray array];
    // 草稿内部重叠
    for (NSUInteger i = 0; i < rows.count; i++) {
        for (NSUInteger j = i + 1; j < rows.count; j++) {
            SLCourse *a = rows[i];
            SLCourse *b = rows[j];
            if (a.day != b.day) continue;
            NSInteger aEnd = a.startNode + a.step - 1;
            NSInteger bEnd = b.startNode + b.step - 1;
            if (a.startNode <= bEnd && b.startNode <= aEnd && [self weeksOverlap:a other:b]) {
                [messages addObject:[NSString stringWithFormat:SLL(@"%@ %@ 与同课程另一时段重叠"), [SLDateUtils dayNameForDay:a.day], [SLTimeTableUtils periodHeaderTextForNode:a.startNode style:@"arabic"]]];
            }
        }
    }
    // 与已有课程重叠
    for (SLCourse *row in rows) {
        for (SLCourse *c in [[SLDatabase shared] conflictingCoursesForCandidate:row]) {
            if (self.course.groupId.length > 0 && [c.groupId isEqualToString:self.course.groupId]) continue;
            [messages addObject:[NSString stringWithFormat:SLL(@"与「%@」%@ 时间冲突"), c.courseName, [SLDateUtils dayNameForDay:c.day]]];
            if (messages.count >= 6) break;
        }
        if (messages.count >= 6) break;
    }
    return messages;
}

- (void)saveTapped {
    [self.view endEditing:YES];
    NSArray *conflicts = [self validateAndCollectConflicts];
    if (conflicts == nil) return;
    NSArray *rows = [self buildRows];
    if (conflicts.count == 0) {
        [self persistRows:rows];
        return;
    }
    self.pendingRows = rows;
    self.pendingConflicts = conflicts;
    NSMutableString *msg = [NSMutableString string];
    for (NSUInteger i = 0; i < conflicts.count && i < 5; i++) {
        [msg appendFormat:@"• %@\n", conflicts[i]];
    }
    [msg appendString:SLL(@"\n仍然保存会与这些课程时间重叠。")];
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"时间冲突")
                                                 message:msg
                                                delegate:self
                                       cancelButtonTitle:SLL(@"返回修改")
                                       otherButtonTitles:SLL(@"仍然保存"), nil] autorelease];
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag == 777) {
        if (buttonIndex == 1) {
            long long tableId = self.course.tableId > 0 ? self.course.tableId : self.table.tableId;
            [[SLUndoManager shared] recordSnapshotForTableId:tableId];
            if (self.course.groupId.length > 0) {
                [[SLDatabase shared] deleteCoursesWithGroupId:self.course.groupId inTableId:tableId];
            } else {
                [[SLDatabase shared] deleteCourseWithId:self.course.courseId];
            }
            [SLNotificationScheduler rescheduleAll];
            [self leavePage];
        }
        return;
    }
    if (buttonIndex == 1 && self.pendingRows.count > 0) {
        [self persistRows:self.pendingRows];
    }
    self.pendingRows = nil;
    self.pendingConflicts = nil;
}

- (void)persistRows:(NSArray *)rows {
    if (rows.count == 0) return;
    long long tableId = self.table.tableId;
    [[SLUndoManager shared] recordSnapshotForTableId:tableId];

    if (self.course.courseId > 0 && self.course.groupId.length > 0) {
        NSMutableArray *stale = [NSMutableArray array];
        for (SLCourse *c in [[SLDatabase shared] coursesForTableId:tableId]) {
            if ([c.groupId isEqualToString:self.course.groupId]) [stale addObject:c];
        }
        for (SLCourse *row in rows) {
            NSString *key = [self rowKey:row];
            for (NSUInteger i = 0; i < stale.count; i++) {
                SLCourse *old = stale[i];
                if ([[self rowKey:old] isEqualToString:key]) {
                    row.courseId = old.courseId;
                    [stale removeObjectAtIndex:i];
                    break;
                }
            }
        }
        for (SLCourse *old in stale) [[SLDatabase shared] deleteCourseWithId:old.courseId];
    }
    for (SLCourse *row in rows) [[SLDatabase shared] saveCourse:row];

    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [SLNotificationScheduler rescheduleAll];
    [self leavePage];
}

- (void)deleteTapped {
    if (self.course.courseId <= 0 || self.course.groupId.length == 0) return;
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"删除课程")
                                                 message:[NSString stringWithFormat:SLL(@"确定要删除课程「%@」吗？此操作不可撤销。"), self.course.courseName]
                                                delegate:self
                                       cancelButtonTitle:SLL(@"取消")
                                       otherButtonTitles:SLL(@"删除"), nil] autorelease];
    av.tag = 777;
    [av show];
}

@end

#pragma mark - SLCourseDetailViewController

@interface SLCourseDetailViewController () <UIActionSheetDelegate>
@property (nonatomic, retain) SLCourse *course;
@property (nonatomic, retain) SLTimeTable *table;
@property (nonatomic, retain) NSArray *clusterCourses;
@property (nonatomic, assign) NSInteger clusterIndex;
@end

@implementation SLCourseDetailViewController

- (instancetype)initWithCourse:(SLCourse *)course table:(SLTimeTable *)table {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _course = [course retain];
        _table = [table retain];
        NSArray *clusters = [SLConflictLayoutEngine clustersForCourses:[[SLDatabase shared] coursesForTableId:table.tableId]];
        for (NSUInteger i = 0; i < clusters.count; i++) {
            SLConflictCluster *cluster = clusters[i];
            for (SLCourse *candidate in cluster.courses) {
                if (candidate.courseId == course.courseId && cluster.courses.count > 1) {
                    _clusterCourses = [cluster.courses retain];
                    _clusterIndex = i;
                    break;
                }
            }
        }
    }
    return self;
}

- (void)dealloc {
    [_course release];
    [_table release];
    [_clusterCourses release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"课程详情");
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:SLL(@"编辑") style:UIBarButtonItemStylePlain target:self action:@selector(editTapped)] autorelease];
    [self buildHeaderCard];
}

- (void)buildHeaderCard {
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    UIView *hdr = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 96)] autorelease];
    UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16, 12, w - 32, 76)] autorelease];
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIColor *bg = [SLCourseColorUtil colorForCourse:self.course dark:[SLCourseColorUtil currentPalette].isDark colorless:NO];
    UIColor *fg = [SLCourseColorUtil contrastTextColorForBackground:bg];
    card.backgroundColor = bg;
    card.layer.cornerRadius = 12.0;

    UILabel *titleLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(14, 12, w - 60, 26)] autorelease];
    titleLbl.font = [UIFont boldSystemFontOfSize:20.0];
    titleLbl.textColor = fg;
    titleLbl.text = self.course.alias.length > 0
        ? [NSString stringWithFormat:@"%@ (%@)", self.course.courseName, self.course.alias]
        : self.course.courseName;
    [card addSubview:titleLbl];

    UILabel *subLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(14, 42, w - 60, 20)] autorelease];
    subLbl.font = [UIFont systemFontOfSize:13.0];
    subLbl.textColor = [fg colorWithAlphaComponent:0.85];
    subLbl.text = [NSString stringWithFormat:@"%@ · %@ · %@", [SLDateUtils dayNameForDay:self.course.day], [SLTimeTableUtils timeRangeTextForCourse:self.course inTable:self.table], self.course.room.length > 0 ? self.course.room : SLL(@"未设教室")];
    [card addSubview:subLbl];

    [hdr addSubview:card];
    self.tableView.tableHeaderView = hdr;
}

- (void)editTapped {
    SLCourseEditViewController *vc = [[[SLCourseEditViewController alloc] initWithCourse:self.course table:self.table] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 4;
    if (section == 1) return 1;
    return self.clusterCourses.count > 1 ? [SLConflictLayoutEngine chainGroupsForCluster:self.clusterCourses].count + 1 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return SLL(@"课程详情");
    if (section == 1) return SLL(@"周次分布");
    return self.clusterCourses.count > 1 ? SLL(@"选择默认置顶课程") : nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 1) {
        NSInteger rows = (MAX(1, self.table.maxWeek) + 9) / 10;
        return 14.0 + rows * 26.0;
    }
    return 44.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil] autorelease];
    if (indexPath.section == 0) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        if (indexPath.row == 0) {
            cell.textLabel.text = SLL(@"课程");
            cell.detailTextLabel.text = self.course.courseName;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = SLL(@"老师");
            cell.detailTextLabel.text = self.course.teacher.length > 0 ? self.course.teacher : @"—";
        } else if (indexPath.row == 2) {
            cell.textLabel.text = SLL(@"地点");
            cell.detailTextLabel.text = self.course.room.length > 0 ? self.course.room : @"—";
        } else {
            cell.textLabel.text = SLL(@"周次");
            if (self.course.fixedDate.length > 0) {
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ %@", [SLTimeTableUtils periodHeaderTextForNode:self.course.startNode style:@"arabic"], self.course.fixedDate];
            } else cell.detailTextLabel.text = [NSString stringWithFormat:SLL(@"%@ 第 %@ 周"), [SLTimeTableUtils periodHeaderTextForNode:self.course.startNode style:@"arabic"], [self.course weekRangeText]];
        }
    } else if (indexPath.section == 1) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        SLThemePalette *pal = [SLCourseColorUtil currentPalette];
        CGFloat w = MAX(290.0, self.view.bounds.size.width - 24.0);
        CGFloat cw = (w - 27.0) / 10.0;
        for (NSInteger wk = 1; wk <= self.table.maxWeek; wk++) {
            NSInteger r = (wk - 1) / 10;
            NSInteger c = (wk - 1) % 10;
            UILabel *chip = [[[SLLabel alloc] initWithFrame:CGRectMake(12 + c * (cw + 3.0), 8 + r * 26.0, cw, 22)] autorelease];
            chip.text = [NSString stringWithFormat:@"%ld", (long)wk];
            chip.textAlignment = NSTextAlignmentCenter;
            chip.font = [UIFont boldSystemFontOfSize:11.0];
            chip.layer.cornerRadius = 4.0;
            chip.layer.masksToBounds = YES;
            BOOL active = [self.course matchesWeek:wk];
            chip.backgroundColor = active ? pal.primary : [UIColor colorWithWhite:0.93 alpha:1.0];
            chip.textColor = active ? [UIColor whiteColor] : [UIColor lightGrayColor];
            [cell.contentView addSubview:chip];
        }
    } else {
        if (self.clusterCourses.count > 1 && indexPath.row < (NSInteger)[SLConflictLayoutEngine chainGroupsForCluster:self.clusterCourses].count) {
            NSArray *layers = [SLConflictLayoutEngine chainGroupsForCluster:self.clusterCourses];
            NSArray *layer = layers[indexPath.row];
            NSMutableString *label = [NSMutableString string];
            for (NSUInteger i = 0; i < layer.count; i++) {
                if (i > 0) [label appendString:SLL(@"、")];
                SLCourse *layerCourse = layer[i];
                [label appendString:layerCourse.courseName.length > 0 ? layerCourse.courseName : SLL(@"—")];
            }
            NSString *key = [NSString stringWithFormat:@"%ld:%ld:%ld", (long)self.course.day, (long)self.course.startNode, (long)self.course.step];
            NSData *savedData = [[SLAppPrefs shared].conflictDefaultTopJson dataUsingEncoding:NSUTF8StringEncoding];
            NSDictionary *savedTop = [NSJSONSerialization JSONObjectWithData:savedData options:0 error:nil] ?: @{};
            SLCourse *layerRep = layer[0];
            BOOL selected = [[savedTop objectForKey:key] isEqual:[@(layerRep.courseId) stringValue]];
            cell.textLabel.text = label;
            cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        } else {
            cell.textLabel.text = SLL(@"删除此课程");
            cell.textLabel.textColor = [UIColor redColor];
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 2 && self.clusterCourses.count > 1) {
        NSArray *layers = [SLConflictLayoutEngine chainGroupsForCluster:self.clusterCourses];
        NSInteger layer = indexPath.row;
        if (layer < (NSInteger)layers.count) {
            NSArray *chain = layers[layer];
            SLCourse *rep = chain[0];
            for (SLCourse *c in chain) if (c.courseId > rep.courseId) rep = c;
            NSString *key = [NSString stringWithFormat:@"%ld:%ld:%ld", (long)self.course.day, (long)self.course.startNode, (long)self.course.step];
            NSData *existing = [[SLAppPrefs shared].conflictDefaultTopJson dataUsingEncoding:NSUTF8StringEncoding];
            NSMutableDictionary *dict = [NSJSONSerialization JSONObjectWithData:existing options:NSJSONReadingMutableContainers error:nil] ?: [NSMutableDictionary dictionary];
            NSString *repId = [@(rep.courseId) stringValue];
            if ([[dict objectForKey:key] isEqual:repId]) [dict removeObjectForKey:key]; else dict[key] = repId;
            NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:0 error:nil];
            [SLAppPrefs shared].conflictDefaultTopJson = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
            [self.tableView reloadData];
            return;
    }
    }
    if (indexPath.section == 2) {
        UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:SLL(@"删除课程")
                                                            delegate:self
                                                   cancelButtonTitle:SLL(@"取消")
                                              destructiveButtonTitle:SLL(@"仅删除本节")
                                                   otherButtonTitles:SLL(@"删除整门课(同组)"), nil] autorelease];
        [sheet showInView:self.view];
    }
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        [[SLUndoManager shared] recordSnapshotForTableId:self.table.tableId];
        [[SLDatabase shared] deleteCourseWithId:self.course.courseId];
        [SLNotificationScheduler rescheduleAll];
        [self.navigationController popViewControllerAnimated:YES];
    } else if (buttonIndex == 1) {
        [[SLUndoManager shared] recordSnapshotForTableId:self.table.tableId];
        [[SLDatabase shared] deleteCoursesWithGroupId:self.course.groupId inTableId:self.course.tableId];
        [SLNotificationScheduler rescheduleAll];
        [self.navigationController popViewControllerAnimated:YES];
    }
}

@end
