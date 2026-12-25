#import "SLThemeTableViewController.h"
#import <objc/runtime.h>
#import "SLManagementViewControllers.h"
#import "SLScheduleParser.h"
#import "SLCourseColorUtil.h"
#import "SLDatabase.h"
#import "SLDateUtils.h"
#import "SLTimeTableUtils.h"
#import "SLCourseEditViewController.h"
#import "SLNotificationScheduler.h"
#import "SLLocalize.h"
#import "SLIcons.h"
#import "SLLabel.h"
#import "SLAppPrefs.h"
#import "SLSettingsViewControllers.h"

#pragma mark - Android 管理页共用绘制

static CGFloat SLMgmtStatusTop(void) {
    return [[UIApplication sharedApplication] statusBarFrame].size.height;
}

// 安卓 Material 图标里 iOS 资源缺失的几个（check / delete / edit / pin / class），
// 这里用 24x24 的矢量笔画补齐，视觉上等同于 Rounded 系列。
static UIImage *SLMgmtGlyph(NSString *kind, UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24.0, 24.0), NO, 0.0);
    [color setStroke];
    [color setFill];
    UIBezierPath *p = [UIBezierPath bezierPath];
    p.lineWidth = 1.8;
    p.lineCapStyle = kCGLineCapRound;
    p.lineJoinStyle = kCGLineJoinRound;
    if ([kind isEqualToString:@"check"]) {
        p.lineWidth = 2.4;
        [p moveToPoint:CGPointMake(4.5, 12.5)];
        [p addLineToPoint:CGPointMake(9.5, 17.5)];
        [p addLineToPoint:CGPointMake(19.5, 6.5)];
        [p stroke];
    } else if ([kind isEqualToString:@"delete"]) {
        [p moveToPoint:CGPointMake(5.0, 7.0)];
        [p addLineToPoint:CGPointMake(19.0, 7.0)];
        [p moveToPoint:CGPointMake(9.5, 7.0)];
        [p addLineToPoint:CGPointMake(9.5, 4.5)];
        [p addLineToPoint:CGPointMake(14.5, 4.5)];
        [p addLineToPoint:CGPointMake(14.5, 7.0)];
        [p moveToPoint:CGPointMake(6.6, 7.0)];
        [p addLineToPoint:CGPointMake(7.6, 19.5)];
        [p addLineToPoint:CGPointMake(16.4, 19.5)];
        [p addLineToPoint:CGPointMake(17.4, 7.0)];
        [p moveToPoint:CGPointMake(10.5, 10.0)];
        [p addLineToPoint:CGPointMake(10.5, 16.5)];
        [p moveToPoint:CGPointMake(13.5, 10.0)];
        [p addLineToPoint:CGPointMake(13.5, 16.5)];
        [p stroke];
    } else if ([kind isEqualToString:@"edit"]) {
        [p moveToPoint:CGPointMake(5.0, 19.0)];
        [p addLineToPoint:CGPointMake(5.6, 15.0)];
        [p addLineToPoint:CGPointMake(15.8, 4.8)];
        [p addLineToPoint:CGPointMake(19.2, 8.2)];
        [p addLineToPoint:CGPointMake(9.0, 18.4)];
        [p closePath];
        [p moveToPoint:CGPointMake(14.2, 6.4)];
        [p addLineToPoint:CGPointMake(17.6, 9.8)];
        [p stroke];
    } else if ([kind isEqualToString:@"pin"]) {
        UIBezierPath *head = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(5.5, 3.0, 13.0, 13.0)];
        head.lineWidth = 1.8;
        [head stroke];
        [p moveToPoint:CGPointMake(8.4, 14.4)];
        [p addLineToPoint:CGPointMake(12.0, 21.0)];
        [p addLineToPoint:CGPointMake(15.6, 14.4)];
        [p stroke];
    } else if ([kind isEqualToString:@"remove"]) {
        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(4.0, 4.0, 16.0, 16.0)];
        ring.lineWidth = 1.6;
        [ring stroke];
        [p moveToPoint:CGPointMake(8.0, 12.0)];
        [p addLineToPoint:CGPointMake(16.0, 12.0)];
        [p stroke];
    } else if ([kind isEqualToString:@"class"]) {
        UIBezierPath *book = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(4.0, 5.0, 16.0, 14.0) cornerRadius:1.8];
        book.lineWidth = 1.7;
        [book stroke];
        [book moveToPoint:CGPointMake(12.0, 5.0)];
        [book addLineToPoint:CGPointMake(12.0, 19.0)];
        [book moveToPoint:CGPointMake(6.5, 9.0)];
        [book addLineToPoint:CGPointMake(9.5, 9.0)];
        [book moveToPoint:CGPointMake(6.5, 12.0)];
        [book addLineToPoint:CGPointMake(9.5, 12.0)];
        [book stroke];
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *SLMgmtRotated(UIImage *image, CGFloat radians) {
    UIGraphicsBeginImageContextWithOptions(image.size, NO, image.scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextTranslateCTM(ctx, image.size.width / 2.0, image.size.height / 2.0);
    CGContextRotateCTM(ctx, radians);
    [image drawInRect:CGRectMake(-image.size.width / 2.0, -image.size.height / 2.0,
                                 image.size.width, image.size.height)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

static UILabel *SLMgmtLabel(UIView *parent, CGRect frame, NSString *text,
                            UIFont *font, UIColor *color) {
    UILabel *l = [[[SLLabel alloc] initWithFrame:frame] autorelease];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.userInteractionEnabled = NO;
    [parent addSubview:l];
    return l;
}

static UIView *SLMgmtCard(UIView *parent, CGRect frame, UIColor *bg) {
    UIView *card = [[[UIView alloc] initWithFrame:frame] autorelease];
    card.backgroundColor = bg;
    card.layer.cornerRadius = 26.0;
    card.layer.masksToBounds = YES;
    [parent addSubview:card];
    return card;
}

static UIButton *SLMgmtCircleButton(UIView *parent, CGRect frame, UIImage *icon,
                                    UIColor *bg, id target, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = frame;
    b.backgroundColor = bg;
    b.layer.cornerRadius = frame.size.width / 2.0;
    [b setImage:icon forState:UIControlStateNormal];
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:b];
    return b;
}

// 安卓 SleepyGlassActionButton：56dp 胶囊，图标 22 + 间距 8 + 文字，整体居中。
static UIButton *SLMgmtPillButton(UIView *parent, CGRect frame, UIColor *bg,
                                  UIImage *icon, NSString *title,
                                  UIColor *textColor) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = frame;
    b.backgroundColor = bg;
    b.layer.cornerRadius = frame.size.height / 2.0;
    [parent addSubview:b];
    UIFont *font = [UIFont boldSystemFontOfSize:16.0];
    CGSize ts = [title sizeWithFont:font];
    CGFloat iconW = icon ? 22.0 : 0.0;
    CGFloat total = iconW + (icon ? 8.0 : 0.0) + ts.width;
    CGFloat x = floorf((frame.size.width - total) / 2.0);
    if (icon) {
        UIImageView *iv = [[[UIImageView alloc] initWithImage:icon] autorelease];
        iv.frame = CGRectMake(x, (frame.size.height - iconW) / 2.0, iconW, iconW);
        iv.userInteractionEnabled = NO;
        [b addSubview:iv];
        x += iconW + 8.0;
    }
    UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(x, 0, ceilf(ts.width) + 2.0, frame.size.height)] autorelease];
    l.text = title;
    l.font = font;
    l.textColor = textColor;
    l.userInteractionEnabled = NO;
    [b addSubview:l];
    return b;
}

// 安卓填充式输入框（surfaceContainerHigh / 圆角 12 / 上标签下值）。
// existing 非空时复用输入框对象，切换折叠/重建布局不会丢正在输入的内容。
static UITextField *SLMgmtFilledField(UIView *parent, CGRect frame, NSString *label,
                                      UITextField *existing, NSString *placeholder,
                                      UIImage *rightIcon, BOOL numeric) {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UIView *box = [[[UIView alloc] initWithFrame:frame] autorelease];
    box.backgroundColor = pal.surfaceContainerHigh;
    box.layer.cornerRadius = 12.0;
    [parent addSubview:box];
    CGFloat textW = frame.size.width - 28.0 - (rightIcon ? 26.0 : 0.0);
    SLMgmtLabel(box, CGRectMake(14.0, 7.0, textW, 14.0), label,
                [UIFont systemFontOfSize:11.0], pal.textSecondary);
    UITextField *tf = existing;
    if (!tf) {
        tf = [[[UITextField alloc] initWithFrame:CGRectZero] autorelease];
        tf.font = [UIFont systemFontOfSize:16.0];
        tf.textColor = pal.textPrimary;
        tf.borderStyle = UITextBorderStyleNone;
        tf.backgroundColor = [UIColor clearColor];
    }
    tf.placeholder = placeholder;
    tf.keyboardType = numeric ? UIKeyboardTypeNumberPad : UIKeyboardTypeDefault;
    tf.frame = CGRectMake(14.0, 22.0, textW, 26.0);
    if (tf.superview) [tf removeFromSuperview];
    [box addSubview:tf];
    if (rightIcon) {
        UIImageView *iv = [[[UIImageView alloc] initWithImage:rightIcon] autorelease];
        iv.frame = CGRectMake(frame.size.width - 14.0 - 20.0, (frame.size.height - 20.0) / 2.0, 20.0, 20.0);
        iv.userInteractionEnabled = NO;
        [box addSubview:iv];
    }
    return tf;
}

static UIColor *SLMgmtErrorTint(SLThemePalette *pal) {
    return pal.isDark ? [UIColor colorWithRed:0.96 green:0.62 blue:0.60 alpha:1.0]
                      : [UIColor colorWithRed:0.72 green:0.09 blue:0.09 alpha:1.0];
}

static UIColor *SLMgmtErrorContainer(SLThemePalette *pal) {
    return pal.isDark ? [UIColor colorWithRed:0.32 green:0.10 blue:0.09 alpha:1.0]
                      : [UIColor colorWithRed:0.98 green:0.87 blue:0.86 alpha:1.0];
}

// 安卓 day_short_N：一…日（课程清单的安排行用）。
static NSString *SLMgmtDayShort(NSInteger day) {
    switch (day) {
        case 1: return SLL(@"一");
        case 2: return SLL(@"二");
        case 3: return SLL(@"三");
        case 4: return SLL(@"四");
        case 5: return SLL(@"五");
        case 6: return SLL(@"六");
        case 7: return SLL(@"日");
        default: return SLL(@"一");
    }
}

// 小号 tonal 按钮（安卓 + 添加一节：secondaryContainer / 圆角 12 / 高 36）。
static UIButton *SLMgmtSmallTonalButton(UIView *parent, CGRect frame, NSString *title) {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = frame;
    b.backgroundColor = pal.secondaryContainer;
    b.layer.cornerRadius = 12.0;
    [b setImage:[SLIcons materialIcon:@"add" color:pal.textPrimary] forState:UIControlStateNormal];
    [b setTitle:[NSString stringWithFormat:@" %@", title] forState:UIControlStateNormal];
    [b setTitleColor:pal.textPrimary forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:12.0];
    [parent addSubview:b];
    return b;
}

