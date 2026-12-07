#import "SLThemeTableViewController.h"
#import "SLImportExportViewControllers.h"
#import "SLLabel.h"
#import "SLCardUI.h"
#import "SLCourseColorUtil.h"
#import "SLDatabase.h"
#import "SLScheduleParser.h"
#import "SLWebDAVService.h"
#import "SLAppPrefs.h"
#import "SLNotificationScheduler.h"
#import "SLTimeTableUtils.h"
#import "SLDateUtils.h"
#import "SLNavAppearance.h"
#import "SLLocalize.h"
#import "SLIcons.h"

#pragma mark - 玻璃弹窗公共部件

static UIColor *SLGlassErrorContainerColor(SLThemePalette *pal) {
    return pal.isDark ? [UIColor colorWithRed:0.576 green:0.0 blue:0.039 alpha:1.0]
                      : [UIColor colorWithRed:1.0 green:0.855 blue:0.839 alpha:1.0];
}

static UIColor *SLGlassOnErrorContainerColor(SLThemePalette *pal) {
    return pal.isDark ? [UIColor colorWithRed:1.0 green:0.855 blue:0.839 alpha:1.0]
                      : [UIColor colorWithRed:0.255 green:0.055 blue:0.043 alpha:1.0];
}

static UIImage *SLGlassGlyph(NSString *kind, UIColor *color) {
    if ([kind hasPrefix:@"mat_"]) {
        UIImage *mat = [SLIcons materialIcon:[kind substringFromIndex:4] color:color];
        if (mat) return mat;
    }
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24.0, 24.0), NO, 0.0);
    [color setStroke];
    [color setFill];
    if ([kind isEqualToString:@"link"]) {
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx, 12.0, 12.0);
        CGContextRotateCTM(ctx, -M_PI / 4.0);
        UIBezierPath *a = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(-9.5, -3.0, 10.0, 6.0) cornerRadius:3.0];
        UIBezierPath *b = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(-0.5, -3.0, 10.0, 6.0) cornerRadius:3.0];
        a.lineWidth = 1.8; b.lineWidth = 1.8;
        [a stroke]; [b stroke];
        CGContextRestoreGState(ctx);
    } else if ([kind isEqualToString:@"star"]) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        for (NSInteger i = 0; i < 10; i++) {
            CGFloat angle = -M_PI / 2.0 + i * M_PI / 5.0;
            CGFloat radius = (i % 2 == 0) ? 9.0 : 3.9;
            CGPoint pt = CGPointMake(12.0 + cosf(angle) * radius, 12.0 + sinf(angle) * radius);
            if (i == 0) [p moveToPoint:pt]; else [p addLineToPoint:pt];
        }
        [p closePath];
        p.lineWidth = 1.7; p.lineJoinStyle = kCGLineJoinRound;
        [p stroke];
    } else if ([kind isEqualToString:@"code"]) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.9; p.lineCapStyle = kCGLineCapRound; p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(9, 7.5)]; [p addLineToPoint:CGPointMake(4.5, 12)]; [p addLineToPoint:CGPointMake(9, 16.5)];
        [p moveToPoint:CGPointMake(15, 7.5)]; [p addLineToPoint:CGPointMake(19.5, 12)]; [p addLineToPoint:CGPointMake(15, 16.5)];
        [p moveToPoint:CGPointMake(13.5, 6)]; [p addLineToPoint:CGPointMake(10.5, 18)];
        [p stroke];
    } else if ([kind isEqualToString:@"robot"]) {
        UIBezierPath *head = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(4.5, 8.5, 15.0, 10.5) cornerRadius:3.0];
        head.lineWidth = 1.7;
        [head stroke];
        UIBezierPath *ant = [UIBezierPath bezierPath];
        ant.lineWidth = 1.7; ant.lineCapStyle = kCGLineCapRound;
        [ant moveToPoint:CGPointMake(12, 8.5)]; [ant addLineToPoint:CGPointMake(12, 5.5)];
        [ant stroke];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(10.6, 2.8, 2.8, 2.8)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.3, 12.0, 3.0, 3.0)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(12.7, 12.0, 3.0, 3.0)] fill];
    } else if ([kind isEqualToString:@"expand_more"]) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 2.0; p.lineCapStyle = kCGLineCapRound; p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(6.5, 9.5)]; [p addLineToPoint:CGPointMake(12, 15)]; [p addLineToPoint:CGPointMake(17.5, 9.5)];
        [p stroke];
    } else if ([kind isEqualToString:@"table"]) {
        UIBezierPath *r = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(4, 5, 16, 14) cornerRadius:2.0];
        r.lineWidth = 1.6;
        [r stroke];
        UIBezierPath *l = [UIBezierPath bezierPath];
        l.lineWidth = 1.4;
        [l moveToPoint:CGPointMake(4, 10)]; [l addLineToPoint:CGPointMake(20, 10)];
        [l moveToPoint:CGPointMake(9.3, 10)]; [l addLineToPoint:CGPointMake(9.3, 19)];
        [l moveToPoint:CGPointMake(14.7, 10)]; [l addLineToPoint:CGPointMake(14.7, 19)];
        [l stroke];
    } else {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9, 9, 6, 6)] fill];
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *SLGlassCheckGlyph(UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(18.0, 18.0), NO, 0.0);
    [color setStroke];
    UIBezierPath *p = [UIBezierPath bezierPath];
    p.lineWidth = 2.0; p.lineCapStyle = kCGLineCapRound; p.lineJoinStyle = kCGLineJoinRound;
    [p moveToPoint:CGPointMake(4, 9.5)];
    [p addLineToPoint:CGPointMake(7.5, 13)];
    [p addLineToPoint:CGPointMake(14, 5.5)];
    [p stroke];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static BOOL SLCoursesConflict(SLCourse *a, SLCourse *b) {
    if (!a || !b || a.day != b.day) return NO;
    NSInteger lo = MAX(a.startWeek, b.startWeek);
    NSInteger hi = MIN(a.endWeek, b.endWeek);
    BOOL weekOverlap = NO;
    for (NSInteger w = lo; w <= hi; w++) {
        if ([a matchesWeek:w] && [b matchesWeek:w]) { weekOverlap = YES; break; }
    }
    if (!weekOverlap) return NO;
    BOOL aTimed = (a.ownTime || a.isIrregularTime) && a.startTime.length > 0 && a.endTime.length > 0;
    BOOL bTimed = (b.ownTime || b.isIrregularTime) && b.startTime.length > 0 && b.endTime.length > 0;
    if (aTimed && bTimed) {
        NSInteger as = [SLTimeTableUtils parseMinutes:a.startTime];
        NSInteger ae = [SLTimeTableUtils parseMinutes:a.endTime];
        NSInteger bs = [SLTimeTableUtils parseMinutes:b.startTime];
        NSInteger be = [SLTimeTableUtils parseMinutes:b.endTime];
        if (as >= 0 && bs >= 0 && as < ae && bs < be) {
            return as < be && bs < ae;
        }
    }
    NSInteger aEnd = a.startNode + MAX(1, a.step) - 1;
    NSInteger bEnd = b.startNode + MAX(1, b.step) - 1;
    return a.startNode <= bEnd && b.startNode <= aEnd;
}

static NSString *SLCourseNodeText(SLCourse *c) {
    if ((c.ownTime || c.isIrregularTime) && c.startTime.length > 0 && c.endTime.length > 0) {
        return [NSString stringWithFormat:@"%@-%@", c.startTime, c.endTime];
    }
    if (c.step > 1) {
        return [NSString stringWithFormat:SLL(@"第%ld-%ld节"), (long)c.startNode, (long)(c.startNode + c.step - 1)];
    }
    return [NSString stringWithFormat:SLL(@"第%ld节"), (long)c.startNode];
}

@interface SLGlassDialogController : UIViewController
@property (nonatomic, retain) UIView *dimView;
@property (nonatomic, retain) UIView *cardView;
@property (nonatomic, assign) BOOL dimDismisses;
@property (nonatomic, assign) CGFloat cardHeight;
@property (nonatomic, copy) void (^dismissBlock)(void);
- (CGFloat)cardWidth;
- (UILabel *)slLabel:(NSString *)text frame:(CGRect)frame font:(UIFont *)font color:(UIColor *)color;
- (UIButton *)slCapsuleButton:(NSString *)title frame:(CGRect)frame primary:(BOOL)primary target:(id)target action:(SEL)action;
- (void)sl_presentFrom:(UIViewController *)presenter;
- (void)sl_close;
- (void)sl_closeThen:(void (^)(void))block;
- (void)buildContent;
@end

#pragma mark - 导出目标选择

@interface SLExportPickerDialog : SLGlassDialogController
@property (nonatomic, retain) NSArray *tables;
@property (nonatomic, retain) NSArray *periodTables;
@property (nonatomic, assign) long long currentTableId;
@property (nonatomic, assign) long long selectedTableId;
@property (nonatomic, assign) long long selectedPeriodTableId;
@property (nonatomic, copy) void (^onPick)(SLTimeTable *table, SLPeriodTable *period);
- (UIButton *)pickerRowAtY:(CGFloat)y title:(NSString *)title subtitle:(NSString *)subtitle
                  selected:(BOOL)selected tag:(NSInteger)tag;
- (void)pickerRowTapped:(UIButton *)sender;
@end

@implementation SLExportPickerDialog

- (void)dealloc {
    [_tables release];
    [_periodTables release];
    [_onPick release];
    [super dealloc];
}

