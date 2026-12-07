#import "SLIcons.h"
#import "SLCourseColorUtil.h"

UIImage *SLIconImage(NSString *name, SLIconColor colorKind) {
    UIColor *color = [UIColor blackColor];
    if (colorKind == SLIconColorWhite) color = [UIColor whiteColor];
    else if (colorKind == SLIconColorCurrent) color = [SLCourseColorUtil currentPalette].textPrimary;
    // Material 官方图标（resources/mat_*.png，24pt 与 @2x）。
    if ([name hasPrefix:@"mat_"]) {
        UIImage *mat = [UIImage imageNamed:name];
        if (mat) return [SLIcons sl_tintedImage:mat color:color];
    }
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24.0, 24.0), NO, 0.0);
    [color setStroke];
    [color setFill];
    UIBezierPath *p = [UIBezierPath bezierPath];
    p.lineWidth = 1.8;
    p.lineCapStyle = kCGLineCapRound;
    p.lineJoinStyle = kCGLineJoinRound;
    if ([name isEqualToString:@"undo"]) {
        [p moveToPoint:CGPointMake(18, 7)];
        [p addCurveToPoint:CGPointMake(10, 7) controlPoint1:CGPointMake(14.5, 4.2) controlPoint2:CGPointMake(10.5, 4.2)];
        [p addLineToPoint:CGPointMake(6, 10.5)];
        [p addLineToPoint:CGPointMake(10, 14)];
        [p moveToPoint:CGPointMake(18, 7)];
        [p addLineToPoint:CGPointMake(18, 18)];
    } else if ([name isEqualToString:@"redo"]) {
        [p moveToPoint:CGPointMake(6, 7)];
        [p addCurveToPoint:CGPointMake(14, 7) controlPoint1:CGPointMake(9.5, 4.2) controlPoint2:CGPointMake(13.5, 4.2)];
        [p addLineToPoint:CGPointMake(18, 10.5)];
        [p addLineToPoint:CGPointMake(14, 14)];
        [p moveToPoint:CGPointMake(6, 7)];
        [p addLineToPoint:CGPointMake(6, 18)];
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
    } else if ([name isEqualToString:@"plus"]) {
        [p moveToPoint:CGPointMake(12, 5)];
        [p addLineToPoint:CGPointMake(12, 19)];
        [p moveToPoint:CGPointMake(5, 12)];
        [p addLineToPoint:CGPointMake(19, 12)];
    }
    [p stroke];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *SLMaterialIcon(NSString *name) {
    UIImage *img = [UIImage imageNamed:[NSString stringWithFormat:@"mat_%@", name]];
    if (img) return img;
    // @2x/@1x pairs are loaded by -imageNamed: automatically; if the asset is
    // missing fall back to nil so callers can keep their vector drawing.
    return nil;
}

@implementation SLIcons

+ (UIImage *)sl_tintedImage:(UIImage *)image color:(UIColor *)color {
    if (!image) return nil;
    UIGraphicsBeginImageContextWithOptions(image.size, NO, image.scale);
    [image drawAtPoint:CGPointZero];
    [color setFill];
    UIRectFillUsingBlendMode(CGRectMake(0, 0, image.size.width, image.size.height), kCGBlendModeSourceIn);
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

+ (UIImage *)materialIcon:(NSString *)name color:(UIColor *)color {
    UIImage *img = SLMaterialIcon(name);
    return img ? [self sl_tintedImage:img color:color] : nil;
}

+ (UIImage *)drawIconSize:(CGSize)size block:(void (^)(CGContextRef ctx, CGSize sz))block {
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor blackColor] setStroke];
    [[UIColor blackColor] setFill];
    if (block) block(ctx, size);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

+ (UIImage *)tabScheduleIcon {
    UIImage *mat = SLMaterialIcon(@"tab_calendar_month");
    if (mat) return mat;
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *outer = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3, 4, 18, 17) cornerRadius:2.5];
        outer.lineWidth = 1.7;
        [outer stroke];

        UIBezierPath *lines = [UIBezierPath bezierPath];
        lines.lineWidth = 1.5;
        [lines moveToPoint:CGPointMake(3, 9.5)];
        [lines addLineToPoint:CGPointMake(21, 9.5)];
        [lines moveToPoint:CGPointMake(9, 9.5)];
        [lines addLineToPoint:CGPointMake(9, 21)];
        [lines moveToPoint:CGPointMake(15, 9.5)];
        [lines addLineToPoint:CGPointMake(15, 21)];
        [lines moveToPoint:CGPointMake(8, 2.5)];
        [lines addLineToPoint:CGPointMake(8, 5.5)];
        [lines moveToPoint:CGPointMake(16, 2.5)];
        [lines addLineToPoint:CGPointMake(16, 5.5)];
        [lines stroke];
    }];
}