// 安卓 TimeSlotEditor 的节次行列表：surfaceContainerLow 容器 + 白色行卡，
// 行内 第N节 / 开始 / 结束 / 红色删除。
static CGFloat SLMgmtSlotRows(UIView *parent, CGFloat x, CGFloat y, CGFloat width,
                              NSArray *slots, id target, SEL tapSel, SEL delSel) {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    NSInteger n = (NSInteger)slots.count;
    if (n <= 0) return 0;
    CGFloat rowH = 60.0;
    CGFloat gap = 10.0;
    CGFloat boxH = gap * 2.0 + n * rowH + (n - 1) * gap;
    UIView *box = [[[UIView alloc] initWithFrame:CGRectMake(x, y, width, boxH)] autorelease];
    box.backgroundColor = pal.surfaceContainerLow;
    box.layer.cornerRadius = 16.0;
    [parent addSubview:box];
    CGFloat rowW = width - gap * 2.0;
    for (NSInteger i = 0; i < n; i++) {
        SLNodeTime *nt = slots[i];
        UIView *row = [[[UIView alloc] initWithFrame:CGRectMake(gap, gap + i * (rowH + gap), rowW, rowH)] autorelease];
        row.backgroundColor = pal.surface;
        row.layer.cornerRadius = 12.0;
        [box addSubview:row];

        SLMgmtLabel(row, CGRectMake(10, 0, 44, rowH),
                    [NSString stringWithFormat:SLL(@"第%ld节"), (long)(i + 1)],
                    [UIFont systemFontOfSize:14.0], pal.textPrimary);

        CGFloat tw = floorf((rowW - 120.0) / 2.0);
        if (tw < 50.0) tw = 50.0;
        NSArray *titles = @[SLL(@"开始"), SLL(@"结束")];
        NSArray *values = @[nt.start ?: @"", nt.end ?: @""];
        for (NSInteger f = 0; f < 2; f++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = CGRectMake(62 + f * (tw + 8.0), 8.0, tw, 44.0);
            b.backgroundColor = pal.surfaceContainerHigh;
            b.layer.cornerRadius = 8.0;
            b.tag = (f == 0 ? 1000 : 2000) + i;
            [b addTarget:target action:tapSel forControlEvents:UIControlEventTouchUpInside];
            UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 5, tw, 13)] autorelease];
            l.text = titles[f];
            l.font = [UIFont systemFontOfSize:10.0];
            l.textColor = pal.textSecondary;
            l.textAlignment = UITextAlignmentCenter;
            l.userInteractionEnabled = NO;
            [b addSubview:l];
            UILabel *v = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 19, tw, 19)] autorelease];
            v.text = values[f];
            v.font = [UIFont systemFontOfSize:14.0];
            v.textColor = pal.textPrimary;
            v.textAlignment = UITextAlignmentCenter;
            v.userInteractionEnabled = NO;
            [b addSubview:v];
            [row addSubview:b];
        }

        UIButton *del = [UIButton buttonWithType:UIButtonTypeCustom];
        del.frame = CGRectMake(rowW - 10.0 - 32.0, 14.0, 32.0, 32.0);
        del.tag = i;
        [del setImage:SLMgmtGlyph(@"remove", SLMgmtErrorTint(pal)) forState:UIControlStateNormal];
        [del addTarget:target action:delSel forControlEvents:UIControlEventTouchUpInside];
        [row addSubview:del];
    }
    return boxH;
}
@interface SLAllTablesViewController () <UIAlertViewDelegate>
@property (nonatomic, retain) NSArray *tables;
@property (nonatomic, retain) UIScrollView *scroll;
@end

@implementation SLAllTablesViewController
- (BOOL)slUsesOwnAndroidHeader { return YES; }
- (void)dealloc { [_tables release]; [_scroll release]; [super dealloc]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"所有课表");
    // 安卓所有课表页是自定义卡片列表：圆形返回 + 大标题，无底栏、无系统表格。
    self.navigationController.navigationBarHidden = YES;
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scroll];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    self.tables = [[SLDatabase shared] allTimeTables];
    [self reloadCards];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // The tab container shows the system bar on every push; this page draws
    // Android's in-content header instead, so hide it again once the
    // navigation transition has finished (otherwise the header doubles).
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scroll.frame = self.view.bounds;
    [self reloadCards];
}

- (CGFloat)slStatusTop {
    return [[UIApplication sharedApplication] statusBarFrame].size.height;
}

- (void)reloadCards {
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - 32.0;
    CGFloat y = [self slStatusTop] + 8.0;

    UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
    back.frame = CGRectMake(12, y, 44, 44);
    back.layer.cornerRadius = 22.0;
    back.backgroundColor = pal.surfaceContainerHigh;
    [back setImage:SLIconImage(@"mat_arrow_back", SLIconColorCurrent) forState:UIControlStateNormal];
    [back addTarget:self action:@selector(slBackTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:back];

    // Android GlassTopAppBar：标题 headlineMedium 28sp/Bold，与 44dp 返回键同一行。
    UILabel *title = [[[SLLabel alloc] initWithFrame:CGRectMake(68, y + 2, cw - 52, 40)] autorelease];
    title.text = SLL(@"所有课表");
    title.font = [UIFont boldSystemFontOfSize:28.0];
    title.textColor = pal.textPrimary;
    [self.scroll addSubview:title];
    y += 44.0 + 16.0;
    // 安卓 LazyColumn 卡片前保留 4dp。
    y += 4.0;

    SLTimeTable *cur = [[SLDatabase shared] defaultTimeTable];
    NSInteger curWk = cur ? [SLDateUtils currentWeekForStartDate:cur.startDate today:[NSDate date]] : 1;
    for (SLTimeTable *t in self.tables) {
        BOOL isCurrent = (t.tableId == cur.tableId);
        // Android titleSmall 14sp/SemiBold、bodySmall 12sp、卡片 26dp 圆角、padding 14dp。
        UIFont *nameFont = [UIFont boldSystemFontOfSize:14.0];
        CGFloat nameH = [t.name sizeWithFont:nameFont
                           constrainedToSize:CGSizeMake(cw - 50.0 - 118.0, 40.0)
                               lineBreakMode:NSLineBreakByTruncatingTail].height;
        nameH = MIN(40.0, MAX(20.0, ceilf(nameH)));
        CGFloat subY = 14.0 + nameH;
        // 安卓：操作按钮 48 高与标题列同一行，导入时间在其下方再让 4dp。
        CGFloat identityH = MAX(nameH + 16.0, 48.0);
        CGFloat createdY = 14.0 + identityH + 4.0;
        CGFloat cardH = (t.createdAt > 0 ? createdY + 16.0 : 14.0 + identityH) + 14.0;
        UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16, y, cw, cardH)] autorelease];
        card.backgroundColor = isCurrent ? pal.primaryContainer : pal.surfaceContainer;
        card.layer.cornerRadius = 26.0;
        card.layer.masksToBounds = YES;

        UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
        hit.frame = card.bounds;
        hit.tag = t.tableId;
        [hit addTarget:self action:@selector(slCardTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:hit];

        UIImageView *mark = [[[UIImageView alloc] initWithFrame:CGRectMake(14, 14, 24, 24)] autorelease];
        mark.image = isCurrent ? [SLIcons materialIcon:@"check_circle" color:pal.primary]
                               : nil;
        if (!isCurrent) {
            mark.layer.cornerRadius = 12.0;
            // Android 非当前课表是实心灰色圆点，不是空环。
            mark.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.28];
        }
        mark.userInteractionEnabled = NO;
        [card addSubview:mark];

        UIColor *titleColor = isCurrent ? pal.onPrimaryContainer : pal.textPrimary;
        UIColor *subColor = isCurrent ? [pal.onPrimaryContainer colorWithAlphaComponent:0.75] : pal.textSecondary;
        UILabel *name = [[[SLLabel alloc] initWithFrame:CGRectMake(50, 14, cw - 50 - 118, nameH)] autorelease];
        name.text = t.name;
        name.font = nameFont;
        name.textColor = titleColor;
        name.numberOfLines = 2;
        name.lineBreakMode = NSLineBreakByTruncatingTail;
        name.userInteractionEnabled = NO;
        [card addSubview:name];

        UILabel *sub = [[[SLLabel alloc] initWithFrame:CGRectMake(50, subY, cw - 50 - 118, 16)] autorelease];
        sub.text = isCurrent ? [NSString stringWithFormat:SLL(@"当前课表 · 第%ld周"), (long)curWk]
                             : [NSString stringWithFormat:SLL(@"开始日期: %@"), t.startDate];
        sub.font = [UIFont systemFontOfSize:12.0];
        sub.textColor = subColor;
        sub.userInteractionEnabled = NO;
        [card addSubview:sub];

        if (t.createdAt > 0) {
            NSDate *d = [NSDate dateWithTimeIntervalSince1970:t.createdAt / 1000.0];
            NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
            [df setDateFormat:@"yyyy-MM-dd HH:mm:ss"];
            // Android：时间戳不参与右侧操作列竞争，从图标列之后横跨整张卡片。
            UILabel *created = [[[SLLabel alloc] initWithFrame:CGRectMake(50, createdY, cw - 50 - 14, 16)] autorelease];
            created.text = [NSString stringWithFormat:SLL(@"导入于 %@"), [df stringFromDate:d]];
            created.font = [UIFont systemFontOfSize:12.0];
            created.textColor = subColor;
            created.userInteractionEnabled = NO;
            [card addSubview:created];
        }

        // Android GlassIconButton: 48dp 白色圆形触控目标，20dp 图标；
        // 当前行图标用 onPrimaryContainer，其余 onSurfaceVariant，间距 8dp。
        UIColor *actionTint = isCurrent ? pal.onPrimaryContainer : pal.textSecondary;
        UIButton *copy = [UIButton buttonWithType:UIButtonTypeCustom];
        copy.frame = CGRectMake(cw - 14.0 - 48.0 - 8.0 - 48.0, 14.0, 48.0, 48.0);
        copy.backgroundColor = pal.surface;
        copy.layer.cornerRadius = 24.0;
        copy.tag = t.tableId;
        [copy setImage:[SLIcons materialIcon:@"content_copy" color:actionTint] forState:UIControlStateNormal];
        [copy addTarget:self action:@selector(slDuplicateTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:copy];

        UIButton *set = [UIButton buttonWithType:UIButtonTypeCustom];
        set.frame = CGRectMake(cw - 14.0 - 48.0, 14.0, 48.0, 48.0);
        set.backgroundColor = pal.surface;
        set.layer.cornerRadius = 24.0;
        set.tag = t.tableId;
        [set setImage:[SLIcons materialIcon:@"settings" color:actionTint] forState:UIControlStateNormal];
        [set addTarget:self action:@selector(slSettingsTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:set];

        [self.scroll addSubview:card];
        y += cardH + 12.0;
    }

    // 安卓 SleepyGlassActionButton(tonal = true)：玻璃白底 + onSurface 文字，
    // 不是主色填充；图标 24，文字与图标间距 8。
    UIButton *create = SLMgmtPillButton(self.scroll, CGRectMake(16, y, cw, 56),
                                        pal.surface,
                                        [SLIcons materialIcon:@"add" color:pal.textPrimary],
                                        SLL(@"新建课表"), pal.textPrimary);
    create.layer.borderWidth = 0.5;
    create.layer.borderColor = pal.surfaceContainerHigh.CGColor;
    [create addTarget:self action:@selector(addTable) forControlEvents:UIControlEventTouchUpInside];
    y += 56.0 + 16.0;
    self.scroll.contentSize = CGSizeMake(w, y);
}

- (void)slBackTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)slCardTapped:(UIButton *)sender {
    [[SLDatabase shared] setDefaultTimeTableId:sender.tag];
    [SLNotificationScheduler rescheduleAll];
    self.tables = [[SLDatabase shared] allTimeTables];
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self reloadCards];
}

- (void)slDuplicateTapped:(UIButton *)sender {
    SLTimeTable *src = nil;
    for (SLTimeTable *t in self.tables) if (t.tableId == sender.tag) { src = t; break; }
    if (!src) return;
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"复制课表")
                                                 message:[NSString stringWithFormat:SLL(@"将「%@」及其全部课程复制为新课表"), src.name]
                                                delegate:self
                                       cancelButtonTitle:SLL(@"取消")
                                       otherButtonTitles:SLL(@"复制"), nil] autorelease];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    av.tag = 9500;
    [av textFieldAtIndex:0].text = [self sl_uniqueBaseName:[src.name stringByAppendingString:SLL(@" 副本")]];
    objc_setAssociatedObject(av, "slDupSrcId", @(src.tableId), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [av show];
}

