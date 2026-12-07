#import "SLVersionUtils.h"

@implementation SLVersionUtils

static NSArray *SLVersionParts(NSString *version) {
    NSMutableArray *parts = [NSMutableArray array];
    NSString *s = version ?: @"";
    if ([s hasPrefix:@"v"]) s = [s substringFromIndex:1];
    NSScanner *scanner = [NSScanner scannerWithString:s];
    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    NSCharacterSet *nonDigits = [digits invertedSet];
    while (![scanner isAtEnd]) {
        [scanner scanCharactersFromSet:nonDigits intoString:NULL];
        NSString *num = nil;
        if ([scanner scanCharactersFromSet:digits intoString:&num] && num.length > 0) {
            [parts addObject:@(num.integerValue)];
        }
    }
    if (parts.count == 0) [parts addObject:@0];
    return parts;
}

+ (NSComparisonResult)compare:(NSString *)left to:(NSString *)right {
    NSArray *a = SLVersionParts(left);
    NSArray *b = SLVersionParts(right);
    NSUInteger n = MAX(a.count, b.count);
    for (NSUInteger i = 0; i < n; i++) {
        NSInteger av = i < a.count ? [a[i] integerValue] : 0;
        NSInteger bv = i < b.count ? [b[i] integerValue] : 0;
        if (av != bv) return av < bv ? NSOrderedAscending : NSOrderedDescending;
    }
    return NSOrderedSame;
}

+ (BOOL)version:(NSString *)left isNewerThan:(NSString *)right {
    return [self compare:left to:right] == NSOrderedDescending;
}

@end
