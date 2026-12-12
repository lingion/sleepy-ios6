#import "SLThemeTableViewController.h"
#import "SLSettingsViewControllers.h"
#import "SLLabel.h"
#import "SLAppPrefs.h"
#import "SLUndoManager.h"
#import "SLCourseColorUtil.h"
#import "SLDatabase.h"
#import "SLNotificationScheduler.h"
#import "SLSystemCalendarManager.h"
#import "SLManagementViewControllers.h"
#import "SLImportExportViewControllers.h"
#import "SLCourseEditViewController.h"
#import "SLDateUtils.h"
#import "SLTimeTableUtils.h"
#import "SLCardUI.h"
#import "SLIcons.h"
#import "SLLocalize.h"
#import <objc/runtime.h>
static void SLEnsureLocalNavControls(UIViewController *vc, NSString *backTitle, NSString *saveTitle, SEL backAction, SEL saveAction) {
    if (![vc isKindOfClass:[UITableViewController class]] || vc.navigationItem.leftBarButtonItem) return;
    CGFloat width = vc.view.bounds.size.width;
    UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
    back.frame = CGRectMake(0, 0, 74, 44);
    back.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    back.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 0);
    [back setTitle:backTitle forState:UIControlStateNormal];
    [back setTitleColor:[SLCourseColorUtil currentPalette].primary forState:UIControlStateNormal];
    back.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [back addTarget:vc action:backAction forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:back];
    if (saveTitle) {
        UIButton *save = [UIButton buttonWithType:UIButtonTypeCustom];
        save.frame = CGRectMake(width - 74, 0, 74, 44);
        save.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        save.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
        save.contentEdgeInsets = UIEdgeInsetsMake(0, 0, 0, 16);
        [save setTitle:saveTitle forState:UIControlStateNormal];
        [save setTitleColor:[SLCourseColorUtil currentPalette].primary forState:UIControlStateNormal];
        save.titleLabel.font = [UIFont boldSystemFontOfSize:16];
        [save addTarget:vc action:saveAction forControlEvents:UIControlEventTouchUpInside];
        [vc.view addSubview:save];
    }
}

#import "SLUpdateManager.h"
#import "SLUpdateNotifier.h"
#import "SLUpdateDialogViewController.h"

#pragma mark - Liquid Glass 设置页公用组件

// 安卓 SettingsLayout（Liquid Glass / Glasmio）实测值：
// 卡片左右 16、卡片圆角 26、组内卡片间距 12、组间距 24、行高 52、
// 组标题从屏幕 32 起（即卡片内 16）、带图标行图标 22 起、标题 58 起。
static const CGFloat SLSInset = 16.0;
static const CGFloat SLSCardRadius = 26.0;
static const CGFloat SLSCardGap = 12.0;
static const CGFloat SLSSectionGap = 24.0;
static const CGFloat SLSRowHeight = 52.0;
static const CGFloat SLSIconTextX = 58.0;

static CGFloat SLSTextHeight(NSString *text, UIFont *font, CGFloat width) {
    if (text.length == 0 || width <= 0) return 0;
    return [text sizeWithFont:font constrainedToSize:CGSizeMake(width, CGFLOAT_MAX)
                lineBreakMode:NSLineBreakByWordWrapping].height;
}

static UIView *SLSCardView(UIScrollView *sv, CGFloat y, CGFloat h, CGFloat pageWidth, SLThemePalette *pal) {
    UIView *card = [SLCardUI cardWithFrame:CGRectMake(SLSInset, y, pageWidth - SLSInset * 2.0, h) palette:pal];
    card.layer.cornerRadius = SLSCardRadius;
    card.layer.masksToBounds = YES;
    [sv addSubview:card];
    return card;
}

// Glasmio 组标题 39dp 高、底部 9dp 内边距、文字左缩进 16（屏幕 32）。
static void SLSSectionTitle(UIScrollView *sv, CGFloat *y, NSString *text, CGFloat pageWidth, SLThemePalette *pal) {
    UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset + 16.0, *y + 10.0,
                                                            pageWidth - SLSInset * 2.0 - 16.0, 20.0)] autorelease];
    l.text = text;
    l.font = [UIFont boldSystemFontOfSize:12.0];
    l.textColor = pal.textSecondary;
    [sv addSubview:l];
    *y += 39.0;
}

static void SLSFooterText(UIScrollView *sv, CGFloat *y, NSString *text, CGFloat pageWidth, SLThemePalette *pal) {
    if (text.length == 0) return;
    CGFloat w = pageWidth - SLSInset * 2.0 - 32.0;
    UIFont *f = [UIFont systemFontOfSize:12.0];
    CGFloat h = SLSTextHeight(text, f, w);
    UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset + 16.0, *y, w, h)] autorelease];
    l.text = text;
    l.font = f;
    l.textColor = pal.textSecondary;
    l.numberOfLines = 0;
    [sv addSubview:l];
    *y += h + 8.0;
}

static void SLSDivider(UIView *card, CGFloat y, SLThemePalette *pal) {
    UIView *line = [[[UIView alloc] initWithFrame:CGRectMake(SLSInset, y, card.frame.size.width - SLSInset * 2.0, 0.5)] autorelease];
    line.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.15];
    [card addSubview:line];
}

// 普通行：可选 24dp 主题色图标、14sp 标题 + 12sp 副标题、可选右侧控件。
// 返回该行占用后的 y。
static CGFloat SLSRow(UIView *card, CGFloat y, UIImage *icon, NSString *title, NSString *subtitle,
                      UIView *trailing, SLThemePalette *pal) {
    CGFloat cw = card.frame.size.width;
    CGFloat textX = icon ? SLSIconTextX : SLSInset;
    CGFloat trailW = trailing ? trailing.frame.size.width : 0.0;
    CGFloat right = SLSInset + (trailing ? trailW + 12.0 : 0.0);
    CGFloat textW = cw - textX - right;
    UIFont *tf = [UIFont systemFontOfSize:14.0];
    UIFont *sf = [UIFont systemFontOfSize:12.0];
    CGFloat th = SLSTextHeight(title, tf, textW);
    CGFloat sh = SLSTextHeight(subtitle, sf, textW);
    CGFloat contentH = th + (sh > 0 ? 3.0 + sh : 0);
    CGFloat rowH = MAX(SLSRowHeight, contentH + 24.0);
    CGFloat top = y + (rowH - contentH) / 2.0;

    if (icon) {
        UIImageView *iv = [[[UIImageView alloc] initWithImage:icon] autorelease];
        iv.frame = CGRectMake(22.0, y + (rowH - 24.0) / 2.0, 24.0, 24.0);
        [card addSubview:iv];
    }
    UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(textX, top, textW, th)] autorelease];
    t.text = title;
    t.font = tf;
    t.textColor = pal.textPrimary;
    t.numberOfLines = 0;
    [card addSubview:t];
    if (sh > 0) {
        UILabel *s = [[[SLLabel alloc] initWithFrame:CGRectMake(textX, top + th + 3.0, textW, sh)] autorelease];
        s.text = subtitle;
        s.font = sf;
        s.textColor = pal.textSecondary;
        s.numberOfLines = 0;
        [card addSubview:s];
    }
    if (trailing) {
        CGRect f = trailing.frame;
        f.origin = CGPointMake(cw - SLSInset - trailW, y + (rowH - f.size.height) / 2.0);
        trailing.frame = f;
        [card addSubview:trailing];
    }
    return y + rowH;
}

// 可点行：标题（可带副标题）+ 右侧灰色数值 + 20dp 箭头。
static CGFloat SLSLinkRow(UIView *card, CGFloat y, UIImage *icon, NSString *title, NSString *subtitle,
                          NSString *detail, NSInteger tag, id target, SEL action, SLThemePalette *pal) {
    CGFloat cw = card.frame.size.width;
    CGFloat textX = icon ? SLSIconTextX : SLSInset;
    CGFloat detailW = detail.length > 0 ? 132.0 : 0.0;
    CGFloat textW = cw - textX - SLSInset - 20.0 - 8.0 - (detailW > 0 ? detailW + 8.0 : 0.0);
    UIFont *tf = [UIFont systemFontOfSize:14.0];
    UIFont *sf = [UIFont systemFontOfSize:12.0];
    CGFloat th = SLSTextHeight(title, tf, textW);
    CGFloat sh = SLSTextHeight(subtitle, sf, textW);
    CGFloat contentH = th + (sh > 0 ? 3.0 + sh : 0);
    CGFloat rowH = MAX(SLSRowHeight, contentH + 24.0);
    CGFloat top = y + (rowH - contentH) / 2.0;

    UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
    hit.frame = CGRectMake(0, y, cw, rowH);
    hit.tag = tag;
    if (target && action) [hit addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:hit];

    if (icon) {
        UIImageView *iv = [[[UIImageView alloc] initWithImage:icon] autorelease];
        iv.frame = CGRectMake(22.0, y + (rowH - 24.0) / 2.0, 24.0, 24.0);
        iv.userInteractionEnabled = NO;
        [card addSubview:iv];
    }
    UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(textX, top, textW, th)] autorelease];
    t.text = title;
    t.font = tf;
    t.textColor = pal.textPrimary;
    t.numberOfLines = 0;
    t.userInteractionEnabled = NO;
    [card addSubview:t];
    if (sh > 0) {
        UILabel *s = [[[SLLabel alloc] initWithFrame:CGRectMake(textX, top + th + 3.0, textW, sh)] autorelease];
        s.text = subtitle;
        s.font = sf;
        s.textColor = pal.textSecondary;
        s.numberOfLines = 0;
        s.userInteractionEnabled = NO;
        [card addSubview:s];
    }
    if (detailW > 0) {
        UILabel *d = [[[SLLabel alloc] initWithFrame:CGRectMake(cw - SLSInset - 28.0 - detailW,
                                                                y + (rowH - 20.0) / 2.0, detailW, 20.0)] autorelease];
        d.text = detail;
        d.font = [UIFont systemFontOfSize:12.0];
        d.textColor = pal.textSecondary;
        d.textAlignment = UITextAlignmentRight;
        d.userInteractionEnabled = NO;
        [card addSubview:d];
    }
    UIImageView *chev = [[[UIImageView alloc] initWithImage:
        [SLIcons materialIcon:@"chevron_right" color:[pal.textSecondary colorWithAlphaComponent:0.55]]] autorelease];
    chev.frame = CGRectMake(cw - SLSInset - 20.0, y + (rowH - 20.0) / 2.0, 20.0, 20.0);
    chev.userInteractionEnabled = NO;
    [card addSubview:chev];
    return y + rowH;
}

static UISwitch *SLSSwitch(BOOL on, NSInteger tag, id target, SEL action, SLThemePalette *pal) {
    UISwitch *sw = [[[UISwitch alloc] init] autorelease];
    sw.on = on;
    sw.tag = tag;
    sw.onTintColor = pal.primary;
    if (target && action) [sw addTarget:target action:action forControlEvents:UIControlEventValueChanged];
    return sw;
}

// UITableViewController 子类（这些页面历史上是 grouped table）不能换掉 self.view。
// 这里保留 tableView 作为容器但停止它的滚动，把真正的分组内容放进内层 scrollView；
// 顶栏仍由基类 SLThemeTableViewController 安装，方法结束后再清掉表格自己的 inset。
static void SLSSetupTablePage(UIViewController *vc, UITableView *tv, UIScrollView *sv) {
    tv.scrollEnabled = NO;
    tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    tv.backgroundColor = [SLCourseColorUtil currentPalette].background;
    tv.contentInset = UIEdgeInsetsZero;
    tv.scrollIndicatorInsets = UIEdgeInsetsZero;
    if (tv.contentOffset.y != 0) tv.contentOffset = CGPointZero;
    if (sv) {
        sv.frame = vc.view.bounds;
        sv.contentInset = UIEdgeInsetsMake(52.0, 0, 24.0, 0);
        sv.scrollIndicatorInsets = sv.contentInset;
    }
}

// 安卓 SegmentedSwitcher（Liquid Glass）：32dp 胶囊轨道，选中段为 28dp secondaryContainer 胶囊。
static UIView *SLSSegmented(NSArray *titles, NSInteger selected, NSInteger tag, id target, SEL action,
                            CGFloat width, SLThemePalette *pal) {
    CGFloat h = 32.0;
    UIView *track = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, width, h)] autorelease];
    track.backgroundColor = pal.surfaceContainerHigh;
    track.layer.cornerRadius = h / 2.0;
    CGFloat n = (CGFloat)titles.count;
    if (n < 1) return track;
    CGFloat segW = (width - 4.0) / n;
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(2.0 + i * segW, 2.0, segW, h - 4.0);
        b.tag = tag + i;
        b.layer.cornerRadius = (h - 4.0) / 2.0;
        BOOL sel = (i == selected);
        b.backgroundColor = sel ? pal.secondaryContainer : [UIColor clearColor];
        [b setTitle:titles[i] forState:UIControlStateNormal];
        [b setTitleColor:sel ? pal.onSecondaryContainer : pal.textSecondary forState:UIControlStateNormal];
        b.titleLabel.font = sel ? [UIFont boldSystemFontOfSize:12.0] : [UIFont systemFontOfSize:12.0];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumFontSize = 9.0;
        if (target && action) [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
        [track addSubview:b];
    }
    return track;
}

static UIImage *SLSStretchImage(UIColor *color, CGFloat h) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(h + 2.0, h), NO, 0.0);
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, h + 2.0, h) cornerRadius:h / 2.0];
    [color setFill];
    [p fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(h / 2.0, h / 2.0, h / 2.0, h / 2.0)];
}

// iOS 6 的 UISlider 只能靠图片换肤（tintColor 是 iOS 7 API）。
static UISlider *SLSSlider(double minValue, double maxValue, double value, NSInteger tag,
                           id target, SEL action, SLThemePalette *pal) {
    UISlider *s = [[[UISlider alloc] initWithFrame:CGRectMake(0, 0, 200, 32)] autorelease];
    s.minimumValue = (float)minValue;
    s.maximumValue = (float)maxValue;
    s.value = (float)value;
    s.tag = tag;
    [s setMinimumTrackImage:SLSStretchImage(pal.primary, 6.0) forState:UIControlStateNormal];
    [s setMaximumTrackImage:SLSStretchImage(pal.surfaceContainerHigh, 6.0) forState:UIControlStateNormal];

    UIGraphicsBeginImageContextWithOptions(CGSizeMake(22, 22), NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, pal.background.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(0, 0, 22, 22));
    CGContextSetFillColorWithColor(ctx, pal.primary.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(3, 3, 16, 16));
    UIImage *thumb = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    [s setThumbImage:thumb forState:UIControlStateNormal];

    if (target && action) [s addTarget:target action:action forControlEvents:UIControlEventValueChanged];
    return s;
}