- (void)slSettingsTapped:(UIButton *)sender {
    for (SLTimeTable *t in self.tables) {
        if (t.tableId == sender.tag) {
            [self.navigationController pushViewController:[[[SLTableEditViewController alloc] initWithTable:t] autorelease] animated:YES];
            return;
        }
    }
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag != 9500 || buttonIndex != 1) return;
    NSNumber *idNum = objc_getAssociatedObject(alertView, "slDupSrcId");
    if (!idNum) return;
    SLTimeTable *src = nil;
    for (SLTimeTable *t in self.tables) if (t.tableId == idNum.longLongValue) { src = t; break; }
    if (!src) return;
    NSString *name = [[alertView textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length == 0) name = [src.name stringByAppendingString:SLL(@" 副本")];
    SLTimeTable *copy = [src copy];
    copy.tableId = 0;
    copy.isDefault = NO;
    copy.name = name;
    long long newId = [[SLDatabase shared] saveTimeTable:copy];
    NSArray *courses = [[SLDatabase shared] coursesForTableId:src.tableId];
    for (SLCourse *c in courses) {
        SLCourse *nc = [c copy];
        nc.courseId = 0;
        nc.tableId = newId;
        [[SLDatabase shared] saveCourse:nc];
    }
    self.tables = [[SLDatabase shared] allTimeTables];
    [self reloadCards];
}

- (void)addTable {
    SLTableEditViewController *vc = [[[SLTableEditViewController alloc] initWithTable:[[[SLTimeTable alloc] init] autorelease]] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (NSString *)sl_uniqueBaseName:(NSString *)base {
    NSArray *tables = [[SLDatabase shared] allTimeTables];
    NSString *name = base;
    NSInteger index = 2;
    BOOL found = YES;
    while (found) {
        found = NO;
        for (SLTimeTable *t in tables) {
            if ([t.name isEqualToString:name]) { found = YES; name = [base stringByAppendingFormat:@" %ld", (long)index++]; break; }
        }
    }
    return name;
}
@end

#pragma mark - SLTableEditViewController

@interface SLTableEditViewController () <UITextFieldDelegate, UIAlertViewDelegate>
@property (nonatomic, retain) SLTimeTable *table;
@property (nonatomic, retain) NSMutableArray *slots;
@property (nonatomic, retain) UITextField *nameField;
@property (nonatomic, retain) UITextField *startDateField;
@property (nonatomic, retain) UITextField *maxWeekField;
@property (nonatomic, retain) UITextField *durationField;
@property (nonatomic, retain) UITextField *countField;
@property (nonatomic, retain) UITextField *startTimeField;
@property (nonatomic, retain) NSArray *periodTables;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, copy) NSString *errorMessage;
@property (nonatomic, assign) BOOL slotsExpanded;
@property (nonatomic, assign) NSInteger slotsMode;
@property (nonatomic, assign) BOOL autoGenerated;
@property (nonatomic, assign) NSInteger pendingEditIndex;
@property (nonatomic, assign) NSInteger pendingEditField;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLTableEditViewController

- (BOOL)slUsesOwnAndroidHeader { return YES; }

- (instancetype)initWithTable:(SLTimeTable *)table {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _table = [[table copy] retain];
        SLTimeTable *src = _table;
        if (table.tableId > 0 && table.periodTableId > 0) {
            SLTimeTable *hydrated = [[SLDatabase shared] hydratedTimeTableWithId:table.tableId];
            if (hydrated) src = hydrated;
        }
        _slots = [[NSMutableArray alloc] initWithArray:[SLTimeTableUtils parseNodes:src.timeJson]];
        if (_slots.count == 0) [_slots addObjectsFromArray:[SLTimeTableUtils timeSlotsForTable:src]];
        _slotsExpanded = YES;
        _slotsMode = 0;
        _pendingEditIndex = -1;
    }
    return self;
}

- (void)dealloc {
    [_table release];
    [_slots release];
    [_nameField release];
    [_startDateField release];
    [_maxWeekField release];
    [_durationField release];
    [_countField release];
    [_startTimeField release];
    [_periodTables release];
    [_scroll release];
    [_errorMessage release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"编辑课表");
    self.periodTables = [[SLDatabase shared] allPeriodTables];
    // UITableViewController 的 self.view 就是 tableView；保留它做底色，自绘 scroll 覆盖其上。
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];

    self.nameField = [self sl_textField:self.table.name];
    self.startDateField = [self sl_textField:self.table.startDate];
    self.maxWeekField = [self sl_textField:[NSString stringWithFormat:@"%ld", (long)self.table.maxWeek]];
    SLNodeTime *first = self.slots.firstObject;
    self.durationField = [self sl_textField:@"45"];
    self.durationField.keyboardType = UIKeyboardTypeNumberPad;
    self.countField = [self sl_textField:[NSString stringWithFormat:@"%ld", (long)MAX(1, (NSInteger)self.slots.count)]];
    self.countField.keyboardType = UIKeyboardTypeNumberPad;
    self.startTimeField = [self sl_textField:(first.start.length > 0 ? first.start : @"08:00")];
}

- (UITextField *)sl_textField:(NSString *)text {
    UITextField *tf = [[[UITextField alloc] initWithFrame:CGRectZero] autorelease];
    tf.text = text;
    tf.delegate = self;
    tf.returnKeyType = UIReturnKeyDone;
    return tf;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    [self rebuild];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scroll.frame = self.view.bounds;
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuild];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField { [textField resignFirstResponder]; return YES; }