- (void)buildContent {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat cw = [self cardWidth];
    CGFloat inner = cw - 40.0;
    CGFloat y = 20.0;

    UILabel *title = [self slLabel:SLL(@"选择要导出的课表") frame:CGRectMake(20, y, inner, 28)
                              font:[UIFont boldSystemFontOfSize:22.0] color:pal.textPrimary];
    [self.cardView addSubview:title];
    y += 38.0;

    CGFloat listH = self.tables.count * 52.0;
    if (self.periodTables.count > 0) {
        listH += 17.0;
        listH += self.periodTables.count * 52.0;
    }
    CGFloat maxH = MIN(360.0, self.view.bounds.size.height - 140.0);
    CGFloat viewport = MIN(listH, maxH);

    UIScrollView *list = [[[UIScrollView alloc] initWithFrame:CGRectMake(20, y, inner, viewport)] autorelease];
    list.showsVerticalScrollIndicator = YES;
    [self.cardView addSubview:list];

    CGFloat ry = 0.0;
    NSInteger index = 0;
    for (SLTimeTable *t in self.tables) {
        BOOL selected = (self.selectedPeriodTableId == 0 && t.tableId == self.selectedTableId);
        NSString *subtitle = (t.tableId == self.currentTableId) ? SLL(@"当前课表") : nil;
        UIButton *row = [self pickerRowAtY:ry title:(t.name ?: SLL(@"未命名课表")) subtitle:subtitle
                                  selected:selected tag:index];
        [list addSubview:row];
        ry += 52.0;
        index++;
    }
    if (self.periodTables.count > 0) {
        UIView *line = [[[UIView alloc] initWithFrame:CGRectMake(0, ry + 8.0, inner, 0.5)] autorelease];
        line.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.18];
        [list addSubview:line];
        ry += 17.0;
        for (SLPeriodTable *pt in self.periodTables) {
            BOOL selected = (pt.periodTableId == self.selectedPeriodTableId);
            UIButton *row = [self pickerRowAtY:ry title:(pt.name ?: SLL(@"默认作息")) subtitle:SLL(@"作息表")
                                      selected:selected tag:1000 + index];
            [list addSubview:row];
            ry += 52.0;
            index++;
        }
    }
    list.contentSize = CGSizeMake(inner, ry);

    self.cardHeight = y + viewport + 20.0;
}

- (UIButton *)pickerRowAtY:(CGFloat)y title:(NSString *)title subtitle:(NSString *)subtitle
                  selected:(BOOL)selected tag:(NSInteger)tag {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat inner = [self cardWidth] - 40.0;
    UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
    row.frame = CGRectMake(0, y, inner, 50.0);
    row.tag = tag;
    row.backgroundColor = selected ? pal.primaryContainer : pal.surfaceContainer;
    row.layer.cornerRadius = 12.0;
    [row addTarget:self action:@selector(pickerRowTapped:) forControlEvents:UIControlEventTouchUpInside];

    UILabel *t = [self slLabel:title frame:CGRectMake(10, subtitle.length > 0 ? 8 : 15, inner - 46, 20)
                          font:[UIFont boldSystemFontOfSize:14.0]
                         color:(selected ? pal.onPrimaryContainer : pal.textPrimary)];
    t.lineBreakMode = NSLineBreakByTruncatingTail;
    t.userInteractionEnabled = NO;
    [row addSubview:t];
    if (subtitle.length > 0) {
        UILabel *s = [self slLabel:subtitle frame:CGRectMake(10, 28, inner - 46, 16)
                              font:[UIFont systemFontOfSize:11.0]
                             color:(selected ? pal.onPrimaryContainer : pal.textSecondary)];
        s.userInteractionEnabled = NO;
        [row addSubview:s];
    }
    if (selected) {
        UIImageView *check = [[[UIImageView alloc] initWithImage:SLGlassCheckGlyph(pal.primary)] autorelease];
        check.frame = CGRectMake(inner - 10 - 18, 16, 18, 18);
        check.userInteractionEnabled = NO;
        [row addSubview:check];
    }
    return row;
}

- (void)pickerRowTapped:(UIButton *)sender {
    NSInteger tag = sender.tag;
    SLTimeTable *table = nil;
    SLPeriodTable *period = nil;
    if (tag >= 1000) {
        NSInteger idx = tag - 1000 - (NSInteger)self.tables.count;
        if (idx >= 0 && idx < (NSInteger)self.periodTables.count) period = self.periodTables[idx];
    } else if (tag >= 0 && tag < (NSInteger)self.tables.count) {
        table = self.tables[tag];
    }
    void (^cb)(SLTimeTable *, SLPeriodTable *) = self.onPick;
    [self dismissViewControllerAnimated:YES completion:^{ if (cb) cb(table, period); }];
}

@end

#pragma mark - 导入预览

@interface SLImportPreviewDialog : SLGlassDialogController
@property (nonatomic, retain) SLParseResult *result;
@property (nonatomic, retain) SLTimeTable *targetTable;
@property (nonatomic, retain) NSArray *existingCourses;
@property (nonatomic, assign) BOOL periodMode;
@property (nonatomic, copy) NSString *periodName;
@property (nonatomic, assign) NSInteger periodNodes;
@property (nonatomic, assign) NSInteger mode;
@property (nonatomic, copy) void (^onApply)(NSInteger mode);
@property (nonatomic, retain) NSMutableArray *optionRows;
@property (nonatomic, retain) NSMutableArray *optionLabels;
@property (nonatomic, retain) NSMutableArray *optionChecks;
@end

@implementation SLImportPreviewDialog

- (void)dealloc {
    [_result release];
    [_targetTable release];
    [_existingCourses release];
    [_periodName release];
    [_onApply release];
    [_optionRows release];
    [_optionLabels release];
    [_optionChecks release];
    [super dealloc];
}