// 无资源图标的 Material 线性图形（iOS 6 直接 CoreGraphics 画）。
static UIImage *SLSGlyph(NSString *kind, UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, 1.7);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    if ([kind isEqualToString:@"download"]) {
        CGContextMoveToPoint(ctx, 12, 3);
        CGContextAddLineToPoint(ctx, 12, 14);
        CGContextMoveToPoint(ctx, 7.5, 10);
        CGContextAddLineToPoint(ctx, 12, 14.5);
        CGContextAddLineToPoint(ctx, 16.5, 10);
        CGContextStrokePath(ctx);
        CGContextMoveToPoint(ctx, 4, 17);
        CGContextAddLineToPoint(ctx, 4, 20);
        CGContextAddLineToPoint(ctx, 20, 20);
        CGContextAddLineToPoint(ctx, 20, 17);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"mail"]) {
        CGContextStrokeRect(ctx, CGRectMake(3, 5.5, 18, 13));
        CGContextMoveToPoint(ctx, 3.5, 6.5);
        CGContextAddLineToPoint(ctx, 12, 13);
        CGContextAddLineToPoint(ctx, 20.5, 6.5);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"group"]) {
        CGContextStrokeEllipseInRect(ctx, CGRectMake(8, 4, 8, 8));
        CGContextMoveToPoint(ctx, 4, 20);
        CGContextAddCurveToPoint(ctx, 4, 15.5, 8, 14, 12, 14);
        CGContextAddCurveToPoint(ctx, 16, 14, 20, 15.5, 20, 21);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"edit"]) {
        CGContextMoveToPoint(ctx, 4, 20);
        CGContextAddLineToPoint(ctx, 5, 15.5);
        CGContextAddLineToPoint(ctx, 16, 4.5);
        CGContextAddLineToPoint(ctx, 19.5, 8);
        CGContextAddLineToPoint(ctx, 8.5, 19);
        CGContextClosePath(ctx);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"trash"]) {
        CGContextMoveToPoint(ctx, 5, 7);
        CGContextAddLineToPoint(ctx, 19, 7);
        CGContextMoveToPoint(ctx, 9, 7);
        CGContextAddLineToPoint(ctx, 9, 4);
        CGContextAddLineToPoint(ctx, 15, 4);
        CGContextAddLineToPoint(ctx, 15, 7);
        CGContextMoveToPoint(ctx, 6.5, 7);
        CGContextAddLineToPoint(ctx, 7.5, 20);
        CGContextAddLineToPoint(ctx, 16.5, 20);
        CGContextAddLineToPoint(ctx, 17.5, 7);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"refresh"]) {
        CGContextAddArc(ctx, 12, 12, 8, (CGFloat)(-M_PI * 0.35), (CGFloat)(M_PI * 1.35), 0);
        CGContextStrokePath(ctx);
        CGContextMoveToPoint(ctx, 18.5, 4.5);
        CGContextAddLineToPoint(ctx, 18.8, 9.2);
        CGContextAddLineToPoint(ctx, 14.2, 8.6);
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);
    } else if ([kind isEqualToString:@"check"]) {
        CGContextMoveToPoint(ctx, 5, 12.5);
        CGContextAddLineToPoint(ctx, 10, 17.5);
        CGContextAddLineToPoint(ctx, 19.5, 6.5);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"code"]) {
        CGContextMoveToPoint(ctx, 9, 6);
        CGContextAddLineToPoint(ctx, 3.5, 12);
        CGContextAddLineToPoint(ctx, 9, 18);
        CGContextMoveToPoint(ctx, 15, 6);
        CGContextAddLineToPoint(ctx, 20.5, 12);
        CGContextAddLineToPoint(ctx, 15, 18);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"shield"]) {
        CGContextMoveToPoint(ctx, 12, 3);
        CGContextAddLineToPoint(ctx, 19.5, 6);
        CGContextAddLineToPoint(ctx, 19.5, 12);
        CGContextAddCurveToPoint(ctx, 19.5, 17, 16, 19.5, 12, 21);
        CGContextAddCurveToPoint(ctx, 8, 19.5, 4.5, 17, 4.5, 12);
        CGContextAddLineToPoint(ctx, 4.5, 6);
        CGContextClosePath(ctx);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"open"]) {
        CGContextStrokeRect(ctx, CGRectMake(4, 10, 10, 10));
        CGContextMoveToPoint(ctx, 12, 12);
        CGContextAddLineToPoint(ctx, 20, 4);
        CGContextMoveToPoint(ctx, 14.5, 4);
        CGContextAddLineToPoint(ctx, 20, 4);
        CGContextAddLineToPoint(ctx, 20, 9.5);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"release"]) {
        CGContextMoveToPoint(ctx, 12, 3);
        CGContextAddLineToPoint(ctx, 14.2, 9.8);
        CGContextAddLineToPoint(ctx, 21, 12);
        CGContextAddLineToPoint(ctx, 14.2, 14.2);
        CGContextAddLineToPoint(ctx, 12, 21);
        CGContextAddLineToPoint(ctx, 9.8, 14.2);
        CGContextAddLineToPoint(ctx, 3, 12);
        CGContextAddLineToPoint(ctx, 9.8, 9.8);
        CGContextClosePath(ctx);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"bug"]) {
        CGContextStrokeEllipseInRect(ctx, CGRectMake(7.5, 7.5, 9, 11));
        CGContextMoveToPoint(ctx, 9, 6);
        CGContextAddCurveToPoint(ctx, 9.5, 3.5, 14.5, 3.5, 15, 6);
        CGContextMoveToPoint(ctx, 7.5, 10);
        CGContextAddLineToPoint(ctx, 3.5, 8);
        CGContextMoveToPoint(ctx, 7.5, 13);
        CGContextAddLineToPoint(ctx, 3.5, 13);
        CGContextMoveToPoint(ctx, 7.5, 16);
        CGContextAddLineToPoint(ctx, 4, 19);
        CGContextMoveToPoint(ctx, 16.5, 10);
        CGContextAddLineToPoint(ctx, 20.5, 8);
        CGContextMoveToPoint(ctx, 16.5, 13);
        CGContextAddLineToPoint(ctx, 20.5, 13);
        CGContextMoveToPoint(ctx, 16.5, 16);
        CGContextAddLineToPoint(ctx, 20, 19);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"close"]) {
        CGContextMoveToPoint(ctx, 6, 6);
        CGContextAddLineToPoint(ctx, 18, 18);
        CGContextMoveToPoint(ctx, 18, 6);
        CGContextAddLineToPoint(ctx, 6, 18);
        CGContextStrokePath(ctx);
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

// 设置子页统一排版：顶栏 52pt 由 SLInstallAndroidHeader/基类绘制，正文滚动层从顶栏顶端
// 开始并留 52pt 内边距，避免 iOS 6 导航控制器把视图下移 44pt 造成的大空隙。
static void SLSLayoutScrollPage(UIViewController *vc, UITableView *tv, UIScrollView *sv) {
    if (tv) {
        tv.scrollEnabled = NO;
        tv.separatorStyle = UITableViewCellSeparatorStyleNone;
        tv.contentInset = UIEdgeInsetsZero;
        tv.scrollIndicatorInsets = UIEdgeInsetsZero;
        // iOS 6 的 UINavigationController 在 push 时会把 table 的 contentOffset
        // 抬到 -44（即便导航栏隐藏），子视图整体上移，正文就压进了自绘顶栏。
        // 这个 -44 也可能发生在本次布局之后，必须在 scrollViewDidScroll 里持续清零。
        if (tv.contentOffset.y != 0) tv.contentOffset = CGPointZero;
    }
    if (!sv) return;
    CGFloat statusTop = [[UIApplication sharedApplication] statusBarFrame].size.height;
    CGRect inWindow = [vc.view convertRect:vc.view.bounds toView:nil];
    // 顶栏由 SLInstallAndroidHeader 画在 vc.view 坐标的 (statusTop - inWindow.y + 11)，
    // 高 52。滚动层必须从顶栏底端开始；用 contentInset 让 iOS 6 自己回弹不可靠，
    // 会把正文压在顶栏下面。
    CGFloat headerTop = statusTop - inWindow.origin.y + 11.0;
    if (headerTop < 0) headerTop = 0;
    CGFloat top = headerTop + 52.0;
    sv.frame = CGRectMake(0, top, vc.view.bounds.size.width, vc.view.bounds.size.height - top);
    sv.clipsToBounds = YES;
    sv.contentInset = UIEdgeInsetsMake(0, 0, 24.0, 0);
    sv.scrollIndicatorInsets = UIEdgeInsetsMake(0, 0, 24.0, 0);
    if (sv.contentOffset.y != 0) sv.contentOffset = CGPointZero;
}

// 安卓 FilledTonalButton：整宽、44dp 高、secondaryContainer 底 + onSecondaryContainer 文字。
static UIButton *SLSTonalButton(CGFloat x, CGFloat y, CGFloat w, NSString *title,
                                NSInteger tag, id target, SEL action, SLThemePalette *pal) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(x, y, w, 44.0);
    b.backgroundColor = pal.secondaryContainer;
    b.layer.cornerRadius = 22.0;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:pal.onSecondaryContainer forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:14.0];
    b.tag = tag;
    if (target && action) [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

// 新建主题的虚线圆 + 加号（安卓 NewThemeCard：40dp 虚线圆，无卡片无文字）。
static UIImage *SLSDashedCircleImage(CGFloat diameter, UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, 1.5);
    CGFloat dash[2] = {6.0, 5.0};
    CGContextSetLineDash(ctx, 0, dash, 2);
    CGContextStrokeEllipseInRect(ctx, CGRectMake(1.0, 1.0, diameter - 2.0, diameter - 2.0));
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

#pragma mark - SLAppearanceViewController

@interface SLAppearanceViewController ()
@property (nonatomic, retain) UISlider *hueSlider;
@property (nonatomic, retain) NSArray *customThemes; // NSArray<NSDictionary *>
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@end

#pragma mark - 添加课表 / 添加课程 选择页（对应安卓 ImportSheet 两张一级页）

enum {
    kSLChoiceAddTable = 0,
    kSLChoiceAddCourse = 1
};

enum {
    SLChoiceRowJw = 100,
    SLChoiceRowPaste,
    SLChoiceRowAI,
    SLChoiceRowBlankTable,
    SLChoiceRowFile,
    SLChoiceRowExisting,
    SLChoiceRowManualCourse
};

static UIImage *SLChoiceGlyph(NSString *kind, UIColor *color) {
    if ([kind isEqualToString:@"add"]) return SLIconImage(@"mat_add", SLIconColorCurrent);
    if ([kind isEqualToString:@"chevron"]) return SLIconImage(@"mat_chevron_right", SLIconColorCurrent);
    if ([kind isEqualToString:@"arrow"]) return SLIconImage(@"mat_arrow_forward", SLIconColorCurrent);
    if ([kind isEqualToString:@"copy"]) return SLIconImage(@"mat_content_copy", SLIconColorCurrent);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, 1.7);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    if ([kind isEqualToString:@"qr"]) {
        for (int i = 0; i < 3; i++) {
            CGFloat x = (i == 1) ? 14.0 : 3.0;
            CGFloat y = (i == 2) ? 14.0 : 3.0;
            CGContextStrokeRect(ctx, CGRectMake(x, y, 7, 7));
            CGContextFillRect(ctx, CGRectMake(x + 2.5, y + 2.5, 2, 2));
        }
        CGContextFillRect(ctx, CGRectMake(14, 14, 2, 2));
        CGContextFillRect(ctx, CGRectMake(18, 14, 3, 2));
        CGContextFillRect(ctx, CGRectMake(14, 18, 2, 3));
    } else if ([kind isEqualToString:@"doc"]) {
        CGContextStrokeRect(ctx, CGRectMake(6, 3, 12, 18));
        for (int i = 0; i < 3; i++) {
            CGContextMoveToPoint(ctx, 9, 8 + i * 4);
            CGContextAddLineToPoint(ctx, 15, 8 + i * 4);
            CGContextStrokePath(ctx);
        }
    } else if ([kind isEqualToString:@"sparkle"]) {
        CGContextMoveToPoint(ctx, 9, 2.5);
        CGContextAddQuadCurveToPoint(ctx, 9, 9, 15.5, 9);
        CGContextAddQuadCurveToPoint(ctx, 9, 9, 9, 15.5);
        CGContextAddQuadCurveToPoint(ctx, 9, 9, 2.5, 9);
        CGContextAddQuadCurveToPoint(ctx, 9, 9, 9, 2.5);
        CGContextFillPath(ctx);
        CGContextMoveToPoint(ctx, 18, 3);
        CGContextAddQuadCurveToPoint(ctx, 18, 6, 21, 6);
        CGContextAddQuadCurveToPoint(ctx, 18, 6, 18, 9);
        CGContextAddQuadCurveToPoint(ctx, 18, 6, 15, 6);
        CGContextAddQuadCurveToPoint(ctx, 18, 6, 18, 3);
        CGContextFillPath(ctx);
    } else if ([kind isEqualToString:@"upload"]) {
        CGContextMoveToPoint(ctx, 12, 16);
        CGContextAddLineToPoint(ctx, 12, 4);
        CGContextMoveToPoint(ctx, 7, 9);
        CGContextAddLineToPoint(ctx, 12, 4);
        CGContextAddLineToPoint(ctx, 17, 9);
        CGContextStrokePath(ctx);
        CGContextMoveToPoint(ctx, 4, 15);
        CGContextAddLineToPoint(ctx, 4, 20);
        CGContextAddLineToPoint(ctx, 20, 20);
        CGContextAddLineToPoint(ctx, 20, 15);
        CGContextStrokePath(ctx);
    } else if ([kind isEqualToString:@"plus"]) {
        CGContextMoveToPoint(ctx, 12, 4);
        CGContextAddLineToPoint(ctx, 12, 20);
        CGContextMoveToPoint(ctx, 4, 12);
        CGContextAddLineToPoint(ctx, 20, 12);
        CGContextStrokePath(ctx);
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *SLChoiceRotated(UIImage *image, CGFloat radians) {
    if (!image) return nil;
    UIGraphicsBeginImageContextWithOptions(image.size, NO, image.scale);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextTranslateCTM(ctx, image.size.width / 2.0, image.size.height / 2.0);
    CGContextRotateCTM(ctx, radians);
    [image drawInRect:CGRectMake(-image.size.width / 2.0, -image.size.height / 2.0, image.size.width, image.size.height)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

@interface SLAddChoiceViewController ()
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, retain) UITextView *pasteView;
@property (nonatomic, assign) BOOL pasteExpanded;
@property (nonatomic, assign) CGFloat builtWidth;
@property (nonatomic, assign) BOOL slNeedsReload;
@end

@implementation SLAddChoiceViewController

- (instancetype)initWithChoiceMode:(NSInteger)mode {
    self = [super initWithNibName:nil bundle:nil];
    if (self) { self.choiceMode = mode; }
    return self;
}

- (void)dealloc {
    [_scroll release];
    [_pasteView release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [SLCourseColorUtil currentPalette].background;
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.builtWidth = 0.0;
    [self rebuildContent];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    if (self.builtWidth > 0.0) [self rebuildContent];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // Pushing from the tab container re-shows the system bar for one frame.
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scroll.frame = self.view.bounds;
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (void)backTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (CGFloat)slTop {
    // The tab container already places this view below the status bar.
    return 8.0;
}

- (UIView *)slAddRowToCard:(UIView *)card
                       tag:(NSInteger)tag
                       icon:(NSString *)icon
                      title:(NSString *)title
                   subtitle:(NSString *)subtitle
                    chevron:(BOOL)chevron
                          y:(CGFloat)y
                      width:(CGFloat)cw
                      color:(UIColor *)color {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat h = subtitle.length > 0 ? 76.0 : 52.0;
    UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
    row.frame = CGRectMake(0, y, cw, h);
    row.tag = tag;
    row.backgroundColor = [UIColor clearColor];
    [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:row];

    UIImageView *iv = [[[UIImageView alloc] initWithImage:SLChoiceGlyph(icon, color)] autorelease];
    iv.frame = CGRectMake(16, subtitle.length > 0 ? 14.0 : (h - 24.0) / 2.0, 24, 24);
    iv.userInteractionEnabled = NO;
    [row addSubview:iv];

    UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(56, subtitle.length > 0 ? 12.0 : (h - 22.0) / 2.0, cw - 56 - 40, 22)] autorelease];
    t.text = title;
    t.font = [UIFont systemFontOfSize:17.0];
    t.textColor = pal.textPrimary;
    t.userInteractionEnabled = NO;
    [row addSubview:t];

    if (subtitle.length > 0) {
        UILabel *st = [[[SLLabel alloc] initWithFrame:CGRectMake(56, 36.0, cw - 56 - 40, 34)] autorelease];
        st.text = subtitle;
        st.font = [UIFont systemFontOfSize:12.5];
        st.textColor = pal.textSecondary;
        st.numberOfLines = 2;
        st.lineBreakMode = NSLineBreakByWordWrapping;
        st.userInteractionEnabled = NO;
        [row addSubview:st];
    }

    if (chevron) {
        UIImage *c = SLChoiceGlyph(@"arrow", pal.textSecondary);
        if ([icon isEqualToString:@"chevron-down"]) c = SLChoiceRotated(c, M_PI_2);
        UIImageView *cv = [[[UIImageView alloc] initWithImage:c] autorelease];
        cv.frame = CGRectMake(cw - 40.0, (h - 24.0) / 2.0, 24, 24);
        cv.userInteractionEnabled = NO;
        [row addSubview:cv];
    }
    return row;
}

- (void)rebuildContent {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];

    CGFloat w = self.view.bounds.size.width;
    CGFloat cw = w - 32.0;
    CGFloat y = [self slTop];

    UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
    back.frame = CGRectMake(16, y, 36, 36);
    back.layer.cornerRadius = 18.0;
    back.backgroundColor = pal.surfaceContainer;
    [back setImage:SLIconImage(@"mat_arrow_back", SLIconColorCurrent) forState:UIControlStateNormal];
    [back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:back];

    UILabel *title = [[[SLLabel alloc] initWithFrame:CGRectMake(64, y - 4, cw - 48, 44)] autorelease];
    title.text = self.choiceMode == kSLChoiceAddTable ? SLL(@"创建新课表") : SLL(@"添加课程");
    title.font = [UIFont boldSystemFontOfSize:24.0];
    title.textColor = pal.textPrimary;
    [self.scroll addSubview:title];
    y += 44.0 + 16.0;

    NSArray *tableRows = @[
        @[@"qr", SLL(@"教务直连"), @"", @(SLChoiceRowJw)],
        @[@"doc", SLL(@"粘贴课表文本"), @"", @(SLChoiceRowPaste)],
        @[@"sparkle", SLL(@"AI 截图转换"), SLL(@"复制提示词，让 AI 把课表截图转成 sleepy-v1 文本"), @(SLChoiceRowAI)],
        @[@"plus", SLL(@"新建空白课表"), @"", @(SLChoiceRowBlankTable)],
        @[@"upload", SLL(@"从文件导入"), @"", @(SLChoiceRowFile)]
    ];
    NSArray *courseRows = @[
        @[@"copy", SLL(@"从现有课表"), @"", @(SLChoiceRowExisting)],
        @[@"qr", SLL(@"教务直连"), @"", @(SLChoiceRowJw)],
        @[@"doc", SLL(@"粘贴课表文本"), @"", @(SLChoiceRowPaste)],
        @[@"sparkle", SLL(@"AI 截图转换"), SLL(@"复制提示词，让 AI 把课表截图转成 sleepy-v1 文本"), @(SLChoiceRowAI)],
        @[@"plus", SLL(@"手动添加课程"), @"", @(SLChoiceRowManualCourse)],
        @[@"upload", SLL(@"从文件导入"), @"", @(SLChoiceRowFile)]
    ];
    NSArray *rows = self.choiceMode == kSLChoiceAddTable ? tableRows : courseRows;

    CGFloat cardH = 0.0;
    for (NSArray *r in rows) cardH += [(NSString *)r[2] length] > 0 ? 76.0 : 52.0;
    if (self.pasteExpanded) cardH += 116.0;
    UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16, y, cw, cardH)] autorelease];
    card.backgroundColor = pal.surfaceContainer;
    card.layer.cornerRadius = 28.0;
    card.layer.masksToBounds = YES;

    CGFloat ry = 0.0;
    for (NSUInteger i = 0; i < rows.count; i++) {
        NSArray *r = rows[i];
        NSInteger rowTag = [(NSNumber *)r[3] integerValue];
        BOOL isPaste = (rowTag == SLChoiceRowPaste);
        [self slAddRowToCard:card tag:rowTag icon:r[0] title:r[1] subtitle:r[2] chevron:!isPaste y:ry width:cw color:pal.primary];
        if (isPaste) {
            UIImage *down = SLChoiceRotated(SLChoiceGlyph(@"chevron", pal.textSecondary), self.pasteExpanded ? -M_PI_2 : M_PI_2);
            UIImageView *dv = [[[UIImageView alloc] initWithImage:down] autorelease];
            dv.frame = CGRectMake(cw - 40.0, ry + (52.0 - 24.0) / 2.0, 24, 24);
            [card addSubview:dv];
        }
        ry += [(NSString *)r[2] length] > 0 ? 76.0 : 52.0;
        if (i + 1 < rows.count) {
            UIView *div = [[[UIView alloc] initWithFrame:CGRectMake(56, ry - 0.5, cw - 72, 0.5)] autorelease];
            div.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.18];
            [card addSubview:div];
        }
        if ([(NSNumber *)r[3] integerValue] == SLChoiceRowPaste && self.pasteExpanded) {
            if (!self.pasteView) {
                self.pasteView = [[[UITextView alloc] initWithFrame:CGRectZero] autorelease];
                self.pasteView.font = [UIFont systemFontOfSize:14.0];
                self.pasteView.backgroundColor = pal.surface;
                self.pasteView.textColor = pal.textPrimary;
                self.pasteView.layer.cornerRadius = 12.0;
                self.pasteView.text = @"";
            }
            self.pasteView.frame = CGRectMake(16, ry + 4.0, cw - 32.0, 100.0);
            [card addSubview:self.pasteView];
            UIButton *preview = [UIButton buttonWithType:UIButtonTypeCustom];
            preview.frame = CGRectMake(16, ry + 108.0, cw - 32.0, 44.0);
            preview.backgroundColor = pal.primary;
            preview.layer.cornerRadius = 22.0;
            [preview setTitle:SLL(@"预览导入") forState:UIControlStateNormal];
            [preview setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
            preview.titleLabel.font = [UIFont systemFontOfSize:16.0];
            [preview addTarget:self action:@selector(previewPaste) forControlEvents:UIControlEventTouchUpInside];
            [card addSubview:preview];
            ry += 116.0;
        }
    }
    [self.scroll addSubview:card];
    y += cardH + 28.0;

    // 支持格式
    UILabel *fmt = [[[SLLabel alloc] initWithFrame:CGRectMake(20, y, cw, 22)] autorelease];
    fmt.text = SLL(@"支持格式");
    fmt.font = [UIFont systemFontOfSize:17.0];
    fmt.textColor = pal.textPrimary;
    [self.scroll addSubview:fmt];
    y += 22.0 + 10.0;

    NSArray *names = @[SLL(@"纯文本"), SLL(@"WakeUp 分享文本"), SLL(@"WakeUp JSON"),
                       SLL(@"ICS 日历"), SLL(@"CSV 文件"), SLL(@"HTML 表格")];
    NSArray *descs = @[SLL(@"Sleepy 原生格式，一行一课，竖线分列；也可让 AI 从课表截图生成"),
                       SLL(@"分享文本或分享口令"), SLL(@"导出文件 .json"),
                       SLL(@"可从学校教务处导出"), SLL(@"含表头的 .csv，逗号分隔"),
                       SLL(@"<table> 形式，识别表头后逐行解析")];
    CGFloat fmtH = 0.0;
    for (NSString *d in descs) fmtH += [d sizeWithFont:[UIFont systemFontOfSize:12.5] constrainedToSize:CGSizeMake(cw - 72, 40) lineBreakMode:NSLineBreakByWordWrapping].height > 18.0 ? 66.0 : 52.0;
    UIView *fmtCard = [[[UIView alloc] initWithFrame:CGRectMake(16, y, cw, fmtH)] autorelease];
    fmtCard.backgroundColor = pal.surfaceContainer;
    fmtCard.layer.cornerRadius = 24.0;
    fmtCard.layer.masksToBounds = YES;
    CGFloat fy = 0.0;
    for (NSUInteger i = 0; i < names.count; i++) {
        CGFloat rh = [descs[i] sizeWithFont:[UIFont systemFontOfSize:12.5] constrainedToSize:CGSizeMake(cw - 72, 40) lineBreakMode:NSLineBreakByWordWrapping].height > 18.0 ? 66.0 : 52.0;
        UILabel *n = [[[SLLabel alloc] initWithFrame:CGRectMake(16, fy + (rh > 52 ? 8 : (rh - 20) / 2.0), cw - 32, 20)] autorelease];
        n.text = names[i];
        n.font = [UIFont systemFontOfSize:15.0];
        n.textColor = pal.textPrimary;
        [fmtCard addSubview:n];
        UILabel *d = [[[SLLabel alloc] initWithFrame:CGRectMake(16, fy + 28, cw - 52, 36)] autorelease];
        d.text = descs[i];
        d.font = [UIFont systemFontOfSize:12.5];
        d.textColor = pal.textSecondary;
        d.numberOfLines = 2;
        [fmtCard addSubview:d];
        fy += rh;
        if (i + 1 < names.count) {
            UIView *div = [[[UIView alloc] initWithFrame:CGRectMake(16, fy - 0.5, cw - 32, 0.5)] autorelease];
            div.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.18];
            [fmtCard addSubview:div];
        }
    }
    [self.scroll addSubview:fmtCard];
    y += fmtH + 24.0;
    self.scroll.contentSize = CGSizeMake(w, y);
    self.builtWidth = w;
}

- (void)togglePaste {
    self.pasteExpanded = !self.pasteExpanded;
    if (!self.pasteExpanded) {
        [_pasteView removeFromSuperview];
        [_pasteView release];
        _pasteView = nil;
    }
    [self rebuildContent];
}