- (void)rebuild {
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    self.builtWidth = self.view.bounds.size.width;
    CGFloat cw = w - 32.0;
    CGFloat y = SLMgmtStatusTop() + 8.0;

    SLMgmtCircleButton(self.scroll, CGRectMake(12, y, 44, 44),
                       SLIconImage(@"mat_arrow_back", SLIconColorCurrent),
                       pal.surfaceContainerHigh, self, @selector(slBackTapped));
    SLMgmtLabel(self.scroll, CGRectMake(68, y + 2, cw - 52, 40), SLL(@"编辑课表"),
                [UIFont boldSystemFontOfSize:28.0], pal.textPrimary);
    y += 44.0 + 16.0;

    // 基础信息：安卓 EditTableScreen v1.0.69 只有名称 / 学期开始日期 / 总周数。
    CGFloat fieldH = 56.0;
    CGFloat fieldGap = 12.0;
    CGFloat basicH = 16.0 + 20.0 + 12.0 + 3.0 * fieldH + 2.0 * fieldGap + 16.0;
    UIView *basic = SLMgmtCard(self.scroll, CGRectMake(16, y, cw, basicH), pal.surfaceContainer);
    SLMgmtLabel(basic, CGRectMake(16, 16, cw - 32.0, 20), SLL(@"基础信息"),
                [UIFont boldSystemFontOfSize:14.0], pal.textPrimary);
    CGFloat fy = 48.0;
    self.nameField = SLMgmtFilledField(basic, CGRectMake(16, fy, cw - 32.0, fieldH),
                                       SLL(@"课表名称"), self.nameField, SLL(@"课表名称"), nil, NO);
    fy += fieldH + fieldGap;
    self.startDateField = SLMgmtFilledField(basic, CGRectMake(16, fy, cw - 32.0, fieldH),
                                            SLL(@"学期开始日期"), self.startDateField, @"yyyy-MM-dd",
                                            [SLIcons materialIcon:@"calendar_month" color:pal.textSecondary], NO);
    fy += fieldH + fieldGap;
    self.maxWeekField = SLMgmtFilledField(basic, CGRectMake(16, fy, cw - 32.0, fieldH),
                                          SLL(@"总周数"), self.maxWeekField, @"20", nil, YES);
    y += basicH + 12.0;

    // 作息表（可折叠）：头部 68 + TimeSlotEditor 三页签（手动/自动/作息表）。
    NSInteger n = (NSInteger)self.slots.count;
    CGFloat headH = 68.0;
    CGFloat innerW = cw - 32.0;
    CGFloat rowsH = 20.0 + n * 60.0 + (n > 1 ? (n - 1) * 10.0 : 0.0);
    NSInteger optCount = 1 + (NSInteger)self.periodTables.count;
    NSInteger tabCount = (self.periodTables.count > 0) ? 3 : 2;
    if (self.slotsMode >= tabCount) self.slotsMode = 0;
    CGFloat contentH = 0.0;
    if (self.slotsExpanded) {
        if (self.slotsMode == 2) {
            contentH = 12.0 + 48.0 + 12.0 + optCount * 56.0 + (optCount - 1) * 6.0 + 16.0;
        } else if (self.slotsMode == 1) {
            contentH = 12.0 + 48.0 + 12.0 + 56.0 + 8.0 + 56.0 + 12.0 + 44.0 + 16.0;
        } else {
            contentH = 12.0 + 48.0 + 12.0 + 36.0 + 8.0 + rowsH + 16.0;
        }
    }
    UIView *periodCard = SLMgmtCard(self.scroll, CGRectMake(16, y, cw, headH + contentH),
                                    pal.surfaceContainer);
    SLMgmtLabel(periodCard, CGRectMake(16, 16, innerW - 40.0, 20), SLL(@"作息表"),
                [UIFont boldSystemFontOfSize:14.0], pal.textPrimary);
    SLMgmtLabel(periodCard, CGRectMake(16, 36, innerW - 40.0, 16),
                [NSString stringWithFormat:@"%@ · %@",
                 [NSString stringWithFormat:SLL(@"%ld 节课"), (long)n],
                 self.slotsExpanded ? SLL(@"点击收起") : SLL(@"点击展开")],
                [UIFont systemFontOfSize:12.0], pal.textSecondary);
    UIImageView *chev = [[[UIImageView alloc] initWithImage:
        SLMgmtRotated([SLIcons materialIcon:@"chevron_right" color:pal.textSecondary],
                      self.slotsExpanded ? -M_PI_2 : 0.0)] autorelease];
    chev.frame = CGRectMake(cw - 16.0 - 24.0, 22.0, 24.0, 24.0);
    chev.userInteractionEnabled = NO;
    [periodCard addSubview:chev];
    UIButton *headHit = [UIButton buttonWithType:UIButtonTypeCustom];
    headHit.frame = CGRectMake(0, 0, cw, headH);
    [headHit addTarget:self action:@selector(sl_toggleSlots) forControlEvents:UIControlEventTouchUpInside];
    [periodCard addSubview:headHit];

    if (self.slotsExpanded) {
        CGFloat cy = headH + 12.0;
        // 手动模式 / 自动模式 / 作息表：secondaryContainer 选中胶囊，轨道 surfaceContainerHigh。
        // 安卓 SegmentedSwitcher 的可见轨道 32 高，占用槽位 48 高（顶部对齐）。
        UIView *seg = [[[UIView alloc] initWithFrame:CGRectMake(16, cy, innerW, 32)] autorelease];
        seg.backgroundColor = pal.surfaceContainerHigh;
        seg.layer.cornerRadius = 16.0;
        [periodCard addSubview:seg];
        CGFloat segGap = 4.0;
        CGFloat sw = floorf((innerW - 8.0 - segGap * (tabCount - 1)) / tabCount);
        NSArray *titles = @[SLL(@"手动模式"), SLL(@"自动模式"), SLL(@"作息表")];
        for (NSInteger i = 0; i < tabCount; i++) {
            BOOL selected = (self.slotsMode == i);
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = CGRectMake(4.0 + i * (sw + segGap), 2.0, sw, 28.0);
            b.backgroundColor = selected ? pal.secondaryContainer : [UIColor clearColor];
            b.layer.cornerRadius = 14.0;
            b.tag = i;
            [b addTarget:self action:@selector(sl_modeTapped:) forControlEvents:UIControlEventTouchUpInside];
            [seg addSubview:b];
            UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 0, sw, 28.0)] autorelease];
            l.text = titles[i];
            l.font = selected ? [UIFont boldSystemFontOfSize:14.0] : [UIFont systemFontOfSize:14.0];
            l.textColor = selected ? pal.textPrimary : pal.textSecondary;
            l.textAlignment = UITextAlignmentCenter;
            l.userInteractionEnabled = NO;
            [b addSubview:l];
        }
        cy += 48.0 + 12.0;

        if (self.slotsMode == 2) {
            for (NSInteger i = 0; i < optCount; i++) {
                BOOL selected = NO;
                NSString *name = nil;
                NSString *sub = nil;
                if (i == 0) {
                    selected = (self.table.periodTableId == 0);
                    name = SLL(@"未绑定（使用本表作息）");
                } else {
                    SLPeriodTable *pt = self.periodTables[i - 1];
                    selected = (self.table.periodTableId == pt.periodTableId);
                    name = pt.name;
                    sub = [NSString stringWithFormat:SLL(@"%ld 节/天"), (long)pt.nodesPerDay];
                }
                UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
                b.frame = CGRectMake(16, cy, innerW, 56.0);
                b.backgroundColor = selected ? pal.primaryContainer : pal.surface;
                b.layer.cornerRadius = 12.0;
                b.tag = i;
                [b addTarget:self action:@selector(sl_bindTapped:) forControlEvents:UIControlEventTouchUpInside];
                [periodCard addSubview:b];
                UIColor *nameColor = selected ? pal.onPrimaryContainer : pal.textPrimary;
                SLMgmtLabel(b, CGRectMake(12, sub ? 10.0 : 18.0, innerW - 60.0, 20), name,
                            [UIFont systemFontOfSize:14.0], nameColor);
                if (sub) {
                    SLMgmtLabel(b, CGRectMake(12, 30, innerW - 60.0, 14), sub,
                                [UIFont systemFontOfSize:12.0], pal.textSecondary);
                }
                if (selected) {
                    UIImageView *ck = [[[UIImageView alloc] initWithImage:SLMgmtGlyph(@"check", pal.onPrimaryContainer)] autorelease];
                    ck.frame = CGRectMake(innerW - 12.0 - 18.0, 19.0, 18.0, 18.0);
                    [b addSubview:ck];
                }
                cy += 56.0 + 6.0;
            }
        } else if (self.slotsMode == 1) {
            CGFloat half = floorf((innerW - 8.0) / 2.0);
            self.durationField = SLMgmtFilledField(periodCard, CGRectMake(16, cy, half, 56),
                                                   SLL(@"每节时长"), self.durationField,
                                                   @"45", nil, YES);
            self.countField = SLMgmtFilledField(periodCard, CGRectMake(16 + half + 8.0, cy, half, 56),
                                                SLL(@"总节数"), self.countField,
                                                @"12", nil, YES);
            cy += 56.0 + 8.0;
            self.startTimeField = SLMgmtFilledField(periodCard, CGRectMake(16, cy, innerW, 56),
                                                    SLL(@"第一节开始"), self.startTimeField,
                                                    @"08:00",
                                                    [SLIcons materialIcon:@"schedule" color:pal.textSecondary], NO);
            cy += 56.0 + 12.0;
            UIButton *gen = SLMgmtPillButton(periodCard, CGRectMake(16, cy, innerW, 44),
                pal.surface,
                [SLIcons materialIcon:@"auto_awesome" color:pal.textPrimary],
                SLL(@"生成节次"), pal.textPrimary);
            [gen addTarget:self action:@selector(sl_generateAuto) forControlEvents:UIControlEventTouchUpInside];
            cy += 44.0 + 16.0;
        } else {
            SLMgmtLabel(periodCard, CGRectMake(16, cy + 10, innerW - 140.0, 16),
                        [NSString stringWithFormat:SLL(@"%ld 节课"), (long)n],
                        [UIFont systemFontOfSize:12.0], pal.textSecondary);
            UIButton *add = SLMgmtSmallTonalButton(periodCard,
                CGRectMake(cw - 16.0 - 116.0, cy, 116.0, 36.0), SLL(@"添加一节"));
            add.backgroundColor = pal.surface;
            add.layer.cornerRadius = 18.0;
            [add addTarget:self action:@selector(sl_addSlot) forControlEvents:UIControlEventTouchUpInside];
            cy += 36.0 + 8.0;
            cy += SLMgmtSlotRows(periodCard, 16, cy, innerW, self.slots,
                                 self, @selector(sl_slotTapped:), @selector(sl_slotDeleted:));
            cy += 16.0;
        }
    }
    y += headH + contentH + 12.0;

    UIView *holiday = SLMgmtCard(self.scroll, CGRectMake(16, y, cw, 56), pal.surfaceContainer);
    SLMgmtLabel(holiday, CGRectMake(16, 18, cw - 32.0 - 40.0, 20), SLL(@"节假日与调休"),
                [UIFont systemFontOfSize:14.0], pal.textPrimary);
    UIImageView *hchev = [[[UIImageView alloc] initWithImage:
        [SLIcons materialIcon:@"chevron_right" color:[pal.textSecondary colorWithAlphaComponent:0.55]]] autorelease];
    hchev.frame = CGRectMake(cw - 16.0 - 20.0, 18.0, 20.0, 20.0);
    [holiday addSubview:hchev];
    UIButton *hHit = [UIButton buttonWithType:UIButtonTypeCustom];
    hHit.frame = holiday.bounds;
    [hHit addTarget:self action:@selector(sl_openHoliday) forControlEvents:UIControlEventTouchUpInside];
    [holiday addSubview:hHit];
    y += 56.0 + 12.0;

    if (self.errorMessage.length > 0) {
        SLMgmtLabel(self.scroll, CGRectMake(16, y, cw, 20), self.errorMessage,
                    [UIFont systemFontOfSize:14.0], SLMgmtErrorTint(pal));
        y += 28.0;
    }

    UIButton *save = SLMgmtPillButton(self.scroll, CGRectMake(16, y, cw, 56), pal.primary,
        SLMgmtGlyph(@"check", [UIColor whiteColor]), SLL(@"保存课表设置"), [UIColor whiteColor]);
    [save addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    y += 56.0 + 12.0;

    if (self.table.tableId > 0) {
        UIColor *errFg = SLMgmtErrorTint(pal);
        UIButton *del = SLMgmtPillButton(self.scroll, CGRectMake(16, y, cw, 56),
            SLMgmtErrorContainer(pal), SLMgmtGlyph(@"delete", errFg), SLL(@"删除课表"), errFg);
        [del addTarget:self action:@selector(sl_deleteTapped) forControlEvents:UIControlEventTouchUpInside];
        y += 56.0;
    }
    y += 28.0;
    self.scroll.contentSize = CGSizeMake(w, y);
}

- (void)slBackTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)sl_toggleSlots {
    self.slotsExpanded = !self.slotsExpanded;
    [self rebuild];
}

- (void)sl_modeTapped:(UIButton *)sender {
    self.slotsMode = sender.tag;
    [self rebuild];
}

- (void)sl_addSlot {
    SLNodeTime *last = self.slots.lastObject;
    SLNodeTime *nt = [[[SLNodeTime alloc] init] autorelease];
    nt.node = last ? last.node + 1 : 1;
    if (last) {
        NSInteger endMin = [SLTimeTableUtils parseMinutes:last.end];
        if (endMin >= 0) nt.start = [SLTimeTableUtils formatMinutes:endMin + 10];
    }
    if (nt.start.length == 0) nt.start = @"08:00";
    NSInteger sm = [SLTimeTableUtils parseMinutes:nt.start];
    nt.end = [SLTimeTableUtils formatMinutes:(sm >= 0 ? sm : 480) + 45];
    [self.slots addObject:nt];
    [self rebuild];
}

- (void)sl_slotDeleted:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.slots.count) return;
    [self.slots removeObjectAtIndex:sender.tag];
    for (NSUInteger i = 0; i < self.slots.count; i++) {
        ((SLNodeTime *)self.slots[i]).node = (NSInteger)i + 1;
    }
    [self rebuild];
}

- (void)sl_slotTapped:(UIButton *)sender {
    if (sender.tag >= 2000) [self sl_promptEditRow:sender.tag - 2000 field:1];
    else if (sender.tag >= 1000) [self sl_promptEditRow:sender.tag - 1000 field:0];
}

- (void)sl_bindTapped:(UIButton *)sender {
    if (sender.tag == 0) {
        self.table.periodTableId = 0;
    } else if (sender.tag - 1 < (NSInteger)self.periodTables.count) {
        SLPeriodTable *pt = self.periodTables[sender.tag - 1];
        self.table.periodTableId = pt.periodTableId;
        NSArray *nodes = [SLTimeTableUtils parseNodes:pt.timeJson];
        if (nodes.count > 0) {
            [self.slots removeAllObjects];
            [self.slots addObjectsFromArray:nodes];
        }
    }
    [self rebuild];
}

- (void)sl_generateAuto {
    NSInteger duration = [self.durationField.text integerValue];
    NSInteger count = [self.countField.text integerValue];
    NSInteger start = [SLTimeTableUtils parseMinutes:self.startTimeField.text];
    if (duration <= 0 || duration > 240 || count <= 0 || count > 20 || start < 0 || start >= 1440) {
        self.errorMessage = SLL(@"请填写有效的时长、节数和开始时间");
        [self rebuild];
        return;
    }
    NSMutableArray *rows = [NSMutableArray array];
    NSInteger cursor = start;
    for (NSInteger i = 0; i < count; i++) {
        NSInteger end = cursor + duration;
        if (end > 1439) break;
        SLNodeTime *nt = [[[SLNodeTime alloc] init] autorelease];
        nt.node = i + 1;
        nt.start = [SLTimeTableUtils formatMinutes:cursor];
        nt.end = [SLTimeTableUtils formatMinutes:end];
        [rows addObject:nt];
        cursor = end + 10;
    }
    if (rows.count == 0) {
        self.errorMessage = SLL(@"请填写有效的时长、节数和开始时间");
        [self rebuild];
        return;
    }
    [self.slots removeAllObjects];
    [self.slots addObjectsFromArray:rows];
    self.autoGenerated = YES;
    self.errorMessage = nil;
    [self rebuild];
}

- (void)sl_openHoliday {
    [self.navigationController pushViewController:
        [[[SLHolidaySettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease]
                                       animated:YES];
}

- (void)sl_promptEditRow:(NSInteger)row field:(NSInteger)field {
    if (row < 0 || row >= (NSInteger)self.slots.count) return;
    self.pendingEditIndex = row;
    self.pendingEditField = field;
    SLNodeTime *nt = self.slots[row];
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:(field == 0 ? SLL(@"开始时间") : SLL(@"结束时间"))
                                                 message:[NSString stringWithFormat:SLL(@"第 %ld 节，格式 HH:mm"), (long)nt.node]
                                                delegate:self
                                       cancelButtonTitle:SLL(@"取消")
                                       otherButtonTitles:SLL(@"下一步"), nil] autorelease];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    UITextField *tf = [av textFieldAtIndex:0];
    tf.text = field == 0 ? nt.start : nt.end;
    tf.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    av.tag = 9200;
    [av show];
}

- (void)sl_deleteTapped {
    NSInteger count = [[SLDatabase shared] coursesForTableId:self.table.tableId].count;
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"确认删除")
        message:[NSString stringWithFormat:SLL(@"确定要删除课表「%@」吗？共 %ld 门课程将一并删除，此操作不可撤销。"),
                 self.table.name, (long)count]
        delegate:self cancelButtonTitle:SLL(@"取消") otherButtonTitles:SLL(@"删除"), nil] autorelease];
    av.tag = 9601;
    [av show];
}