- (void)buildContent {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat cw = [self cardWidth];
    CGFloat inner = cw - 40.0;
    CGFloat y = 20.0;

    // 标题
    UILabel *title = [self slLabel:(self.periodMode ? SLL(@"导入作息表") : SLL(@"导入预览"))
                             frame:CGRectMake(20, y, inner, 28)
                              font:[UIFont boldSystemFontOfSize:22.0] color:pal.textPrimary];
    [self.cardView addSubview:title];
    y += 32.0;

    // 副标题 / 说明
    if (self.periodMode) {
        UIFont *bf = [UIFont systemFontOfSize:12.0];
        NSString *body = SLL(@"检测到输入仅包含作息表内容，将只创建一张作息表。");
        CGSize bs = [body sizeWithFont:bf constrainedToSize:CGSizeMake(inner, 80.0) lineBreakMode:NSLineBreakByWordWrapping];
        UILabel *sub = [self slLabel:body frame:CGRectMake(20, y, inner, bs.height) font:bf color:pal.textSecondary];
        [self.cardView addSubview:sub];
        y += bs.height + 14.0;
    } else if (!self.targetTable) {
        UILabel *sub = [self slLabel:SLL(@"（将作为新课表创建）") frame:CGRectMake(20, y, inner, 16)
                              font:[UIFont systemFontOfSize:12.0] color:pal.primary];
        [self.cardView addSubview:sub];
        y += 24.0;
    } else {
        NSString *subText = [NSString stringWithFormat:SLL(@"目标课表：%@"), self.targetTable.name ?: SLL(@"当前课表")];
        UILabel *sub = [self slLabel:subText frame:CGRectMake(20, y, inner, 16)
                              font:[UIFont systemFontOfSize:12.0] color:pal.textSecondary];
        [self.cardView addSubview:sub];
        y += 24.0;
    }

    NSInteger incoming = self.periodMode ? self.periodNodes : (NSInteger)self.result.courses.count;
    NSInteger conflictCount = 0;
    NSMutableArray *conflicts = [NSMutableArray array];
    if (!self.periodMode && self.targetTable) {
        for (SLCourse *incomingCourse in self.result.courses) {
            for (SLCourse *existing in self.existingCourses) {
                if (SLCoursesConflict(incomingCourse, existing)) {
                    conflictCount++;
                    if (conflicts.count < 30) [conflicts addObject:@[incomingCourse, existing]];
                    break;
                }
            }
        }
    }

    // 指标卡
    if (self.periodMode) {
        UIView *metric = [[[UIView alloc] initWithFrame:CGRectMake(20, y, inner, 72)] autorelease];
        metric.backgroundColor = pal.primaryContainer;
        metric.layer.cornerRadius = 26.0;
        UILabel *ml = [self slLabel:SLL(@"节/天") frame:CGRectMake(14, 12, inner - 28, 16)
                              font:[UIFont systemFontOfSize:11.0] color:pal.onPrimaryContainer];
        ml.alpha = 0.8;
        [metric addSubview:ml];
        UILabel *mv = [self slLabel:[NSString stringWithFormat:@"%ld", (long)incoming] frame:CGRectMake(14, 32, inner - 28, 30)
                              font:[UIFont boldSystemFontOfSize:22.0] color:pal.onPrimaryContainer];
        [metric addSubview:mv];
        [self.cardView addSubview:metric];
        y += 72.0 + 12.0;
    } else if (!self.targetTable) {
        UIView *metric = [[[UIView alloc] initWithFrame:CGRectMake(20, y, inner, 72)] autorelease];
        metric.backgroundColor = pal.primaryContainer;
        metric.layer.cornerRadius = 26.0;
        UILabel *ml = [self slLabel:SLL(@"导入课程") frame:CGRectMake(14, 12, inner - 28, 16)
                              font:[UIFont systemFontOfSize:11.0] color:pal.onPrimaryContainer];
        ml.alpha = 0.8;
        [metric addSubview:ml];
        UILabel *mv = [self slLabel:[NSString stringWithFormat:@"%ld", (long)incoming] frame:CGRectMake(14, 32, inner - 28, 30)
                              font:[UIFont boldSystemFontOfSize:22.0] color:pal.onPrimaryContainer];
        [metric addSubview:mv];
        [self.cardView addSubview:metric];
        y += 72.0 + 12.0;
    } else {
        CGFloat gap = 8.0;
        CGFloat mw = floorf((inner - gap * 2.0) / 3.0);
        NSArray *labels = @[SLL(@"导入课程"), SLL(@"冲突课程"), SLL(@"可追加")];
        NSArray *values = @[[NSString stringWithFormat:@"%ld", (long)incoming],
                            [NSString stringWithFormat:@"%ld", (long)conflictCount],
                            [NSString stringWithFormat:@"%ld", (long)(incoming - conflictCount)]];
        for (NSInteger i = 0; i < 3; i++) {
            UIColor *bg = pal.primaryContainer;
            UIColor *fg = pal.onPrimaryContainer;
            if (i == 1) {
                bg = conflictCount > 0 ? SLGlassErrorContainerColor(pal) : pal.secondaryContainer;
                fg = conflictCount > 0 ? SLGlassOnErrorContainerColor(pal) : (pal.onSecondaryContainer ?: pal.textPrimary);
            } else if (i == 2) {
                bg = pal.surfaceContainerHigh;
                fg = pal.textPrimary;
            }
            UIView *metric = [[[UIView alloc] initWithFrame:CGRectMake(20 + i * (mw + gap), y, mw, 72)] autorelease];
            metric.backgroundColor = bg;
            metric.layer.cornerRadius = 26.0;
            UILabel *ml = [self slLabel:labels[i] frame:CGRectMake(10, 12, mw - 20, 16)
                                  font:[UIFont systemFontOfSize:11.0] color:fg];
            ml.alpha = 0.8;
            ml.lineBreakMode = NSLineBreakByTruncatingTail;
            [metric addSubview:ml];
            UILabel *mv = [self slLabel:values[i] frame:CGRectMake(10, 32, mw - 20, 30)
                                  font:[UIFont boldSystemFontOfSize:22.0] color:fg];
            [metric addSubview:mv];
            [self.cardView addSubview:metric];
        }
        y += 72.0 + 12.0;
    }

    // 中部滚动区
    UIScrollView *mid = [[[UIScrollView alloc] initWithFrame:CGRectMake(20, y, inner, 80)] autorelease];
    mid.showsVerticalScrollIndicator = YES;
    [self.cardView addSubview:mid];

    CGFloat my = 0.0;
    NSString *tableName = self.periodMode ? self.periodName
                                          : (self.result.tableName.length > 0 ? self.result.tableName : SLL(@"导入的课表"));
    NSString *startDate = (self.result.startDate.length > 0) ? self.result.startDate : [SLDateUtils formatDate:[NSDate date]];

    // 信息卡
    NSMutableArray *infoRows = [NSMutableArray array];
    if (self.periodMode) {
        [infoRows addObject:@[SLL(@"作息表名称"), tableName ?: SLL(@"默认作息")]];
        [infoRows addObject:@[SLL(@"节/天"), [NSString stringWithFormat:SLL(@"%ld 节/天"), (long)self.periodNodes]]];
    } else {
        [infoRows addObject:@[SLL(@"导入后课表名"), tableName]];
        [infoRows addObject:@[SLL(@"学期开始日期"), startDate]];
        if (self.targetTable) {
            NSString *suggestion = conflictCount == 0
                ? SLL(@"没有冲突，可直接追加或覆盖")
                : [NSString stringWithFormat:SLL(@"发现 %ld 门冲突课程。建议导入为新课表，或仅追加无冲突部分。"), (long)conflictCount];
            [infoRows addObject:@[SLL(@"建议"), suggestion]];
        }
    }
    UIView *infoCard = [[[UIView alloc] initWithFrame:CGRectMake(0, my, inner, 10)] autorelease];
    infoCard.backgroundColor = pal.surfaceContainer;
    infoCard.layer.cornerRadius = 26.0;
    [mid addSubview:infoCard];
    CGFloat iy = 14.0;
    for (NSArray *pair in infoRows) {
        UILabel *label = [self slLabel:pair[0] frame:CGRectMake(14, iy, inner - 28, 13)
                                  font:[UIFont systemFontOfSize:11.0] color:pal.textSecondary];
        [infoCard addSubview:label];
        UIFont *vf = [UIFont systemFontOfSize:14.0];
        NSString *value = pair[1];
        CGSize vs = [value sizeWithFont:vf constrainedToSize:CGSizeMake(inner - 28, 80) lineBreakMode:NSLineBreakByWordWrapping];
        UILabel *val = [self slLabel:value frame:CGRectMake(14, iy + 15, inner - 28, MAX(17.0, vs.height))
                                font:vf color:pal.textPrimary];
        [infoCard addSubview:val];
        iy += 15 + MAX(17.0, vs.height) + 8;
    }
    infoCard.frame = CGRectMake(0, my, inner, iy + 6);
    my += infoCard.frame.size.height + 10.0;

    // 导入方式
    if (self.targetTable) {
        NSArray *modes = self.periodMode
            ? @[SLL(@"保存作息表"), SLL(@"保存并绑定当前课表")]
            : @[SLL(@"新建课表并导入"), SLL(@"覆盖当前课表"), SLL(@"追加到当前课表")];
        self.optionRows = [NSMutableArray array];
        self.optionLabels = [NSMutableArray array];
        self.optionChecks = [NSMutableArray array];
        for (NSUInteger i = 0; i < modes.count; i++) {
            UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
            row.frame = CGRectMake(0, my, inner, 44);
            row.tag = i;
            row.layer.cornerRadius = 12.0;
            [row addTarget:self action:@selector(optionTapped:) forControlEvents:UIControlEventTouchUpInside];
            UILabel *label = [self slLabel:modes[i] frame:CGRectMake(12, 0, inner - 44, 44)
                                      font:[UIFont boldSystemFontOfSize:14.0] color:pal.textPrimary];
            label.userInteractionEnabled = NO;
            [row addSubview:label];
            UIImageView *check = [[[UIImageView alloc] initWithImage:SLGlassCheckGlyph(pal.primary)] autorelease];
            check.frame = CGRectMake(inner - 12 - 18, 13, 18, 18);
            check.userInteractionEnabled = NO;
            [row addSubview:check];
            [mid addSubview:row];
            [self.optionRows addObject:row];
            [self.optionLabels addObject:label];
            [self.optionChecks addObject:check];
            my += 44.0;
            if (i + 1 < modes.count) my += 6.0;
        }
        my += 10.0;
        [self updateOptionStyles];
    }

    // 冲突明细
    if (conflicts.count > 0) {
        UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(0, my, inner, 10)] autorelease];
        card.backgroundColor = pal.surfaceContainer;
        card.layer.cornerRadius = 26.0;
        [mid addSubview:card];
        CGFloat cy = 12.0;
        UILabel *ct = [self slLabel:SLL(@"冲突课程") frame:CGRectMake(14, cy, inner - 28, 18)
                              font:[UIFont boldSystemFontOfSize:13.0] color:pal.textPrimary];
        [card addSubview:ct];
        cy += 22.0;
        NSInteger shown = MIN(3, (NSInteger)conflicts.count);
        for (NSInteger i = 0; i < shown; i++) {
            SLCourse *ic = conflicts[i][0];
            SLCourse *ec = conflicts[i][1];
            NSString *line = [NSString stringWithFormat:@"• %@ ↔ %@（%@ %@）",
                              ic.courseName ?: @"", ec.courseName ?: @"",
                              [SLDateUtils dayNameForDay:ic.day], SLCourseNodeText(ic)];
            UIFont *lf = [UIFont systemFontOfSize:12.0];
            CGSize ls = [line sizeWithFont:lf constrainedToSize:CGSizeMake(inner - 28, 40) lineBreakMode:NSLineBreakByWordWrapping];
            UILabel *l = [self slLabel:line frame:CGRectMake(14, cy, inner - 28, ls.height) font:lf color:pal.textSecondary];
            [card addSubview:l];
            cy += ls.height + 4.0;
        }
        if ((NSInteger)conflicts.count > 3) {
            UILabel *more = [self slLabel:[NSString stringWithFormat:SLL(@"还有 %ld 条冲突未展开"), (long)(conflicts.count - 3)]
                                    frame:CGRectMake(14, cy, inner - 28, 14)
                                     font:[UIFont systemFontOfSize:11.0] color:pal.textSecondary];
            [card addSubview:more];
            cy += 18.0;
        }
        card.frame = CGRectMake(0, my, inner, cy + 10.0);
        my += card.frame.size.height + 10.0;
    }

    // 提示
    NSArray *warnings = self.result.warnings ?: @[];
    if (warnings.count > 0) {
        UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(0, my, inner, 10)] autorelease];
        card.backgroundColor = pal.secondaryContainer;
        card.layer.cornerRadius = 26.0;
        [mid addSubview:card];
        CGFloat wy = 12.0;
        UILabel *wt = [self slLabel:SLL(@"提示") frame:CGRectMake(14, wy, inner - 28, 18)
                              font:[UIFont boldSystemFontOfSize:13.0] color:pal.onSecondaryContainer];
        [card addSubview:wt];
        wy += 22.0;
        NSInteger shown = MIN(4, (NSInteger)warnings.count);
        for (NSInteger i = 0; i < shown; i++) {
            NSString *line = [NSString stringWithFormat:@"• %@", warnings[i]];
            UIFont *lf = [UIFont systemFontOfSize:12.0];
            CGSize ls = [line sizeWithFont:lf constrainedToSize:CGSizeMake(inner - 28, 60) lineBreakMode:NSLineBreakByWordWrapping];
            UILabel *l = [self slLabel:line frame:CGRectMake(14, wy, inner - 28, ls.height) font:lf color:pal.onSecondaryContainer];
            [card addSubview:l];
            wy += ls.height + 4.0;
        }
        if ((NSInteger)warnings.count > 4) {
            UILabel *more = [self slLabel:[NSString stringWithFormat:SLL(@"还有 %ld 条冲突未展开"), (long)(warnings.count - 4)]
                                    frame:CGRectMake(14, wy, inner - 28, 14)
                                     font:[UIFont systemFontOfSize:11.0] color:pal.onSecondaryContainer];
            [card addSubview:more];
            wy += 18.0;
        }
        card.frame = CGRectMake(0, my, inner, wy + 10.0);
        my += card.frame.size.height + 10.0;
    }

    // 未识别行
    NSArray *dropped = self.result.droppedLines ?: @[];
    if (dropped.count > 0) {
        UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(0, my, inner, 10)] autorelease];
        card.backgroundColor = SLGlassErrorContainerColor(pal);
        card.layer.cornerRadius = 26.0;
        [mid addSubview:card];
        UIColor *fg = SLGlassOnErrorContainerColor(pal);
        CGFloat dy = 12.0;
        UILabel *dt = [self slLabel:[NSString stringWithFormat:SLL(@"有 %ld 行没能识别"), (long)dropped.count]
                              frame:CGRectMake(14, dy, inner - 28, 18)
                               font:[UIFont boldSystemFontOfSize:13.0] color:fg];
        [card addSubview:dt];
        dy += 22.0;
        UILabel *hint = [self slLabel:SLL(@"这些行被跳过了，检查格式后可以重新导入：")
                                frame:CGRectMake(14, dy, inner - 28, 30)
                                 font:[UIFont systemFontOfSize:12.0] color:fg];
        [card addSubview:hint];
        dy += 34.0;
        NSInteger shown = MIN(3, (NSInteger)dropped.count);
        for (NSInteger i = 0; i < shown; i++) {
            NSString *line = [NSString stringWithFormat:@"• %@", dropped[i]];
            UILabel *l = [self slLabel:line frame:CGRectMake(14, dy, inner - 28, 16)
                                  font:[UIFont fontWithName:@"Menlo" size:11.0] ?: [UIFont systemFontOfSize:11.0]
                                 color:fg];
            l.lineBreakMode = NSLineBreakByTruncatingTail;
            [card addSubview:l];
            dy += 18.0;
        }
        if ((NSInteger)dropped.count > 3) {
            UILabel *more = [self slLabel:[NSString stringWithFormat:SLL(@"还有 %ld 条冲突未展开"), (long)(dropped.count - 3)]
                                    frame:CGRectMake(14, dy, inner - 28, 14)
                                     font:[UIFont systemFontOfSize:11.0] color:fg];
            [card addSubview:more];
            dy += 18.0;
        }
        card.frame = CGRectMake(0, my, inner, dy + 10.0);
        my += card.frame.size.height + 10.0;
    }

    CGFloat buttonArea = 44.0 + 20.0 + 12.0;
    CGFloat avail = self.view.bounds.size.height - 24.0 - y - buttonArea;
    CGFloat viewport = MIN(my, MAX(60.0, avail));
    mid.frame = CGRectMake(20, y, inner, viewport);
    mid.contentSize = CGSizeMake(inner, my);
    y += viewport + 12.0;

    UIButton *cancel = [self slCapsuleButton:SLL(@"取消") frame:CGRectMake(20, y, floorf((inner - 12.0) / 2.0), 44)
                                     primary:NO target:self action:@selector(cancelTapped)];
    UIButton *confirm = [self slCapsuleButton:(self.periodMode ? SLL(@"确认导入作息表") : SLL(@"确认"))
                                       frame:CGRectMake(20 + floorf((inner - 12.0) / 2.0) + 12.0, y,
                                                        floorf((inner - 12.0) / 2.0), 44)
                                     primary:YES target:self action:@selector(confirmTapped)];
    [self.cardView addSubview:cancel];
    [self.cardView addSubview:confirm];
    self.cardHeight = y + 44.0 + 20.0;
}