- (void)previewPaste {
    NSString *text = self.pasteView.text ?: @"";
    if (text.length == 0) return;
    SLImportViewController *vc = [[[SLImportViewController alloc] init] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
    [vc importExternalText:text];
}

- (void)rowTapped:(UIButton *)sender {
    NSInteger tag = sender.tag;
    if (tag == SLChoiceRowPaste) { [self togglePaste]; return; }
    if (tag == SLChoiceRowAI) {
        NSString *prompt = SLL(@"把这张课表截图转成 sleepy-v1 纯文本：一行一课，列用竖线分隔。");
        [UIPasteboard generalPasteboard].string = prompt;
        UILabel *toast = [[[UILabel alloc] initWithFrame:CGRectMake(40, self.view.bounds.size.height - 90.0, self.view.bounds.size.width - 80.0, 40)] autorelease];
        toast.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.75];
        toast.textColor = [UIColor whiteColor];
        toast.font = [UIFont systemFontOfSize:13.0];
        toast.textAlignment = NSTextAlignmentCenter;
        toast.layer.cornerRadius = 20.0;
        toast.clipsToBounds = YES;
        toast.text = SLL(@"已复制提示词");
        toast.alpha = 0.0;
        [self.view addSubview:toast];
        [UIView animateWithDuration:0.2 animations:^{ toast.alpha = 1.0; } completion:^(BOOL done) {
            [UIView animateWithDuration:0.4 delay:1.2 options:0 animations:^{ toast.alpha = 0.0; } completion:^(BOOL done2) { [toast removeFromSuperview]; }];
        }];
        return;
    }
    if (tag == SLChoiceRowBlankTable) {
        SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
        t.name = SLL(@"新课表");
        t.startDate = [SLDateUtils formatDate:[NSDate date]];
        t.maxWeek = 20;
        t.nodesPerDay = 12;
        [[SLDatabase shared] saveTimeTable:t];
        [[SLDatabase shared] setDefaultTimeTableId:t.tableId];
        [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
        [self.navigationController pushViewController:[[[SLTableEditViewController alloc] initWithTable:[[SLDatabase shared] timeTableWithId:t.tableId]] autorelease] animated:YES];
        return;
    }
    if (tag == SLChoiceRowExisting) {
        [self.navigationController pushViewController:[[[SLAllTablesViewController alloc] init] autorelease] animated:YES];
        return;
    }
    if (tag == SLChoiceRowManualCourse) {
        SLTimeTable *table = [[SLDatabase shared] defaultTimeTable];
        if (!table) {
            table = [[[SLTimeTable alloc] init] autorelease];
            table.name = SLL(@"我的课表");
            table.startDate = [SLDateUtils formatDate:[NSDate date]];
            table.maxWeek = 20;
            table.nodesPerDay = 12;
            [[SLDatabase shared] saveTimeTable:table];
            [[SLDatabase shared] setDefaultTimeTableId:table.tableId];
            [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
        }
        SLCourse *c = [[[SLCourse alloc] init] autorelease];
        c.tableId = table.tableId;
        c.endWeek = table.maxWeek;
        [self.navigationController pushViewController:[[[SLCourseEditViewController alloc] initWithCourse:c table:table] autorelease] animated:YES];
        return;
    }
    if (tag == SLChoiceRowJw || tag == SLChoiceRowFile) {
        SLImportViewController *vc = [[[SLImportViewController alloc] init] autorelease];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

@end

@implementation SLAddTableChoiceViewController
- (instancetype)init {
    return [super initWithChoiceMode:kSLChoiceAddTable];
}
@end

@implementation SLAddCourseChoiceViewController
- (instancetype)init {
    return [super initWithChoiceMode:kSLChoiceAddCourse];
}
@end

@implementation SLAppearanceViewController

- (void)dealloc {
    [_hueSlider release];
    [_customThemes release];
    [_scroll release];
    [super dealloc];
}

+ (NSArray *)sl_loadCustomThemes {
    NSString *json = [SLAppPrefs shared].customThemesJson;
    if (json.length == 0) return @[];
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    NSArray *arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [arr isKindOfClass:[NSArray class]] ? arr : @[];
}

+ (void)sl_saveCustomThemes:(NSArray *)themes {
    NSData *data = [NSJSONSerialization dataWithJSONObject:themes options:0 error:nil];
    [SLAppPrefs shared].customThemesJson = data ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease] : @"[]";
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"外观与主题");
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.builtWidth = 0.0;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.customThemes = [SLAppearanceViewController sl_loadCustomThemes];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

#pragma mark - 构建

- (void)sl_themeCardIn:(UIScrollView *)sv frame:(CGRect)f name:(NSString *)name
               colors:(NSArray *)colors selected:(BOOL)sel tag:(NSInteger)tag
              editTag:(NSInteger)editTag pal:(SLThemePalette *)pal {
    UIView *card = [[[UIView alloc] initWithFrame:f] autorelease];
    card.backgroundColor = sel ? pal.primaryContainer : pal.surfaceContainer;
    card.layer.cornerRadius = SLSCardRadius;
    card.layer.masksToBounds = YES;
    [sv addSubview:card];

    CGFloat inner = f.size.width - 32.0;
    CGFloat sw = (inner - 8.0) / 3.0;
    if (sw > 28.0) sw = 28.0;
    for (NSInteger i = 0; i < 3 && i < (NSInteger)colors.count; i++) {
        UIView *dot = [[[UIView alloc] initWithFrame:CGRectMake(16.0 + i * (sw + 4.0), 16.0, sw, 28.0)] autorelease];
        dot.backgroundColor = colors[i];
        dot.layer.cornerRadius = 8.0;
        [card addSubview:dot];
    }
    UILabel *n = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 56.0, inner - 24.0, 20.0)] autorelease];
    n.text = name;
    n.font = [UIFont boldSystemFontOfSize:12.0];
    n.textColor = sel ? pal.onPrimaryContainer : pal.textPrimary;
    n.lineBreakMode = NSLineBreakByTruncatingTail;
    [card addSubview:n];
    UIImageView *check = [[[UIImageView alloc] initWithImage:SLSGlyph(@"check", pal.primary)] autorelease];
    check.frame = CGRectMake(f.size.width - 16.0 - 20.0, 56.0, 20.0, 20.0);
    check.hidden = !sel;
    [card addSubview:check];

    UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
    hit.frame = card.bounds;
    hit.tag = tag;
    [hit addTarget:self action:@selector(sl_themeTapped:) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:hit];

    if (editTag != 0) {
        UIButton *edit = [UIButton buttonWithType:UIButtonTypeCustom];
        edit.frame = CGRectMake(f.size.width - 8.0 - 32.0, 12.0, 32.0, 32.0);
        edit.backgroundColor = pal.surfaceContainerHigh;
        edit.layer.cornerRadius = 16.0;
        edit.tag = editTag;
        [edit setImage:SLSGlyph(@"edit", pal.textSecondary) forState:UIControlStateNormal];
        [edit addTarget:self action:@selector(sl_editThemeTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:edit];
    }
}

- (void)rebuildContent {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    SLAppPrefs *p = [SLAppPrefs shared];

    // 外观（安卓：SegmentedSwitcher 深浅色跟随系统/浅色/深色；iOS 只有 darkMode 布尔）
    SLSSectionTitle(self.scroll, &y, SLL(@"外观"), w, pal);
    UIView *modeCard = SLSCardView(self.scroll, y, 56.0, w, pal);
    UIView *seg = SLSSegmented(@[SLL(@"浅色"), SLL(@"深色")], p.darkMode ? 1 : 0,
                               0x7001, self, @selector(sl_themeModeTapped:), cw - 24.0, pal);
    seg.frame = CGRectMake(12.0, 12.0, cw - 24.0, 32.0);
    [modeCard addSubview:seg];
    y += 56.0 + SLSSectionGap;

    // 主题色彩：预设与自定义主题 2 列网格（安卓 ThemePresets 5 套 + 自定义 + 新建）
    SLSSectionTitle(self.scroll, &y, SLL(@"主题色彩"), w, pal);
    NSArray *presets = [SLCourseColorUtil presetThemes];
    NSInteger cellCount = (NSInteger)presets.count + (NSInteger)self.customThemes.count + 1;
    CGFloat cellW = (cw - 12.0) / 2.0;
    CGFloat cellH = 92.0;
    for (NSInteger idx = 0; idx < cellCount; idx++) {
        NSInteger row = idx / 2;
        NSInteger col = idx % 2;
        CGRect f = CGRectMake(SLSInset + col * (cellW + 12.0), y + row * (cellH + 12.0), cellW, cellH);
        if (idx < (NSInteger)presets.count) {
            NSDictionary *t = presets[idx];
            SLThemePalette *tp = [SLCourseColorUtil paletteForPrimaryHex:t[@"primary"]
                                                                    dark:pal.isDark
                                                                    name:t[@"name"]
                                                                     key:t[@"key"]];
            BOOL sel = [[SLCourseColorUtil canonicalThemeKey:p.themeKey] isEqualToString:t[@"key"]];
            [self sl_themeCardIn:self.scroll frame:f name:t[@"name"]
                          colors:@[tp.primary, tp.secondaryContainer, tp.primaryContainer]
                        selected:sel tag:(0x7100 + idx) editTag:0 pal:pal];
        } else if (idx < (NSInteger)presets.count + (NSInteger)self.customThemes.count) {
            NSInteger ci = idx - (NSInteger)presets.count;
            NSDictionary *t = self.customThemes[ci];
            NSString *key = [NSString stringWithFormat:@"custom:%@", t[@"id"]];
            SLThemePalette *tp = [SLCourseColorUtil customPaletteWithKey:key
                                                                    name:t[@"name"] ?: SLL(@"自定义主题")
                                                              primaryHex:t[@"primary"] ?: @"#FF6750A4"
                                                            secondaryHex:t[@"secondary"] ?: t[@"primary"] ?: @"#FF6750A4"
                                                              surfaceHue:[t[@"surfaceHue"] doubleValue]
                                                           surfaceChroma:[t[@"surfaceChroma"] doubleValue]
                                                                    dark:pal.isDark];
            BOOL sel = [p.themeKey isEqualToString:key];
            [self sl_themeCardIn:self.scroll frame:f name:(t[@"name"] ?: SLL(@"自定义主题"))
                          colors:@[tp.primary, tp.secondaryContainer, tp.primaryContainer]
                        selected:sel tag:(0x7100 + idx) editTag:(0x7200 + ci) pal:pal];
        } else {
            UIButton *add = [UIButton buttonWithType:UIButtonTypeCustom];
            add.frame = f;
            add.backgroundColor = [UIColor clearColor];
            add.tag = 0x7300;
            [add addTarget:self action:@selector(sl_newThemeTapped) forControlEvents:UIControlEventTouchUpInside];
            UIImageView *dash = [[[UIImageView alloc] initWithImage:SLSDashedCircleImage(40.0, pal.textPrimary)] autorelease];
            dash.frame = CGRectMake((cellW - 40.0) / 2.0, (cellH - 40.0) / 2.0, 40.0, 40.0);
            dash.userInteractionEnabled = NO;
            [add addSubview:dash];
            UIImageView *plus = [[[UIImageView alloc] initWithImage:SLSGlyph(@"open", [UIColor clearColor])] autorelease];
            plus.hidden = YES;
            [add addSubview:plus];
            UILabel *pl = [[[SLLabel alloc] initWithFrame:CGRectMake((cellW - 40.0) / 2.0, (cellH - 40.0) / 2.0, 40.0, 40.0)] autorelease];
            pl.text = @"+";
            pl.font = [UIFont systemFontOfSize:20.0];
            pl.textColor = pal.textPrimary;
            pl.textAlignment = UITextAlignmentCenter;
            pl.userInteractionEnabled = NO;
            [add addSubview:pl];
            [self.scroll addSubview:add];
        }
    }
    NSInteger gridRows = (cellCount + 1) / 2;
    y += gridRows * (cellH + 12.0) - 12.0 + SLSSectionGap;

    // 底部导航（安卓 FlatCard：底栏样式 贴底/悬浮）
    SLSSectionTitle(self.scroll, &y, SLL(@"底部导航"), w, pal);
    UIView *dockCard = SLSCardView(self.scroll, y, 92.0, w, pal);
    UILabel *dockTitle = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 16.0, cw - 32.0, 20.0)] autorelease];
    dockTitle.text = SLL(@"底栏样式");
    dockTitle.font = [UIFont systemFontOfSize:14.0];
    dockTitle.textColor = pal.textPrimary;
    [dockCard addSubview:dockTitle];
    UIView *dockSeg = SLSSegmented(@[SLL(@"贴底"), SLL(@"悬浮")], p.navDock ? 1 : 0,
                                   0x7401, self, @selector(sl_dockTapped:), cw - 32.0, pal);
    dockSeg.frame = CGRectMake(16.0, 44.0, cw - 32.0, 32.0);
    [dockCard addSubview:dockSeg];
    y += 92.0 + SLSSectionGap;

    // 课程配色（安卓 CourseColorSection：统一底色/经典/跟随主题/自定义种子 + 色相 + 预览 + 重排）
    SLSSectionTitle(self.scroll, &y, SLL(@"课程配色"), w, pal);
    CGFloat innerW = cw - 32.0;
    CGFloat cardH = 16.0 + 32.0 + 4.0;
    BOOL customMode = (p.courseColorMode == 2 && !p.courseColorless);
    if (customMode) cardH += 20.0 + 8.0 + 40.0;
    cardH += 8.0 + 16.0 + 8.0 + 34.0;      // 预览标签 + 色块
    cardH += 8.0 + 44.0 + 16.0;            // 重排按钮
    UIView *ccCard = SLSCardView(self.scroll, y, cardH, w, pal);
    NSInteger ccSel = p.courseColorless ? 0 : (p.courseColorMode == 0 ? 1 : (p.courseColorMode == 1 ? 2 : 3));
    UIView *ccSeg = SLSSegmented(@[SLL(@"统一底色"), SLL(@"经典"), SLL(@"跟随主题"), SLL(@"自定义种子")],
                                 ccSel, 0x7501, self, @selector(sl_courseModeTapped:), innerW, pal);
    ccSeg.frame = CGRectMake(16.0, 16.0, innerW, 32.0);
    [ccCard addSubview:ccSeg];
    CGFloat cy = 16.0 + 32.0 + 4.0;
    if (customMode) {
        UILabel *lbl = [[[SLLabel alloc] initWithFrame:CGRectMake(24.0, cy, innerW - 16.0 - 56.0, 20.0)] autorelease];
        lbl.text = SLL(@"基准色相");
        lbl.font = [UIFont systemFontOfSize:12.0];
        lbl.textColor = pal.textSecondary;
        [ccCard addSubview:lbl];
        UILabel *val = [[[SLLabel alloc] initWithFrame:CGRectMake(ccCard.frame.size.width - 16.0 - 56.0, cy, 48.0, 20.0)] autorelease];
        double seed = p.courseColorSeedHue >= 0 ? p.courseColorSeedHue : 265.0;
        val.text = [NSString stringWithFormat:@"%ld°", (long)round(seed)];
        val.font = [UIFont boldSystemFontOfSize:12.0];
        val.textColor = pal.textPrimary;
        val.textAlignment = UITextAlignmentRight;
        val.tag = 0x7506;
        [ccCard addSubview:val];
        self.hueSlider = SLSSlider(0, 360, seed, 0x7505, self, @selector(sl_hueChanged:), pal);
        [self.hueSlider addTarget:self action:@selector(sl_hueCommitted:)
                 forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
        self.hueSlider.frame = CGRectMake(24.0, cy + 20.0 + 4.0, innerW - 16.0, 40.0);
        [ccCard addSubview:self.hueSlider];
        cy += 20.0 + 8.0 + 40.0;
    }
    UILabel *preview = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, cy + 8.0, innerW, 16.0)] autorelease];
    preview.text = SLL(@"预览");
    preview.font = [UIFont boldSystemFontOfSize:12.0];
    preview.textColor = pal.textSecondary;
    [ccCard addSubview:preview];

    SLTimeTable *table = [[SLDatabase shared] defaultTimeTable];
    NSArray *courses = table ? [[SLDatabase shared] coursesForTableId:table.tableId] : @[];
    NSMutableArray *chips = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (SLCourse *c in courses) {
        NSString *gid = c.groupId.length > 0 ? c.groupId : c.courseName;
        if (gid.length == 0 || [seen containsObject:gid]) continue;
        [seen addObject:gid];
        [chips addObject:c];
        if (chips.count >= 5) break;
    }
    if (chips.count == 0) {
        NSArray *demo = @[SLL(@"高等数学"), SLL(@"大学英语"), SLL(@"数据结构"), SLL(@"物理学"), SLL(@"体育")];
        CGFloat chipX = 16.0;
        for (NSString *name in demo) {
            UIFont *cf = [UIFont systemFontOfSize:12.0];
            CGFloat tw = [name sizeWithFont:cf].width + 24.0;
            UIView *chip = [[[UIView alloc] initWithFrame:CGRectMake(chipX, cy + 32.0, tw, 26.0)] autorelease];
            chip.backgroundColor = p.courseColorless ? pal.secondaryContainer : pal.surfaceContainerHigh;
            chip.layer.cornerRadius = 8.0;
            UILabel *cl = [[[SLLabel alloc] initWithFrame:CGRectMake(12.0, 0, tw - 24.0, 26.0)] autorelease];
            cl.text = name;
            cl.font = cf;
            cl.textColor = pal.textPrimary;
            [chip addSubview:cl];
            [ccCard addSubview:chip];
            chipX += tw + 8.0;
        }
    } else {
        CGFloat chipX = 16.0;
        for (SLCourse *c in chips) {
            NSString *name = c.courseName.length > 0 ? c.courseName : c.groupId;
            UIFont *cf = [UIFont systemFontOfSize:12.0];
            CGFloat tw = [name sizeWithFont:cf].width + 24.0;
            if (chipX + tw > cw - 16.0) break;
            UIColor *bg = [SLCourseColorUtil colorForCourse:c dark:pal.isDark colorless:p.courseColorless];
            UIView *chip = [[[UIView alloc] initWithFrame:CGRectMake(chipX, cy + 32.0, tw, 26.0)] autorelease];
            chip.backgroundColor = bg;
            chip.layer.cornerRadius = 8.0;
            UILabel *cl = [[[SLLabel alloc] initWithFrame:CGRectMake(12.0, 0, tw - 24.0, 26.0)] autorelease];
            cl.text = name;
            cl.font = cf;
            cl.textColor = [SLCourseColorUtil contrastTextColorForBackground:bg];
            [chip addSubview:cl];
            [ccCard addSubview:chip];
            chipX += tw + 8.0;
        }
    }
    UIButton *recalc = SLSTonalButton(16.0, cardH - 16.0 - 44.0, innerW, SLL(@"重新编排所有课程配色"),
                                     0x7504, self, @selector(sl_recalcTapped), pal);
    [ccCard addSubview:recalc];
    y += cardH + SLSSectionGap;

    self.scroll.contentSize = CGSizeMake(w, y);
    self.builtWidth = w;
}

#pragma mark - 动作

- (void)sl_themeModeTapped:(UIButton *)b {
    [SLAppPrefs shared].darkMode = (b.tag - 0x7001 == 1);
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self rebuildContent];
}

- (void)sl_themeTapped:(UIButton *)b {
    NSInteger idx = b.tag - 0x7100;
    NSArray *presets = [SLCourseColorUtil presetThemes];
    if (idx < 0) return;
    if (idx < (NSInteger)presets.count) {
        [SLAppPrefs shared].themeKey = presets[idx][@"key"];
    } else {
        NSInteger ci = idx - (NSInteger)presets.count;
        if (ci >= (NSInteger)self.customThemes.count) return;
        [SLAppPrefs shared].themeKey = [NSString stringWithFormat:@"custom:%@", self.customThemes[ci][@"id"]];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self rebuildContent];
}

- (void)sl_editThemeTapped:(UIButton *)b {
    NSInteger ci = b.tag - 0x7200;
    if (ci < 0 || ci >= (NSInteger)self.customThemes.count) return;
    NSString *key = [NSString stringWithFormat:@"custom:%@", self.customThemes[ci][@"id"]];
    SLCustomThemeEditorViewController *vc = [[[SLCustomThemeEditorViewController alloc] initWithEditingKey:key] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)sl_newThemeTapped {
    SLCustomThemeEditorViewController *vc = [[[SLCustomThemeEditorViewController alloc] initWithEditingKey:nil] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)sl_dockTapped:(UIButton *)b {
    [SLAppPrefs shared].navDock = (b.tag - 0x7401 == 1);
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self rebuildContent];
}

- (void)sl_courseModeTapped:(UIButton *)b {
    NSInteger idx = b.tag - 0x7501;
    SLAppPrefs *p = [SLAppPrefs shared];
    if (idx == 0) {
        p.courseColorless = YES;
    } else {
        p.courseColorless = NO;
        p.courseColorMode = idx - 1;
        if (idx == 3 && p.courseColorSeedHue < 0) p.courseColorSeedHue = 265.0;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self rebuildContent];
}

- (void)sl_hueChanged:(UISlider *)s {
    SLAppPrefs *p = [SLAppPrefs shared];
    p.courseColorless = NO;
    p.courseColorMode = 2;
    p.courseColorSeedHue = s.value;
    UILabel *val = (UILabel *)[self.scroll viewWithTag:0x7506];
    if ([val isKindOfClass:[UILabel class]]) {
        val.text = [NSString stringWithFormat:@"%ld\u00b0", (long)round(s.value)];
    }
}

// 拖动过程中不重建滚动层（会把正在拖的滑杆一起移除），松手后再整体重排配色。
- (void)sl_hueCommitted:(UISlider *)s {
    (void)s;
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self rebuildContent];
}

- (void)sl_recalcTapped {
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"已重新计算")
                                                 message:SLL(@"所有课程卡片已按当前配色模式重新着色。")
                                                delegate:nil
                                       cancelButtonTitle:SLL(@"好")
                                       otherButtonTitles:nil] autorelease];
    [av show];
}

@end

#pragma mark - SLCustomThemeEditorViewController

@interface SLCustomThemeEditorViewController ()
@property (nonatomic, copy) NSString *existingKey; // nil = 新建
@property (nonatomic, retain) UITextField *nameField;
@property (nonatomic, retain) UISlider *primaryHueSlider;
@property (nonatomic, retain) UISlider *secondaryHueSlider;
@property (nonatomic, retain) UISlider *surfaceHueSlider;
@property (nonatomic, retain) UISlider *surfaceChromaSlider;
@property (nonatomic, retain) UIView *previewCard;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLCustomThemeEditorViewController

- (instancetype)initWithEditingKey:(NSString *)existingKey {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) { self.existingKey = existingKey; }
    return self;
}

- (void)dealloc {
    [_existingKey release];
    [_nameField release];
    [_primaryHueSlider release];
    [_secondaryHueSlider release];
    [_surfaceHueSlider release];
    [_surfaceChromaSlider release];
    [_previewCard release];
    [_scroll release];
    [super dealloc];
}

- (CGFloat)sl_hueOfHex:(NSString *)hex fallback:(CGFloat)fallback {
    if (!hex) return fallback;
    UIColor *c = [SLCourseColorUtil colorFromHex:hex];
    CGFloat h, s, v, a;
    [c getHue:&h saturation:&s brightness:&v alpha:&a];
    if (s < 0.02) return fallback;
    return h * 360.0;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.existingKey ? SLL(@"编辑自定义主题") : SLL(@"新建自定义主题");

    double primaryHue = 265, secondaryHue = 265, surfaceHue = 265, surfaceChroma = 8;
    NSString *initialName = SLL(@"我的主题");

    if (self.existingKey) {
        NSString *cid = [self.existingKey hasPrefix:@"custom:"] ? [self.existingKey substringFromIndex:7] : self.existingKey;
        for (NSDictionary *t in [SLAppearanceViewController sl_loadCustomThemes]) {
            if ([t[@"id"] isEqualToString:cid]) {
                initialName = t[@"name"] ?: initialName;
                primaryHue = [self sl_hueOfHex:t[@"primary"] fallback:primaryHue];
                secondaryHue = [self sl_hueOfHex:t[@"secondary"] fallback:secondaryHue];
                if (t[@"surfaceHue"]) surfaceHue = [t[@"surfaceHue"] doubleValue];
                if (t[@"surfaceChroma"]) surfaceChroma = [t[@"surfaceChroma"] doubleValue];
                break;
            }
        }
    }

    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];

    self.nameField = [[[UITextField alloc] initWithFrame:CGRectMake(16.0, 16.0, 200.0, 24.0)] autorelease];
    self.nameField.text = initialName;
    self.nameField.font = [UIFont systemFontOfSize:14.0];
    self.nameField.textColor = pal.textPrimary;
    self.nameField.backgroundColor = [UIColor clearColor];
    self.nameField.returnKeyType = UIReturnKeyDone;
    self.nameField.delegate = self;

    self.primaryHueSlider = SLSSlider(0, 360, primaryHue, 0, nil, nil, pal);
    self.secondaryHueSlider = SLSSlider(0, 360, secondaryHue, 0, nil, nil, pal);
    self.surfaceHueSlider = SLSSlider(0, 360, surfaceHue, 0, nil, nil, pal);
    self.surfaceChromaSlider = SLSSlider(0, 48, surfaceChroma, 0, nil, nil, pal);
    [self.primaryHueSlider addTarget:self action:@selector(sl_sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.secondaryHueSlider addTarget:self action:@selector(sl_sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.surfaceHueSlider addTarget:self action:@selector(sl_sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.surfaceChromaSlider addTarget:self action:@selector(sl_sliderChanged:) forControlEvents:UIControlEventValueChanged];
    self.builtWidth = 0.0;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

- (BOOL)textFieldShouldReturn:(UITextField *)textField { [textField resignFirstResponder]; return YES; }

- (UIColor *)sl_colorForHue:(CGFloat)hue {
    return [UIColor colorWithHue:hue / 360.0 saturation:0.55 brightness:0.84 alpha:1.0];
}

- (CGFloat)sl_sliderRow:(UIView *)card y:(CGFloat)y title:(NSString *)title slider:(UISlider *)slider value:(NSString *)value pal:(SLThemePalette *)pal {
    CGFloat cw = card.frame.size.width;
    UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, y, cw - 32.0 - 56.0, 20.0)] autorelease];
    l.text = title;
    l.font = [UIFont systemFontOfSize:14.0];
    l.textColor = pal.textPrimary;
    [card addSubview:l];
    UILabel *v = [[[SLLabel alloc] initWithFrame:CGRectMake(cw - 16.0 - 56.0, y, 56.0, 20.0)] autorelease];
    v.text = value;
    v.font = [UIFont systemFontOfSize:12.0];
    v.textColor = pal.textSecondary;
    v.textAlignment = UITextAlignmentRight;
    [card addSubview:v];
    slider.frame = CGRectMake(12.0, y + 20.0, cw - 24.0, 40.0);
    [card addSubview:slider];
    return y + 20.0 + 40.0 + 8.0;
}

- (void)rebuildContent {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;

    // 主题名称（安卓 TextField 整宽）
    UIView *nameCard = SLSCardView(self.scroll, y, 56.0, w, pal);
    UILabel *nameLabel = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 8.0, cw - 32.0, 14.0)] autorelease];
    nameLabel.text = SLL(@"主题名称");
    nameLabel.font = [UIFont systemFontOfSize:12.0];
    nameLabel.textColor = pal.textSecondary;
    [nameCard addSubview:nameLabel];
    self.nameField.frame = CGRectMake(16.0, 24.0, cw - 32.0, 26.0);
    [nameCard addSubview:self.nameField];
    y += 56.0 + SLSCardGap;

    // 预览
    SLSSectionTitle(self.scroll, &y, SLL(@"预览"), w, pal);
    UIView *pv = SLSCardView(self.scroll, y, 116.0, w, pal);
    UIView *bar = [[[UIView alloc] initWithFrame:CGRectMake(16.0, 16.0, cw - 32.0, 24.0)] autorelease];
    bar.backgroundColor = [self sl_colorForHue:self.primaryHueSlider.value];
    bar.layer.cornerRadius = 12.0;
    [pv addSubview:bar];
    NSArray *chipNames = @[SLL(@"高等数学"), SLL(@"大学英语"), SLL(@"数据结构")];
    for (NSInteger i = 0; i < 3; i++) {
        CGFloat chipW = (cw - 32.0 - 16.0) / 3.0;
        UIView *chip = [[[UIView alloc] initWithFrame:CGRectMake(16.0 + i * (chipW + 8.0), 52.0, chipW, 44.0)] autorelease];
        UIColor *bg = [self sl_colorForHue:self.primaryHueSlider.value + i * 40.0];
        chip.backgroundColor = bg;
        chip.layer.cornerRadius = 10.0;
        UILabel *cl = [[[SLLabel alloc] initWithFrame:CGRectMake(8.0, 0, chipW - 16.0, 44.0)] autorelease];
        cl.text = chipNames[i];
        cl.font = [UIFont systemFontOfSize:11.0];
        cl.textColor = [SLCourseColorUtil contrastTextColorForBackground:bg];
        cl.numberOfLines = 2;
        cl.textAlignment = UITextAlignmentCenter;
        [chip addSubview:cl];
        [pv addSubview:chip];
    }
    self.previewCard = pv;
    y += 116.0 + SLSSectionGap;

    // 手动微调（安卓「逐角色手选」；iOS 数据模型是色相/色度滑杆，沿用并呈现为微调）
    SLSSectionTitle(self.scroll, &y, SLL(@"手动微调"), w, pal);
    UIView *ctrl = SLSCardView(self.scroll, y, 16.0 + 4.0 * 68.0 + 8.0, w, pal);
    CGFloat cy = 16.0;
    cy = [self sl_sliderRow:ctrl y:cy title:SLL(@"主色相") slider:self.primaryHueSlider
                      value:[NSString stringWithFormat:@"%ld°", (long)round(self.primaryHueSlider.value)] pal:pal];
    cy = [self sl_sliderRow:ctrl y:cy title:SLL(@"次色相") slider:self.secondaryHueSlider
                      value:[NSString stringWithFormat:@"%ld°", (long)round(self.secondaryHueSlider.value)] pal:pal];
    cy = [self sl_sliderRow:ctrl y:cy title:SLL(@"表面色相") slider:self.surfaceHueSlider
                      value:[NSString stringWithFormat:@"%ld°", (long)round(self.surfaceHueSlider.value)] pal:pal];
    cy = [self sl_sliderRow:ctrl y:cy title:SLL(@"表面色度") slider:self.surfaceChromaSlider
                      value:[NSString stringWithFormat:@"%ld", (long)round(self.surfaceChromaSlider.value)] pal:pal];
    y += ctrl.frame.size.height + SLSSectionGap;
    SLSFooterText(self.scroll, &y, SLL(@"主色相决定强调色，次色相决定次级容器色，表面色相与色度决定背景和卡片基调。"), w, pal);

    UIButton *save = [UIButton buttonWithType:UIButtonTypeCustom];
    save.frame = CGRectMake(SLSInset, y, cw, 48.0);
    save.backgroundColor = pal.primary;
    save.layer.cornerRadius = 24.0;
    [save setTitle:SLL(@"保存") forState:UIControlStateNormal];
    [save setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    save.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
    [save addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:save];
    y += 48.0 + 12.0;

    if (self.existingKey) {
        UIButton *del = [UIButton buttonWithType:UIButtonTypeCustom];
        del.frame = CGRectMake(SLSInset, y, cw, 44.0);
        del.backgroundColor = pal.surfaceContainer;
        del.layer.cornerRadius = 22.0;
        [del setTitle:SLL(@"删除主题") forState:UIControlStateNormal];
        [del setTitleColor:[UIColor redColor] forState:UIControlStateNormal];
        del.titleLabel.font = [UIFont systemFontOfSize:14.0];
        [del addTarget:self action:@selector(sl_deleteTheme) forControlEvents:UIControlEventTouchUpInside];
        [self.scroll addSubview:del];
        y += 44.0;
    }

    self.scroll.contentSize = CGSizeMake(w, y + 24.0);
    self.builtWidth = w;
}