- (void)saveTapped {
    [self.view endEditing:YES];
    if (self.slots.count == 0) {
        self.errorMessage = SLL(@"至少保留一节");
        [self rebuild];
        return;
    }
    for (SLNodeTime *nt in self.slots) {
        NSInteger sm = [SLTimeTableUtils parseMinutes:nt.start];
        NSInteger em = [SLTimeTableUtils parseMinutes:nt.end];
        if (sm < 0 || em < 0 || em <= sm) {
            self.errorMessage = SLL(@"作息时间有误，请检查每节的开始和结束时间");
            [self rebuild];
            return;
        }
    }
    self.errorMessage = nil;
    self.table.name = self.nameField.text.length > 0 ? self.nameField.text : SLL(@"我的课表");
    self.table.startDate = [SLDateUtils normalizeStartDate:self.startDateField.text];
    self.table.maxWeek = MAX(1, [self.maxWeekField.text integerValue] ?: 20);
    self.table.nodesPerDay = MAX(1, (NSInteger)self.slots.count);
    self.table.timeJson = [SLTimeTableUtils serializeNodes:self.slots];
    if (self.autoGenerated) self.table.smartConfigJson = @"";
    long long savedId = [[SLDatabase shared] saveTimeTable:self.table];
    self.table.tableId = savedId;
    if (self.table.periodTableId > 0) {
        SLPeriodTable *pt = [[SLDatabase shared] periodTableWithId:self.table.periodTableId];
        if (pt) {
            pt.timeJson = self.table.timeJson;
            pt.nodesPerDay = self.table.nodesPerDay;
            [[SLDatabase shared] savePeriodTable:pt];
        }
    }
    [SLNotificationScheduler rescheduleAll];
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag == 9601) {
        if (buttonIndex != 1) return;
        [[SLDatabase shared] deleteTimeTableWithId:self.table.tableId];
        [SLNotificationScheduler rescheduleAll];
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    if (alertView.tag != 9200 || buttonIndex != 1) {
        self.pendingEditIndex = -1;
        return;
    }
    NSInteger row = self.pendingEditIndex;
    if (row < 0 || row >= (NSInteger)self.slots.count) return;
    NSString *raw = [[[alertView textFieldAtIndex:0] text] stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSInteger mins = [SLTimeTableUtils parseMinutes:raw];
    if (mins < 0) {
        UIAlertView *bad = [[[UIAlertView alloc] initWithTitle:SLL(@"时间格式不对")
                                                      message:SLL(@"请按 HH:mm 输入，例如 08:00")
                                                     delegate:nil cancelButtonTitle:SLL(@"好")
                                            otherButtonTitles:nil] autorelease];
        [bad show];
        self.pendingEditIndex = -1;
        return;
    }
    SLNodeTime *nt = self.slots[row];
    NSString *hhmm = [SLTimeTableUtils formatMinutes:mins];
    if (self.pendingEditField == 0) {
        nt.start = hhmm;
        NSInteger em = [SLTimeTableUtils parseMinutes:nt.end];
        if (em < 0 || em <= mins) nt.end = [SLTimeTableUtils formatMinutes:mins + 45];
        [self rebuild];
        [self sl_promptEditRow:row field:1];
    } else {
        NSInteger sm = [SLTimeTableUtils parseMinutes:nt.start];
        if (sm < 0 || mins <= sm) {
            UIAlertView *bad = [[[UIAlertView alloc] initWithTitle:SLL(@"结束时间必须晚于开始时间")
                                                          message:SLL(@"请重新点击这一节修改")
                                                         delegate:nil cancelButtonTitle:SLL(@"好")
                                                otherButtonTitles:nil] autorelease];
            [bad show];
            self.pendingEditIndex = -1;
            return;
        }
        nt.end = hhmm;
        self.pendingEditIndex = -1;
        [self rebuild];
    }
}

@end

#pragma mark - SLPeriodTablesViewController & SLPeriodTableEditViewController

@interface SLPeriodTablesViewController () <UIAlertViewDelegate>
@property (nonatomic, retain) NSArray *items;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, retain) UIButton *cta;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLPeriodTablesViewController
- (BOOL)slUsesOwnAndroidHeader { return YES; }
- (void)dealloc { [_items release]; [_scroll release]; [super dealloc]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"所有作息表");
    // UITableViewController 的 self.view 就是 tableView，隐藏它会把整页连同
    // 自绘列表一起藏掉（白屏）。保留 tableView 但清空外观，自绘 scroll 覆盖其上。
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    self.items = [[SLDatabase shared] allPeriodTables];
    [self rebuild];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scroll.frame = self.view.bounds;
    [self sl_layoutCta];
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuild];
}

- (void)sl_layoutCta {
    if (!self.cta) return;
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat h = self.view.bounds.size.height;
    self.cta.frame = CGRectMake(16, h - 12.0 - 56.0, w - 32.0, 56.0);
}

- (NSString *)sl_uniquePeriodName:(NSString *)base {
    NSMutableSet *names = [NSMutableSet set];
    for (SLPeriodTable *p in [[SLDatabase shared] allPeriodTables]) [names addObject:p.name ?: @""];
    for (SLTimeTable *t in [[SLDatabase shared] allTimeTables]) [names addObject:t.name ?: @""];
    NSString *name = base;
    NSInteger i = 2;
    while ([names containsObject:name]) name = [base stringByAppendingFormat:@" %ld", (long)i++];
    return name;
}

- (void)rebuild {
    [self.cta removeFromSuperview];
    self.cta = nil;
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    self.builtWidth = self.view.bounds.size.width;
    CGFloat cw = w - 32.0;
    CGFloat y = [[UIApplication sharedApplication] statusBarFrame].size.height + 8.0;

    UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
    back.frame = CGRectMake(12, y, 44, 44);
    back.layer.cornerRadius = 22.0;
    back.backgroundColor = pal.surfaceContainerHigh;
    [back setImage:SLIconImage(@"mat_arrow_back", SLIconColorCurrent) forState:UIControlStateNormal];
    [back addTarget:self action:@selector(slBackTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:back];

    UILabel *title = [[[SLLabel alloc] initWithFrame:CGRectMake(68, y + 2, cw - 68, 40)] autorelease];
    title.text = SLL(@"所有作息表");
    title.font = [UIFont boldSystemFontOfSize:28.0];
    title.textColor = pal.textPrimary;
    [self.scroll addSubview:title];

    // Android PeriodTablesScreen has no top-right action; creating lives in the
    // full-width bottom CTA only.
    y += 44.0 + 16.0;

    for (SLPeriodTable *pt in self.items) {
        NSInteger bound = 0;
        for (SLTimeTable *t in [[SLDatabase shared] allTimeTables]) if (t.periodTableId == pt.periodTableId) bound++;
        UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16, y, cw, 68)] autorelease];
        card.backgroundColor = pal.surfaceContainer;
        card.layer.cornerRadius = 26.0;
        card.layer.masksToBounds = YES;
        [self.scroll addSubview:card];

        UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
        hit.frame = CGRectMake(0, 0, cw - 120, 68);
        hit.tag = pt.periodTableId;
        [hit addTarget:self action:@selector(openPeriodTable:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:hit];

        UILabel *name = [[[SLLabel alloc] initWithFrame:CGRectMake(16, 14, cw - 150, 20)] autorelease];
        name.text = pt.name;
        name.font = [UIFont systemFontOfSize:14.0];
        name.textColor = pal.textPrimary;
        name.userInteractionEnabled = NO;
        [hit addSubview:name];
        UILabel *sub = [[[SLLabel alloc] initWithFrame:CGRectMake(16, 38, cw - 150, 16)] autorelease];
        sub.text = [NSString stringWithFormat:SLL(@"已绑定 %ld 张课表"), (long)bound];
        sub.font = [UIFont systemFontOfSize:12.0];
        sub.textColor = pal.textSecondary;
        sub.userInteractionEnabled = NO;
        [hit addSubview:sub];

        UIButton *edit = [UIButton buttonWithType:UIButtonTypeCustom];
        edit.frame = CGRectMake(cw - 14 - 48 - 8 - 48, 10, 48, 48);
        edit.backgroundColor = pal.surface;
        edit.layer.cornerRadius = 24.0;
        edit.tag = pt.periodTableId;
        [edit setImage:SLMgmtGlyph(@"edit", pal.textSecondary) forState:UIControlStateNormal];
        [edit addTarget:self action:@selector(openPeriodTable:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:edit];

        UIButton *copy = [UIButton buttonWithType:UIButtonTypeCustom];
        copy.frame = CGRectMake(cw - 14 - 48, 10, 48, 48);
        copy.backgroundColor = pal.surface;
        copy.layer.cornerRadius = 24.0;
        copy.tag = pt.periodTableId;
        [copy setImage:[SLIcons materialIcon:@"content_copy" color:pal.textSecondary] forState:UIControlStateNormal];
        [copy addTarget:self action:@selector(copyPeriodTable:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:copy];
        y += 68.0 + 12.0;
    }

    // 安卓把 CTA 固定在底部（navigationBarsPadding + 12），不随列表滚动。
    self.cta = SLMgmtPillButton(self.view, CGRectMake(16, 0, cw, 56), pal.primary,
                                SLIconImage(@"mat_add", SLIconColorWhite),
                                SLL(@"新建作息表"), [UIColor whiteColor]);
    [self.cta addTarget:self action:@selector(addPT) forControlEvents:UIControlEventTouchUpInside];
    [self sl_layoutCta];
    y += 56.0 + 40.0;
    self.scroll.contentSize = CGSizeMake(w, y);
}

- (void)addPT {
    SLPeriodTable *pt = [[[SLPeriodTable alloc] init] autorelease];
    pt.name = [self sl_uniquePeriodName:SLL(@"新作息表")];
    pt.nodesPerDay = 12;
    pt.timeJson = [SLTimeTableUtils defaultTimeJson];
    SLPeriodTableEditViewController *vc = [[[SLPeriodTableEditViewController alloc] initWithPeriodTable:pt] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)slBackTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)openPeriodTable:(UIButton *)sender {
    SLPeriodTable *pt = [[SLDatabase shared] periodTableWithId:sender.tag];
    if (!pt) return;
    SLPeriodTableEditViewController *vc = [[[SLPeriodTableEditViewController alloc] initWithPeriodTable:pt] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)copyPeriodTable:(UIButton *)sender {
    SLPeriodTable *src = [[SLDatabase shared] periodTableWithId:sender.tag];
    if (!src) return;
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"复制作息表")
                                                 message:[NSString stringWithFormat:SLL(@"将「%@」复制为新作息表"), src.name]
                                                delegate:self
                                       cancelButtonTitle:SLL(@"取消")
                                       otherButtonTitles:SLL(@"复制"), nil] autorelease];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    av.tag = 9502;
    [av textFieldAtIndex:0].text = [self sl_uniquePeriodName:[src.name stringByAppendingString:SLL(@" 副本")]];
    objc_setAssociatedObject(av, "slPtCopyId", @(src.periodTableId), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag != 9502 || buttonIndex != 1) return;
    NSNumber *idNum = objc_getAssociatedObject(alertView, "slPtCopyId");
    if (!idNum) return;
    SLPeriodTable *src = [[SLDatabase shared] periodTableWithId:idNum.longLongValue];
    if (!src) return;
    NSString *name = [[alertView textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length == 0) name = [src.name stringByAppendingString:SLL(@" 副本")];
    if (![[self sl_uniquePeriodName:name] isEqualToString:name]) {
        UIAlertView *dup = [[[UIAlertView alloc] initWithTitle:SLL(@"名称已存在")
                                                       message:SLL(@"课表或作息表已经有这个名称，请换一个。")
                                                      delegate:nil cancelButtonTitle:SLL(@"知道了") otherButtonTitles:nil] autorelease];
        [dup show];
        return;
    }
    SLPeriodTable *copy = [[[SLPeriodTable alloc] init] autorelease];
    copy.name = name;
    copy.nodesPerDay = src.nodesPerDay;
    copy.timeJson = src.timeJson;
    copy.smartConfigJson = src.smartConfigJson;
    [[SLDatabase shared] savePeriodTable:copy];
    self.items = [[SLDatabase shared] allPeriodTables];
    [self rebuild];
}
@end