- (void)optionTapped:(UIButton *)sender {
    self.mode = sender.tag;
    [self updateOptionStyles];
}

- (void)updateOptionStyles {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    for (NSUInteger i = 0; i < self.optionRows.count; i++) {
        BOOL selected = ((NSInteger)i == self.mode);
        UIButton *row = self.optionRows[i];
        row.backgroundColor = selected ? pal.primaryContainer : pal.surfaceContainerHigh;
        UILabel *label = self.optionLabels[i];
        label.textColor = selected ? pal.onPrimaryContainer : pal.textPrimary;
        UIImageView *check = self.optionChecks[i];
        check.hidden = !selected;
    }
}

- (void)cancelTapped {
    [self sl_close];
}

- (void)confirmTapped {
    NSInteger picked = self.mode;
    void (^cb)(NSInteger) = self.onApply;
    [self dismissViewControllerAnimated:YES completion:^{ if (cb) cb(picked); }];
}

@end

@implementation SLGlassDialogController

- (void)dealloc {
    [_dimView release];
    [_cardView release];
    [_dismissBlock release];
    [super dealloc];
}

- (void)loadView {
    UIView *root = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    root.backgroundColor = [UIColor clearColor];
    self.view = root;
    [root release];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];

    self.dimView = [[[UIView alloc] initWithFrame:self.view.bounds] autorelease];
    self.dimView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.45];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    UITapGestureRecognizer *tap = [[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dimTapped)] autorelease];
    [self.dimView addGestureRecognizer:tap];
    [self.view addSubview:self.dimView];

    self.cardView = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, [self cardWidth], 0)] autorelease];
    self.cardView.backgroundColor = pal.surface;
    self.cardView.layer.cornerRadius = 26.0;
    self.cardView.layer.masksToBounds = YES;
    [self.view addSubview:self.cardView];

    [self buildContent];
    CGFloat cw = [self cardWidth];
    CGFloat ch = self.cardHeight;
    self.cardView.frame = CGRectMake(floorf((self.view.bounds.size.width - cw) / 2.0),
                                     MAX(12.0, floorf((self.view.bounds.size.height - ch) / 2.0)),
                                     cw, ch);
}

- (CGFloat)cardWidth {
    return MIN(300.0, self.view.bounds.size.width - 32.0);
}

- (UILabel *)slLabel:(NSString *)text frame:(CGRect)frame font:(UIFont *)font color:(UIColor *)color {
    UILabel *l = [[[SLLabel alloc] initWithFrame:frame] autorelease];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}

- (UIButton *)slCapsuleButton:(NSString *)title frame:(CGRect)frame primary:(BOOL)primary target:(id)target action:(SEL)action {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = frame;
    btn.layer.cornerRadius = MIN(22.0, frame.size.height / 2.0);
    btn.backgroundColor = primary ? pal.primary : pal.secondaryContainer;
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:(primary ? [UIColor whiteColor] : (pal.onSecondaryContainer ?: pal.textPrimary)) forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
    [btn addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)buildContent {
}

- (void)dimTapped {
    if (self.dimDismisses) [self sl_close];
}

- (void)sl_presentFrom:(UIViewController *)presenter {
    self.modalPresentationStyle = UIModalPresentationCurrentContext;
    self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [presenter presentViewController:self animated:YES completion:nil];
}

- (void)sl_close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)sl_closeThen:(void (^)(void))block {
    self.dismissBlock = block;
    [self dismissViewControllerAnimated:YES completion:^{
        void (^b)(void) = self.dismissBlock;
        self.dismissBlock = nil;
        if (b) b();
    }];
}

@end

@interface SLGlassMessageDialog : SLGlassDialogController
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, copy) NSString *messageText;
@property (nonatomic, copy) void (^onDismissed)(void);
@end

@implementation SLGlassMessageDialog

- (void)dealloc {
    [_titleText release];
    [_messageText release];
    [_onDismissed release];
    [super dealloc];
}

- (void)buildContent {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat inner = [self cardWidth] - 40.0;
    CGFloat y = 20.0;

    UILabel *title = [self slLabel:self.titleText frame:CGRectMake(20, y, inner, 28)
                              font:[UIFont boldSystemFontOfSize:22.0] color:pal.textPrimary];
    [self.cardView addSubview:title];
    y += 34.0;

    UIFont *mf = [UIFont systemFontOfSize:13.5];
    CGSize ms = [(self.messageText ?: @"") sizeWithFont:mf
                                     constrainedToSize:CGSizeMake(inner, 220.0)
                                         lineBreakMode:NSLineBreakByWordWrapping];
    UILabel *msg = [self slLabel:self.messageText frame:CGRectMake(20, y, inner, MAX(18.0, ms.height))
                            font:mf color:pal.textSecondary];
    [self.cardView addSubview:msg];
    y += MAX(18.0, ms.height) + 20.0;

    UIButton *ok = [self slCapsuleButton:SLL(@"好") frame:CGRectMake(20, y, inner, 44)
                                 primary:YES target:self action:@selector(okTapped)];
    [self.cardView addSubview:ok];
    self.cardHeight = y + 44.0 + 20.0;
}

- (void)okTapped {
    void (^cb)(void) = self.onDismissed;
    [self dismissViewControllerAnimated:YES completion:^{ if (cb) cb(); }];
}

@end

#pragma mark - 导入页

enum {
    kSLImpTagPasteView = 8301,
    kSLImpTagToggle = 8303
};

@interface SLImportViewController () <UITextViewDelegate>
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, retain) UITextView *pasteView;
@property (nonatomic, retain) SLParseResult *preview;
@property (nonatomic, assign) BOOL pasteExpanded;
- (void)applyImportMode:(NSInteger)mode;
- (SLGlassMessageDialog *)messageDialogWithTitle:(NSString *)title message:(NSString *)message;
- (void)showResultTitle:(NSString *)title message:(NSString *)message;
@end

@implementation SLImportViewController

- (void)dealloc {
    [_scroll release];
    [_pasteView release];
    [_preview release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"导入课表/作息表");
    self.view.backgroundColor = [SLCourseColorUtil currentPalette].background;
    [self.navigationController setNavigationBarHidden:YES animated:NO];

    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];

    [self rebuildContent];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)backTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scroll.frame = self.view.bounds;
}

#pragma mark 构建

- (UILabel *)label:(NSString *)text frame:(CGRect)frame font:(UIFont *)font color:(UIColor *)color {
    UILabel *l = [[[SLLabel alloc] initWithFrame:frame] autorelease];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}