- (void)sl_sliderChanged:(UISlider *)slider {
    CGFloat cw = MAX(320.0, self.view.bounds.size.width) - SLSInset * 2.0;
    (void)cw;
    // 只重绘预览与数值，避免重建滚动层打断拖动。
    for (UIView *v in [self.previewCard.subviews copy]) {
        if (v.tag == 0x7901) [v removeFromSuperview];
    }
    UIView *bar = nil;
    for (UIView *v in self.previewCard.subviews) {
        if (v.frame.size.height == 24.0 && v.frame.origin.y == 16.0) bar = v;
    }
    bar.backgroundColor = [self sl_colorForHue:self.primaryHueSlider.value];
    NSInteger i = 0;
    for (UIView *v in self.previewCard.subviews) {
        if (v.frame.size.height == 44.0) {
            UIColor *bg = [self sl_colorForHue:self.primaryHueSlider.value + i * 40.0];
            v.backgroundColor = bg;
            [(UILabel *)[v.subviews lastObject] setTextColor:[SLCourseColorUtil contrastTextColorForBackground:bg]];
            i++;
        }
    }
}

- (void)saveTapped {
    [self.nameField resignFirstResponder];
    NSMutableArray *themes = [NSMutableArray arrayWithArray:[SLAppearanceViewController sl_loadCustomThemes]];
    NSString *cid = nil;
    if (self.existingKey) {
        cid = [self.existingKey hasPrefix:@"custom:"] ? [self.existingKey substringFromIndex:7] : self.existingKey;
        for (NSUInteger i = 0; i < themes.count; i++) {
            if ([themes[i][@"id"] isEqualToString:cid]) { [themes removeObjectAtIndex:i]; break; }
        }
    } else {
        cid = [[NSProcessInfo processInfo] globallyUniqueString];
    }
    NSString *name = self.nameField.text.length > 0 ? self.nameField.text : SLL(@"自定义主题");
    NSDictionary *entry = @{
        @"id": cid,
        @"name": name,
        @"primary": [SLCourseColorUtil hexFromColor:[self sl_colorForHue:self.primaryHueSlider.value]],
        @"secondary": [SLCourseColorUtil hexFromColor:[self sl_colorForHue:self.secondaryHueSlider.value]],
        @"surfaceHue": @(self.surfaceHueSlider.value),
        @"surfaceChroma": @(self.surfaceChromaSlider.value)
    };
    [themes addObject:entry];
    [SLAppearanceViewController sl_saveCustomThemes:themes];
    [SLAppPrefs shared].themeKey = [NSString stringWithFormat:@"custom:%@", cid];
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)sl_deleteTheme {
    if (!self.existingKey) return;
    NSString *cid = [self.existingKey hasPrefix:@"custom:"] ? [self.existingKey substringFromIndex:7] : self.existingKey;
    NSMutableArray *keep = [NSMutableArray array];
    for (NSDictionary *t in [SLAppearanceViewController sl_loadCustomThemes]) {
        if (![t[@"id"] isEqualToString:cid]) [keep addObject:t];
    }
    [SLAppearanceViewController sl_saveCustomThemes:keep];
    if ([[SLAppPrefs shared].themeKey isEqualToString:self.existingKey]) {
        [SLAppPrefs shared].themeKey = [SLCourseColorUtil presetThemes][0][@"key"];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self.navigationController popViewControllerAnimated:YES];
}

@end

@interface SLDisplaySettingsViewController ()
@property (nonatomic, retain) UISlider *gridScaleSlider;
@property (nonatomic, retain) UISlider *weekScaleSlider;
@property (nonatomic, retain) UISlider *cornerRatioSlider;
@property (nonatomic, retain) UISlider *conflictParameterSlider;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@property (nonatomic, assign) BOOL daysExpanded;
@property (nonatomic, assign) BOOL weekExpanded;
@property (nonatomic, assign) BOOL gridExpanded;
@property (nonatomic, assign) BOOL conflictExpanded;
@property (nonatomic, assign) BOOL holidayExpanded;
@end

@implementation SLDisplaySettingsViewController

enum {
    kSLDispShowViewSwitcher = 0,
    kSLDispShowDate = 1,
    kSLDispWeekHideEmpty = 2,
    kSLDispWeekAlias = 3,
    kSLDispGridAlias = 4,
    kSLDispGridAdaptive = 5,
    kSLDispGridPinch = 6,
    kSLDispGridEvening = 7,
    kSLDispGridSeparators = 8,
    kSLDispGridLongBreak = 9,
    kSLDispNearestBusy = 10,
    kSLDispNearestSchedule = 11,
    kSLDispNearestToday = 12,
    kSLDispHolidayGrey = 13,
    kSLDispWeekendGrey = 14,
    kSLDispIgnoreWorkday = 15
};

- (void)dealloc {
    [_gridScaleSlider release];
    [_weekScaleSlider release];
    [_cornerRatioSlider release];
    [_conflictParameterSlider release];
    [_scroll release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"课表设置");
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.builtWidth = 0.0;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

#pragma mark - 组件

- (CGFloat)sl_accordionHeader:(UIView *)card y:(CGFloat)y title:(NSString *)title expanded:(BOOL)exp tag:(NSInteger)tag pal:(SLThemePalette *)pal {
    UILabel *chev = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 0, 20.0, 20.0)] autorelease];
    chev.text = exp ? @"\u2303" : @"\u2304";
    chev.font = [UIFont systemFontOfSize:16.0];
    chev.textColor = pal.textSecondary;
    chev.textAlignment = UITextAlignmentCenter;
    CGFloat newY = SLSRow(card, y, nil, title, nil, chev, pal);
    UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
    hit.frame = CGRectMake(0, y, card.frame.size.width, newY - y);
    hit.tag = tag;
    [hit addTarget:self action:@selector(sl_accordionTapped:) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:hit];
    return newY;
}

- (CGFloat)sl_sliderRow:(UIView *)card y:(CGFloat)y title:(NSString *)title slider:(UISlider *)slider suffix:(NSString *)suffix pal:(SLThemePalette *)pal {
    CGFloat cw = card.frame.size.width;
    UIFont *f = [UIFont systemFontOfSize:14.0];
    UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, y + 8.0, cw - 32.0 - 60.0, 20.0)] autorelease];
    l.text = title;
    l.font = f;
    l.textColor = pal.textPrimary;
    [card addSubview:l];
    UILabel *v = [[[SLLabel alloc] initWithFrame:CGRectMake(cw - 16.0 - 60.0, y + 8.0, 60.0, 20.0)] autorelease];
    v.text = [NSString stringWithFormat:@"%ld%@", (long)round(slider.value * (suffix.length && [suffix isEqualToString:@"%"] ? 100.0 : 1.0)), suffix];
    v.font = [UIFont systemFontOfSize:12.0];
    v.textColor = pal.textSecondary;
    v.textAlignment = UITextAlignmentRight;
    v.tag = slider.tag + 100;
    [card addSubview:v];
    slider.frame = CGRectMake(12.0, y + 28.0, cw - 24.0, 40.0);
    [card addSubview:slider];
    return y + 28.0 + 40.0 + 4.0;
}

- (CGFloat)sl_toggleRow:(UIView *)card y:(CGFloat)y title:(NSString *)title subtitle:(NSString *)subtitle on:(BOOL)on tag:(NSInteger)tag pal:(SLThemePalette *)pal {
    UISwitch *sw = SLSSwitch(on, tag, self, @selector(sl_switchChanged:), pal);
    sw.frame = CGRectMake(0, 0, 51.0, 31.0);
    return SLSRow(card, y, nil, title, subtitle, sw, pal);
}

- (CGFloat)sl_toggleRow:(UIView *)card y:(CGFloat)y title:(NSString *)title on:(BOOL)on tag:(NSInteger)tag pal:(SLThemePalette *)pal {
    return [self sl_toggleRow:card y:y title:title subtitle:nil on:on tag:tag pal:pal];
}

- (CGFloat)sl_segmentedRow:(UIView *)card y:(CGFloat)y title:(NSString *)title
                   options:(NSArray *)options selected:(NSInteger)selected
                       tag:(NSInteger)tag pal:(SLThemePalette *)pal {
    CGFloat cw = card.frame.size.width;
    UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, y + 8.0, cw - 32.0, 20.0)] autorelease];
    l.text = title;
    l.font = [UIFont systemFontOfSize:14.0];
    l.textColor = pal.textPrimary;
    [card addSubview:l];
    UIView *seg = SLSSegmented(options, selected, tag, self, @selector(sl_segmentTapped:), cw - 32.0, pal);
    seg.frame = CGRectMake(16.0, y + 32.0, cw - 32.0, 32.0);
    [card addSubview:seg];
    return y + 32.0 + 32.0 + 8.0;
}

#pragma mark - 构建

- (void)rebuildContent {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    SLAppPrefs *p = [SLAppPrefs shared];

    self.gridScaleSlider = SLSSlider(0.7, 1.3, p.gridScale, 0x7701, self, @selector(sl_sliderChanged:), pal);
    self.weekScaleSlider = SLSSlider(0.7, 1.3, p.weekScale, 0x7702, self, @selector(sl_sliderChanged:), pal);
    self.cornerRatioSlider = SLSSlider(0.0, 2.0, p.gridCornerRatio, 0x7703, self, @selector(sl_sliderChanged:), pal);
    self.conflictParameterSlider = SLSSlider(4.0, 20.0, p.conflictStackInset, 0x7704, self, @selector(sl_sliderChanged:), pal);

    // ── 共同设置 ──
    SLSSectionTitle(self.scroll, &y, SLL(@"共同设置"), w, pal);

    // 默认视图
    CGFloat y0 = y;
    CGFloat baseH = 16.0 + 20.0 + 4.0 + 16.0 + 8.0 + 32.0 + 16.0;
    UIView *startCard = SLSCardView(self.scroll, y, baseH, w, pal);
    NSString *sv = p.startView ?: @"grid";
    NSInteger svIdx = [sv isEqualToString:@"grid"] ? 0 : ([sv isEqualToString:@"today"] ? 2 : 1);
    UILabel *svTitle = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 16.0, cw - 32.0, 20.0)] autorelease];
    svTitle.text = SLL(@"默认视图");
    svTitle.font = [UIFont systemFontOfSize:14.0];
    svTitle.textColor = pal.textPrimary;
    [startCard addSubview:svTitle];
    UILabel *svSub = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 36.0, cw - 32.0, 16.0)] autorelease];
    svSub.text = SLL(@"打开课表时默认展示的视图");
    svSub.font = [UIFont systemFontOfSize:12.0];
    svSub.textColor = pal.textSecondary;
    [startCard addSubview:svSub];
    UIView *svSeg = SLSSegmented(@[SLL(@"周视图"), SLL(@"网格"), SLL(@"今天")], svIdx, 0x7601, self, @selector(sl_segmentTapped:), cw - 32.0, pal);
    svSeg.frame = CGRectMake(16.0, baseH - 16.0 - 32.0, cw - 32.0, 32.0);
    [startCard addSubview:svSeg];
    y += baseH + SLSCardGap;

    // 视图切换栏
    UIView *swCard = SLSCardView(self.scroll, y, SLSRowHeight, w, pal);
    [self sl_toggleRow:swCard y:0.0 title:SLL(@"显示周视图/网格视图切换栏") subtitle:nil on:p.showViewSwitcher tag:kSLDispShowViewSwitcher pal:pal];
    y += SLSRowHeight + SLSCardGap;

    // 显示星期（手风琴）
    {
        CGFloat h = SLSRowHeight;
        if (self.daysExpanded) h += 7.0 * 52.0;
        UIView *card = SLSCardView(self.scroll, y, h, w, pal);
        CGFloat cy = [self sl_accordionHeader:card y:0.0 title:SLL(@"显示星期") expanded:self.daysExpanded tag:0x7801 pal:pal];
        if (self.daysExpanded) {
            NSMutableSet *set = [NSMutableSet set];
            for (NSString *s in [p.visibleDays componentsSeparatedByString:@","]) [set addObject:s];
            NSArray *names = @[SLL(@"周一"), SLL(@"周二"), SLL(@"周三"), SLL(@"周四"), SLL(@"周五"), SLL(@"周六"), SLL(@"周日")];
            for (NSInteger d = 1; d <= 7; d++) {
                NSString *key = [NSString stringWithFormat:@"%ld", (long)d];
                BOOL on = [set containsObject:key];
                UISwitch *sw = SLSSwitch(on, 0x7820 + d, self, @selector(sl_switchChanged:), pal);
                sw.frame = CGRectMake(0, 0, 51.0, 31.0);
                SLSRow(card, cy, nil, names[d - 1], nil, sw, pal);
                cy += 48.0;
                if (d < 7) SLSDivider(card, cy, pal);
            }
        }
        y += h + SLSCardGap;
    }

    // 表头显示日期
    {
        UIView *card = SLSCardView(self.scroll, y, 60.0, w, pal);
        [self sl_toggleRow:card y:4.0 title:SLL(@"表头显示日期") subtitle:nil on:p.showDate tag:kSLDispShowDate pal:pal];
        y += 60.0 + SLSCardGap;
    }

    // 课程时间显示
    {
        CGFloat h = 16.0 + 20.0 + 4.0 + 16.0 + 8.0 + 32.0 + 16.0;
        UIView *card = SLSCardView(self.scroll, y, h, w, pal);
        UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 16.0, cw - 32.0, 20.0)] autorelease];
        t.text = SLL(@"课程时间显示");
        t.font = [UIFont systemFontOfSize:14.0];
        t.textColor = pal.textPrimary;
        [card addSubview:t];
        UILabel *s = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, 36.0, cw - 32.0, 16.0)] autorelease];
        s.text = SLL(@"选择以节次或具体时间显示");
        s.font = [UIFont systemFontOfSize:12.0];
        s.textColor = pal.textSecondary;
        [card addSubview:s];
        NSInteger dmIdx = [p.displayMode isEqualToString:@"time"] ? 1 : 0;
        UIView *seg = SLSSegmented(@[SLL(@"节次"), SLL(@"时间")], dmIdx, 0x7602, self, @selector(sl_segmentTapped:), cw - 32.0, pal);
        seg.frame = CGRectMake(16.0, h - 16.0 - 32.0, cw - 32.0, 32.0);
        [card addSubview:seg];
        y += h + SLSCardGap;
    }

    // 没课时显示最近有课的一天
    {
        CGFloat base = 16.0 + 20.0 + 16.0 + 8.0 + 20.0 + 16.0;
        CGFloat h = 16.0 + 4.0;
        h += 52.0;
        if (p.nearestBusyDay) h += 8.0 + 32.0 + 8.0 + 16.0 + 52.0 * 3.0 + 8.0;
        h += 16.0;
        h = MAX(h, base);
        UIView *card = SLSCardView(self.scroll, y, h, w, pal);
        CGFloat cy = 8.0;
        cy = [self sl_toggleRow:card y:cy title:SLL(@"没课时显示最近有课的一天")
                       subtitle:SLL(@"当天无课时，自动切换到最近有课的一天")
                             on:p.nearestBusyDay tag:kSLDispNearestBusy pal:pal];
        if (p.nearestBusyDay) {
            SLSDivider(card, cy, pal);
            cy += 8.0;
            UILabel *tl = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, cy, cw - 32.0, 20.0)] autorelease];
            tl.text = SLL(@"切换时机");
            tl.font = [UIFont systemFontOfSize:14.0];
            tl.textColor = pal.textPrimary;
            [card addSubview:tl];
            cy += 24.0;
            NSInteger trig = [p.nearestBusyDayTrigger isEqualToString:@"empty_day"] ? 1 : 0;
            UIView *seg = SLSSegmented(@[SLL(@"下课后"), SLL(@"空白日")], trig, 0x7605, self, @selector(sl_segmentTapped:), cw - 32.0, pal);
            seg.frame = CGRectMake(16.0, cy, cw - 32.0, 32.0);
            [card addSubview:seg];
            cy += 32.0 + 6.0;
            UILabel *ts = [[[SLLabel alloc] initWithFrame:CGRectMake(16.0, cy, cw - 32.0, 16.0)] autorelease];
            ts.text = SLL(@"下课后：当天课程结束后切换；空白日：进入无课的一天即切换。");
            ts.font = [UIFont systemFontOfSize:12.0];
            ts.textColor = pal.textSecondary;
            [card addSubview:ts];
            cy += 16.0 + 6.0;
            cy = [self sl_toggleRow:card y:cy title:SLL(@"课表页") on:p.nearestBusyDaySchedule tag:kSLDispNearestSchedule pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"今天页") on:p.nearestBusyDayToday tag:kSLDispNearestToday pal:pal];
        }
        y += h + SLSCardGap;
    }
    SLSFooterText(self.scroll, &y, SLL(@"部分基础显示选项会同步应用到桌面小组件。"), w, pal);
    y += SLSSectionGap - 8.0;

    // ── 视图专属设置 ──
    SLSSectionTitle(self.scroll, &y, SLL(@"视图专属设置"), w, pal);

    // 周视图
    {
        CGFloat h = SLSRowHeight;
        if (self.weekExpanded) h += 72.0 + 52.0 * 2.0;
        UIView *card = SLSCardView(self.scroll, y, h, w, pal);
        CGFloat cy = [self sl_accordionHeader:card y:0.0 title:SLL(@"周视图") expanded:self.weekExpanded tag:0x7802 pal:pal];
        if (self.weekExpanded) {
            cy = [self sl_sliderRow:card y:cy title:SLL(@"周视图整体缩放") slider:self.weekScaleSlider suffix:@"%" pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"周视图隐藏无课日") on:p.weekHideEmptyDays tag:kSLDispWeekHideEmpty pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"周视图显示课程别名") on:p.weekUseAlias tag:kSLDispWeekAlias pal:pal];
        }
        y += h + SLSCardGap;
    }

    // 网格
    {
        CGFloat h = SLSRowHeight;
        if (self.gridExpanded) {
            h += 60.0 * 2.0;
            h += 32.0 + 40.0;
            h += 56.0 * 6.0;
            if (p.gridAutoHideEmptyEvening) h += 56.0;
        }
        UIView *card = SLSCardView(self.scroll, y, h, w, pal);
        CGFloat cy = [self sl_accordionHeader:card y:0.0 title:SLL(@"网格") expanded:self.gridExpanded tag:0x7803 pal:pal];
        if (self.gridExpanded) {
            cy = [self sl_sliderRow:card y:cy title:SLL(@"网格整体缩放") slider:self.gridScaleSlider suffix:@"%" pal:pal];
            cy = [self sl_sliderRow:card y:cy title:SLL(@"课程卡片圆角比例") slider:self.cornerRatioSlider suffix:@"%" pal:pal];
            NSInteger si = [p.gridSubInfo isEqualToString:@"teacher"] ? 1 : ([p.gridSubInfo isEqualToString:@"none"] ? 2 : 0);
            cy = [self sl_segmentedRow:card y:cy title:SLL(@"网格副信息") options:@[SLL(@"教室"), SLL(@"教师"), SLL(@"不显示")]
                              selected:si tag:0x7604 pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"网格显示课程别名") on:p.gridUseAlias tag:kSLDispGridAlias pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"网格自适应高度") on:p.gridAdaptiveHeight tag:kSLDispGridAdaptive pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"网格双指缩放") on:p.gridPinchZoom tag:kSLDispGridPinch pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"自动隐藏空闲晚间") on:p.gridAutoHideEmptyEvening tag:kSLDispGridEvening pal:pal];
            if (p.gridAutoHideEmptyEvening) {
                UILabel *e = [[[SLLabel alloc] initWithFrame:CGRectMake(32.0, cy + 18.0, cw - 64.0 - 80.0, 20.0)] autorelease];
                e.text = [NSString stringWithFormat:SLL(@"晚间开始 %@"), p.gridEveningStart];
                e.font = [UIFont systemFontOfSize:12.0];
                e.textColor = pal.textSecondary;
                [card addSubview:e];
                cy += 56.0;
            }
            cy = [self sl_toggleRow:card y:cy title:SLL(@"网格显示分隔线") on:p.gridShowSeparators tag:kSLDispGridSeparators pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"网格长课间留白") on:p.gridLongBreakSpacing tag:kSLDispGridLongBreak pal:pal];
        }
        y += h + SLSCardGap;
    }

    // 冲突课程样式
    {
        CGFloat h = SLSRowHeight;
        if (self.conflictExpanded) h += 32.0 + 40.0 + 60.0;
        UIView *card = SLSCardView(self.scroll, y, h, w, pal);
        CGFloat cy = [self sl_accordionHeader:card y:0.0 title:SLL(@"冲突课程样式") expanded:self.conflictExpanded tag:0x7804 pal:pal];
        if (self.conflictExpanded) {
            NSInteger ci = [p.conflictStyle isEqualToString:@"stack"] ? 0 : ([p.conflictStyle isEqualToString:@"fold"] ? 1 : 2);
            UIView *seg = SLSSegmented(@[SLL(@"堆叠"), SLL(@"折叠"), SLL(@"轨道")], ci, 0x7603, self, @selector(sl_segmentTapped:), cw - 32.0, pal);
            seg.frame = CGRectMake(16.0, cy + 6.0, cw - 32.0, 32.0);
            [card addSubview:seg];
            cy += 32.0 + 12.0;
            if ([p.conflictStyle isEqualToString:@"stack"]) {
                self.conflictParameterSlider.minimumValue = 4.0f; self.conflictParameterSlider.maximumValue = 20.0f;
                self.conflictParameterSlider.value = (float)p.conflictStackInset;
            } else if ([p.conflictStyle isEqualToString:@"rail"]) {
                self.conflictParameterSlider.minimumValue = 4.0f; self.conflictParameterSlider.maximumValue = 20.0f;
                self.conflictParameterSlider.value = (float)p.conflictRailInset;
            } else {
                self.conflictParameterSlider.minimumValue = 8.0f; self.conflictParameterSlider.maximumValue = 28.0f;
                self.conflictParameterSlider.value = (float)p.conflictFoldSize;
            }
            [self sl_sliderRow:card y:cy title:SLL(@"参数") slider:self.conflictParameterSlider suffix:@"dp" pal:pal];
        }
        y += h + SLSCardGap;
    }

    // 节假日显示
    {
        CGFloat h = SLSRowHeight;
        if (self.holidayExpanded) h += 60.0 + 60.0 + (p.holidayGreyWeekend ? 60.0 : 0.0) + 72.0;
        UIView *card = SLSCardView(self.scroll, y, h, w, pal);
        CGFloat cy = [self sl_accordionHeader:card y:0.0 title:SLL(@"节假日显示") expanded:self.holidayExpanded tag:0x7805 pal:pal];
        if (self.holidayExpanded) {
            cy = [self sl_toggleRow:card y:cy title:SLL(@"法定节假日置灰") subtitle:SLL(@"节假日当天不显示课程色块") on:p.holidayGreyHoliday tag:kSLDispHolidayGrey pal:pal];
            cy = [self sl_toggleRow:card y:cy title:SLL(@"周末置灰") subtitle:SLL(@"普通周末也按休息日显示") on:p.holidayGreyWeekend tag:kSLDispWeekendGrey pal:pal];
            if (p.holidayGreyWeekend) {
                cy = [self sl_toggleRow:card y:cy title:SLL(@"工作日可见") subtitle:SLL(@"调休补班日按工作日显示") on:p.holidayIgnoreWorkday tag:kSLDispIgnoreWorkday pal:pal];
            }
            NSInteger hs = [p.holidayStyle isEqualToString:@"strikethrough"] ? 1 : 0;
            cy = [self sl_segmentedRow:card y:cy title:SLL(@"节假日样式") options:@[SLL(@"置灰"), SLL(@"删除线")]
                              selected:hs tag:0x7606 pal:pal];
        }
        y += h + SLSCardGap;
    }

    self.scroll.contentSize = CGSizeMake(w, y + 24.0);
    self.builtWidth = w;
    (void)y0;
}