+ (UIImage *)tabTodayIcon {
    UIImage *mat = SLMaterialIcon(@"tab_today");
    if (mat) return mat;
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *outer = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3, 4, 18, 17) cornerRadius:2.5];
        outer.lineWidth = 1.7;
        [outer stroke];
        UIBezierPath *top = [UIBezierPath bezierPath];
        top.lineWidth = 1.5;
        [top moveToPoint:CGPointMake(3, 9)];
        [top addLineToPoint:CGPointMake(21, 9)];
        [top moveToPoint:CGPointMake(8, 2.5)];
        [top addLineToPoint:CGPointMake(8, 5.5)];
        [top moveToPoint:CGPointMake(16, 2.5)];
        [top addLineToPoint:CGPointMake(16, 5.5)];
        [top stroke];
        UIBezierPath *square = [UIBezierPath bezierPathWithRect:CGRectMake(7.5, 12, 5, 5)];
        [square fill];
    }];
}

+ (UIImage *)tabManageIcon {
    UIImage *mat = SLMaterialIcon(@"tab_settings");
    if (mat) return mat;
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        // Gear: ring of teeth around an outer circle, hollow core.
        UIBezierPath *teeth = [UIBezierPath bezierPath];
        teeth.lineWidth = 2.0;
        teeth.lineCapStyle = kCGLineCapRound;
        for (NSInteger i = 0; i < 8; i++) {
            CGFloat angle = (CGFloat)i * M_PI / 4.0;
            CGFloat ox = cosf(angle) * 8.2f;
            CGFloat oy = sinf(angle) * 8.2f;
            CGFloat ix = cosf(angle) * 5.6f;
            CGFloat iy = sinf(angle) * 5.6f;
            [teeth moveToPoint:CGPointMake(12.0 + ix, 12.0 + iy)];
            [teeth addLineToPoint:CGPointMake(12.0 + ox, 12.0 + oy)];
        }
        [teeth stroke];
        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(6.4, 6.4, 11.2, 11.2)];
        ring.lineWidth = 2.0;
        [ring stroke];
        UIBezierPath *core = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(10.0, 10.0, 4.0, 4.0)];
        core.lineWidth = 1.8;
        [core stroke];
    }];
}

+ (UIImage *)tabMineIcon {
    UIImage *mat = SLMaterialIcon(@"tab_person");
    if (mat) return mat;
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *head = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.5, 3.5, 7, 7)];
        head.lineWidth = 1.7;
        [head stroke];

        UIBezierPath *body = [UIBezierPath bezierPath];
        body.lineWidth = 1.7;
        body.lineCapStyle = kCGLineCapRound;
        [body moveToPoint:CGPointMake(4.5, 20.5)];
        [body addCurveToPoint:CGPointMake(19.5, 20.5) controlPoint1:CGPointMake(5.5, 13.5) controlPoint2:CGPointMake(18.5, 13.5)];
        [body stroke];
    }];
}

+ (UIImage *)clockEmptyIconWithColor:(UIColor *)color {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(56, 56), NO, 0.0);
    [color setStroke];
    UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(6, 6, 44, 44)];
    circle.lineWidth = 2.5;
    [circle stroke];
    UIBezierPath *hands = [UIBezierPath bezierPath];
    hands.lineWidth = 2.5;
    hands.lineCapStyle = kCGLineCapRound;
    [hands moveToPoint:CGPointMake(28, 16)];
    [hands addLineToPoint:CGPointMake(28, 28)];
    [hands addLineToPoint:CGPointMake(37, 33)];
    [hands stroke];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

+ (UIImage *)clockScheduleIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(3.5, 3.5, 17, 17)];
        circle.lineWidth = 1.8;
        [circle stroke];
        UIBezierPath *hands = [UIBezierPath bezierPath];
        hands.lineWidth = 1.8;
        hands.lineCapStyle = kCGLineCapRound;
        [hands moveToPoint:CGPointMake(12, 7.5)];
        [hands addLineToPoint:CGPointMake(12, 12)];
        [hands addLineToPoint:CGPointMake(15.5, 14)];
        [hands stroke];
    }];
}