@interface SLPeriodTableEditViewController () <UITextFieldDelegate, UIAlertViewDelegate>
@property (nonatomic, retain) SLPeriodTable *pt;
@property (nonatomic, retain) UITextField *nameField;
@property (nonatomic, retain) UITextField *durationField;
@property (nonatomic, retain) UITextField *countField;
@property (nonatomic, retain) UITextField *startTimeField;
@property (nonatomic, retain) NSMutableArray *slots;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, copy) NSString *errorMessage;
@property (nonatomic, assign) BOOL slotsExpanded;
@property (nonatomic, assign) BOOL autoMode;
@property (nonatomic, assign) BOOL autoGenerated;
@property (nonatomic, assign) NSInteger pendingEditIndex;
@property (nonatomic, assign) NSInteger pendingEditField;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLPeriodTableEditViewController
- (BOOL)slUsesOwnAndroidHeader { return YES; }

- (instancetype)initWithPeriodTable:(SLPeriodTable *)pt {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _pt = [pt retain];
        _slots = [[NSMutableArray alloc] initWithArray:[SLTimeTableUtils parseNodes:pt.timeJson]];
        if (_slots.count == 0) {
            [_slots addObjectsFromArray:[SLTimeTableUtils parseNodes:[SLTimeTableUtils defaultTimeJson]]];
        }
        _slotsExpanded = YES;
        _pendingEditIndex = -1;
    }
    return self;
}

- (void)dealloc {
    [_pt release];
    [_nameField release];
    [_durationField release];
    [_countField release];
    [_startTimeField release];
    [_slots release];
    [_scroll release];
    [_errorMessage release];
    [super dealloc];
}

- (UITextField *)sl_textField:(NSString *)text numeric:(BOOL)numeric {
    UITextField *tf = [[[UITextField alloc] initWithFrame:CGRectZero] autorelease];
    tf.text = text;
    tf.delegate = self;
    tf.returnKeyType = UIReturnKeyDone;
    tf.keyboardType = numeric ? UIKeyboardTypeNumberPad : UIKeyboardTypeNumbersAndPunctuation;
    return tf;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"作息表");
    // UITableViewController 的 self.view 就是 tableView；保留底色，自绘 scroll 覆盖其上。
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];

    self.nameField = [self sl_textField:self.pt.name numeric:NO];
    SLNodeTime *first = self.slots.firstObject;
    self.durationField = [self sl_textField:@"45" numeric:YES];
    self.countField = [self sl_textField:[NSString stringWithFormat:@"%ld", (long)MAX(1, (NSInteger)self.slots.count)] numeric:YES];
    self.startTimeField = [self sl_textField:(first.start.length > 0 ? first.start : @"08:00") numeric:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    [self rebuild];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scroll.frame = self.view.bounds;
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuild];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField { [textField resignFirstResponder]; return YES; }

- (void)rebuild {
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    self.builtWidth = self.view.bounds.size.width;
    CGFloat cw = w - 32.0;
    CGFloat y = SLMgmtStatusTop() + 8.0;

    SLMgmtCircleButton(self.scroll, CGRectMake(12, y, 44, 44),
                       SLIconImage(@"mat_arrow_back", SLIconColorCurrent),
                       pal.surfaceContainerHigh, self, @selector(slBackTapped));
    SLMgmtLabel(self.scroll, CGRectMake(68, y + 2, cw - 52, 40), SLL(@"作息表"),
                [UIFont boldSystemFontOfSize:28.0], pal.textPrimary);

    // Android 顶栏右侧：分享 + 复制（44dp 白色圆，间距 8）。
    SLMgmtCircleButton(self.scroll,
        CGRectMake(w - 12.0 - 44.0 - 8.0 - 44.0, y, 44, 44),
        [SLIcons materialIcon:@"share" color:pal.textPrimary],
        pal.surfaceContainerHigh, self, @selector(sl_shareTapped));
    SLMgmtCircleButton(self.scroll, CGRectMake(w - 12.0 - 44.0, y, 44, 44),
                       [SLIcons materialIcon:@"content_copy" color:pal.textPrimary],
                       pal.surfaceContainerHigh, self, @selector(sl_copyTapped));
    y += 44.0 + 16.0;

    // 名称卡：26 圆角 surfaceContainer + padding 16 的填充字段。
    UIView *nameCard = SLMgmtCard(self.scroll, CGRectMake(16, y, cw, 88), pal.surfaceContainer);
    self.nameField = SLMgmtFilledField(nameCard, CGRectMake(16, 16, cw - 32.0, 56),
                                       SLL(@"作息表名称"), self.nameField,
                                       SLL(@"作息表名称"), nil, NO);
    y += 88.0 + 12.0;

    NSInteger n = (NSInteger)self.slots.count;
    CGFloat headH = 68.0;
    CGFloat innerW = cw - 32.0;
    CGFloat rowsH = n > 0 ? 20.0 + n * 60.0 + (n - 1) * 10.0 : 0.0;
    CGFloat contentH = 0.0;
    if (self.slotsExpanded) {
        contentH = self.autoMode ? (12.0 + 48.0 + 12.0 + 56.0 + 8.0 + 56.0 + 12.0 + 44.0 + 16.0)
                                 : (12.0 + 48.0 + 12.0 + 36.0 + 8.0 + rowsH + 16.0);
    }
    UIView *periodCard = SLMgmtCard(self.scroll, CGRectMake(16, y, cw, headH + contentH),
                                    pal.surfaceContainer);
    SLMgmtLabel(periodCard, CGRectMake(16, 16, innerW - 40.0, 20), SLL(@"作息表"),
                [UIFont boldSystemFontOfSize:14.0], pal.textPrimary);
    SLMgmtLabel(periodCard, CGRectMake(16, 36, innerW - 40.0, 16),
                [NSString stringWithFormat:@"%@ · %@",
                 [NSString stringWithFormat:SLL(@"%ld 节课"), (long)n],
                 self.slotsExpanded ? SLL(@"点击收起") : SLL(@"点击展开")],
                [UIFont systemFontOfSize:12.0], pal.textSecondary);
    UIImageView *chev = [[[UIImageView alloc] initWithImage:
        SLMgmtRotated([SLIcons materialIcon:@"chevron_right" color:pal.textSecondary],
                      self.slotsExpanded ? -M_PI_2 : 0.0)] autorelease];
    chev.frame = CGRectMake(cw - 16.0 - 24.0, 22.0, 24.0, 24.0);
    chev.userInteractionEnabled = NO;
    [periodCard addSubview:chev];
    UIButton *headHit = [UIButton buttonWithType:UIButtonTypeCustom];
    headHit.frame = CGRectMake(0, 0, cw, headH);
    [headHit addTarget:self action:@selector(sl_toggleSlots) forControlEvents:UIControlEventTouchUpInside];
    [periodCard addSubview:headHit];

    if (self.slotsExpanded) {
        CGFloat cy = headH + 12.0;
        // 手动模式 / 自动模式：secondaryContainer 选中胶囊，轨道 surfaceContainerHigh。
        // 安卓 SegmentedSwitcher 的可见轨道 32 高，占用槽位 48 高（顶部对齐）。
        UIView *seg = [[[UIView alloc] initWithFrame:CGRectMake(16, cy, innerW, 32)] autorelease];
        seg.backgroundColor = pal.surfaceContainerHigh;
        seg.layer.cornerRadius = 16.0;
        [periodCard addSubview:seg];
        CGFloat sw = floorf((innerW - 12.0) / 2.0);
        NSArray *titles = @[SLL(@"手动模式"), SLL(@"自动模式")];
        for (NSInteger i = 0; i < 2; i++) {
            BOOL selected = (i == 0) ? !self.autoMode : self.autoMode;
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = CGRectMake(4.0 + i * (sw + 4.0), 2.0, sw, 28.0);
            b.backgroundColor = selected ? pal.secondaryContainer : [UIColor clearColor];
            b.layer.cornerRadius = 14.0;
            b.tag = i;
            [b addTarget:self action:@selector(sl_modeTapped:) forControlEvents:UIControlEventTouchUpInside];
            [seg addSubview:b];
            UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 0, sw, 28.0)] autorelease];
            l.text = titles[i];
            l.font = selected ? [UIFont boldSystemFontOfSize:14.0] : [UIFont systemFontOfSize:14.0];
            l.textColor = selected ? pal.textPrimary : pal.textSecondary;
            l.textAlignment = UITextAlignmentCenter;
            l.userInteractionEnabled = NO;
            [b addSubview:l];
        }
        cy += 48.0 + 12.0;

        if (!self.autoMode) {
            SLMgmtLabel(periodCard, CGRectMake(16, cy + 10, 120, 16),
                        [NSString stringWithFormat:SLL(@"%ld 节课"), (long)n],
                        [UIFont systemFontOfSize:12.0], pal.textSecondary);
            UIButton *add = SLMgmtSmallTonalButton(periodCard,
                CGRectMake(cw - 16.0 - 116.0, cy, 116.0, 36.0), SLL(@"添加一节"));
            add.backgroundColor = pal.surface;
            add.layer.cornerRadius = 18.0;
            [add addTarget:self action:@selector(sl_addSlot) forControlEvents:UIControlEventTouchUpInside];
            cy += 36.0 + 8.0;
            cy += SLMgmtSlotRows(periodCard, 16, cy, innerW, self.slots,
                                 self, @selector(sl_slotTapped:), @selector(sl_slotDeleted:));
            cy += 16.0;
        } else {
            CGFloat half = floorf((innerW - 8.0) / 2.0);
            self.durationField = SLMgmtFilledField(periodCard, CGRectMake(16, cy, half, 56),
                                                   SLL(@"每节时长"), self.durationField,
                                                   @"45", nil, YES);
            self.countField = SLMgmtFilledField(periodCard, CGRectMake(16 + half + 8.0, cy, half, 56),
                                                SLL(@"总节数"), self.countField,
                                                @"12", nil, YES);
            cy += 56.0 + 8.0;
            self.startTimeField = SLMgmtFilledField(periodCard, CGRectMake(16, cy, innerW, 56),
                                                    SLL(@"第一节开始"), self.startTimeField,
                                                    @"08:00",
                                                    [SLIcons materialIcon:@"schedule" color:pal.textSecondary], NO);
            cy += 56.0 + 12.0;
            UIButton *gen = SLMgmtPillButton(periodCard, CGRectMake(16, cy, innerW, 44),
                pal.surface,
                [SLIcons materialIcon:@"auto_awesome" color:pal.textPrimary],
                SLL(@"生成节次"), pal.textPrimary);
            [gen addTarget:self action:@selector(sl_generateAuto) forControlEvents:UIControlEventTouchUpInside];
            cy += 44.0 + 16.0;
        }
    }
    y += headH + contentH + 12.0;

    if (self.errorMessage.length > 0) {
        SLMgmtLabel(self.scroll, CGRectMake(16, y, cw, 20), self.errorMessage,
                    [UIFont systemFontOfSize:14.0], SLMgmtErrorTint(pal));
        y += 28.0;
    }

    UIButton *save = SLMgmtPillButton(self.scroll, CGRectMake(16, y, cw, 56), pal.primary,
        SLMgmtGlyph(@"check", [UIColor whiteColor]), SLL(@"保存课表设置"), [UIColor whiteColor]);
    [save addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    y += 56.0 + 12.0;

    if (self.pt.periodTableId > 0) {
        UIColor *errFg = SLMgmtErrorTint(pal);
        UIButton *del = SLMgmtPillButton(self.scroll, CGRectMake(16, y, cw, 56),
            SLMgmtErrorContainer(pal), SLMgmtGlyph(@"delete", errFg), SLL(@"删除作息表"), errFg);
        [del addTarget:self action:@selector(sl_deleteTapped) forControlEvents:UIControlEventTouchUpInside];
        y += 56.0;
    }
    y += 28.0;
    self.scroll.contentSize = CGSizeMake(w, y);
}