#pragma mark - 动作

- (void)sl_accordionTapped:(UIButton *)b {
    if (b.tag == 0x7801) self.daysExpanded = !self.daysExpanded;
    else if (b.tag == 0x7802) self.weekExpanded = !self.weekExpanded;
    else if (b.tag == 0x7803) self.gridExpanded = !self.gridExpanded;
    else if (b.tag == 0x7804) self.conflictExpanded = !self.conflictExpanded;
    else if (b.tag == 0x7805) self.holidayExpanded = !self.holidayExpanded;
    [self rebuildContent];
}

- (void)sl_switchChanged:(UISwitch *)sw {
    SLAppPrefs *p = [SLAppPrefs shared];
    if (sw.tag >= 0x7821 && sw.tag <= 0x7827) {
        NSInteger day = sw.tag - 0x7820;
        NSMutableSet *set = [NSMutableSet set];
        for (NSString *s in [p.visibleDays componentsSeparatedByString:@","]) [set addObject:s];
        NSString *key = [NSString stringWithFormat:@"%ld", (long)day];
        if (sw.on) [set addObject:key]; else [set removeObject:key];
        if (set.count == 0) { [set addObject:key]; sw.on = YES; }
        NSArray *sorted = [[set allObjects] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            return [a integerValue] < [b integerValue] ? NSOrderedAscending : NSOrderedDescending;
        }];
        p.visibleDays = [sorted componentsJoinedByString:@","];
        [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
        [self rebuildContent];
        return;
    }
    switch (sw.tag) {
        case kSLDispShowViewSwitcher: p.showViewSwitcher = sw.on; break;
        case kSLDispShowDate: p.showDate = sw.on; break;
        case kSLDispWeekHideEmpty: p.weekHideEmptyDays = sw.on; break;
        case kSLDispWeekAlias: p.weekUseAlias = sw.on; break;
        case kSLDispGridAlias: p.gridUseAlias = sw.on; break;
        case kSLDispGridAdaptive: p.gridAdaptiveHeight = sw.on; break;
        case kSLDispGridPinch: p.gridPinchZoom = sw.on; break;
        case kSLDispGridEvening: p.gridAutoHideEmptyEvening = sw.on; break;
        case kSLDispGridSeparators: p.gridShowSeparators = sw.on; break;
        case kSLDispGridLongBreak: p.gridLongBreakSpacing = sw.on; break;
        case kSLDispNearestBusy: p.nearestBusyDay = sw.on; break;
        case kSLDispNearestSchedule: p.nearestBusyDaySchedule = sw.on; break;
        case kSLDispNearestToday: p.nearestBusyDayToday = sw.on; break;
        case kSLDispHolidayGrey: p.holidayGreyHoliday = sw.on; break;
        case kSLDispWeekendGrey: p.holidayGreyWeekend = sw.on; break;
        case kSLDispIgnoreWorkday: p.holidayIgnoreWorkday = sw.on; break;
        default: break;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self rebuildContent];
}

- (void)sl_segmentTapped:(UIButton *)b {
    SLAppPrefs *p = [SLAppPrefs shared];
    NSInteger idx = b.tag % 100;
    NSInteger group = b.tag - idx;
    if (group == 0x7601) {
        p.startView = idx == 0 ? @"grid" : (idx == 1 ? @"cards" : @"today");
    } else if (group == 0x7602) {
        p.displayMode = idx == 1 ? @"time" : @"node";
    } else if (group == 0x7603) {
        p.conflictStyle = idx == 0 ? @"stack" : (idx == 1 ? @"fold" : @"rail");
    } else if (group == 0x7604) {
        p.gridSubInfo = idx == 0 ? @"room" : (idx == 1 ? @"teacher" : @"none");
    } else if (group == 0x7605) {
        p.nearestBusyDayTrigger = idx == 1 ? @"empty_day" : @"after_classes";
    } else if (group == 0x7606) {
        p.holidayStyle = idx == 1 ? @"strikethrough" : @"grey";
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self rebuildContent];
}

- (void)sl_sliderChanged:(UISlider *)slider {
    SLAppPrefs *p = [SLAppPrefs shared];
    if (slider.tag == 0x7701) {
        double v = round(slider.value * 20.0) / 20.0; slider.value = (float)v; p.gridScale = v;
    } else if (slider.tag == 0x7702) {
        double v = round(slider.value * 20.0) / 20.0; slider.value = (float)v; p.weekScale = v;
    } else if (slider.tag == 0x7703) {
        double v = round(slider.value * 20.0) / 20.0; slider.value = (float)v; p.gridCornerRatio = v;
    } else if (slider.tag == 0x7704) {
        double v = round(slider.value); slider.value = (float)v;
        if ([p.conflictStyle isEqualToString:@"stack"]) p.conflictStackInset = v;
        else if ([p.conflictStyle isEqualToString:@"rail"]) p.conflictRailInset = v;
        else p.conflictFoldSize = v;
    }
    UILabel *val = (UILabel *)[self.scroll viewWithTag:slider.tag + 100];
    if (val) {
        BOOL pct = (slider.tag != 0x7704);
        val.text = pct ? [NSString stringWithFormat:@"%ld%%", (long)round(slider.value * 100.0)]
                       : [NSString stringWithFormat:@"%lddp", (long)round(slider.value)];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
}

@end

#pragma mark - SLReminderSettingsViewController

@implementation SLReminderSettingsViewController {
    UIScrollView *_scrollView;
    CGFloat _builtWidth;
}

enum {
    kSLRemTagMaster = 20,
    kSLRemTagBefore = 21,
    kSLRemTagDaily = 22,
    kSLRemTagToday = 23,
    kSLRemTagTomorrow = 24,
    kSLRemTagRulesMaster = 25,
    kSLRemTagRulesHoliday = 26,
    kSLRemTagRulesTransfer = 27,
    kSLRemTagRulesMakeup = 28,
    kSLRemTagRulesWeekend = 29,
    kSLRemTagTimeAlert = 9301,
    kSLRemTagBeforeAlert = 9302,
    kSLRemTagTomorrowAlert = 9303
};

- (instancetype)init {
    self = [super init];
    if (self) self.title = SLL(@"提醒");
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_scrollView release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.wantsFullScreenLayout = YES;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    _scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scrollView.backgroundColor = pal.background;
    _scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:_scrollView];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadContent)
                                                 name:SLPrefsChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadContent];
    SLInstallAndroidHeader(self, SLL(@"提醒"), nil, nil, nil);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!_scrollView) return;
    SLSLayoutScrollPage(self, nil, _scrollView);
    if (fabs(_builtWidth - self.view.bounds.size.width) > 0.5) [self reloadContent];
}

- (BOOL)sl_notificationsDisabled {
    return ([[UIApplication sharedApplication] enabledRemoteNotificationTypes] == UIRemoteNotificationTypeNone);
}

- (CGFloat)sl_minutesRowInCard:(UIView *)card y:(CGFloat)y value:(NSInteger)minutes pal:(SLThemePalette *)pal {
    CGFloat cw = card.frame.size.width;
    UILabel *label = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, y, 90.0, 56.0)] autorelease];
    label.text = SLL(@"提前");
    label.font = [UIFont systemFontOfSize:14.0];
    label.textColor = pal.textPrimary;
    [card addSubview:label];

    UILabel *unit = [[[SLLabel alloc] initWithFrame:CGRectMake(cw - SLSInset - 40.0, y, 40.0, 56.0)] autorelease];
    unit.text = SLL(@"分钟");
    unit.font = [UIFont systemFontOfSize:14.0];
    unit.textColor = pal.textSecondary;
    unit.textAlignment = UITextAlignmentRight;
    [card addSubview:unit];

    UITextField *field = [[[UITextField alloc] initWithFrame:CGRectMake(cw - SLSInset - 40.0 - 8.0 - 84.0, y + 10.0, 84.0, 36.0)] autorelease];
    field.text = [NSString stringWithFormat:@"%ld", (long)minutes];
    field.keyboardType = UIKeyboardTypeNumberPad;
    field.textAlignment = UITextAlignmentCenter;
    field.font = [UIFont systemFontOfSize:14.0];
    field.textColor = pal.textPrimary;
    field.backgroundColor = pal.surfaceContainerHigh;
    field.tag = 0x9001;
    field.delegate = self;
    field.layer.cornerRadius = 10.0;
    [field addTarget:self action:@selector(sl_minutesEditingEnded:) forControlEvents:UIControlEventEditingDidEnd];
    [card addSubview:field];
    return y + 56.0;
}

- (void)reloadContent {
    if (!_scrollView) return;
    CGFloat keep = _scrollView.contentOffset.y;
    for (UIView *v in [_scrollView.subviews copy]) [v removeFromSuperview];

    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    _scrollView.backgroundColor = pal.background;
    SLAppPrefs *p = [SLAppPrefs shared];
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    _builtWidth = w;

    // 1. 开启提醒
    {
        UIView *card = SLSCardView(_scrollView, y, 52.0, w, pal);
        UISwitch *sw = SLSSwitch(p.reminderMaster, kSLRemTagMaster, self, @selector(sl_switchChanged:), pal);
        sw.frame = CGRectMake(0, 0, 79.0, 27.0);
        CGFloat cy = SLSRow(card, 0, [SLIcons sl_tintedImage:[SLIcons bellIcon] color:pal.primary],
                            SLL(@"开启提醒"), SLL(@"允许 Sleepy 发送课程通知"), sw, pal);
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
        y += cy + SLSCardGap;
    }

    // 2. 通知权限提示（权限未开启时）
    if ([self sl_notificationsDisabled]) {
        UIButton *btn = SLSTonalButton(SLSInset, y, cw, SLL(@"提醒权限需要处理"),
                                       0x9000, self, @selector(sl_notificationSettingsTapped), pal);
        [_scrollView addSubview:btn];
        y += 44.0 + SLSCardGap;
    }

    // 3. 需要提醒的课表
    {
        UIView *card = SLSCardView(_scrollView, y, 52.0, w, pal);
        UIImageView *chev = [[[UIImageView alloc] initWithImage:
            [SLIcons materialIcon:@"chevron_right" color:[pal.textSecondary colorWithAlphaComponent:0.55]]] autorelease];
        chev.frame = CGRectMake(0, 0, 20.0, 20.0);
        CGFloat cy = SLSRow(card, 0, [SLIcons sl_tintedImage:[SLIcons schoolIcon] color:pal.primary],
                            SLL(@"需要提醒的课表"), nil, chev, pal);
        UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
        hit.frame = CGRectMake(0, 0, cw, cy);
        [hit addTarget:self action:@selector(sl_openTableReminder) forControlEvents:UIControlEventTouchUpInside];
        [card insertSubview:hit atIndex:0];
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
        y += cy + SLSCardGap;
    }

    if (p.reminderMaster) {
        // 4. 每节课前提醒
        {
            UIView *card = SLSCardView(_scrollView, y, 52.0, w, pal);
            UISwitch *sw = SLSSwitch(p.beforeClassEnabled, kSLRemTagBefore, self, @selector(sl_switchChanged:), pal);
            sw.frame = CGRectMake(0, 0, 79.0, 27.0);
            CGFloat cy = SLSRow(card, 0, [SLIcons sl_tintedImage:[SLIcons schoolIcon] color:pal.primary],
                                SLL(@"每节课前提醒"), SLL(@"在每节课开始前提醒下节课信息"), sw, pal);
            if (p.beforeClassEnabled) {
                SLSDivider(card, cy, pal);
                cy = [self sl_minutesRowInCard:card y:cy value:p.beforeClassMinutes pal:pal];
            }
            card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
            y += cy + SLSCardGap;
        }

        // 5. 每日提醒
        {
            UIView *card = SLSCardView(_scrollView, y, 52.0, w, pal);
            UISwitch *sw = SLSSwitch(p.dailyReminderEnabled, kSLRemTagDaily, self, @selector(sl_switchChanged:), pal);
            sw.frame = CGRectMake(0, 0, 79.0, 27.0);
            CGFloat cy = SLSRow(card, 0, [SLIcons sl_tintedImage:[SLIcons clockScheduleIcon] color:pal.primary],
                                SLL(@"每日提醒"), SLL(@"每天定时推送今日摘要与明日预告"), sw, pal);
            if (p.dailyReminderEnabled) {
                SLSDivider(card, cy, pal);
                UISwitch *today = SLSSwitch(p.dailyReminderEnabled, kSLRemTagToday, self, @selector(sl_switchChanged:), pal);
                today.frame = CGRectMake(0, 0, 79.0, 27.0);
                cy = SLSRow(card, cy, nil, SLL(@"今日摘要"), SLL(@"在设定时间推送今日课程摘要"), today, pal);
                cy = SLSLinkRow(card, cy, nil, SLL(@"今日摘要时间"), nil, p.dailyReminderTime, 100, self, @selector(sl_valueRowTapped), pal);
                SLSDivider(card, cy, pal);
                UISwitch *tomorrow = SLSSwitch(p.tomorrowReminderEnabled, kSLRemTagTomorrow, self, @selector(sl_switchChanged:), pal);
                tomorrow.frame = CGRectMake(0, 0, 79.0, 27.0);
                cy = SLSRow(card, cy, nil, SLL(@"明日预告"), SLL(@"前一天晚上推送明日课程摘要"), tomorrow, pal);
                cy = SLSLinkRow(card, cy, nil, SLL(@"明日预告时间"), nil, p.tomorrowReminderTime, 101, self, @selector(sl_valueRowTapped), pal);
            }
            card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
            y += cy + SLSCardGap;
        }

        // 6. 按日期设置提醒
        {
            UIView *card = SLSCardView(_scrollView, y, 52.0, w, pal);
            UISwitch *sw = SLSSwitch(p.holidayReminderRulesEnabled, kSLRemTagRulesMaster, self, @selector(sl_switchChanged:), pal);
            sw.frame = CGRectMake(0, 0, 79.0, 27.0);
            CGFloat cy = SLSRow(card, 0, nil, SLL(@"按日期设置提醒"),
                                SLL(@"关闭时所有日期照常发送提醒；开启后可分别设置日期类型，同时影响每日摘要、课前提醒和上课自动勿扰。"),
                                sw, pal);
            if (p.holidayReminderRulesEnabled) {
                SLSDivider(card, cy, pal);
                cy += 12.0;
                NSString *adv = SLL(@"仅在开启时生效。映射按当前课表区分，周末不等于法定节假日，并影响四类提醒。");
                UIFont *sf = [UIFont systemFontOfSize:12.0];
                CGFloat advH = SLSTextHeight(adv, sf, cw - SLSInset * 2.0);
                UILabel *advL = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, cy, cw - SLSInset * 2.0, advH)] autorelease];
                advL.text = adv;
                advL.font = sf;
                advL.textColor = pal.textSecondary;
                advL.numberOfLines = 0;
                [card addSubview:advL];
                cy += advH + 8.0;

                NSArray *labels = @[SLL(@"法定节假日提醒"), SLL(@"调休放假日提醒"), SLL(@"补班日提醒"), SLL(@"普通周末提醒")];
                NSArray *tags = @[@(kSLRemTagRulesHoliday), @(kSLRemTagRulesTransfer),
                                  @(kSLRemTagRulesMakeup), @(kSLRemTagRulesWeekend)];
                NSArray *ons = @[@(p.reminderOnHoliday), @(p.reminderOnTransferHoliday),
                                 @(p.reminderOnMakeupWorkday), @(p.reminderOnNormalWeekend)];
                for (NSInteger i = 0; i < 4; i++) {
                    UISwitch *sub = SLSSwitch([ons[i] boolValue], [tags[i] integerValue], self, @selector(sl_switchChanged:), pal);
                    sub.frame = CGRectMake(0, 0, 79.0, 27.0);
                    cy = SLSRow(card, cy, nil, labels[i], nil, sub, pal);
                }
                UIButton *btn = SLSTonalButton(SLSInset, cy + 4.0, cw - SLSInset * 2.0,
                                               SLL(@"打开节假日调休设置"), 0x9003, self, @selector(sl_openHolidaySettings), pal);
                [card addSubview:btn];
                cy += 4.0 + 44.0 + 12.0;
            } else {
                cy += 12.0;
                NSString *off = SLL(@"当前未生效。关闭时所有日期照常提醒，子选项会保留。");
                UIFont *sf = [UIFont systemFontOfSize:12.0];
                CGFloat offH = SLSTextHeight(off, sf, cw - SLSInset * 2.0);
                UILabel *offL = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, cy, cw - SLSInset * 2.0, offH)] autorelease];
                offL.text = off;
                offL.font = sf;
                offL.textColor = pal.textSecondary;
                offL.numberOfLines = 0;
                [card addSubview:offL];
                cy += offH + 16.0;
            }
            card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
            y += cy + SLSCardGap;
        }
    }

    // 7. 权限与后台运行
    {
        UIView *card = SLSCardView(_scrollView, y, 52.0, w, pal);
        UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, 16.0, cw - SLSInset * 2.0, 20.0)] autorelease];
        t.text = SLL(@"权限与后台运行");
        t.font = [UIFont boldSystemFontOfSize:14.0];
        t.textColor = pal.textPrimary;
        [card addSubview:t];
        BOOL granted = ![self sl_notificationsDisabled];
        NSArray *labels = @[SLL(@"通知权限"), SLL(@"精确提醒")];
        NSArray *values = @[granted ? SLL(@"已满足") : SLL(@"未满足"), SLL(@"已满足")];
        CGFloat cy = 44.0;
        for (NSInteger i = 0; i < 2; i++) {
            UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, cy, cw - SLSInset * 2.0, 44.0)] autorelease];
            l.text = labels[i];
            l.font = [UIFont systemFontOfSize:14.0];
            l.textColor = pal.textPrimary;
            [card addSubview:l];
            UILabel *v = [[[SLLabel alloc] initWithFrame:CGRectMake(cw - SLSInset - 120.0, cy, 120.0, 44.0)] autorelease];
            v.text = values[i];
            v.font = [UIFont systemFontOfSize:14.0];
            v.textColor = (!granted && i == 0) ? pal.primary : pal.textSecondary;
            v.textAlignment = UITextAlignmentRight;
            [card addSubview:v];
            cy += 44.0;
        }
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy + 16.0);
        y += cy + 16.0;
    }

    _scrollView.contentSize = CGSizeMake(w, y + 24.0);
    if (keep > 0) _scrollView.contentOffset = CGPointMake(0, keep);
}

#pragma mark - Actions

- (void)sl_switchChanged:(UISwitch *)sw {
    SLAppPrefs *p = [SLAppPrefs shared];
    if (sw.tag == kSLRemTagMaster) p.reminderMaster = sw.on;
    else if (sw.tag == kSLRemTagBefore) p.beforeClassEnabled = sw.on;
    else if (sw.tag == kSLRemTagDaily) p.dailyReminderEnabled = sw.on;
    else if (sw.tag == kSLRemTagToday) p.dailyReminderEnabled = sw.on;
    else if (sw.tag == kSLRemTagTomorrow) p.tomorrowReminderEnabled = sw.on;
    else if (sw.tag == kSLRemTagRulesMaster) p.holidayReminderRulesEnabled = sw.on;
    else if (sw.tag == kSLRemTagRulesHoliday) p.reminderOnHoliday = sw.on;
    else if (sw.tag == kSLRemTagRulesTransfer) p.reminderOnTransferHoliday = sw.on;
    else if (sw.tag == kSLRemTagRulesMakeup) p.reminderOnMakeupWorkday = sw.on;
    else if (sw.tag == kSLRemTagRulesWeekend) p.reminderOnNormalWeekend = sw.on;
    [SLNotificationScheduler rescheduleAll];
    [self reloadContent];
}

- (void)sl_minutesEditingEnded:(UITextField *)field {
    NSInteger v = [field.text integerValue];
    if (v < 1) v = 1;
    if (v > 120) v = 120;
    [SLAppPrefs shared].beforeClassMinutes = v;
    [SLNotificationScheduler rescheduleAll];
    [self reloadContent];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)sl_valueRowTapped:(UIButton *)btn {
    SLAppPrefs *p = [SLAppPrefs shared];
    if (btn.tag == 100) {
        [self promptTime:kSLRemTagTimeAlert title:SLL(@"今日摘要时间") value:p.dailyReminderTime];
    } else if (btn.tag == 101) {
        [self promptTime:kSLRemTagTomorrowAlert title:SLL(@"明日预告时间") value:p.tomorrowReminderTime];
    }
}

- (void)sl_openTableReminder {
    [self.navigationController pushViewController:[[[SLTableReminderViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease] animated:YES];
}

- (void)sl_openHolidaySettings {
    [self.navigationController pushViewController:[[[SLHolidaySettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease] animated:YES];
}

- (void)sl_notificationSettingsTapped {
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"通知权限")
                                                 message:SLL(@"请在 设置 > 通知 中允许 Sleepy 发送通知。")
                                                delegate:nil cancelButtonTitle:SLL(@"好")
                                       otherButtonTitles:nil] autorelease];
    [av show];
}

- (void)promptTime:(NSInteger)tag title:(NSString *)title value:(NSString *)value {
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:title
                                                 message:SLL(@"格式 HH:mm，例如 07:00")
                                                delegate:self
                                       cancelButtonTitle:SLL(@"取消")
                                       otherButtonTitles:SLL(@"保存"), nil] autorelease];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    av.tag = tag;
    [av textFieldAtIndex:0].keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    [av textFieldAtIndex:0].text = value;
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex != 1) return;
    NSString *raw = [[[alertView textFieldAtIndex:0] text] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    SLAppPrefs *p = [SLAppPrefs shared];
    if (alertView.tag == kSLRemTagTimeAlert || alertView.tag == kSLRemTagTomorrowAlert) {
        NSInteger mins = [SLTimeTableUtils parseMinutes:raw];
        if (mins < 0) {
            UIAlertView *bad = [[[UIAlertView alloc] initWithTitle:SLL(@"时间格式不对")
                                                          message:SLL(@"请按 HH:mm 输入，例如 07:00")
                                                         delegate:nil cancelButtonTitle:SLL(@"好")
                                                otherButtonTitles:nil] autorelease];
            [bad show];
            return;
        }
        if (alertView.tag == kSLRemTagTimeAlert) p.dailyReminderTime = [SLTimeTableUtils formatMinutes:mins];
        else p.tomorrowReminderTime = [SLTimeTableUtils formatMinutes:mins];
    } else if (alertView.tag == kSLRemTagBeforeAlert) {
        NSInteger v = [raw integerValue];
        if (v < 1 || v > 120) {
            UIAlertView *bad = [[[UIAlertView alloc] initWithTitle:SLL(@"分钟数不对")
                                                          message:SLL(@"请填 1 到 120 之间的整数")
                                                         delegate:nil cancelButtonTitle:SLL(@"好")
                                                otherButtonTitles:nil] autorelease];
            [bad show];
            return;
        }
        p.beforeClassMinutes = v;
    }
    [SLNotificationScheduler rescheduleAll];
    [self reloadContent];
}