+ (UIImage *)calendarIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *outer = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3, 4.5, 18, 16) cornerRadius:2.5];
        outer.lineWidth = 1.8;
        [outer stroke];
        UIBezierPath *lines = [UIBezierPath bezierPath];
        lines.lineWidth = 1.8;
        [lines moveToPoint:CGPointMake(3, 9.5)];
        [lines addLineToPoint:CGPointMake(21, 9.5)];
        [lines moveToPoint:CGPointMake(8, 2.5)];
        [lines addLineToPoint:CGPointMake(8, 6)];
        [lines moveToPoint:CGPointMake(16, 2.5)];
        [lines addLineToPoint:CGPointMake(16, 6)];
        [lines stroke];
    }];
}

+ (UIImage *)bellIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *bell = [UIBezierPath bezierPath];
        bell.lineWidth = 1.8;
        [bell moveToPoint:CGPointMake(6, 17)];
        [bell addCurveToPoint:CGPointMake(18, 17) controlPoint1:CGPointMake(7, 15.5) controlPoint2:CGPointMake(17, 15.5)];
        [bell moveToPoint:CGPointMake(8, 15.5)];
        [bell addCurveToPoint:CGPointMake(8, 10) controlPoint1:CGPointMake(8, 13.5) controlPoint2:CGPointMake(8, 9)];
        [bell addCurveToPoint:CGPointMake(16, 10) controlPoint1:CGPointMake(8, 5.5) controlPoint2:CGPointMake(16, 5.5)];
        [bell addLineToPoint:CGPointMake(16, 15.5)];
        [bell stroke];
        UIBezierPath *clapper = [UIBezierPath bezierPath];
        clapper.lineWidth = 1.8;
        clapper.lineCapStyle = kCGLineCapRound;
        [clapper moveToPoint:CGPointMake(10, 19)];
        [clapper addLineToPoint:CGPointMake(14, 19)];
        [clapper stroke];
    }];
}

+ (UIImage *)schoolIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *cap = [UIBezierPath bezierPath];
        cap.lineWidth = 1.8;
        cap.lineJoinStyle = kCGLineJoinRound;
        [cap moveToPoint:CGPointMake(2.5, 9.5)];
        [cap addLineToPoint:CGPointMake(12, 5)];
        [cap addLineToPoint:CGPointMake(21.5, 9.5)];
        [cap addLineToPoint:CGPointMake(12, 14)];
        [cap closePath];
        [cap stroke];
        UIBezierPath *body = [UIBezierPath bezierPath];
        body.lineWidth = 1.8;
        body.lineCapStyle = kCGLineCapRound;
        [body moveToPoint:CGPointMake(6, 12)];
        [body addLineToPoint:CGPointMake(6, 16.5)];
        [body addCurveToPoint:CGPointMake(18, 16.5) controlPoint1:CGPointMake(8.5, 19) controlPoint2:CGPointMake(15.5, 19)];
        [body addLineToPoint:CGPointMake(18, 12)];
        [body stroke];
    }];
}

+ (UIImage *)paletteIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *body = [UIBezierPath bezierPath];
        body.lineWidth = 1.8;
        [body moveToPoint:CGPointMake(12, 3.5)];
        [body addCurveToPoint:CGPointMake(3.5, 12) controlPoint1:CGPointMake(7.2, 3.5) controlPoint2:CGPointMake(3.5, 7.2)];
        [body addCurveToPoint:CGPointMake(12, 20.5) controlPoint1:CGPointMake(3.5, 16.8) controlPoint2:CGPointMake(7.2, 20.5)];
        [body addCurveToPoint:CGPointMake(14, 18.5) controlPoint1:CGPointMake(13.8, 20.5) controlPoint2:CGPointMake(14, 19.5)];
        [body addCurveToPoint:CGPointMake(13, 17) controlPoint1:CGPointMake(13.2, 18.2) controlPoint2:CGPointMake(13, 17.6)];
        [body addCurveToPoint:CGPointMake(15, 15) controlPoint1:CGPointMake(13, 15.9) controlPoint2:CGPointMake(13.9, 15)];
        [body addLineToPoint:CGPointMake(17, 15)];
        [body addCurveToPoint:CGPointMake(20.5, 11.5) controlPoint1:CGPointMake(19, 15) controlPoint2:CGPointMake(20.5, 13.5)];
        [body addCurveToPoint:CGPointMake(12, 3.5) controlPoint1:CGPointMake(20.5, 6.7) controlPoint2:CGPointMake(16.8, 3.5)];
        [body stroke];
        NSArray *dots = @[@[@7.5, @10.5], @[@10.5, @6.5], @[@15, @6.5], @[@7.5, @15]];
        for (NSArray *d in dots) {
            UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake([d[0] doubleValue] - 1.1, [d[1] doubleValue] - 1.1, 2.2, 2.2)];
            [dot fill];
        }
    }];
}