- (UIView *)iconTileAt:(CGRect)frame glyph:(NSString *)glyph palette:(SLThemePalette *)pal {
    UIView *tile = [[[UIView alloc] initWithFrame:frame] autorelease];
    tile.backgroundColor = pal.primaryContainer;
    tile.layer.cornerRadius = 12.0;
    UIImageView *iv = [[[UIImageView alloc] initWithImage:SLGlassGlyph(glyph, pal.onPrimaryContainer)] autorelease];
    iv.frame = CGRectMake((frame.size.width - 24.0) / 2.0, (frame.size.height - 24.0) / 2.0, 24, 24);
    [tile addSubview:iv];
    return tile;
}

- (UIButton *)methodRowAtY:(CGFloat)y title:(NSString *)title subtitle:(NSString *)subtitle
                     glyph:(NSString *)glyph chevron:(BOOL)showChevron expanded:(BOOL)expanded
                       gap:(CGFloat *)gapOut {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat cw = self.scroll.bounds.size.width - 32.0;
    UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
    row.frame = CGRectMake(0, y, cw, 72.0);
    row.backgroundColor = [UIColor clearColor];
    UIView *tile = [self iconTileAt:CGRectMake(16, 14, 44, 44) glyph:glyph palette:pal];
    tile.userInteractionEnabled = NO;
    [row addSubview:tile];
    UILabel *t = [self label:title frame:CGRectMake(72, 14, cw - 72 - 44, 20)
                        font:[UIFont boldSystemFontOfSize:14.0] color:pal.textPrimary];
    t.userInteractionEnabled = NO;
    [row addSubview:t];
    UILabel *s = [self label:subtitle frame:CGRectMake(72, 34, cw - 72 - 44, 30)
                        font:[UIFont systemFontOfSize:12.0] color:pal.textSecondary];
    s.userInteractionEnabled = NO;
    [row addSubview:s];
    if (showChevron) {
        UIImageView *chev = [[[UIImageView alloc] initWithImage:SLGlassGlyph(@"expand_more", pal.textSecondary)] autorelease];
        chev.frame = CGRectMake(cw - 16 - 22, 25, 22, 22);
        chev.transform = expanded ? CGAffineTransformMakeRotation((CGFloat)M_PI) : CGAffineTransformIdentity;
        chev.userInteractionEnabled = NO;
        [row addSubview:chev];
    }
    if (gapOut) *gapOut = y + 72.0;
    return row;
}

- (void)rebuildContent {
    [self.view endEditing:YES];
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];
    self.pasteView = nil;

    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - 32.0;
    CGFloat statusTop = [[UIApplication sharedApplication] statusBarFrame].size.height;
    CGFloat y = statusTop + 8.0;

    UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
    back.frame = CGRectMake(12, y, 44, 44);
    back.backgroundColor = pal.surfaceContainerHigh;
    back.layer.cornerRadius = 22.0;
    [back setImage:SLIconImage(@"mat_arrow_back", SLIconColorCurrent) forState:UIControlStateNormal];
    [back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:back];

    UILabel *head = [self label:SLL(@"导入课表/作息表") frame:CGRectMake(68, y + 7, cw - 52, 32)
                           font:[UIFont boldSystemFontOfSize:28.0] color:pal.textPrimary];
    [self.scroll addSubview:head];
    y += 44.0 + 16.0;

    // 导入方式：安卓 ImportSheet 分组卡（SurfaceContainer / 26dp 圆角 / 行 72dp）
    UIView *methodCard = [[[UIView alloc] initWithFrame:CGRectMake(16, y, cw, 0)] autorelease];
    methodCard.backgroundColor = pal.surfaceContainer;
    methodCard.layer.cornerRadius = 26.0;
    methodCard.layer.masksToBounds = YES;
    [self.scroll addSubview:methodCard];

    CGFloat my = 0.0;
    UIButton *toggle = [self methodRowAtY:my title:SLL(@"粘贴课表文本")
                                 subtitle:SLL(@"从剪贴板粘贴，或直接输入课表文本")
                                    glyph:@"mat_content_copy" chevron:YES expanded:self.pasteExpanded gap:&my];
    toggle.tag = kSLImpTagToggle;
    [toggle addTarget:self action:@selector(togglePasteTapped) forControlEvents:UIControlEventTouchUpInside];
    [methodCard addSubview:toggle];

    if (self.pasteExpanded) {
        UIView *line = [[[UIView alloc] initWithFrame:CGRectMake(16, my, cw - 32, 0.5)] autorelease];
        line.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.18];
        [methodCard addSubview:line];

        UITextView *tv = [[[UITextView alloc] initWithFrame:CGRectMake(16, my + 10, cw - 32, 150)] autorelease];
        tv.tag = kSLImpTagPasteView;
        tv.delegate = self;
        tv.font = [UIFont systemFontOfSize:13.0];
        tv.textColor = pal.textPrimary;
        tv.backgroundColor = pal.surfaceContainerHigh;
        tv.layer.cornerRadius = 12.0;
        [methodCard addSubview:tv];
        self.pasteView = tv;

        UIButton *previewBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        previewBtn.frame = CGRectMake(16, my + 170, cw - 32, 44);
        previewBtn.backgroundColor = pal.primary;
        previewBtn.layer.cornerRadius = 22.0;
        [previewBtn setTitle:SLL(@"预览导入") forState:UIControlStateNormal];
        [previewBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        previewBtn.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
        [previewBtn addTarget:self action:@selector(previewTapped) forControlEvents:UIControlEventTouchUpInside];
        [methodCard addSubview:previewBtn];

        UIButton *clip = [UIButton buttonWithType:UIButtonTypeCustom];
        clip.frame = CGRectMake(16, my + 222, cw - 32, 44);
        clip.backgroundColor = pal.secondaryContainer;
        clip.layer.cornerRadius = 22.0;
        [clip setTitle:SLL(@"从剪贴板粘贴") forState:UIControlStateNormal];
        [clip setTitleColor:(pal.onSecondaryContainer ?: pal.textPrimary) forState:UIControlStateNormal];
        clip.titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
        [clip addTarget:self action:@selector(clipboardTapped) forControlEvents:UIControlEventTouchUpInside];
        [methodCard addSubview:clip];
        my += 282.0;
    }

    UIView *line2 = [[[UIView alloc] initWithFrame:CGRectMake(16, my, cw - 32, 0.5)] autorelease];
    line2.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.18];
    [methodCard addSubview:line2];
    my += 1.0;

    UIButton *fileRow = [self methodRowAtY:my title:SLL(@"从文件导入")
                                  subtitle:SLL(@"在文件或邮件附件里选择「用 Sleepy 打开」即可导入")
                                     glyph:@"mat_file_upload" chevron:NO expanded:NO gap:&my];
    [fileRow addTarget:self action:@selector(fileHintTapped) forControlEvents:UIControlEventTouchUpInside];
    [methodCard addSubview:fileRow];
    methodCard.frame = CGRectMake(16, y, cw, my);
    y = CGRectGetMaxY(methodCard.frame) + 18.0;

    // 支持格式
    UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16, y, cw, 0)] autorelease];
    card.backgroundColor = pal.surfaceContainer;
    card.layer.cornerRadius = 26.0;
    card.layer.masksToBounds = YES;
    [self.scroll addSubview:card];

    UILabel *cardTitle = [self label:SLL(@"支持格式") frame:CGRectMake(14, 14, cw - 28, 18)
                                font:[UIFont boldSystemFontOfSize:14.0] color:pal.textPrimary];
    [card addSubview:cardTitle];

    NSArray *names = @[SLL(@"Sleepy 原生"), SLL(@"WakeUp 分享文本"), SLL(@"WakeUp JSON"),
                       SLL(@"ICS 日历"), SLL(@"CSV 表格"), SLL(@"纯文本一行一课")];
    NSArray *descs = @[SLL(@"#sleepy-v1，可带校验和"), SLL(@"【来自WakeUp课程表】开头"),
                       SLL(@"导出文件 .json"), SLL(@"学校教务或日历导出"),
                       SLL(@"含表头的逗号分隔"), SLL(@"竖线分隔的课程行")];
    CGFloat ry = 40.0;
    for (NSUInteger i = 0; i < names.count; i++) {
        UIFont *df = [UIFont systemFontOfSize:12.0];
        CGSize ds = [descs[i] sizeWithFont:df constrainedToSize:CGSizeMake(cw - 148, 40)
                             lineBreakMode:NSLineBreakByWordWrapping];
        CGFloat rowH = MAX(24.0, ds.height) + 10.0;
        UILabel *dot = [self label:@"•" frame:CGRectMake(14, ry + 1, 10, 16)
                              font:[UIFont boldSystemFontOfSize:12.0] color:pal.primary];
        [card addSubview:dot];
        UILabel *n = [self label:names[i] frame:CGRectMake(26, ry, 108, 34)
                            font:[UIFont boldSystemFontOfSize:12.0] color:pal.textPrimary];
        [card addSubview:n];
        UILabel *d = [self label:descs[i] frame:CGRectMake(134, ry, cw - 148, rowH - 6)
                            font:df color:pal.textSecondary];
        [card addSubview:d];
        ry += rowH;
    }
    card.frame = CGRectMake(16, y, cw, ry + 10.0);
    y = CGRectGetMaxY(card.frame) + 24.0;

    self.scroll.contentSize = CGSizeMake(w, y);
}

#pragma mark 交互

- (void)togglePasteTapped {
    self.pasteExpanded = !self.pasteExpanded;
    NSString *kept = self.pasteView.text ?: @"";
    [self rebuildContent];
    self.pasteView.text = kept;
}

- (void)clipboardTapped {
    NSString *s = [UIPasteboard generalPasteboard].string ?: @"";
    self.pasteExpanded = YES;
    [self rebuildContent];
    self.pasteView.text = s;
}