@end

#pragma mark - SLWidgetSettingsViewController

@implementation SLWidgetSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"小组件");
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 1; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return SLL(@"iOS 6 不支持桌面小组件。");
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil] autorelease];
    cell.textLabel.text = SLL(@"桌面小组件");
    cell.textLabel.textColor = [SLCourseColorUtil currentPalette].textSecondary;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

@end

#pragma mark - SLAboutViewController

@interface SLAboutViewController ()
@property (nonatomic, retain) id updateDownloadToken;
@property (nonatomic, retain) SLUpdateDialogViewController *updateDialog;
@property (nonatomic, assign) BOOL checkingUpdate;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@property (nonatomic, retain) UILabel *toastLabel;
@end

@implementation SLAboutViewController

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_updateDownloadToken release];
    [_updateDialog release];
    [_scroll release];
    [_toastLabel release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"关于");
    self.providesPresentationContextTransitionStyle = YES;
    self.definesPresentationContext = YES;
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.builtWidth = 0.0;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadUpdateBanner)
                                                 name:SLUpdateNoticeChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

#pragma mark - 构建

- (NSString *)sl_versionText {
    NSString *build = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleVersion"];
    build = build.length > 0 ? build : @"-";
    return [NSString stringWithFormat:SLL(@"版本 %@（构建 %@）"),
            [SLUpdateManager currentVersionString], build];
}

- (void)rebuildContent {
    if (!self.scroll) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    self.builtWidth = w;

    // 新版可用横幅（安卓 UpdateBanner：primary 12% 底、26 圆角、点此查看与关闭）
    SLUpdateNotifier *notifier = [SLUpdateNotifier shared];
    if ([notifier noticeVisible] && notifier.updateAvailable) {
        UIView *banner = SLSCardView(self.scroll, y, 52.0, w, pal);
        banner.backgroundColor = [pal.primary colorWithAlphaComponent:0.12];
        UIImageView *icon = [[[UIImageView alloc] initWithImage:SLSGlyph(@"release", pal.primary)] autorelease];
        icon.frame = CGRectMake(16.0, 16.0, 20.0, 20.0);
        icon.userInteractionEnabled = NO;
        [banner addSubview:icon];
        UILabel *lbl = [[[SLLabel alloc] initWithFrame:CGRectMake(46.0, 0, cw - 46.0 - 44.0, 52.0)] autorelease];
        lbl.text = [NSString stringWithFormat:SLL(@"新版 v%@ 可用，点此查看"), notifier.updateAvailable.version];
        lbl.font = [UIFont boldSystemFontOfSize:14.0];
        lbl.textColor = pal.primary;
        lbl.userInteractionEnabled = NO;
        [banner addSubview:lbl];
        UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
        hit.frame = CGRectMake(0, 0, cw - 44.0, 52.0);
        [hit addTarget:self action:@selector(bannerTapped) forControlEvents:UIControlEventTouchUpInside];
        [banner addSubview:hit];
        UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
        close.frame = CGRectMake(cw - 44.0, 4.0, 40.0, 44.0);
        [close setImage:SLSGlyph(@"close", pal.primary) forState:UIControlStateNormal];
        [close addTarget:self action:@selector(bannerDismissTapped) forControlEvents:UIControlEventTouchUpInside];
        [banner addSubview:close];
        y += 52.0 + 12.0;
    }
    y += 24.0;

    // 应用名与版本号（安卓：headlineMedium Bold 居中 + 12sp 版本）
    UILabel *name = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, y, cw, 34.0)] autorelease];
    name.text = @"Sleepy";
    name.font = [UIFont boldSystemFontOfSize:28.0];
    name.textColor = pal.textPrimary;
    name.textAlignment = NSTextAlignmentCenter;
    [self.scroll addSubview:name];
    y += 34.0 + 4.0;
    UIButton *verHit = [UIButton buttonWithType:UIButtonTypeCustom];
    verHit.frame = CGRectMake(SLSInset, y, cw, 20.0);
    [verHit addTarget:self action:@selector(sl_versionTapped) forControlEvents:UIControlEventTouchUpInside];
    UILabel *ver = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 0, cw, 20.0)] autorelease];
    ver.text = [NSString stringWithFormat:@"v%@", [SLUpdateManager currentVersionString]];
    ver.font = [UIFont systemFontOfSize:12.0];
    ver.textColor = pal.textSecondary;
    ver.textAlignment = NSTextAlignmentCenter;
    ver.userInteractionEnabled = NO;
    [verHit addSubview:ver];
    [self.scroll addSubview:verHit];
    y += 20.0 + 24.0;

    // 版本信息
    SLSSectionTitle(self.scroll, &y, SLL(@"版本信息"), w, pal);
    UIView *verCard = SLSCardView(self.scroll, y, 56.0, w, pal);
    UIImageView *verIcon = [[[UIImageView alloc] initWithImage:SLSGlyph(@"release", pal.primary)] autorelease];
    verIcon.frame = CGRectMake(22.0, 16.0, 24.0, 24.0);
    [verCard addSubview:verIcon];
    UILabel *verDetail = [[[SLLabel alloc] initWithFrame:CGRectMake(58.0, 16.0, cw - 78.0, 24.0)] autorelease];
    verDetail.text = [self sl_versionText];
    verDetail.font = [UIFont systemFontOfSize:12.0];
    verDetail.textColor = pal.textSecondary;
    [verCard addSubview:verDetail];
    UIButton *verCardHit = [UIButton buttonWithType:UIButtonTypeCustom];
    verCardHit.frame = verCard.bounds;
    [verCardHit addTarget:self action:@selector(sl_versionTapped) forControlEvents:UIControlEventTouchUpInside];
    [verCard addSubview:verCardHit];
    y += 56.0 + 12.0;

    // 获取更新（图标 + 标题副标题 + 整宽操作按钮）
    {
        CGFloat textW = cw - 58.0 - 20.0;
        UIFont *tf = [UIFont boldSystemFontOfSize:14.0];
        UIFont *sf = [UIFont systemFontOfSize:12.0];
        CGFloat th = SLSTextHeight(SLL(@"获取更新"), tf, textW);
        CGFloat sh = SLSTextHeight(SLL(@"GitHub 主站不可用时，自动回退镜像下载"), sf, textW);
        CGFloat headH = MAX(24.0, th + 3.0 + sh);
        CGFloat cardH = 16.0 + headH + 12.0 + 44.0 + 16.0;
        UIView *card = SLSCardView(self.scroll, y, cardH, w, pal);
        UIImageView *icon = [[[UIImageView alloc] initWithImage:SLSGlyph(@"download", pal.primary)] autorelease];
        icon.frame = CGRectMake(22.0, 16.0 + (headH - 24.0) / 2.0, 24.0, 24.0);
        [card addSubview:icon];
        UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(58.0, 16.0, textW, th)] autorelease];
        t.text = SLL(@"获取更新");
        t.font = tf;
        t.textColor = pal.textPrimary;
        [card addSubview:t];
        UILabel *s = [[[SLLabel alloc] initWithFrame:CGRectMake(58.0, 16.0 + th + 3.0, textW, sh)] autorelease];
        s.text = SLL(@"GitHub 主站不可用时，自动回退镜像下载");
        s.font = sf;
        s.textColor = pal.textSecondary;
        s.numberOfLines = 0;
        [card addSubview:s];
        UIButton *btn = SLSTonalButton(16.0, 16.0 + headH + 12.0, cw - 32.0,
                                       self.checkingUpdate ? SLL(@"正在检查更新…") : SLL(@"获取更新"),
                                       0x9A10, self, @selector(sl_updateTapped), pal);
        btn.enabled = !self.checkingUpdate;
        if (self.checkingUpdate) btn.alpha = 0.6;
        [card addSubview:btn];
        y += cardH + 12.0;
    }

    // 自动检查更新
    UISwitch *autoSw = SLSSwitch([SLAppPrefs shared].updateCheckEnabled, 0x9A11, self, @selector(sl_updateCheckChanged:), pal);
    autoSw.frame = CGRectMake(0, 0, 79.0, 27.0);
    {
        UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
        CGFloat cy = SLSRow(card, 0, nil, SLL(@"自动检查更新"),
                            SLL(@"启动时自动检查 GitHub Releases, 发现新版本会在「关于」页顶部提示"),
                            autoSw, pal);
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
        y += cy + 12.0;
    }

    // 反馈与建议（两个右侧图标按钮）
    {
        UIView *trail = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 96.0, 44.0)] autorelease];
        UIButton *gh = [UIButton buttonWithType:UIButtonTypeCustom];
        gh.frame = CGRectMake(0, 0, 44.0, 44.0);
        [gh setImage:SLSGlyph(@"open", pal.primary) forState:UIControlStateNormal];
        [gh addTarget:self action:@selector(sl_githubTapped) forControlEvents:UIControlEventTouchUpInside];
        [trail addSubview:gh];
        UIButton *mail = [UIButton buttonWithType:UIButtonTypeCustom];
        mail.frame = CGRectMake(52.0, 0, 44.0, 44.0);
        [mail setImage:SLSGlyph(@"mail", pal.primary) forState:UIControlStateNormal];
        [mail addTarget:self action:@selector(sl_mailTapped) forControlEvents:UIControlEventTouchUpInside];
        [trail addSubview:mail];
        UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
        CGFloat cy = SLSRow(card, 0, SLSGlyph(@"bug", pal.primary), SLL(@"反馈与建议"),
                            SLL(@"提交 Bug 或新想法到 GitHub Issue，或通过邮件联系作者"), trail, pal);
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
        y += cy + 12.0;
    }

    // QQ 交流群（点卡片复制群号并尝试拉起 QQ）
    {
        UIButton *copy = [UIButton buttonWithType:UIButtonTypeCustom];
        copy.frame = CGRectMake(0, 0, 44.0, 44.0);
        [copy setImage:[SLIcons materialIcon:@"content_copy" color:pal.primary] forState:UIControlStateNormal];
        [copy addTarget:self action:@selector(sl_qqTapped) forControlEvents:UIControlEventTouchUpInside];
        UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
        CGFloat cy = SLSRow(card, 0, SLSGlyph(@"group", pal.primary), SLL(@"QQ 交流群"),
                            [NSString stringWithFormat:SLL(@"群号 %@ · 点击复制并拉起 QQ 申请加入"), @"1063407652"],
                            copy, pal);
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
        UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
        hit.frame = CGRectMake(0, 0, cw - 60.0, cy);
        [hit addTarget:self action:@selector(sl_qqTapped) forControlEvents:UIControlEventTouchUpInside];
        [card insertSubview:hit atIndex:0];
        y += cy + 12.0;
    }

    // 作者
    {
        UIButton *open = [UIButton buttonWithType:UIButtonTypeCustom];
        open.frame = CGRectMake(0, 0, 44.0, 44.0);
        [open setImage:SLSGlyph(@"open", pal.primary) forState:UIControlStateNormal];
        [open addTarget:self action:@selector(sl_authorTapped) forControlEvents:UIControlEventTouchUpInside];
        UIImage *person = [SLIcons materialIcon:@"person" color:pal.primary];
        UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
        CGFloat cy = SLSRow(card, 0, person ? person : SLSGlyph(@"group", pal.primary), SLL(@"作者"),
                            SLL(@"Lingion"), open, pal);
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
        y += cy + 12.0;
    }

    // 开源地址 / 隐私政策 / 开源声明
    {
        NSArray *titles = @[SLL(@"开源地址"), SLL(@"隐私政策"), SLL(@"开源声明")];
        NSArray *urls = @[@"github.com/lingion/sleepy", @"sleepy.qdp.qzz.io/privacy", @"sleepy.is-my.app/licenses"];
        NSArray *details = @[SLL(@"在 GitHub 查看源代码与版本历史"),
                             SLL(@"查看 Sleepy 如何收集与使用数据"),
                             SLL(@"在官网查看许可、贡献者与完整来源清单")];
        for (NSInteger i = 0; i < 3; i++) {
            CGFloat textW = cw - 58.0 - 20.0 - 44.0 - 12.0;
            UIFont *tf = [UIFont boldSystemFontOfSize:14.0];
            UIFont *sf = [UIFont systemFontOfSize:12.0];
            CGFloat th = SLSTextHeight(titles[i], tf, textW);
            CGFloat sh = SLSTextHeight(urls[i], sf, textW);
            CGFloat contentH = th + 3.0 + sh;
            CGFloat cardH = MAX(52.0, contentH + 24.0);
            UIView *card = SLSCardView(self.scroll, y, cardH, w, pal);
            UIImage *icon = nil;
            if (i == 0) icon = SLSGlyph(@"code", pal.primary);
            else if (i == 1) icon = SLSGlyph(@"shield", pal.primary);
            else icon = [SLIcons materialIcon:@"description" color:pal.primary];
            UIImageView *iv = [[[UIImageView alloc] initWithImage:icon] autorelease];
            iv.frame = CGRectMake(22.0, (cardH - 24.0) / 2.0, 24.0, 24.0);
            [card addSubview:iv];
            UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(58.0, (cardH - contentH) / 2.0, textW, th)] autorelease];
            t.text = titles[i];
            t.font = tf;
            t.textColor = pal.textPrimary;
            [card addSubview:t];
            UILabel *u = [[[SLLabel alloc] initWithFrame:CGRectMake(58.0, (cardH - contentH) / 2.0 + th + 3.0, textW, sh)] autorelease];
            u.attributedText = [[[NSAttributedString alloc] initWithString:urls[i] attributes:
                                 @{NSFontAttributeName: sf,
                                   NSForegroundColorAttributeName: pal.primary,
                                   NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle)}] autorelease];
            [card addSubview:u];
            UIButton *open = [UIButton buttonWithType:UIButtonTypeCustom];
            open.frame = CGRectMake(0, 0, 44.0, 44.0);
            open.tag = 0x9A20 + i;
            [open setImage:SLSGlyph(@"open", pal.primary) forState:UIControlStateNormal];
            [open addTarget:self action:@selector(sl_linkTapped:) forControlEvents:UIControlEventTouchUpInside];
            open.frame = CGRectMake(cw - SLSInset - 44.0, (cardH - 44.0) / 2.0, 44.0, 44.0);
            [card addSubview:open];
            UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
            hit.frame = CGRectMake(0, 0, cw - 60.0, cardH);
            hit.tag = 0x9A20 + i;
            [hit addTarget:self action:@selector(sl_linkTapped:) forControlEvents:UIControlEventTouchUpInside];
            [card insertSubview:hit atIndex:0];
            y += cardH + 12.0;
        }
    }

    y += 20.0;
    self.scroll.contentSize = CGSizeMake(w, y + 24.0);
}

#pragma mark - Actions

- (void)sl_versionTapped {
    NSString *text = [NSString stringWithFormat:@"Sleepy\nv%@  (iOS 6)", [SLUpdateManager currentVersionString]];
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"版本详情") message:text
                                                 delegate:nil cancelButtonTitle:SLL(@"知道了")
                                        otherButtonTitles:nil] autorelease];
    [av show];
}

- (void)sl_updateTapped {
    if (!self.checkingUpdate) [self checkForUpdate];
}

- (void)sl_updateCheckChanged:(UISwitch *)sw {
    [SLAppPrefs shared].updateCheckEnabled = sw.on;
    if (!sw.on) [[SLUpdateNotifier shared] clearCache];
}

- (void)sl_githubTapped {
    NSString *url = @"https://github.com/lingion/sleepy/issues/new/choose";
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:url]];
}

- (void)sl_mailTapped {
    NSString *subject = [SLL(@"[Sleepy 反馈]") stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    NSString *body = [SLL(@"请描述你遇到的问题或建议：\n\n— 环境 —\n（选填）\n") stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    NSString *url = [NSString stringWithFormat:@"mailto:lingion@hrbeu.edu.cn?subject=%@&body=%@", subject, body];
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:url]];
}

- (void)sl_qqTapped {
    [[UIPasteboard generalPasteboard] setString:@"1063407652"];
    BOOL opened = [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"mqq://"]];
    [self showToast:opened ? SLL(@"群号已复制，请在 QQ 中申请加入")
                           : SLL(@"群号已复制，未检测到 QQ，请手动打开 QQ 搜索加入")];
}

- (void)sl_authorTapped {
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"https://github.com/lingion"]];
}

- (void)sl_linkTapped:(UIButton *)sender {
    NSString *url = nil;
    if (sender.tag == 0x9A20) url = @"https://github.com/lingion/sleepy";
    else if (sender.tag == 0x9A21) url = @"https://sleepy.qdp.qzz.io/privacy";
    else url = @"https://sleepy.is-my.app/licenses/";
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:url]];
}

#pragma mark - Update banner

- (void)reloadUpdateBanner {
    [self rebuildContent];
}

- (void)bannerTapped {
    NSString *version = [SLUpdateNotifier shared].updateAvailable.version;
    if (version.length == 0) return;
    NSString *urlStr = [NSString stringWithFormat:@"https://github.com/lingion/sleepy-ios6/releases/tag/v%@", version];
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:urlStr]];
}

- (void)bannerDismissTapped {
    [[SLUpdateNotifier shared] dismissVersion:[SLUpdateNotifier shared].updateAvailable.version];
    [self rebuildContent];
}
#pragma mark - Check / download / install flow

- (void)checkForUpdate {
    if (self.checkingUpdate) return;
    self.checkingUpdate = YES;
    [self rebuildContent];
    [SLUpdateManager fetchUpdateInfoWithCompletion:^(SLUpdateInfo *info, NSError *error) {
        self.checkingUpdate = NO;
        [self rebuildContent];
        if (error) {
            [self presentFailedDialogWithMessage:(error.localizedDescription ?: SLL(@"网络请求失败")) version:@"" changelog:@"" url:@"" isCheckFailure:YES];
            return;
        }
        if (info.updateAvailable) {
            [self presentUpdateAvailableDialogWithVersion:info.version changelog:info.changelog url:info.downloadUrl];
        } else {
            [self showToast:[NSString stringWithFormat:SLL(@"当前已是最新版本 v%@"), info.version]];
        }
    }];
}

- (SLUpdateDialogViewController *)makeAndPresentUpdateDialog {
    SLUpdateDialogViewController *dialog = [[SLUpdateDialogViewController alloc] init];
    dialog.modalPresentationStyle = UIModalPresentationCurrentContext;
    dialog.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    __typeof(self) weakSelf = self;
    dialog.onDismiss = ^{ [weakSelf dismissUpdateDialog]; };
    dialog.onDownload = ^(NSString *version, NSString *changelog, NSString *url) {
        [weakSelf startDownloadVersion:version changelog:changelog url:url];
    };
    dialog.onCancelDownload = ^{ [weakSelf cancelUpdateDownload]; };
    dialog.onRetry = ^(NSString *version, NSString *changelog, NSString *url) {
        if (version.length == 0) { [weakSelf checkForUpdate]; }
        else { [weakSelf startDownloadVersion:version changelog:changelog url:url]; }
    };
    self.updateDialog = dialog;
    [self presentViewController:dialog animated:YES completion:nil];
    [dialog release];
    return self.updateDialog;
}

- (void)presentUpdateAvailableDialogWithVersion:(NSString *)version changelog:(NSString *)changelog url:(NSString *)url {
    SLUpdateDialogViewController *dialog = self.updateDialog ?: [self makeAndPresentUpdateDialog];
    [dialog showUpdateAvailableVersion:version changelog:changelog url:url];
}

- (void)presentFailedDialogWithMessage:(NSString *)message version:(NSString *)version changelog:(NSString *)changelog url:(NSString *)url isCheckFailure:(BOOL)isCheckFailure {
    SLUpdateDialogViewController *dialog = self.updateDialog ?: [self makeAndPresentUpdateDialog];
    [dialog showFailedMessage:message version:version changelog:changelog url:url];
}

- (void)dismissUpdateDialog {
    if (!self.updateDialog) return;
    [self dismissViewControllerAnimated:YES completion:nil];
    self.updateDialog = nil;
}

- (void)startDownloadVersion:(NSString *)version changelog:(NSString *)changelog url:(NSString *)url {
    if (url.length == 0) {
        [self presentFailedDialogWithMessage:SLL(@"主站和镜像都没找到最新版本") version:version changelog:changelog url:url isCheckFailure:NO];
        return;
    }
    SLUpdateInfo *info = [[[SLUpdateInfo alloc] initWithVersion:version changelog:changelog downloadUrl:url updateAvailable:YES] autorelease];
    SLUpdateDialogViewController *dialog = self.updateDialog ?: [self makeAndPresentUpdateDialog];
    [dialog showDownloadingProgress:0];
    __typeof(self) weakSelf = self;
    self.updateDownloadToken = [SLUpdateManager downloadIpaWithInfo:info progress:^(NSInteger percent) {
        [weakSelf.updateDialog showDownloadingProgress:percent];
    } completion:^(NSString *filePath, NSError *error) {
        weakSelf.updateDownloadToken = nil;
        if (error) {
            [weakSelf presentFailedDialogWithMessage:(error.localizedDescription ?: SLL(@"下载失败")) version:version changelog:changelog url:url isCheckFailure:NO];
            return;
        }
        [weakSelf.updateDialog showInstalling];
        [weakSelf finishInstallAtPath:filePath];
    }];
}

- (void)finishInstallAtPath:(NSString *)filePath {
    UIView *anchor = self.view;
    [self dismissUpdateDialog];
    [SLUpdateManager presentInstallForFile:filePath fromView:anchor];
}

- (void)cancelUpdateDownload {
    [SLUpdateManager cancelDownload:self.updateDownloadToken];
    self.updateDownloadToken = nil;
    [self dismissUpdateDialog];
}

#pragma mark - Toast (轻量替代安卓 Snackbar)

- (void)showToast:(NSString *)message {
    [self.toastLabel removeFromSuperview];
    UILabel *lbl = [[[SLLabel alloc] init] autorelease];
    lbl.text = message;
    lbl.textColor = [UIColor whiteColor];
    lbl.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.78];
    lbl.font = [UIFont systemFontOfSize:13.5];
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.layer.cornerRadius = 10.0;
    lbl.layer.masksToBounds = YES;
    lbl.numberOfLines = 0;
    CGFloat w = MIN(280.0, self.view.bounds.size.width - 40.0);
    CGSize sz = [message sizeWithFont:lbl.font constrainedToSize:CGSizeMake(w - 24, 80) lineBreakMode:NSLineBreakByWordWrapping];
    lbl.frame = CGRectMake((self.view.bounds.size.width - (w)) / 2.0, self.view.bounds.size.height - 110.0, w, sz.height + 20.0);
    lbl.alpha = 0;
    [self.view addSubview:lbl];
    self.toastLabel = lbl;
    [UIView animateWithDuration:0.25 animations:^{ lbl.alpha = 1.0; } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.25 delay:1.6 options:0 animations:^{ lbl.alpha = 0.0; } completion:^(BOOL finished2) {
            [lbl removeFromSuperview];
        }];
    }];
}

@end

#pragma mark - SLHolidaySettingsViewController

@interface SLHolidaySettingsViewController ()
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLHolidaySettingsViewController

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_scroll release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"节假日");
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.builtWidth = 0.0;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuildContent)
                                                 name:SLPrefsChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