- (void)slBackTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)sl_toggleSlots {
    self.slotsExpanded = !self.slotsExpanded;
    [self rebuild];
}

- (void)sl_modeTapped:(UIButton *)sender {
    self.autoMode = (sender.tag == 1);
    [self rebuild];
}

- (void)sl_addSlot {
    SLNodeTime *last = self.slots.lastObject;
    SLNodeTime *nt = [[[SLNodeTime alloc] init] autorelease];
    nt.node = last ? last.node + 1 : 1;
    if (last) {
        NSInteger endMin = [SLTimeTableUtils parseMinutes:last.end];
        if (endMin >= 0) nt.start = [SLTimeTableUtils formatMinutes:endMin + 10];
    }
    if (nt.start.length == 0) nt.start = @"08:00";
    NSInteger sm = [SLTimeTableUtils parseMinutes:nt.start];
    nt.end = [SLTimeTableUtils formatMinutes:(sm >= 0 ? sm : 480) + 45];
    [self.slots addObject:nt];
    [self rebuild];
}

- (void)sl_slotDeleted:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.slots.count) return;
    [self.slots removeObjectAtIndex:sender.tag];
    for (NSUInteger i = 0; i < self.slots.count; i++) {
        ((SLNodeTime *)self.slots[i]).node = (NSInteger)i + 1;
    }
    [self rebuild];
}

- (void)sl_slotTapped:(UIButton *)sender {
    if (sender.tag >= 2000) [self promptEditRow:sender.tag - 2000 field:1];
    else if (sender.tag >= 1000) [self promptEditRow:sender.tag - 1000 field:0];
}

- (void)sl_generateAuto {
    NSInteger duration = [self.durationField.text integerValue];
    NSInteger count = [self.countField.text integerValue];
    NSInteger start = [SLTimeTableUtils parseMinutes:self.startTimeField.text];
    if (duration <= 0 || duration > 240 || count <= 0 || count > 20 || start < 0 || start >= 1440) {
        self.errorMessage = SLL(@"请填写有效的时长、节数和开始时间");
        [self rebuild];
        return;
    }
    NSMutableArray *rows = [NSMutableArray array];
    NSInteger cursor = start;
    for (NSInteger i = 0; i < count; i++) {
        NSInteger end = cursor + duration;
        if (end > 1439) break;
        SLNodeTime *nt = [[[SLNodeTime alloc] init] autorelease];
        nt.node = i + 1;
        nt.start = [SLTimeTableUtils formatMinutes:cursor];
        nt.end = [SLTimeTableUtils formatMinutes:end];
        [rows addObject:nt];
        cursor = end + 10;
    }
    if (rows.count == 0) {
        self.errorMessage = SLL(@"请填写有效的时长、节数和开始时间");
        [self rebuild];
        return;
    }
    [self.slots removeAllObjects];
    [self.slots addObjectsFromArray:rows];
    self.autoGenerated = YES;
    self.errorMessage = nil;
    [self rebuild];
}

- (void)sl_shareTapped {
    SLPeriodTable *tmp = [[[SLPeriodTable alloc] init] autorelease];
    tmp.name = self.nameField.text.length > 0 ? self.nameField.text : self.pt.name;
    tmp.nodesPerDay = MAX(1, (NSInteger)self.slots.count);
    tmp.timeJson = [SLTimeTableUtils serializeNodes:self.slots];
    NSString *text = [SLScheduleExporter exportPeriodShareText:tmp];
    UIActivityViewController *act = [[[UIActivityViewController alloc]
        initWithActivityItems:@[text] applicationActivities:nil] autorelease];
    [self presentViewController:act animated:YES completion:nil];
}

- (NSString *)sl_uniqueCopyName:(NSString *)base {
    NSMutableSet *used = [NSMutableSet set];
    for (SLPeriodTable *p in [[SLDatabase shared] allPeriodTables]) [used addObject:(p.name ?: @"")];
    for (SLTimeTable *t in [[SLDatabase shared] allTimeTables]) [used addObject:(t.name ?: @"")];
    NSString *candidate = [base stringByAppendingString:SLL(@" 副本")];
    NSInteger i = 2;
    while ([used containsObject:candidate]) {
        candidate = [base stringByAppendingFormat:SLL(@" 副本 %ld"), (long)i++];
    }
    return candidate;
}

- (BOOL)sl_nameTaken:(NSString *)name excludingPeriodId:(long long)pid {
    for (SLPeriodTable *p in [[SLDatabase shared] allPeriodTables]) {
        if (p.periodTableId != pid && [p.name isEqualToString:name]) return YES;
    }
    for (SLTimeTable *t in [[SLDatabase shared] allTimeTables]) {
        if ([t.name isEqualToString:name]) return YES;
    }
    return NO;
}

// 安卓 updateSharedPeriodPreservingEdgeCourses：作息表保存/删除前把内容同步进绑定课表，
// 解绑或删除后这些课表仍沿用相同的内置作息。
- (void)sl_syncBoundTables {
    NSString *json = [SLTimeTableUtils serializeNodes:self.slots];
    NSInteger nodes = MAX(1, (NSInteger)self.slots.count);
    for (SLTimeTable *t in [[SLDatabase shared] allTimeTables]) {
        if (t.periodTableId != self.pt.periodTableId || t.periodTableId <= 0) continue;
        t.timeJson = json;
        t.nodesPerDay = nodes;
        [[SLDatabase shared] saveTimeTable:t];
    }
}

- (void)sl_copyTapped {
    if (self.pt.periodTableId <= 0) {
        UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"复制作息表")
            message:SLL(@"请先保存作息表后再复制")
            delegate:nil cancelButtonTitle:SLL(@"知道了") otherButtonTitles:nil] autorelease];
        [av show];
        return;
    }
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"复制作息表")
        message:[NSString stringWithFormat:SLL(@"将「%@」复制为新作息表"), self.pt.name]
        delegate:self cancelButtonTitle:SLL(@"取消") otherButtonTitles:SLL(@"复制"), nil] autorelease];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    av.tag = 9503;
    [av textFieldAtIndex:0].text = [self sl_uniqueCopyName:self.pt.name];
    [av show];
}

- (void)sl_deleteTapped {
    if ([[SLDatabase shared] allPeriodTables].count <= 1) {
        UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"删除作息表")
            message:SLL(@"至少保留一张作息表")
            delegate:nil cancelButtonTitle:SLL(@"知道了") otherButtonTitles:nil] autorelease];
        [av show];
        return;
    }
    NSInteger bound = 0;
    for (SLTimeTable *t in [[SLDatabase shared] allTimeTables]) {
        if (t.periodTableId == self.pt.periodTableId) bound++;
    }
    NSMutableString *msg = [NSMutableString stringWithFormat:
        SLL(@"确定要删除作息表「%@」吗？"), self.pt.name];
    if (bound > 0) {
        [msg appendFormat:@"\n\n%@", [NSString stringWithFormat:
            SLL(@"该作息表仍被 %ld 张课表绑定，删除后课表将使用相同的内置作息表"), (long)bound]];
    }
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"删除作息表")
        message:msg delegate:self cancelButtonTitle:SLL(@"取消")
        otherButtonTitles:SLL(@"删除"), nil] autorelease];
    av.tag = 9603;
    [av show];
}