- (void)fileHintTapped {
    SLGlassMessageDialog *d = [self messageDialogWithTitle:SLL(@"从文件导入")
                                                   message:SLL(@"把 .txt / .json / .ics / .csv 文件用「Sleepy」打开即可直接进入预览。也可以把内容复制后粘贴到上方输入框。")];
    [d sl_presentFrom:self];
}

- (void)importExternalText:(NSString *)text {
    [self view];
    self.pasteExpanded = YES;
    [self rebuildContent];
    self.pasteView.text = text ?: @"";
    [self previewTapped];
}

- (void)previewTapped {
    [self.view endEditing:YES];
    NSString *text = self.pasteView.text ?: @"";
    if ([[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] length] == 0) {
        SLGlassMessageDialog *d = [self messageDialogWithTitle:SLL(@"没有内容")
                                                       message:SLL(@"先粘贴课表文本，或从文件用 Sleepy 打开。")];
        [d sl_presentFrom:self];
        return;
    }
    SLTimeTable *cur = [[SLDatabase shared] defaultTimeTable];
    NSError *err = nil;
    SLParseResult *res = [SLScheduleParser parseText:text defaultTableId:(cur ? cur.tableId : 0) error:&err];
    if (!res) {
        SLGlassMessageDialog *d = [self messageDialogWithTitle:SLL(@"解析失败")
                                                       message:(err.localizedDescription ?: SLL(@"无法识别这段课表文本"))];
        [d sl_presentFrom:self];
        return;
    }
    self.preview = res;
    SLImportPreviewDialog *dialog = [[[SLImportPreviewDialog alloc] init] autorelease];
    dialog.result = res;
    BOOL purePeriod = (res.periodTable != nil && res.courses.count == 0);
    if (purePeriod) {
        dialog.periodMode = YES;
        dialog.targetTable = cur;
        dialog.periodName = res.periodTable.name ?: SLL(@"默认作息");
        dialog.periodNodes = MAX(1, res.periodTable.nodesPerDay);
        dialog.mode = 0;
    } else {
        dialog.targetTable = cur;
        dialog.existingCourses = cur ? [[SLDatabase shared] coursesForTableId:cur.tableId] : @[];
        dialog.mode = 0;
    }
    __typeof(self) weakSelf = self;
    dialog.onApply = ^(NSInteger mode) { [weakSelf applyImportMode:mode]; };
    [dialog sl_presentFrom:self];
}

- (SLGlassMessageDialog *)messageDialogWithTitle:(NSString *)title message:(NSString *)message {
    SLGlassMessageDialog *d = [[[SLGlassMessageDialog alloc] init] autorelease];
    d.titleText = title;
    d.messageText = message;
    return d;
}

- (void)showResultTitle:(NSString *)title message:(NSString *)message {
    SLGlassMessageDialog *d = [self messageDialogWithTitle:title message:message];
    __typeof(self) weakSelf = self;
    d.onDismissed = ^{ [weakSelf.navigationController popViewControllerAnimated:YES]; };
    [d sl_presentFrom:self];
}