- (void)rebuildContent {
    if (!self.scroll) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    self.builtWidth = w;
    SLAppPrefs *p = [SLAppPrefs shared];

    SLSSectionTitle(self.scroll, &y, SLL(@"节假日与调休"), w, pal);
    UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
    CGFloat cy = SLSRow(card, 0, nil, SLL(@"法定节假日置灰"), nil,
                        SLSSwitch(p.holidayGreyHoliday, 0x9501, self, @selector(sl_switchChanged:), pal), pal);
    SLSDivider(card, cy, pal);
    cy = SLSRow(card, cy, nil, SLL(@"周末置灰"), nil,
                SLSSwitch(p.holidayGreyWeekend, 0x9502, self, @selector(sl_switchChanged:), pal), pal);
    SLSDivider(card, cy, pal);

    UILabel *styleTitle = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, cy, 110.0, 52.0)] autorelease];
    styleTitle.text = SLL(@"节假日样式");
    styleTitle.font = [UIFont systemFontOfSize:14.0];
    styleTitle.textColor = pal.textPrimary;
    [card addSubview:styleTitle];
    UIView *seg = SLSSegmented(@[SLL(@"置灰"), SLL(@"删除线")],
                               [p.holidayStyle isEqualToString:@"strikethrough"] ? 1 : 0,
                               0x9503, self, @selector(sl_styleTapped:), 152.0, pal);
    seg.frame = CGRectMake(cw - SLSInset - 152.0, cy + 10.0, 152.0, 32.0);
    [card addSubview:seg];
    cy += 52.0;
    SLSDivider(card, cy, pal);
    cy = SLSRow(card, cy, nil, SLL(@"忽略调休补班"), nil,
                SLSSwitch(p.holidayIgnoreWorkday, 0x9504, self, @selector(sl_switchChanged:), pal), pal);
    card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);

    y += cy;
    SLSFooterText(self.scroll, &y, SLL(@"关闭时所有日期照常显示；补班日可指定补哪一天的课，留空则当天不显示课程。"), w, pal);
    y += SLSSectionGap - 8.0;

    SLSSectionTitle(self.scroll, &y, SLL(@"手动覆盖"), w, pal);
    UIView *linkCard = SLSCardView(self.scroll, y, 52.0, w, pal);
    NSString *detail = [NSString stringWithFormat:@"%lu", (unsigned long)[self sl_overrideCount]];
    CGFloat cy2 = SLSLinkRow(linkCard, 0, nil, SLL(@"当前覆盖记录"), nil, detail,
                             0x9510, self, @selector(sl_openOverrides), pal);
    linkCard.frame = CGRectMake(linkCard.frame.origin.x, y, linkCard.frame.size.width, cy2);
    y += cy2;
    SLSFooterText(self.scroll, &y, SLL(@"覆盖记录格式：日期,类型,名称。类型使用 holiday 或 workday。"), w, pal);

    self.scroll.contentSize = CGSizeMake(w, y + 24.0);
}

- (NSUInteger)sl_overrideCount {
    NSData *data = [[SLAppPrefs shared].holidayOverridesJson dataUsingEncoding:NSUTF8StringEncoding];
    id value = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [value isKindOfClass:[NSArray class]] ? [(NSArray *)value count] : 0;
}

- (void)sl_switchChanged:(UISwitch *)sw {
    SLAppPrefs *p = [SLAppPrefs shared];
    if (sw.tag == 0x9501) p.holidayGreyHoliday = sw.on;
    else if (sw.tag == 0x9502) p.holidayGreyWeekend = sw.on;
    else if (sw.tag == 0x9504) p.holidayIgnoreWorkday = sw.on;
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
}

- (void)sl_styleTapped:(UIButton *)sender {
    [SLAppPrefs shared].holidayStyle = (sender.tag == 0x9504) ? @"strikethrough" : @"grey";
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self rebuildContent];
}

- (void)sl_openOverrides {
    [self.navigationController pushViewController:[[[SLHolidayOverrideViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease] animated:YES];
}

@end

#pragma mark - SLHolidayOverrideViewController

@interface SLHolidayOverrideViewController () <UIAlertViewDelegate, UIActionSheetDelegate>
@property (nonatomic, retain) NSMutableArray *entries;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLHolidayOverrideViewController

- (void)dealloc {
    [_entries release];
    [_scroll release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"手动覆盖");
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.builtWidth = 0.0;
    [self reloadEntries];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

- (void)reloadEntries {
    NSData *data = [[SLAppPrefs shared].holidayOverridesJson dataUsingEncoding:NSUTF8StringEncoding];
    id value = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    self.entries = [NSMutableArray array];
    if ([value isKindOfClass:[NSArray class]]) {
        for (NSDictionary *item in value) {
            if ([item isKindOfClass:[NSDictionary class]] && [item[@"date"] isKindOfClass:[NSString class]]) {
                [self.entries addObject:[NSMutableDictionary dictionaryWithDictionary:item]];
            }
        }
    }
    [self.entries sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"date"] compare:b[@"date"]];
    }];
    [self persist];
    [self rebuildContent];
}

- (void)persist {
    NSData *data = [NSJSONSerialization dataWithJSONObject:self.entries options:0 error:nil];
    [SLAppPrefs shared].holidayOverridesJson = data ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease] : @"[]";
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
}

- (void)rebuildContent {
    if (!self.scroll) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    self.builtWidth = w;

    SLSSectionTitle(self.scroll, &y, SLL(@"覆盖日期"), w, pal);
    if (self.entries.count == 0) {
        UIView *empty = SLSCardView(self.scroll, y, 52.0, w, pal);
        UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, 0, cw - SLSInset * 2.0, 52.0)] autorelease];
        l.text = SLL(@"暂无覆盖记录");
        l.font = [UIFont systemFontOfSize:14.0];
        l.textColor = pal.textSecondary;
        [empty addSubview:l];
        y += 52.0;
    } else {
        UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
        CGFloat cy = 0.0;
        for (NSInteger i = 0; i < (NSInteger)self.entries.count; i++) {
            NSDictionary *e = self.entries[i];
            BOOL hol = [e[@"type"] isEqualToString:@"holiday"];
            NSString *pair = e[@"pairedDate"];
            NSString *subtitle = hol ? SLL(@"放假日")
                : (pair.length > 0 ? [NSString stringWithFormat:SLL(@"补班日 · 补 %@"), pair] : SLL(@"补班日 · 未设置补课日期"));
            CGFloat textW = cw - SLSInset - 44.0 - 20.0 - SLSInset;
            UIFont *tf = [UIFont boldSystemFontOfSize:14.0];
            UIFont *sf = [UIFont systemFontOfSize:12.0];
            CGFloat th = SLSTextHeight(e[@"date"], tf, textW);
            CGFloat sh = SLSTextHeight(subtitle, sf, textW);
            CGFloat contentH = th + 3.0 + sh;
            CGFloat rowH = MAX(52.0, contentH + 22.0);
            UILabel *t = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, (rowH - contentH) / 2.0, textW, th)] autorelease];
            t.text = e[@"date"];
            t.font = tf;
            t.textColor = hol ? [UIColor colorWithRed:0.85 green:0.25 blue:0.25 alpha:1.0] : pal.primary;
            [card addSubview:t];
            UILabel *s = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, (rowH - contentH) / 2.0 + th + 3.0, textW, sh)] autorelease];
            s.text = subtitle;
            s.font = sf;
            s.textColor = pal.textSecondary;
            [card addSubview:s];

            if (!hol) {
                UIImageView *chev = [[[UIImageView alloc] initWithImage:
                    [SLIcons materialIcon:@"chevron_right" color:[pal.textSecondary colorWithAlphaComponent:0.55]]] autorelease];
                chev.frame = CGRectMake(cw - SLSInset - 44.0 - 24.0, (rowH - 20.0) / 2.0, 20.0, 20.0);
                [card addSubview:chev];
                UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
                hit.frame = CGRectMake(0, cy, cw - 56.0, rowH);
                hit.tag = 0xA100 + i;
                [hit addTarget:self action:@selector(sl_editPair:) forControlEvents:UIControlEventTouchUpInside];
                [card insertSubview:hit atIndex:0];
            }
            UIButton *del = [UIButton buttonWithType:UIButtonTypeCustom];
            del.frame = CGRectMake(0, 0, 36.0, 36.0);
            del.tag = 0xA001 + i;
            [del setImage:SLSGlyph(@"trash", pal.textSecondary) forState:UIControlStateNormal];
            [del addTarget:self action:@selector(sl_deleteEntry:) forControlEvents:UIControlEventTouchUpInside];
            del.frame = CGRectMake(cw - SLSInset - 36.0, cy + (rowH - 36.0) / 2.0, 36.0, 36.0);
            [card addSubview:del];

            cy += rowH;
            if (i + 1 < (NSInteger)self.entries.count) { SLSDivider(card, cy, pal); }
        }
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
        y += cy;
    }
    y += 12.0;

    UIButton *add = SLSTonalButton(SLSInset, y, cw, SLL(@"+ 添加覆盖日期"), 0xA200, self, @selector(addEntry), pal);
    [self.scroll addSubview:add];
    y += 44.0;
    SLSFooterText(self.scroll, &y, SLL(@"点添加选择日期与类型；补班日可指定补哪一天，留空则当天不显示课程。"), w, pal);

    self.scroll.contentSize = CGSizeMake(w, y + 24.0);
}

- (void)sl_deleteEntry:(UIButton *)sender {
    NSInteger idx = sender.tag - 0xA001;
    if (idx < 0 || idx >= (NSInteger)self.entries.count) return;
    [self.entries removeObjectAtIndex:idx];
    [self persist];
    [self rebuildContent];
}

- (void)addEntry {
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"添加覆盖日期")
                                                 message:SLL(@"日期用 yyyy-MM-dd，接着选类型")
                                                delegate:self
                                       cancelButtonTitle:SLL(@"取消")
                                       otherButtonTitles:SLL(@"下一步"), nil] autorelease];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    av.tag = 9401;
    [av textFieldAtIndex:0].placeholder = @"2026-10-01";
    [av show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex != 1) return;
    if (alertView.tag == 9403) {
        NSNumber *idx = objc_getAssociatedObject(alertView, "sl_index");
        if (!idx || idx.integerValue >= (NSInteger)self.entries.count) return;
        NSString *rawPair = [[[alertView textFieldAtIndex:0] text] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableDictionary *e = self.entries[idx.integerValue];
        if (rawPair.length == 0) {
            [e removeObjectForKey:@"pairedDate"];
        } else {
            NSDate *pd = [SLDateUtils parseDate:rawPair];
            if (!pd) {
                UIAlertView *bad = [[[UIAlertView alloc] initWithTitle:SLL(@"日期格式不对")
                                                              message:SLL(@"请用 yyyy-MM-dd")
                                                             delegate:nil cancelButtonTitle:SLL(@"好")
                                                    otherButtonTitles:nil] autorelease];
                [bad show];
                return;
            }
            e[@"pairedDate"] = [SLDateUtils formatDate:pd];
        }
        [self persist];
        [self rebuildContent];
        return;
    }
    NSString *raw = [[[alertView textFieldAtIndex:0] text] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSDate *d = [SLDateUtils parseDate:raw];
    if (!d) {
        UIAlertView *bad = [[[UIAlertView alloc] initWithTitle:SLL(@"日期格式不对")
                                                      message:SLL(@"请用 yyyy-MM-dd，例如 2026-10-01")
                                                     delegate:nil cancelButtonTitle:SLL(@"好")
                                            otherButtonTitles:nil] autorelease];
        [bad show];
        return;
    }
    NSString *date = [SLDateUtils formatDate:d];
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:[NSString stringWithFormat:SLL(@"%@ 是什么日子？"), date]
                                                        delegate:self
                                               cancelButtonTitle:SLL(@"取消")
                                          destructiveButtonTitle:nil
                                               otherButtonTitles:SLL(@"放假日（不上课）"), SLL(@"补班日（按某天的课）"), nil] autorelease];
    sheet.tag = 9402;
    [sheet showInView:self.view];
    objc_setAssociatedObject(sheet, "sl_date", date, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (actionSheet.tag != 9402 || buttonIndex < 0) return;
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    NSString *date = objc_getAssociatedObject(actionSheet, "sl_date");
    if (date.length == 0) return;
    NSMutableDictionary *e = [NSMutableDictionary dictionary];
    e[@"date"] = date;
    e[@"type"] = buttonIndex == 0 ? @"holiday" : @"workday";
    e[@"name"] = buttonIndex == 0 ? SLL(@"手动放假") : SLL(@"手动补班");
    [self.entries addObject:e];
    [self persist];
    [self rebuildContent];
}

- (void)sl_editPair:(UIButton *)sender {
    NSInteger idx = sender.tag - 0xA100;
    if (idx < 0 || idx >= (NSInteger)self.entries.count) return;
    NSMutableDictionary *e = self.entries[idx];
    if (![e[@"type"] isEqualToString:@"workday"]) return;
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"补的是哪一天的课")
                                                 message:SLL(@"用 yyyy-MM-dd 输入源日期，留空表示不显示课程")
                                                delegate:self
                                       cancelButtonTitle:SLL(@"取消")
                                       otherButtonTitles:SLL(@"保存"), nil] autorelease];
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    av.tag = 9403;
    [av textFieldAtIndex:0].text = e[@"pairedDate"] ?: @"";
    [av show];
    objc_setAssociatedObject(av, "sl_index", @(idx), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@end

#pragma mark - SLTableReminderViewController

@interface SLTableReminderViewController ()
@property (nonatomic, retain) NSArray *tables;
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLTableReminderViewController

- (void)dealloc {
    [_tables release];
    [_scroll release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"课表提醒总览");
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.builtWidth = 0.0;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.tables = [[SLDatabase shared] allTimeTables];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

- (void)rebuildContent {
    if (!self.scroll) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    self.builtWidth = w;

    if (self.tables.count == 0) {
        UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
        UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, 0, cw - SLSInset * 2.0, 52.0)] autorelease];
        l.text = SLL(@"还没有课表，请先添加或导入课表。");
        l.font = [UIFont systemFontOfSize:14.0];
        l.textColor = pal.textSecondary;
        [card addSubview:l];
        y += 52.0;
    } else {
        UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
        CGFloat cy = 0.0;
        for (NSInteger i = 0; i < (NSInteger)self.tables.count; i++) {
            SLTimeTable *t = self.tables[i];
            UISwitch *sw = SLSSwitch(t.reminderEnabled, i, self, @selector(tableReminderChanged:), pal);
            sw.frame = CGRectMake(0, 0, 79.0, 27.0);
            cy = SLSRow(card, cy, nil, t.name, nil, sw, pal);
            if (i + 1 < (NSInteger)self.tables.count) SLSDivider(card, cy, pal);
        }
        card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
        y += cy;
    }

    NSString *footer = [SLAppPrefs shared].reminderMaster
        ? SLL(@"选择需要接收提醒的课表")
        : SLL(@"总开关已关闭。可以先设置各课表，开启总开关后生效。");
    SLSFooterText(self.scroll, &y, footer, w, pal);

    self.scroll.contentSize = CGSizeMake(w, y + 24.0);
}

- (void)tableReminderChanged:(UISwitch *)sw {
    if (sw.tag < 0 || sw.tag >= (NSInteger)self.tables.count) return;
    SLTimeTable *t = self.tables[sw.tag];
    t.reminderEnabled = sw.on;
    [[SLDatabase shared] saveTimeTable:t];
    [SLNotificationScheduler rescheduleAll];
}

@end

#pragma mark - SLGeneralSettingsViewController

static NSString *SLSLanguageLabel(NSString *code) {
    if ([code isEqualToString:@"zh-Hans"]) return SLL(@"简体中文");
    if ([code isEqualToString:@"zh-Hant"]) return SLL(@"繁體中文");
    if ([code isEqualToString:@"en"]) return @"English";
    if ([code isEqualToString:@"ja"]) return @"日本語";
    if ([code isEqualToString:@"es"]) return @"Español";
    return SLL(@"跟随系统 / System Default");
}

@interface SLGeneralSettingsViewController ()
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, retain) UITextField *undoDepthField;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLGeneralSettingsViewController

- (void)dealloc {
    [_scroll release];
    [_undoDepthField release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"通用");
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.builtWidth = 0.0;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

- (NSInteger)sl_undoModeIndex {
    NSInteger depth = [SLAppPrefs shared].undoDepth;
    return depth == 0 ? 0 : (depth < 0 ? 2 : 1);
}

- (void)rebuildContent {
    if (!self.scroll) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    self.builtWidth = w;
    SLAppPrefs *p = [SLAppPrefs shared];

    // 语言
    UIView *langCard = SLSCardView(self.scroll, y, 52.0, w, pal);
    NSString *code = p.language.length > 0 ? p.language : @"system";
    CGFloat cy = SLSLinkRow(langCard, 0, nil, SLL(@"语言 / Language"), nil, SLSLanguageLabel(code),
                            0x9601, self, @selector(sl_languageTapped), pal);
    langCard.frame = CGRectMake(langCard.frame.origin.x, y, langCard.frame.size.width, cy);
    y += cy + SLSSectionGap;

    // 编辑操作
    SLSSectionTitle(self.scroll, &y, SLL(@"编辑操作"), w, pal);
    UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
    CGFloat innerW = cw - SLSInset * 2.0;
    CGFloat py = 16.0;

    UILabel *heading = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, py, innerW, 20.0)] autorelease];
    heading.text = SLL(@"撤回保留步数");
    heading.font = [UIFont boldSystemFontOfSize:14.0];
    heading.textColor = pal.textPrimary;
    [card addSubview:heading];
    py += 20.0 + 6.0;

    NSString *desc = SLL(@"实验功能。历史仅保存在内存中，应用进程结束后清空。");
    UIFont *sf = [UIFont systemFontOfSize:12.0];
    CGFloat descH = SLSTextHeight(desc, sf, innerW);
    UILabel *descL = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, py, innerW, descH)] autorelease];
    descL.text = desc;
    descL.font = sf;
    descL.textColor = pal.textSecondary;
    descL.numberOfLines = 0;
    [card addSubview:descL];
    py += descH + 14.0;

    UILabel *modeL = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, py, innerW, 20.0)] autorelease];
    modeL.text = SLL(@"保留方式");
    modeL.font = [UIFont systemFontOfSize:14.0];
    modeL.textColor = pal.textPrimary;
    [card addSubview:modeL];
    py += 20.0 + 8.0;

    UIView *seg = SLSSegmented(@[SLL(@"关闭"), SLL(@"指定步数"), SLL(@"无限")], [self sl_undoModeIndex],
                               0x9602, self, @selector(sl_undoModeTapped:), innerW, pal);
    seg.frame = CGRectMake(SLSInset, py, innerW, 32.0);
    [card addSubview:seg];
    py += 32.0;

    NSInteger depth = p.undoDepth;
    if (depth > 0) {
        py += 16.0;
        UILabel *fieldL = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, py, innerW, 18.0)] autorelease];
        fieldL.text = SLL(@"撤回保留步数");
        fieldL.font = sf;
        fieldL.textColor = pal.textSecondary;
        [card addSubview:fieldL];
        py += 18.0 + 6.0;

        UITextField *field = [[[UITextField alloc] initWithFrame:CGRectMake(SLSInset, py, innerW, 44.0)] autorelease];
        field.text = [NSString stringWithFormat:@"%ld", (long)depth];
        field.font = [UIFont systemFontOfSize:14.0];
        field.textColor = pal.textPrimary;
        field.backgroundColor = pal.surfaceContainerHigh;
        field.layer.cornerRadius = 12.0;
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.delegate = self;
        UIView *pad = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 12.0, 44.0)] autorelease];
        field.leftView = pad;
        field.leftViewMode = UITextFieldViewModeAlways;
        [field addTarget:self action:@selector(undoDepthChanged:) forControlEvents:UIControlEventEditingChanged];
        self.undoDepthField = field;
        [card addSubview:field];
        py += 44.0 + 6.0;

        UILabel *hint = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, py, innerW, 18.0)] autorelease];
        hint.text = SLL(@"请输入大于零的保留步数。");
        hint.font = sf;
        hint.textColor = pal.textSecondary;
        [card addSubview:hint];
        py += 18.0;
    }
    py += 16.0;
    card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, py);
    y += py;

    self.scroll.contentSize = CGSizeMake(w, y + 24.0);
}

#pragma mark - Actions

- (void)sl_languageTapped {
    [self.navigationController pushViewController:[[[SLLanguageViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease] animated:YES];
}

- (void)sl_undoModeTapped:(UIButton *)sender {
    NSInteger idx = sender.tag - 0x9602;
    NSInteger next = 0;
    if (idx == 0) next = 0;
    else if (idx == 2) next = -1;
    else {
        NSInteger typed = [self.undoDepthField.text integerValue];
        next = typed > 0 ? typed : 5;
    }
    [SLAppPrefs shared].undoDepth = next;
    [[SLUndoManager shared] applyMaxDepth:next];
    [self rebuildContent];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)undoDepthChanged:(UITextField *)field {
    NSString *text = [field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    if (text.length > 0 && text.length <= 6 && [text rangeOfCharacterFromSet:nonDigits].location == NSNotFound) {
        NSInteger depth = [text integerValue];
        if (depth > 0) {
            [SLAppPrefs shared].undoDepth = depth;
            [[SLUndoManager shared] applyMaxDepth:depth];
        }
    }
}

@end

#pragma mark - SLLanguageViewController

@interface SLLanguageViewController ()
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, assign) CGFloat builtWidth;
@end

@implementation SLLanguageViewController

- (void)dealloc {
    [_scroll release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"语言");
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tableView.tableFooterView = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    self.builtWidth = 0.0;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildContent];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SLSLayoutScrollPage(self, self.tableView, self.scroll);
    if (fabs(self.builtWidth - self.view.bounds.size.width) > 0.5) [self rebuildContent];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }

- (NSArray *)sl_codes { return @[@"system", @"zh-Hans", @"zh-Hant", @"en", @"ja", @"es"]; }
- (NSArray *)sl_labels {
    return @[SLL(@"跟随系统 / System Default"), SLL(@"简体中文"), SLL(@"繁體中文"), @"English", @"日本語", @"Español"];
}

- (void)rebuildContent {
    if (!self.scroll) return;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scroll.backgroundColor = pal.background;
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - SLSInset * 2.0;
    CGFloat y = 16.0;
    self.builtWidth = w;
    NSString *current = [SLAppPrefs shared].language;
    if (current.length == 0) current = @"system";
    NSArray *codes = [self sl_codes];
    NSArray *labels = [self sl_labels];

    UIView *card = SLSCardView(self.scroll, y, 52.0, w, pal);
    CGFloat cy = 0.0;
    for (NSInteger i = 0; i < (NSInteger)codes.count; i++) {
        BOOL sel = [current isEqualToString:codes[i]];
        UILabel *l = [[[SLLabel alloc] initWithFrame:CGRectMake(SLSInset, cy, cw - SLSInset * 2.0 - 32.0, 52.0)] autorelease];
        l.text = labels[i];
        l.font = [UIFont systemFontOfSize:14.0];
        l.textColor = pal.textPrimary;
        [card addSubview:l];
        if (sel) {
            UIImageView *check = [[[UIImageView alloc] initWithImage:SLSGlyph(@"check", pal.primary)] autorelease];
            check.frame = CGRectMake(cw - SLSInset - 20.0, cy + 16.0, 20.0, 20.0);
            [card addSubview:check];
        }
        UIButton *hit = [UIButton buttonWithType:UIButtonTypeCustom];
        hit.frame = CGRectMake(0, cy, cw, 52.0);
        hit.tag = i;
        [hit addTarget:self action:@selector(sl_languageTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card insertSubview:hit atIndex:0];
        cy += 52.0;
        if (i + 1 < (NSInteger)codes.count) SLSDivider(card, cy, pal);
    }
    card.frame = CGRectMake(card.frame.origin.x, y, card.frame.size.width, cy);
    y += cy;

    SLSFooterText(self.scroll, &y, SLL(@"部分已打开的页面需要返回上一页或重新进入才会切换文案。"), w, pal);
    self.scroll.contentSize = CGSizeMake(w, y + 24.0);
}

- (void)sl_languageTapped:(UIButton *)sender {
    NSArray *codes = [self sl_codes];
    if (sender.tag < 0 || sender.tag >= (NSInteger)codes.count) return;
    NSString *code = codes[sender.tag];
    [SLAppPrefs shared].language = code;
    SLLocalizeInvalidateCache();
    [self rebuildContent];
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"提示")
                                                   message:SLL(@"部分已打开的页面需要返回上一页或重新进入才会切换文案。")
                                                  delegate:nil cancelButtonTitle:SLL(@"知道了") otherButtonTitles:nil] autorelease];
    [av show];
}