- (void)saveTapped {
    [self.view endEditing:YES];
    if (self.slots.count == 0) {
        self.errorMessage = SLL(@"至少保留一节");
        [self rebuild];
        return;
    }
    NSArray *sorted = [self.slots sortedArrayUsingComparator:^NSComparisonResult(SLNodeTime *a, SLNodeTime *b) {
        if (a.node < b.node) return NSOrderedAscending;
        if (a.node > b.node) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSInteger prevEnd = -1;
    for (SLNodeTime *nt in sorted) {
        NSInteger sm = [SLTimeTableUtils parseMinutes:nt.start];
        NSInteger em = [SLTimeTableUtils parseMinutes:nt.end];
        if (sm < 0 || em < 0 || em <= sm || (prevEnd >= 0 && sm < prevEnd)) {
            self.errorMessage = SLL(@"作息时间有误，请检查每节的开始和结束时间");
            [self rebuild];
            return;
        }
        prevEnd = em;
    }
    NSString *name = [self.nameField.text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length == 0) name = self.pt.name;
    if (name.length == 0) name = SLL(@"默认作息");
    if ([self sl_nameTaken:name excludingPeriodId:self.pt.periodTableId]) {
        self.errorMessage = SLL(@"该名称已被其他课表或作息表使用");
        [self rebuild];
        return;
    }
    self.errorMessage = nil;
    self.pt.name = name;
    self.pt.nodesPerDay = MAX(1, (NSInteger)self.slots.count);
    self.pt.timeJson = [SLTimeTableUtils serializeNodes:self.slots];
    if (self.autoGenerated) self.pt.smartConfigJson = @"";
    [[SLDatabase shared] savePeriodTable:self.pt];
    [self sl_syncBoundTables];
    [SLNotificationScheduler rescheduleAll];
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)promptEditRow:(NSInteger)row field:(NSInteger)field {
    if (row < 0 || row >= (NSInteger)self.slots.count) return;
    self.pendingEditIndex = row;
    self.pendingEditField = field;
    SLNodeTime *nt = self.slots[row];
    NSString *title = field == 0 ? SLL(@"开始时间") : SLL(@"结束时间");
    NSString *cur = field == 0 ? nt.start : nt.end;
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:title
                                                 message:[NSString stringWithFormat:SLL(@"第 %ld 节，格式 HH:mm"), (long)nt.node]
                                                delegate:self
                                       cancelButtonTitle:SLL(@"取消")
                                       otherButtonTitles:SLL(@"下一步"), nil] autorelease];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    UITextField *tf = [av textFieldAtIndex:0];
    tf.text = cur;
    tf.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    av.tag = 9200;
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag == 9503) {
        if (buttonIndex != 1) return;
        NSString *name = [[[alertView textFieldAtIndex:0] text] stringByTrimmingCharactersInSet:
                          [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) name = [self.pt.name stringByAppendingString:SLL(@" 副本")];
        if ([self sl_nameTaken:name excludingPeriodId:0]) {
            UIAlertView *dup = [[[UIAlertView alloc] initWithTitle:SLL(@"名称已存在")
                message:SLL(@"课表或作息表已经有这个名称，请换一个。")
                delegate:nil cancelButtonTitle:SLL(@"知道了") otherButtonTitles:nil] autorelease];
            [dup show];
            return;
        }
        SLPeriodTable *copy = [[[SLPeriodTable alloc] init] autorelease];
        copy.name = name;
        copy.nodesPerDay = MAX(1, (NSInteger)self.slots.count);
        copy.timeJson = [SLTimeTableUtils serializeNodes:self.slots];
        copy.smartConfigJson = self.autoGenerated ? @"" : self.pt.smartConfigJson;
        [[SLDatabase shared] savePeriodTable:copy];
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    if (alertView.tag == 9603) {
        if (buttonIndex != 1) return;
        [self sl_syncBoundTables];
        [[SLDatabase shared] deletePeriodTableWithId:self.pt.periodTableId];
        [SLNotificationScheduler rescheduleAll];
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    if (alertView.tag != 9200 || buttonIndex != 1) {
        self.pendingEditIndex = -1;
        return;
    }
    NSInteger row = self.pendingEditIndex;
    if (row < 0 || row >= (NSInteger)self.slots.count) return;
    NSString *raw = [[[alertView textFieldAtIndex:0] text] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSInteger mins = [SLTimeTableUtils parseMinutes:raw];
    if (mins < 0) {
        UIAlertView *bad = [[[UIAlertView alloc] initWithTitle:SLL(@"时间格式不对")
                                                      message:SLL(@"请按 HH:mm 输入，例如 08:00")
                                                     delegate:nil cancelButtonTitle:SLL(@"好")
                                            otherButtonTitles:nil] autorelease];
        [bad show];
        self.pendingEditIndex = -1;
        return;
    }
    SLNodeTime *nt = self.slots[row];
    NSString *hhmm = [SLTimeTableUtils formatMinutes:mins];
    if (self.pendingEditField == 0) {
        nt.start = hhmm;
        NSInteger em = [SLTimeTableUtils parseMinutes:nt.end];
        if (em < 0 || em <= mins) nt.end = [SLTimeTableUtils formatMinutes:mins + 45];
        [self rebuild];
        [self promptEditRow:row field:1];
    } else {
        NSInteger sm = [SLTimeTableUtils parseMinutes:nt.start];
        if (sm < 0 || mins <= sm) {
            UIAlertView *bad = [[[UIAlertView alloc] initWithTitle:SLL(@"结束时间必须晚于开始时间")
                                                          message:SLL(@"请重新点击这一节修改")
                                                         delegate:nil cancelButtonTitle:SLL(@"好")
                                                otherButtonTitles:nil] autorelease];
            [bad show];
            self.pendingEditIndex = -1;
            return;
        }
        nt.end = hhmm;
        self.pendingEditIndex = -1;
        [self rebuild];
    }
}
@end

#pragma mark - SLCourseListViewController

@interface SLCourseListViewController () <UIAlertViewDelegate>
@property (nonatomic, retain) SLTimeTable *activeTable;
@property (nonatomic, retain) NSArray *allCourses;
@property (nonatomic, retain) NSArray *groups;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLCourseListViewController
- (BOOL)slUsesOwnAndroidHeader { return YES; }
- (void)dealloc {
    [_activeTable release];
    [_allCourses release];
    [_groups release];
    [_scroll release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"课程清单");
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    [self sl_reload];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scroll.frame = self.view.bounds;
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuild];
}

- (void)sl_reload {
    self.activeTable = [[SLDatabase shared] defaultTimeTable];
    self.allCourses = self.activeTable ? [[SLDatabase shared] coursesForTableId:self.activeTable.tableId] : @[];
    [self sl_buildGroups];
    [self rebuild];
}

- (void)sl_buildGroups {
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (SLCourse *c in self.allCourses) {
        NSString *name = [(c.courseName ?: @"") stringByTrimmingCharactersInSet:
                          [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) name = c.groupId ?: @"";
        NSMutableArray *rows = [map objectForKey:name];
        if (!rows) {
            rows = [NSMutableArray array];
            [map setObject:rows forKey:name];
        }
        [rows addObject:c];
    }
    NSArray *names = [[map allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    NSMutableArray *groups = [NSMutableArray array];
    for (NSString *name in names) [groups addObject:[map objectForKey:name]];
    self.groups = groups;
}

- (NSString *)sl_nodeTextForCourse:(SLCourse *)c {
    if (c.ownTime && c.startTime.length > 0 && c.endTime.length > 0) {
        return [NSString stringWithFormat:@"%@-%@", c.startTime, c.endTime];
    }
    NSInteger lastNode = c.startNode + MAX(1, c.step) - 1;
    return [NSString stringWithFormat:SLL(@"%ld-%ld节"), (long)c.startNode, (long)lastNode];
}

- (void)rebuild {
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    self.builtWidth = self.view.bounds.size.width;
    CGFloat cw = w - 32.0;
    CGFloat y = SLMgmtStatusTop() + 8.0;

    SLMgmtCircleButton(self.scroll, CGRectMake(12, y, 44, 44),
                       SLIconImage(@"mat_arrow_back", SLIconColorCurrent),
                       pal.surfaceContainerHigh, self, @selector(slBackTapped));
    SLMgmtLabel(self.scroll, CGRectMake(68, y + 2, cw - 52, 40), SLL(@"课程清单"),
                [UIFont boldSystemFontOfSize:28.0], pal.textPrimary);
    y += 44.0 + 16.0;

    if (self.groups.count == 0) {
        CGFloat top = MAX(y + 80.0, (self.view.bounds.size.height - 40.0) / 2.0);
        UILabel *empty = SLMgmtLabel(self.scroll, CGRectMake(16, top, cw, 40),
                                     SLL(@"当前课表还没有课程"),
                                     [UIFont systemFontOfSize:16.0], pal.textSecondary);
        empty.textAlignment = UITextAlignmentCenter;
        self.scroll.contentSize = CGSizeMake(w, top + 72.0);
        return;
    }

    for (NSInteger gi = 0; gi < (NSInteger)self.groups.count; gi++) {
        NSArray *rows = self.groups[gi];
        SLCourse *first = rows[0];
        NSString *name = [(first.courseName ?: @"") stringByTrimmingCharactersInSet:
                          [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) name = first.groupId ?: @"";
        if (name.length == 0) name = SLL(@"课程详情");

        BOOL shared = YES;
        NSString *sharedTeacher = [(first.teacher ?: @"") stringByTrimmingCharactersInSet:
                                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *sharedRoom = [(first.room ?: @"") stringByTrimmingCharactersInSet:
                                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        for (SLCourse *c in rows) {
            if (![[(c.teacher ?: @"") stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]] isEqualToString:sharedTeacher] ||
                ![[(c.room ?: @"") stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]] isEqualToString:sharedRoom]) {
                shared = NO;
                break;
            }
        }

        // 安卓 CourseGroupCard：card padding 16，元素间距 8；
        // 共享教师/教室时安排行之间 2dp，否则 8dp，教师/教室缩进 16。
        CGFloat blockGap = shared ? 2.0 : 8.0;
        UIView *card = SLMgmtCard(self.scroll, CGRectMake(16, y, cw, 10), pal.surfaceContainer);
        card.tag = gi;

        CGFloat cy = 16.0;
        SLMgmtLabel(card, CGRectMake(16, cy, cw - 32.0, 22), name,
                    [UIFont boldSystemFontOfSize:16.0], pal.textPrimary);
        cy += 22.0 + 8.0;
        if (shared) {
            if (sharedTeacher.length > 0) {
                UIImageView *person = [[[UIImageView alloc] initWithImage:
                    [SLIcons materialIcon:@"person" color:pal.textSecondary]] autorelease];
                person.frame = CGRectMake(16, cy + 1.0, 14, 14);
                [card addSubview:person];
                SLMgmtLabel(card, CGRectMake(36, cy, cw - 52.0, 16), sharedTeacher,
                            [UIFont systemFontOfSize:12.0], pal.textPrimary);
                cy += 16.0;
            }
            if (sharedRoom.length > 0) {
                UIImageView *pin = [[[UIImageView alloc] initWithImage:
                    SLMgmtGlyph(@"pin", pal.textSecondary)] autorelease];
                pin.frame = CGRectMake(16, cy + 1.0, 14, 14);
                [card addSubview:pin];
                SLMgmtLabel(card, CGRectMake(36, cy, cw - 52.0, 16), sharedRoom,
                            [UIFont systemFontOfSize:12.0], pal.textPrimary);
                cy += 16.0;
            }
            cy += 8.0;
        }
        SLMgmtLabel(card, CGRectMake(16, cy, cw - 32.0, 16),
                    [NSString stringWithFormat:SLL(@"%ld个上课安排"), (long)rows.count],
                    [UIFont systemFontOfSize:11.0], pal.textSecondary);
        cy += 16.0 + 8.0;

        for (SLCourse *c in rows) {
            UIImageView *cls = [[[UIImageView alloc] initWithImage:
                SLMgmtGlyph(@"class", pal.textSecondary)] autorelease];
            cls.frame = CGRectMake(16, cy + 2.0, 12, 12);
            [card addSubview:cls];
            NSString *text = [NSString stringWithFormat:SLL(@"%@ · %@ (%@周)"),
                              SLMgmtDayShort(c.day), [self sl_nodeTextForCourse:c],
                              [c weekRangeText]];
            if (c.fixedDate.length > 0) {
                text = [NSString stringWithFormat:@"%@ · %@ (%@)", SLMgmtDayShort(c.day), [self sl_nodeTextForCourse:c], c.fixedDate];
            }
            SLMgmtLabel(card, CGRectMake(32, cy, cw - 48.0, 16), text,
                        [UIFont systemFontOfSize:12.0], pal.textSecondary);
            cy += 16.0;
            if (!shared) {
                NSString *teacher = [(c.teacher ?: @"") stringByTrimmingCharactersInSet:
                                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                NSString *room = [(c.room ?: @"") stringByTrimmingCharactersInSet:
                                  [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (teacher.length > 0) {
                    cy += 2.0;
                    UIImageView *person = [[[UIImageView alloc] initWithImage:
                        [SLIcons materialIcon:@"person" color:pal.textSecondary]] autorelease];
                    person.frame = CGRectMake(32, cy + 1.0, 14, 14);
                    [card addSubview:person];
                    SLMgmtLabel(card, CGRectMake(52, cy, cw - 68.0, 16), teacher,
                                [UIFont systemFontOfSize:12.0], pal.textPrimary);
                    cy += 16.0;
                }
                if (room.length > 0) {
                    cy += 2.0;
                    UIImageView *pin = [[[UIImageView alloc] initWithImage:
                        SLMgmtGlyph(@"pin", pal.textSecondary)] autorelease];
                    pin.frame = CGRectMake(32, cy + 1.0, 14, 14);
                    [card addSubview:pin];
                    SLMgmtLabel(card, CGRectMake(52, cy, cw - 68.0, 16), room,
                                [UIFont systemFontOfSize:12.0], pal.textPrimary);
                    cy += 16.0;
                }
            }
            cy += blockGap;
        }
        CGFloat cardH = cy - blockGap + 16.0;
        card.frame = CGRectMake(16, y, cw, cardH);

        UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
        hit.frame = card.bounds;
        hit.tag = gi;
        [hit addTarget:self action:@selector(sl_groupTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:hit];
        UILongPressGestureRecognizer *press = [[[UILongPressGestureRecognizer alloc]
            initWithTarget:self action:@selector(sl_groupLongPressed:)] autorelease];
        [card addGestureRecognizer:press];
        y += cardH + 12.0;
    }
    y += 12.0;
    self.scroll.contentSize = CGSizeMake(w, y);
}

- (void)slBackTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)sl_groupTapped:(UIButton *)sender {
    if (sender.tag < 0 || sender.tag >= (NSInteger)self.groups.count) return;
    NSArray *rows = self.groups[sender.tag];
    if (rows.count == 0) return;
    SLCourseDetailViewController *vc = [[[SLCourseDetailViewController alloc]
        initWithCourse:rows[0] table:self.activeTable] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)sl_groupLongPressed:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    NSInteger idx = gesture.view.tag;
    if (idx < 0 || idx >= (NSInteger)self.groups.count) return;
    NSArray *rows = self.groups[idx];
    if (rows.count == 0) return;
    SLCourse *first = rows[0];
    NSString *name = [(first.courseName ?: @"") stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length == 0) name = first.groupId ?: @"";
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"删除课程")
        message:[NSString stringWithFormat:SLL(@"确定要删除课程「%@」吗？此操作不可撤销。"), name]
        delegate:self cancelButtonTitle:SLL(@"取消") otherButtonTitles:SLL(@"删除"), nil] autorelease];
    av.tag = 9602;
    objc_setAssociatedObject(av, "slCourseGroup", @(idx), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView.tag != 9602 || buttonIndex != 1) return;
    NSNumber *idxNum = objc_getAssociatedObject(alertView, "slCourseGroup");
    if (!idxNum || idxNum.integerValue < 0 || idxNum.integerValue >= (NSInteger)self.groups.count) return;
    NSArray *rows = self.groups[idxNum.integerValue];
    for (SLCourse *c in rows) [[SLDatabase shared] deleteCourseWithId:c.courseId];
    [self sl_reload];
}
@end