- (void)applyImportMode:(NSInteger)mode {
    SLParseResult *res = self.preview;
    if (!res) return;
    SLDatabase *db = [SLDatabase shared];
    SLTimeTable *cur = [db defaultTimeTable];
    if (res.periodTable && res.courses.count == 0) {
        long long pid = [db savePeriodTable:res.periodTable];
        BOOL bind = (mode == 1);
        if (bind && cur) {
            cur.timeJson = res.periodTable.timeJson;
            cur.nodesPerDay = MAX(1, res.periodTable.nodesPerDay);
            cur.periodTableId = pid;
            [db saveTimeTable:cur];
            [db bindTimeTableId:cur.tableId toPeriodTableId:pid];
        }
        [SLNotificationScheduler rescheduleAll];
        [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
        self.preview = nil;
        [self showResultTitle:SLL(@"作息表已保存")
                      message:(bind ? SLL(@"已绑定到当前课表") : SLL(@"可在作息表管理中查看"))];
        return;
    }
    if (mode == 0) {
        SLTimeTable *nt = [[[SLTimeTable alloc] init] autorelease];
        nt.name = res.tableName.length > 0 ? res.tableName : SLL(@"导入的课表");
        nt.startDate = res.startDate.length > 0 ? res.startDate : [SLDateUtils formatDate:[NSDate date]];
        nt.maxWeek = MAX(1, res.maxWeek);
        nt.nodesPerDay = MAX(1, res.nodesPerDay);
        if (res.timeJson.length > 0) nt.timeJson = res.timeJson;
        long long nid = [db saveTimeTable:nt];
        [db setDefaultTimeTableId:nid];
        [db saveCourses:res.courses replacingTableId:nid];
    } else if (mode == 1) {
        if (!cur) return;
        if (res.timeJson.length > 0) cur.timeJson = res.timeJson;
        if (res.nodesPerDay > 0) cur.nodesPerDay = res.nodesPerDay;
        [db saveTimeTable:cur];
        [db saveCourses:res.courses replacingTableId:cur.tableId];
    } else if (mode == 2) {
        if (!cur) return;
        for (SLCourse *c in res.courses) {
            SLCourse *copy = [c copy];
            copy.courseId = 0;
            copy.tableId = cur.tableId;
            [db saveCourse:copy];
            [copy release];
        }
    }
    [SLNotificationScheduler rescheduleAll];
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
    NSUInteger count = res.courses.count;
    self.preview = nil;
    [self showResultTitle:SLL(@"导入成功")
                  message:[NSString stringWithFormat:SLL(@"已导入 %lu 条课程记录"), (unsigned long)count]];
}

@end

#pragma mark - 导出页

@interface SLExportViewController ()
@property (nonatomic, retain) UIScrollView *scroll;
@property (nonatomic, retain) NSArray *tables;
@property (nonatomic, retain) NSArray *periodTables;
@property (nonatomic, retain) SLTimeTable *targetTable;
@property (nonatomic, retain) SLPeriodTable *targetPeriodTable;
@end

@implementation SLExportViewController

- (void)dealloc {
    [_scroll release];
    [_tables release];
    [_periodTables release];
    [_targetTable release];
    [_targetPeriodTable release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"导出课表/作息表");
    self.view.backgroundColor = [SLCourseColorUtil currentPalette].background;
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    self.scroll = [[[UIScrollView alloc] initWithFrame:self.view.bounds] autorelease];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    self.tables = [[SLDatabase shared] allTimeTables];
    self.periodTables = [[SLDatabase shared] allPeriodTables];
    self.targetTable = [[SLDatabase shared] defaultTimeTable];
    if (!self.targetTable && self.tables.count > 0) self.targetTable = self.tables[0];
    if (!self.targetTable && self.periodTables.count > 0) self.targetPeriodTable = self.periodTables[0];
    [self rebuild];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)backTapped {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.scroll.frame = self.view.bounds;
}

- (void)rebuild {
    for (UIView *v in [self.scroll.subviews copy]) [v removeFromSuperview];
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    CGFloat w = MAX(320.0, self.view.bounds.size.width);
    CGFloat cw = w - 32.0;
    CGFloat statusTop = [[UIApplication sharedApplication] statusBarFrame].size.height;
    CGFloat y = statusTop + 8.0;

    UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
    back.frame = CGRectMake(12, y, 44, 44);
    back.backgroundColor = pal.surfaceContainerHigh;
    back.layer.cornerRadius = 22.0;
    [back setImage:SLIconImage(@"mat_arrow_back", SLIconColorCurrent) forState:UIControlStateNormal];
    [back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:back];

    UILabel *head = [self textLabel:SLL(@"导出课表/作息表") frame:CGRectMake(68, y + 2, cw - 52, 40)
                               font:[UIFont boldSystemFontOfSize:28.0] color:pal.textPrimary];
    [self.scroll addSubview:head];
    // 安卓 GlassTopAppBar 44dp + 标题下 16dp + LazyColumn 卡片前 4dp。
    y += 44.0 + 16.0 + 4.0;

    if (!self.targetTable && !self.targetPeriodTable) {
        CGFloat avail = self.view.bounds.size.height - y;
        UILabel *empty = [self textLabel:SLL(@"暂无可导出的课表")
                                   frame:CGRectMake(16, y + MAX(0.0, (avail - 40.0) / 2.0), cw, 40)
                                    font:[UIFont systemFontOfSize:14.0] color:pal.textSecondary];
        empty.textAlignment = NSTextAlignmentCenter;
        [self.scroll addSubview:empty];
        self.scroll.contentSize = CGSizeMake(w, CGRectGetMaxY(empty.frame) + 24.0);
        return;
    }

    // 导出目标卡 — 安卓 Liquid Glass 走 SettingsGroupedList + SettingsListRow：
    // surfaceContainer / 26dp 圆角 / 行首尾内边距 16dp / 上下 12dp / 最小行高 68dp / 右侧 disclosure 箭头。
    UIButton *target = [UIButton buttonWithType:UIButtonTypeCustom];
    target.frame = CGRectMake(16, y, cw, 68);
    target.backgroundColor = pal.surfaceContainer;
    target.layer.cornerRadius = 26.0;
    target.layer.masksToBounds = YES;
    [target addTarget:self action:@selector(targetTapped) forControlEvents:UIControlEventTouchUpInside];

    NSString *nameText = self.targetPeriodTable ? self.targetPeriodTable.name
                                                : (self.targetTable.name ?: SLL(@"暂无课表"));
    UILabel *name = [self textLabel:nameText frame:CGRectMake(16, 14, cw - 32 - 28, 20)
                               font:[UIFont systemFontOfSize:14.0] color:pal.textPrimary];
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    name.userInteractionEnabled = NO;
    [target addSubview:name];

    NSString *metaText;
    if (self.targetPeriodTable) {
        metaText = [NSString stringWithFormat:SLL(@"作息表 · %ld 节/天"), (long)MAX(1, self.targetPeriodTable.nodesPerDay)];
    } else {
        NSInteger cnt = self.targetTable ? [[[SLDatabase shared] coursesForTableId:self.targetTable.tableId] count] : 0;
        metaText = [NSString stringWithFormat:SLL(@"%ld 门课程 · 开学 %@"), (long)cnt, self.targetTable.startDate ?: @""];
    }
    UILabel *meta = [self textLabel:metaText frame:CGRectMake(16, 38, cw - 32 - 28, 16)
                               font:[UIFont systemFontOfSize:12.0] color:pal.textSecondary];
    meta.lineBreakMode = NSLineBreakByTruncatingTail;
    meta.userInteractionEnabled = NO;
    [target addSubview:meta];

    UIImageView *chev = [[[UIImageView alloc] initWithImage:
        SLGlassGlyph(@"mat_chevron_right", [pal.textSecondary colorWithAlphaComponent:0.55])] autorelease];
    chev.frame = CGRectMake(cw - 16 - 20, 24, 20, 20);
    chev.userInteractionEnabled = NO;
    [target addSubview:chev];
    [self.scroll addSubview:target];
    y = CGRectGetMaxY(target.frame) + 24.0;

    if (self.targetPeriodTable) {
        UIView *card = [self exportCardAtY:y width:cw
                                    glyphs:@[@"star", @"code"]
                                    titles:@[SLL(@"Sleepy 原生格式"), SLL(@"JSON 格式")]
                                 subtitles:@[SLL(@"纯作息分享·其他 Sleepy 可导入"), SLL(@"节次时间数据·通用格式")]
                                      tags:@[@0, @1]];
        y = CGRectGetMaxY(card.frame) + 16.0;
    } else {
        UILabel *shareLabel = [self textLabel:SLL(@"分享") frame:CGRectMake(16, y, cw, 20)
                                         font:[UIFont boldSystemFontOfSize:14.0] color:pal.textSecondary];
        [self.scroll addSubview:shareLabel];
        y += 20.0 + 8.0;

        UIView *shareCard = [self exportCardAtY:y width:cw
                                         glyphs:@[@"star", @"mat_share", @"code", @"mat_description", @"table"]
                                         titles:@[SLL(@"课表原生文件"), SLL(@"分享文本"), SLL(@"WakeUp 兼容 JSON"),
                                                  SLL(@"WakeUp 分享文本"), SLL(@"CSV 表格")]
                                      subtitles:@[SLL(@"分享这张课表及其作息；如需全部课表、偏好与小组件配置，请使用备份与恢复。"),
                                                  SLL(@"短文本格式，可粘贴到任何聊天工具"),
                                                  SLL(@"完整课表结构，可被 WakeUp 课表等同类 App 直接导入"),
                                                  SLL(@"【来自WakeUp课程表】开头，适合微信/QQ直接发送"),
                                                  SLL(@"逗号分隔，可用 Excel / Numbers 打开")]
                                           tags:@[@0, @5, @1, @2, @4]];
        y = CGRectGetMaxY(shareCard.frame) + 24.0;

        UILabel *calendarLabel = [self textLabel:SLL(@"日历与助手") frame:CGRectMake(16, y, cw, 20)
                                            font:[UIFont boldSystemFontOfSize:14.0] color:pal.textSecondary];
        [self.scroll addSubview:calendarLabel];
        y += 20.0 + 8.0;

        UIView *calendarCard = [self exportCardAtY:y width:cw
                                            glyphs:@[@"mat_calendar_month"]
                                            titles:@[SLL(@"ICS 日历")]
                                         subtitles:@[SLL(@"标准 iCalendar 格式，可导入系统日历 / Google / Apple Calendar")]
                                              tags:@[@3]];
        y = CGRectGetMaxY(calendarCard.frame) + 16.0;
    }
    self.scroll.contentSize = CGSizeMake(w, y);
}

- (UILabel *)textLabel:(NSString *)text frame:(CGRect)frame font:(UIFont *)font color:(UIColor *)color {
    UILabel *l = [[[SLLabel alloc] initWithFrame:frame] autorelease];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.numberOfLines = 0;
    return l;
}

- (UIView *)exportCardAtY:(CGFloat)y width:(CGFloat)cw
                   glyphs:(NSArray *)glyphs titles:(NSArray *)titles
                subtitles:(NSArray *)subtitles tags:(NSArray *)tags {
    SLThemePalette *pal = [SLCourseColorUtil currentPalette];
    UIFont *sf = [UIFont systemFontOfSize:12.0];
    // 安卓 SettingsPreferenceEntry（Liquid Glass）：左右 16dp，上下 12dp，
    // 有副标题时最小行高 68dp，图标 23dp 直接着色 primary，行间 hairline 内缩 16dp。
    CGFloat textX = 59.0;
    CGFloat textW = cw - textX - 16.0;
    NSMutableArray *heights = [NSMutableArray arrayWithCapacity:glyphs.count];
    CGFloat totalH = 0.0;
    for (NSUInteger i = 0; i < glyphs.count; i++) {
        CGSize ss = [subtitles[i] sizeWithFont:sf constrainedToSize:CGSizeMake(textW, 300.0)
                                 lineBreakMode:NSLineBreakByWordWrapping];
        CGFloat h = MAX(68.0, 48.0 + ceilf(ss.height));
        [heights addObject:@(h)];
        totalH += h;
    }
    UIView *card = [[[UIView alloc] initWithFrame:CGRectMake(16, y, cw, totalH)] autorelease];
    card.backgroundColor = pal.surfaceContainer;
    card.layer.cornerRadius = 26.0;
    card.layer.masksToBounds = YES;
    [self.scroll addSubview:card];
    CGFloat ry = 0.0;
    for (NSUInteger i = 0; i < glyphs.count; i++) {
        CGFloat rowH = [heights[i] floatValue];
        CGSize ss = [subtitles[i] sizeWithFont:sf constrainedToSize:CGSizeMake(textW, 300.0)
                                 lineBreakMode:NSLineBreakByWordWrapping];
        CGFloat ty = floorf((rowH - (24.0 + ss.height)) / 2.0);
        UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
        row.frame = CGRectMake(0, ry, cw, rowH);
        row.tag = [tags[i] integerValue];
        [row addTarget:self action:@selector(exportRowTapped:) forControlEvents:UIControlEventTouchUpInside];

        // 安卓 SettingsPreferenceEntry：leading Box 左右 4dp 内边距 + 23dp 图标 + 12dp 间距。
        UIImageView *iv = [[[UIImageView alloc] initWithImage:SLGlassGlyph(glyphs[i], pal.primary)] autorelease];
        iv.frame = CGRectMake(20, (rowH - 23.0) / 2.0, 23, 23);
        iv.userInteractionEnabled = NO;
        [row addSubview:iv];

        UILabel *t = [self textLabel:titles[i] frame:CGRectMake(textX, ty, textW, 20)
                                font:[UIFont systemFontOfSize:14.0] color:pal.textPrimary];
        t.lineBreakMode = NSLineBreakByTruncatingTail;
        t.userInteractionEnabled = NO;
        [row addSubview:t];
        UILabel *s = [self textLabel:subtitles[i] frame:CGRectMake(textX, ty + 24.0, textW, ceilf(ss.height))
                                font:sf color:pal.textSecondary];
        s.userInteractionEnabled = NO;
        [row addSubview:s];

        if (i > 0) {
            UIView *div = [[[UIView alloc] initWithFrame:CGRectMake(16, 0, cw - 32, 0.5)] autorelease];
            div.backgroundColor = [pal.textSecondary colorWithAlphaComponent:0.15];
            div.userInteractionEnabled = NO;
            [row addSubview:div];
        }
        [card addSubview:row];
        ry += rowH;
    }
    return card;
}

- (void)targetTapped {
    SLExportPickerDialog *dialog = [[[SLExportPickerDialog alloc] init] autorelease];
    dialog.tables = self.tables;
    dialog.periodTables = self.periodTables;
    SLTimeTable *def = [[SLDatabase shared] defaultTimeTable];
    dialog.currentTableId = def ? def.tableId : 0;
    dialog.selectedTableId = self.targetTable ? self.targetTable.tableId : 0;
    dialog.selectedPeriodTableId = self.targetPeriodTable ? self.targetPeriodTable.periodTableId : 0;
    dialog.dimDismisses = YES;
    __typeof(self) weakSelf = self;
    dialog.onPick = ^(SLTimeTable *table, SLPeriodTable *period) {
        if (period) {
            weakSelf.targetPeriodTable = period;
            weakSelf.targetTable = nil;
        } else if (table) {
            weakSelf.targetTable = table;
            weakSelf.targetPeriodTable = nil;
        }
        [weakSelf rebuild];
    };
    [dialog sl_presentFrom:self];
}

- (void)shareText:(NSString *)text file:(NSString *)fileName ext:(NSString *)ext {
    if (text.length == 0) {
        SLGlassMessageDialog *d = [[[SLGlassMessageDialog alloc] init] autorelease];
        d.titleText = SLL(@"无法导出");
        d.messageText = SLL(@"当前选择没有可导出的内容");
        [d sl_presentFrom:self];
        return;
    }
    [UIPasteboard generalPasteboard].string = text;
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", fileName, ext]];
    [text writeToFile:tmp atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSURL *url = [NSURL fileURLWithPath:tmp];
    NSArray *items = url ? @[text, url] : @[text];
    UIActivityViewController *act = [[[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil] autorelease];
    [self presentViewController:act animated:YES completion:nil];
}

- (void)exportRowTapped:(UIButton *)sender {
    if (self.targetPeriodTable) {
        SLPeriodTable *pt = self.targetPeriodTable;
        if (sender.tag == 0) {
            [self shareText:[SLScheduleExporter exportPeriodShareText:pt] file:(pt.name ?: @"sleepy") ext:@"txt"];
        } else {
            [self shareText:[self periodTableJson:pt] file:(pt.name ?: @"sleepy") ext:@"json"];
        }
        return;
    }
    SLTimeTable *t = self.targetTable;
    if (!t) return;
    NSArray *cs = [[SLDatabase shared] coursesForTableId:t.tableId];
    NSString *name = t.name.length > 0 ? t.name : @"sleepy";
    switch (sender.tag) {
        case 0: [self shareText:[SLScheduleExporter exportSleepyV1:t courses:cs] file:name ext:@"txt"]; break;
        case 1: [self shareText:[SLScheduleExporter exportWakeUpJson:t courses:cs] file:name ext:@"json"]; break;
        case 2: [self shareText:[SLScheduleExporter exportWakeUpShareText:t courses:cs] file:name ext:@"txt"]; break;
        case 3: [self shareText:[SLScheduleExporter exportICS:t courses:cs] file:name ext:@"ics"]; break;
        case 4: [self shareText:[SLScheduleExporter exportCSV:t courses:cs] file:name ext:@"csv"]; break;
        case 5: [self shareText:[SLScheduleExporter exportNativeShareText:t courses:cs] file:name ext:@"txt"]; break;
        default: break;
    }
}

- (NSString *)periodTableJson:(SLPeriodTable *)pt {
    NSMutableArray *times = [NSMutableArray array];
    for (SLNodeTime *n in [SLTimeTableUtils parseNodes:pt.timeJson]) {
        [times addObject:[NSString stringWithFormat:@"{\"node\":%ld,\"startTime\":\"%@\",\"endTime\":\"%@\"}",
                          (long)n.node, n.start, n.end]];
    }
    return [NSString stringWithFormat:@"{\"name\":\"%@\",\"tableInfo\":{\"nodesPerDay\":%ld,\"timeList\":[%@]}}",
            pt.name ?: @"", (long)MAX(1, pt.nodesPerDay), [times componentsJoinedByString:@","]];
}

@end

#pragma mark - SLWebDAVBackupPickerViewController

@interface SLWebDAVBackupPickerViewController : UITableViewController
@property (nonatomic, retain) NSArray *backups;
@end

@implementation SLWebDAVBackupPickerViewController
- (void)dealloc { [_backups release]; [super dealloc]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"云端备份列表");
    [self refreshList];
}

- (void)refreshList {
    [SLWebDAVService listBackupsWithCompletion:^(NSArray *backups, NSError *error) {
        if (error) {
            UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"列举失败") message:error.localizedDescription delegate:nil cancelButtonTitle:SLL(@"好") otherButtonTitles:nil] autorelease];
            [av show];
            return;
        }
        self.backups = backups;
        [self.tableView reloadData];
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX(1, self.backups.count);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil] autorelease];
    if (self.backups.count == 0) {
        cell.textLabel.text = SLL(@"目录中暂无备份文件");
        cell.textLabel.textColor = [UIColor grayColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    SLWebDAVRemoteBackup *b = self.backups[indexPath.row];
    cell.textLabel.text = b.fileName;
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%lld B · %@", b.sizeBytes, b.modified.length > 0 ? b.modified : @""];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= (NSInteger)self.backups.count) return;
    SLWebDAVRemoteBackup *b = self.backups[indexPath.row];
    [SLWebDAVService downloadBackupFile:b.fileName completion:^(NSData *data, NSError *error) {
        if (error || !data) {
            UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"下载失败") message:error.localizedDescription delegate:nil cancelButtonTitle:SLL(@"好") otherButtonTitles:nil] autorelease];
            [av show];
            return;
        }
        NSString *summary = nil;
        NSError *rErr = nil;
        if ([SLWebDAVService restoreFullBackupArchiveData:data summary:&summary error:&rErr]) {
            [SLNotificationScheduler rescheduleAll];
            UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"恢复成功") message:summary delegate:nil cancelButtonTitle:SLL(@"好") otherButtonTitles:nil] autorelease];
            [av show];
            [self.navigationController popViewControllerAnimated:YES];
        } else {
            NSString *raw = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
            if (raw.length > 0) {
                SLImportViewController *imp = [[[SLImportViewController alloc] init] autorelease];
                [self.navigationController pushViewController:imp animated:YES];
                [imp importExternalText:raw];
            } else {
                UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"恢复失败") message:rErr.localizedDescription delegate:nil cancelButtonTitle:SLL(@"好") otherButtonTitles:nil] autorelease];
                [av show];
            }
        }
    }];
}
@end