+ (UIImage *)tuneIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *lines = [UIBezierPath bezierPath];
        lines.lineWidth = 1.8;
        lines.lineCapStyle = kCGLineCapRound;
        [lines moveToPoint:CGPointMake(4, 7)];
        [lines addLineToPoint:CGPointMake(20, 7)];
        [lines moveToPoint:CGPointMake(4, 12)];
        [lines addLineToPoint:CGPointMake(20, 12)];
        [lines moveToPoint:CGPointMake(4, 17)];
        [lines addLineToPoint:CGPointMake(20, 17)];
        [lines stroke];
        UIBezierPath *knobs = [UIBezierPath bezierPath];
        knobs.lineWidth = 1.8;
        [knobs appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(7.5, 5, 4, 4)]];
        [knobs appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(13.5, 10, 4, 4)]];
        [knobs appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(6.5, 15, 4, 4)]];
        [knobs stroke];
    }];
}

+ (UIImage *)widgetIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *diamond = [UIBezierPath bezierPath];
        diamond.lineWidth = 1.7;
        [diamond moveToPoint:CGPointMake(9, 3.5)];
        [diamond addLineToPoint:CGPointMake(13, 7.5)];
        [diamond addLineToPoint:CGPointMake(9, 11.5)];
        [diamond addLineToPoint:CGPointMake(5, 7.5)];
        [diamond closePath];
        [diamond stroke];
        UIBezierPath *square = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(13.5, 13, 6.5, 6.5) cornerRadius:1.2];
        square.lineWidth = 1.7;
        [square stroke];
        UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(5.5, 14, 6, 6)];
        dot.lineWidth = 1.7;
        [dot stroke];
    }];
}

+ (UIImage *)saveIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 1.8;
        p.lineJoinStyle = kCGLineJoinRound;
        [p moveToPoint:CGPointMake(4, 4)];
        [p addLineToPoint:CGPointMake(17, 4)];
        [p addLineToPoint:CGPointMake(20, 7)];
        [p addLineToPoint:CGPointMake(20, 20)];
        [p addLineToPoint:CGPointMake(4, 20)];
        [p closePath];
        [p moveToPoint:CGPointMake(7, 4)];
        [p addLineToPoint:CGPointMake(7, 9)];
        [p addLineToPoint:CGPointMake(16, 9)];
        [p addLineToPoint:CGPointMake(16, 4)];
        [p moveToPoint:CGPointMake(7, 20)];
        [p addLineToPoint:CGPointMake(7, 14)];
        [p addLineToPoint:CGPointMake(17, 14)];
        [p addLineToPoint:CGPointMake(17, 20)];
        [p stroke];
    }];
}

+ (UIImage *)infoIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(3.5, 3.5, 17, 17)];
        circle.lineWidth = 1.8;
        [circle stroke];
        UIBezierPath *marks = [UIBezierPath bezierPath];
        marks.lineWidth = 2.0;
        marks.lineCapStyle = kCGLineCapRound;
        [marks moveToPoint:CGPointMake(12, 10.5)];
        [marks addLineToPoint:CGPointMake(12, 16)];
        [marks moveToPoint:CGPointMake(12, 7.4)];
        [marks addLineToPoint:CGPointMake(12, 7.5)];
        [marks stroke];
    }];
}