@end
#pragma mark - SLManagePageViewController (Tab 3)

@interface SLManagePageViewController ()
@property (nonatomic, retain) UIScrollView *scrollView;
@property (nonatomic, retain) SLTimeTable *activeTable;
@end

@implementation SLManagePageViewController
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_scrollView release];
    [_activeTable release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"课表管理");
    self.scrollView = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scrollView];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadCards) name:SLPrefsChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadCards];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scrollView.frame = self.view.bounds;
}

- (void)reloadCards {
    for (UIView *v in self.scrollView.subviews) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scrollView.backgroundColor = pal.background;

    self.activeTable = [[SLDatabase shared] defaultTimeTable];
    NSInteger courseCount = self.activeTable ? [[SLDatabase shared] coursesForTableId:self.activeTable.tableId].count : 0;

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - 32.0;
    CGFloat y = 16.0;

    UILabel *head = [[[SLLabel alloc] initWithFrame:CGRectMake(16, y, cw, 40)] autorelease];
    head.text = SLL(@"课表管理");
    // Android headlineMedium = 28sp，Bold。
    head.font = [UIFont boldSystemFontOfSize:28.0];
    head.textColor = pal.textPrimary;
    [self.scrollView addSubview:head];
    y += 40.0 + 16.0;

    UIView *curCard = nil;
    if (self.activeTable) {
        // 安卓卡片：Row(Column(weight=1) 文本区 + 右上「查看全部」)，文本区
        // padding 16dp、垂直 8dp 间距；标题 titleLarge(22sp) 允许两行，
        // 信息行 bodySmall(12sp) 允许换行，不截断。
        NSString *nameText = self.activeTable.name ?: @"";
        UIFont *nameFont = [UIFont boldSystemFontOfSize:22.0];
        CGFloat nameW = cw - 32.0 - 96.0;
        CGFloat nameH = [nameText sizeWithFont:nameFont constrainedToSize:CGSizeMake(nameW, CGFLOAT_MAX) lineBreakMode:NSLineBreakByTruncatingTail].height;
        if (nameH < 28.0) nameH = 28.0;
        if (nameH > 58.0) nameH = 58.0;
        NSInteger curWk = [SLDateUtils currentWeekForStartDate:self.activeTable.startDate today:[NSDate date]];
        NSString *infoText = [NSString stringWithFormat:SLL(@"开始日期: %@ | 第%ld周 | %ld个上课安排"), self.activeTable.startDate, (long)curWk, (long)courseCount];
        UIFont *infoFont = [UIFont systemFontOfSize:12.0];
        // 安卓信息行位于 weight=1 的文本列内，右侧「查看全部」按钮占去约 96dp，
        // 因此信息行会折成两行；用同一宽度才能得到与安卓一致的卡片高度。
        CGFloat infoW = cw - 32.0 - 96.0;
        CGFloat infoH = [infoText sizeWithFont:infoFont constrainedToSize:CGSizeMake(infoW, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping].height;
        if (infoH < 16.0) infoH = 16.0;
        CGFloat cardH = 16.0 + 18.0 + 8.0 + nameH + 8.0 + infoH + 16.0;
        curCard = [SLCardUI cardWithFrame:CGRectMake(16, y, cw, cardH) palette:pal];
        UIButton *editBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        editBtn.frame = CGRectMake(0, 0, cw - 96.0, cardH);
        [editBtn addTarget:self action:@selector(editCurrentTableTapped) forControlEvents:UIControlEventTouchUpInside];

    UILabel *tag = [[[SLLabel alloc] initWithFrame:CGRectMake(16, 16, cw - 128, 18)] autorelease];
    tag.font = [UIFont boldSystemFontOfSize:14.0];
    tag.textColor = pal.primary;
    tag.text = SLL(@"当前课表");
    [editBtn addSubview:tag];

    UILabel *name = [[[SLLabel alloc] initWithFrame:CGRectMake(16, 40, nameW, nameH)] autorelease];
    name.font = nameFont;
    name.textColor = pal.textPrimary;
    name.numberOfLines = 2;
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    name.text = nameText;
    [editBtn addSubview:name];

    CGFloat infoY = 40.0 + nameH + 8.0;
    UILabel *info = [[[SLLabel alloc] initWithFrame:CGRectMake(16, infoY, infoW, infoH)] autorelease];
    info.font = infoFont;
    info.textColor = pal.textSecondary;
    info.numberOfLines = 2;
    info.lineBreakMode = NSLineBreakByWordWrapping;
    info.text = infoText;
    [editBtn addSubview:info];
        [curCard addSubview:editBtn];

        // TextButton：安卓 liquid-glass 形态是 44dp 高的白色胶囊，labelMedium 12sp。
        UIButton *allBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        allBtn.frame = CGRectMake(cw - 88.0, 8.0, 80.0, 44.0);
        allBtn.backgroundColor = pal.surface;
        allBtn.layer.cornerRadius = 22.0;
        allBtn.titleLabel.font = [UIFont systemFontOfSize:12.0];
        [allBtn setTitle:SLL(@"查看全部") forState:UIControlStateNormal];
        [allBtn setTitleColor:pal.textSecondary forState:UIControlStateNormal];
        [allBtn addTarget:self action:@selector(openAllTablesTapped) forControlEvents:UIControlEventTouchUpInside];
        [curCard addSubview:allBtn];
        [self.scrollView addSubview:curCard];
        y += cardH + 16.0;
    }
    else {
        UIView *curCard = [SLCardUI cardWithFrame:CGRectMake(16, y, cw, 76) palette:pal];
        UILabel *name = [[[SLLabel alloc] initWithFrame:CGRectMake(16, 16, cw - 32, 24)] autorelease];
        name.font = [UIFont boldSystemFontOfSize:20.0];
        name.textColor = pal.textPrimary;
        name.text = SLL(@"暂无课表");
        [curCard addSubview:name];
        UILabel *info = [[[SLLabel alloc] initWithFrame:CGRectMake(16, 44, cw - 32, 18)] autorelease];
        info.font = [UIFont systemFontOfSize:12.0];
        info.textColor = pal.textSecondary;
        info.text = SLL(@"前往「添加课表」导入或创建课表");
        [curCard addSubview:info];
        [self.scrollView addSubview:curCard];
        y += 76.0 + 16.0;
    }

    NSArray *titles = @[
        SLL(@"添加课表"),
        SLL(@"添加课程"),
        SLL(@"作息表管理"),
        SLL(@"备份与导出")
    ];
    NSArray *subs = @[
        SLL(@"导入课表或创建空白课表"),
        SLL(@"从课表导入或手动添加课程"),
        SLL(@"添加、修改或删除作息表"),
        SLL(@"导出课表/作息表")
    ];
    NSArray *icons = @[
        [SLIcons exportActionIcon],
        [SLIcons addCourseActionIcon],
        [SLIcons clockScheduleIcon],
        [SLIcons shareNodesIcon]
    ];
    SEL sels[] = {
        @selector(addTableTapped),
        @selector(addCourseTapped),
        @selector(openPeriodTables),
        @selector(openExport)
    };

    // Android ManageCard: heightIn(min = 68dp)，四张卡间距 Spacing.sm = 12dp。
    for (NSInteger i = 0; i < 4; i++) {
        UIButton *c = [SLCardUI manageActionCardWithFrame:CGRectMake(16, y, cw, 68) title:titles[i] subtitle:subs[i] icon:icons[i] palette:pal target:self action:sels[i]];
        [self.scrollView addSubview:c];
        y += 68.0 + 12.0;
    }
    CGFloat navInset = [SLAppPrefs shared].navDock ? 82.0 : 76.0;
    self.scrollView.contentSize = CGSizeMake(w, y + navInset + 24.0);
    self.scrollView.contentInset = UIEdgeInsetsMake(0, 0, navInset, 0);
    self.scrollView.scrollIndicatorInsets = self.scrollView.contentInset;
}

- (void)addTableTapped {
    SLAddTableChoiceViewController *vc = [[[SLAddTableChoiceViewController alloc] init] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)editCurrentTableTapped {
    if (!self.activeTable) return;
    SLTableEditViewController *vc = [[[SLTableEditViewController alloc] initWithTable:self.activeTable] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)addCourseTapped {
    SLAddCourseChoiceViewController *vc = [[[SLAddCourseChoiceViewController alloc] init] autorelease];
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
            if ([t.name isEqualToString:name]) {
                found = YES;
                name = [base stringByAppendingFormat:@" %ld", (long)index++];
                break;
            }
        }
    }
    return name;
}

- (void)createNewTableTapped {
    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    t.name = [self sl_uniqueBaseName:SLL(@"新课表")];
    t.startDate = [SLDateUtils formatDate:[NSDate date]];
    t.maxWeek = 20;
    t.nodesPerDay = 12;
    [[SLDatabase shared] saveTimeTable:t];
    [[SLDatabase shared] setDefaultTimeTableId:t.tableId];
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self.navigationController pushViewController:[[[SLTableEditViewController alloc] initWithTable:[[SLDatabase shared] timeTableWithId:t.tableId]] autorelease] animated:YES];
}

- (void)createNewPeriodTableTapped {
    SLPeriodTable *pt = [[[SLPeriodTable alloc] init] autorelease];
    pt.name = SLL(@"新作息表");
    pt.nodesPerDay = 12;
    pt.timeJson = @"";
    [[SLDatabase shared] savePeriodTable:pt];
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    [self.navigationController pushViewController:[[[SLPeriodTableEditViewController alloc] initWithPeriodTable:[[SLDatabase shared] periodTableWithId:pt.periodTableId]] autorelease] animated:YES];
}

- (void)openAllTablesTapped {
    [self.navigationController pushViewController:[[[SLAllTablesViewController alloc] initWithStyle:UITableViewStylePlain] autorelease] animated:YES];
}
- (void)openImport {
    [self.navigationController pushViewController:[[[SLImportViewController alloc] init] autorelease] animated:YES];
}
- (void)openAddCourse {
    SLTimeTable *table = self.activeTable ?: [[SLDatabase shared] defaultTimeTable];
    if (!table) {
        table = [[[SLTimeTable alloc] init] autorelease];
        table.name = SLL(@"我的课表");
        table.startDate = [SLDateUtils formatDate:[NSDate date]];
        table.maxWeek = 20;
        table.nodesPerDay = 12;
        table.isDefault = YES;
        [[SLDatabase shared] saveTimeTable:table];
        [[SLDatabase shared] setDefaultTimeTableId:table.tableId];
        [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    }
    self.activeTable = table;
    SLCourse *c = [[[SLCourse alloc] init] autorelease];
    c.tableId = table.tableId;
    c.endWeek = table.maxWeek;
    [self.navigationController pushViewController:[[[SLCourseEditViewController alloc] initWithCourse:c table:table] autorelease] animated:YES];
}
- (void)openPeriodTables {
    [self.navigationController pushViewController:[[[SLPeriodTablesViewController alloc] initWithStyle:UITableViewStylePlain] autorelease] animated:YES];
}
- (void)openExport {
    [self.navigationController pushViewController:[[[SLExportViewController alloc] init] autorelease] animated:YES];
}

@end

#pragma mark - SLMineViewController (Tab 4)

@interface SLMineViewController ()
@property (nonatomic, retain) UIScrollView *scrollView;
@end

@implementation SLMineViewController
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_scrollView release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"我的");
    self.scrollView = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scrollView];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadCards) name:SLPrefsChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadCards];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scrollView.frame = self.view.bounds;
}

- (void)reloadCards {
    for (UIView *v in self.scrollView.subviews) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    self.view.backgroundColor = pal.background;
    self.scrollView.backgroundColor = pal.background;

    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - 32.0;
    CGFloat y = 24.0;

    UILabel *head = [[[SLLabel alloc] initWithFrame:CGRectMake(16, y, cw, 34)] autorelease];
    head.text = SLL(@"我的");
    head.font = [UIFont boldSystemFontOfSize:28.0];
    head.textColor = pal.textPrimary;
    [self.scrollView addSubview:head];
    y += 34.0;

    UILabel *sub = [[[SLLabel alloc] initWithFrame:CGRectMake(16, y, cw, 18)] autorelease];
    sub.text = SLL(@"管理你的课表与设置");
    sub.font = [UIFont systemFontOfSize:14.0];
    sub.textColor = pal.textSecondary;
    [self.scrollView addSubview:sub];
    y += 28.0;

    // 3-column StatsCard
    NSInteger tableCnt = [[SLDatabase shared] allTimeTables].count;
    SLTimeTable *cur = [[SLDatabase shared] defaultTimeTable];
    NSArray *cs = cur ? [[SLDatabase shared] coursesForTableId:cur.tableId] : @[];
    NSMutableSet *names = [NSMutableSet set];
    for (SLCourse *c in cs) [names addObject:(c.courseName.length > 0 ? c.courseName : c.groupId)];
    NSInteger ptCnt = [[SLDatabase shared] allPeriodTables].count;

    // 安卓 StatsCard: 上下 16dp 内边距 + 24sp 数值行 32dp + 4dp 间隔 + 12sp 标签 16dp = 84dp。
    UIView *statsCard = [SLCardUI cardWithFrame:CGRectMake(16, y, cw, 84) palette:pal];
    NSArray *vals = @[@(tableCnt), @(names.count), @(ptCnt)];
    NSArray *labels = @[SLL(@"课表数"), SLL(@"课程数"), SLL(@"作息表数")];
    CGFloat colW = cw / 3.0;
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
        btn.frame = CGRectMake(i * colW, 0, colW, 84);
        btn.tag = i;
        [btn addTarget:self action:@selector(statTapped:) forControlEvents:UIControlEventTouchUpInside];

        UILabel *vLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 16, colW, 32)] autorelease];
        vLbl.textAlignment = NSTextAlignmentCenter;
        vLbl.font = [UIFont boldSystemFontOfSize:24.0];
        vLbl.textColor = pal.primary;
        vLbl.text = [NSString stringWithFormat:@"%ld", (long)[vals[i] integerValue]];
        [btn addSubview:vLbl];

        UILabel *kLbl = [[[SLLabel alloc] initWithFrame:CGRectMake(0, 52, colW, 16)] autorelease];
        kLbl.textAlignment = NSTextAlignmentCenter;
        kLbl.font = [UIFont systemFontOfSize:12.0];
        kLbl.textColor = pal.textSecondary;
        kLbl.text = labels[i];
        [btn addSubview:kLbl];

        [statsCard addSubview:btn];
        if (i > 0) {
            UIView *div = [[[UIView alloc] initWithFrame:CGRectMake(i * colW, 24, 0.5, 36)] autorelease];
            div.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.2];
            [statsCard addSubview:div];
        }
    }
    [self.scrollView addSubview:statsCard];
    y += 84.0 + 24.0;

    SLAppPrefs *prefs = [SLAppPrefs shared];
    NSString *reminderDetail = prefs.reminderMaster ? SLL(@"已开启") : SLL(@"已关闭");
    NSString *styleDetail = SLL(@"液态玻璃");
    NSString *startViewDetail = SLL(@"网格");
    if ([prefs.startView isEqualToString:@"full"]) startViewDetail = SLL(@"周视图");
    else if ([prefs.startView isEqualToString:@"today"]) startViewDetail = SLL(@"今日");
    NSString *lang = prefs.language ?: @"system";
    NSString *languageDetail = SLL(@"跟随系统");
    if ([lang isEqualToString:@"zh-Hans"]) languageDetail = SLL(@"简体中文");
    else if ([lang isEqualToString:@"zh-Hant"]) languageDetail = SLL(@"繁體中文");
    else if ([lang isEqualToString:@"en"]) languageDetail = @"English";
    else if ([lang isEqualToString:@"ja"]) languageDetail = @"日本語";
    else if ([lang isEqualToString:@"es"]) languageDetail = @"Español";
    BOOL updateNotice = [[SLUpdateNotifier shared] noticeVisible];
    NSString *aboutDetail = updateNotice ? SLL(@"有新版本")
        : [NSString stringWithFormat:@"v%@", [SLUpdateManager currentVersionString]];
    NSArray *sectionTitles = @[SLL(@"外观与显示"), SLL(@"提醒与日程"), SLL(@"通用与数据"), @""];
    NSArray *groupTitles = @[
        @[SLL(@"外观与主题"), SLL(@"课表设置")],
        @[SLL(@"提醒"), SLL(@"节假日与调休"), SLL(@"小组件")],
        @[SLL(@"通用"), SLL(@"备份与恢复")],
        @[SLL(@"关于")]
    ];
    NSArray *groupDetails = @[
        @[styleDetail, startViewDetail],
        @[reminderDetail, @"", @""],
        @[languageDetail, @""],
        @[aboutDetail]
    ];
    for (NSUInteger g = 0; g < groupTitles.count; g++) {
        NSArray *items = groupTitles[g];
        NSArray *details = groupDetails[g];
        NSString *sectionTitle = sectionTitles[g];
        if (sectionTitle.length > 0) {
            // Android SettingsLayout.headingStyle: titleSmall 14sp SemiBold at page inset 16.
            UILabel *sectionLabel = [[[SLLabel alloc] initWithFrame:CGRectMake(32, y + 10.0, cw - 16.0, 20)] autorelease];
            sectionLabel.text = sectionTitle;
            sectionLabel.font = [UIFont boldSystemFontOfSize:14.0];
            sectionLabel.textColor = pal.textSecondary;
            [self.scrollView addSubview:sectionLabel];
            y += 39.0;
        }
        // 安卓 SettingsLayout.minRowHeight = 52dp。
        CGFloat rowH = 52.0;
        UIView *navCard = [SLCardUI cardWithFrame:CGRectMake(16, y, cw, items.count * rowH) palette:pal];
        for (NSUInteger i = 0; i < items.count; i++) {
            UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
            row.frame = CGRectMake(0, i * rowH, cw, rowH);
            static const NSInteger tags[] = {0, 1, 10, 11, 12, 20, 21, 30};
            NSInteger tagIndex = 0;
            for (NSUInteger k = 0; k < g; k++) tagIndex += [groupTitles[k] count];
            tagIndex += i;
            row.tag = tags[tagIndex];
            [row addTarget:self action:@selector(navRowTapped:) forControlEvents:UIControlEventTouchUpInside];
            // Android Liquid Glass row: 16dp inset, 22dp primary icon, 12dp gap,
            // 14sp body title, 12sp detail, 20dp KeyboardArrowRight.
            UIImageView *iconView = [[[UIImageView alloc] initWithImage:[self sl_mineIconForTag:row.tag]] autorelease];
            iconView.frame = CGRectMake(20, (rowH - 22) / 2.0, 22, 22);
            iconView.userInteractionEnabled = NO;
            [row addSubview:iconView];
            UILabel *lbl = [[[SLLabel alloc] initWithFrame:CGRectMake(54, 0, cw - 54 - 110, rowH)] autorelease];
            lbl.text = items[i];
            lbl.font = [UIFont systemFontOfSize:14.0];
            lbl.textColor = pal.textPrimary;
            lbl.userInteractionEnabled = NO;
            [row addSubview:lbl];
            NSString *detail = details[i];
            if (detail.length > 0) {
                UILabel *dv = [[[SLLabel alloc] initWithFrame:CGRectMake(cw - 168, 0, 124, rowH)] autorelease];
                dv.text = detail;
                dv.font = [UIFont systemFontOfSize:12.0];
                dv.textColor = pal.textSecondary;
                dv.textAlignment = NSTextAlignmentRight;
                dv.userInteractionEnabled = NO;
                [row addSubview:dv];
            }
            UIImageView *chev = [[[UIImageView alloc] initWithImage:
                [SLIcons materialIcon:@"chevron_right"
                                color:[pal.textSecondary colorWithAlphaComponent:0.55]]] autorelease];
            chev.frame = CGRectMake(cw - 16 - 20, (rowH - 20) / 2.0, 20, 20);
            chev.userInteractionEnabled = NO;
            [row addSubview:chev];
            [navCard addSubview:row];
            if (i + 1 < items.count) {
                UIView *div = [[[UIView alloc] initWithFrame:CGRectMake(54, (i + 1) * rowH - 0.5, cw - 54, 0.5)] autorelease];
                div.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.15];
                [navCard addSubview:div];
            }
        }
        [self.scrollView addSubview:navCard];
        y += items.count * rowH + 24.0;
    }
    y += 52.0;
    CGFloat navInset = [SLAppPrefs shared].navDock ? 82.0 : 90.0;
    self.scrollView.contentSize = CGSizeMake(w, y + navInset);
    self.scrollView.contentInset = UIEdgeInsetsMake(0, 0, navInset, 0);
    self.scrollView.scrollIndicatorInsets = self.scrollView.contentInset;
}

- (void)statTapped:(UIButton *)sender {
    UIViewController *vc = nil;
    if (sender.tag == 0) vc = [[[SLAllTablesViewController alloc] initWithStyle:UITableViewStylePlain] autorelease];
    else if (sender.tag == 1) vc = [[[SLCourseListViewController alloc] initWithStyle:UITableViewStylePlain] autorelease];
    else vc = [[[SLPeriodTablesViewController alloc] initWithStyle:UITableViewStylePlain] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}

- (UIImage *)sl_tintedMineIcon:(UIImage *)image palette:(SLThemePalette *)pal {
    UIGraphicsBeginImageContextWithOptions(image.size, NO, image.scale);
    [image drawAtPoint:CGPointZero];
    [pal.primary set];
    UIRectFillUsingBlendMode(CGRectMake(0, 0, image.size.width, image.size.height), kCGBlendModeSourceIn);
    UIImage *tinted = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return tinted;
}

- (UIImage *)sl_mineIconForTag:(NSInteger)tag {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UIImage *icon = nil;
    switch (tag) {
        case 0: icon = [UIImage imageNamed:@"mat_filled_palette"]; break;
        case 1: icon = [UIImage imageNamed:@"mat_filled_view_week"]; break;
        case 10: icon = [UIImage imageNamed:@"mat_filled_notifications"]; break;
        case 11: icon = [UIImage imageNamed:@"mat_filled_date_range"]; break;
        case 12: icon = [UIImage imageNamed:@"mat_filled_widgets"]; break;
        case 20: icon = [UIImage imageNamed:@"mat_filled_tune"]; break;
        case 21: icon = [UIImage imageNamed:@"mat_filled_save_alt"]; break;
        case 30: icon = [UIImage imageNamed:@"mat_filled_info"]; break;
        default: icon = [UIImage imageNamed:@"mat_filled_tune"]; break;
    }
    if (!icon) icon = [SLIcons tuneIcon];
    return [self sl_tintedMineIcon:icon palette:pal];
}

- (void)navRowTapped:(UIButton *)sender {
    UIViewController *vc = nil;
    switch (sender.tag) {
        case 0: vc = [[[SLAppearanceViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease]; break;
        case 1: vc = [[[SLDisplaySettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease]; break;
        case 10: vc = [[[SLReminderSettingsViewController alloc] init] autorelease]; break;
        case 11: vc = [[[SLHolidaySettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease]; break;
        case 12: vc = [[[SLWidgetSettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease]; break;
        case 20: vc = [[[SLGeneralSettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease]; break;
        case 21: vc = [[[SLWebDAVViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease]; break;
        case 30: vc = [[[SLAboutViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease]; break;
    }
    if (vc) [self.navigationController pushViewController:vc animated:YES];
}

@end