#pragma mark - SLWebDAVViewController

@interface SLWebDAVViewController () <UITextFieldDelegate, UIAlertViewDelegate>
@property (nonatomic, retain) UITextField *urlField;
@property (nonatomic, retain) UITextField *dirField;
@property (nonatomic, retain) UITextField *userField;
@property (nonatomic, retain) UITextField *passField;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, copy) NSString *statusText;
@end

@implementation SLWebDAVViewController

- (void)dealloc {
    [_urlField release];
    [_dirField release];
    [_userField release];
    [_passField release];
    [_statusText release];
    [super dealloc];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SLL(@"备份与恢复");
    SLAppPrefs *p = [SLAppPrefs shared];
    self.urlField = [self field:p.webdavURL ph:@"https://dav.jianguoyun.com/dav" secure:NO];
    self.urlField.keyboardType = UIKeyboardTypeURL;
    self.dirField = [self field:p.webdavDirectory ph:@"Sleepy" secure:NO];
    self.userField = [self field:p.webdavUser ph:SLL(@"用户名/邮箱") secure:NO];
    self.passField = [self field:p.webdavPass ph:SLL(@"应用密码") secure:YES];
}

- (UITextField *)field:(NSString *)t ph:(NSString *)ph secure:(BOOL)sec {
    UITextField *tf = [[[UITextField alloc] initWithFrame:CGRectMake(100, 7, 200, 30)] autorelease];
    tf.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    tf.text = t;
    tf.placeholder = ph;
    tf.secureTextEntry = sec;
    tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.delegate = self;
    return tf;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField { [textField resignFirstResponder]; return YES; }

- (void)testAndSave {
    [self.view endEditing:YES];
    self.busy = YES;
    self.statusText = SLL(@"正在测试连接并检查目录...");
    [self.tableView reloadData];

    NSString *u = self.urlField.text ?: @"";
    NSString *d = self.dirField.text.length > 0 ? self.dirField.text : @"Sleepy";
    NSString *user = self.userField.text ?: @"";
    NSString *pass = self.passField.text ?: @"";

    [SLWebDAVService testAndCreateDirectoryWithURL:u directory:d username:user password:pass completion:^(BOOL success, NSError *error) {
        self.busy = NO;
        if (success) {
            SLAppPrefs *p = [SLAppPrefs shared];
            p.webdavURL = u;
            p.webdavDirectory = d;
            p.webdavUser = user;
            p.webdavPass = pass;
            self.statusText = SLL(@"连接成功，已保存配置");
        } else {
            self.statusText = error.localizedDescription ?: SLL(@"连接失败");
        }
        [self.tableView reloadData];
    }];
}

- (void)forgetConfig {
    SLAppPrefs *p = [SLAppPrefs shared];
    p.webdavURL = @""; p.webdavDirectory = @"Sleepy"; p.webdavUser = @""; p.webdavPass = @"";
    self.urlField.text = @""; self.dirField.text = @"Sleepy"; self.userField.text = @""; self.passField.text = @"";
    self.statusText = SLL(@"已清除 WebDAV 配置");
    [self.tableView reloadData];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == 1) {
        self.busy = YES;
        self.statusText = SLL(@"正在打包并上传完整备份...");
        [self.tableView reloadData];
        [SLWebDAVService uploadFullArchiveWithCompletion:^(BOOL success, NSError *error) {
            self.busy = NO;
            self.statusText = success ? SLL(@"上传成功 (.sleepybackup)") : (error.localizedDescription ?: SLL(@"上传失败"));
            [self.tableView reloadData];
        }];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 5 : 3; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? SLL(@"服务器配置") : SLL(@"备份与恢复");
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 1 ? self.statusText : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil] autorelease];
    if (indexPath.section == 0) {
        if (indexPath.row < 4) {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            NSArray *l = @[SLL(@"服务器"), SLL(@"目录"), SLL(@"用户名"), SLL(@"密码")];
            NSArray *f = @[self.urlField, self.dirField, self.userField, self.passField];
            cell.textLabel.text = l[indexPath.row];
            [cell.contentView addSubview:f[indexPath.row]];
        } else {
            cell.textLabel.text = self.busy ? SLL(@"测试中...") : SLL(@"测试连接并保存");
            cell.textLabel.textColor = [SLCourseColorUtil currentPalette].primary;
        }
    } else {
        if (indexPath.row == 0) {
            cell.textLabel.text = SLL(@"上传完整备份 (.sleepybackup)");
            cell.textLabel.textColor = [SLCourseColorUtil currentPalette].primary;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = SLL(@"从云端列举并恢复备份");
            cell.textLabel.textColor = [SLCourseColorUtil currentPalette].primary;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = SLL(@"忘记 WebDAV 配置");
            cell.textLabel.textColor = [UIColor redColor];
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.busy) return;
    if (indexPath.section == 0 && indexPath.row == 4) {
        [self testAndSave];
    } else if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            SLAppPrefs *p = [SLAppPrefs shared];
            NSString *msg = [NSString stringWithFormat:SLL(@"将上传全部课表、课程与作息表至 %@/%@/"), p.webdavURL, p.webdavDirectory];
            UIAlertView *av = [[[UIAlertView alloc] initWithTitle:SLL(@"确认上传备份") message:msg delegate:self cancelButtonTitle:SLL(@"取消") otherButtonTitles:SLL(@"上传"), nil] autorelease];
            [av show];
        } else if (indexPath.row == 1) {
            SLWebDAVBackupPickerViewController *vc = [[[SLWebDAVBackupPickerViewController alloc] initWithStyle:UITableViewStylePlain] autorelease];
            [self.navigationController pushViewController:vc animated:YES];
        } else {
            [self forgetConfig];
        }
    }
}

@end