+ (UIImage *)shareNodesIcon {
    return [self drawIconSize:CGSizeMake(24, 24) block:^(CGContextRef ctx, CGSize sz) {
        UIBezierPath *dots = [UIBezierPath bezierPath];
        dots.lineWidth = 1.8;
        [dots appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(15.5, 3.5, 5, 5)]];
        [dots appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(3.5, 9.5, 5, 5)]];
        [dots appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(15.5, 15.5, 5, 5)]];
        [dots stroke];
        UIBezierPath *links = [UIBezierPath bezierPath];
        links.lineWidth = 1.8;
        [links moveToPoint:CGPointMake(8.2, 11.2)];
        [links addLineToPoint:CGPointMake(15.8, 6.8)];
        [links moveToPoint:CGPointMake(8.2, 12.8)];
        [links addLineToPoint:CGPointMake(15.8, 17.2)];
        [links stroke];
    }];
}

+ (UIImage *)actionIcon:(void (^)(UIBezierPath *p))draw {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0.0);
    [[UIColor blackColor] setStroke];
    UIBezierPath *p = [UIBezierPath bezierPath];
    p.lineWidth = 1.7;
    p.lineCapStyle = kCGLineCapRound;
    p.lineJoinStyle = kCGLineJoinRound;
    if (draw) draw(p);
    [p stroke];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

+ (UIImage *)importActionIcon {
    return [self actionIcon:^(UIBezierPath *p) {
        [p moveToPoint:CGPointMake(4, 4)];
        [p addLineToPoint:CGPointMake(20, 4)];
        [p moveToPoint:CGPointMake(12, 7)];
        [p addLineToPoint:CGPointMake(12, 19)];
        [p moveToPoint:CGPointMake(8, 15)];
        [p addLineToPoint:CGPointMake(12, 19)];
        [p addLineToPoint:CGPointMake(16, 15)];
    }];
}

+ (UIImage *)newTableActionIcon {
    return [self actionIcon:^(UIBezierPath *p) {
        NSMutableArray *points = [NSMutableArray array];
        for (NSInteger i = 0; i < 10; i++) {
            CGFloat angle = (CGFloat)(-M_PI_2 + i * M_PI / 5.0);
            CGFloat radius = (i % 2 == 0) ? 9.0 : 3.8;
            [points addObject:[NSValue valueWithCGPoint:CGPointMake(12.0 + radius * cos(angle), 12.0 + radius * sin(angle))]];
        }
        [p moveToPoint:[(NSValue *)points[0] CGPointValue]];
        for (NSInteger i = 1; i < points.count; i++) {
            [p addLineToPoint:[(NSValue *)points[i] CGPointValue]];
        }
        [p closePath];
    }];
}

+ (UIImage *)newPeriodActionIcon {
    return [self actionIcon:^(UIBezierPath *p) {
        UIBezierPath *outer = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3, 5, 18, 15) cornerRadius:3];
        [p appendPath:outer];
        [p moveToPoint:CGPointMake(3, 10)];
        [p addLineToPoint:CGPointMake(21, 10)];
        [p moveToPoint:CGPointMake(12, 13.5)];
        [p addLineToPoint:CGPointMake(12, 17)];
    }];
}

+ (UIImage *)editActionIcon {
    return [self actionIcon:^(UIBezierPath *p) {
        [p moveToPoint:CGPointMake(4, 20)];
        [p addLineToPoint:CGPointMake(18.5, 5.5)];
        [p addLineToPoint:CGPointMake(19.5, 6.5)];
        [p addLineToPoint:CGPointMake(5, 21)];
        [p closePath];
        [p moveToPoint:CGPointMake(16.5, 3.5)];
        [p addLineToPoint:CGPointMake(19.5, 6.5)];
    }];
}

+ (UIImage *)exportActionIcon {
    return [self actionIcon:^(UIBezierPath *p) {
        [p moveToPoint:CGPointMake(6, 10)];
        [p addLineToPoint:CGPointMake(6, 19)];
        [p addLineToPoint:CGPointMake(18, 19)];
        [p addLineToPoint:CGPointMake(18, 10)];
        [p moveToPoint:CGPointMake(12, 4)];
        [p addLineToPoint:CGPointMake(12, 14)];
        [p moveToPoint:CGPointMake(8.5, 7.5)];
        [p addLineToPoint:CGPointMake(12, 4)];
        [p addLineToPoint:CGPointMake(15.5, 7.5)];
    }];
}

+ (UIImage *)addCourseActionIcon {
    return [self actionIcon:^(UIBezierPath *p) {
        [p moveToPoint:CGPointMake(12, 5)];
        [p addLineToPoint:CGPointMake(12, 19)];
        [p moveToPoint:CGPointMake(5, 12)];
        [p addLineToPoint:CGPointMake(19, 12)];
    }];
}

@end
