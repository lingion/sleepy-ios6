#import "SLMarkdownBlocks.h"

@implementation SLMarkdownBlocks

static NSRegularExpression *SLRawHtmlTagRegex(void) {
    static NSRegularExpression *re = nil;
    if (!re) re = [NSRegularExpression regularExpressionWithPattern:@"</?[A-Za-z][^>]*>" options:0 error:NULL];
    return re;
}

static NSString *SLStripRawHtmlTags(NSString *text) {
    NSRegularExpression *re = SLRawHtmlTagRegex();
    return [re stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@""];
}

+ (NSArray *)parse:(NSString *)markdown {
    NSMutableArray *blocks = [NSMutableArray array];
    NSMutableArray *listItems = [NSMutableArray array];
    NSMutableArray *paragraphLines = [NSMutableArray array];

    void (^flushList)(void) = ^{
        if (listItems.count > 0) {
            [blocks addObject:@{@"type": @"bullet", @"items": [listItems copy]}];
            [listItems removeAllObjects];
        }
    };
    void (^flushParagraph)(void) = ^{
        if (paragraphLines.count > 0) {
            NSString *joined = [[paragraphLines componentsJoinedByString:@" "]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            [blocks addObject:@{@"type": @"paragraph", @"text": joined}];
            [paragraphLines removeAllObjects];
        }
    };
    void (^flushAll)(void) = ^{ flushList(); flushParagraph(); };

    static NSRegularExpression *headingRe;
    static NSRegularExpression *bulletRe;
    if (!headingRe) headingRe = [NSRegularExpression regularExpressionWithPattern:@"^(#{1,6})\\s+(.*)$" options:0 error:NULL];
    if (!bulletRe) bulletRe = [NSRegularExpression regularExpressionWithPattern:@"^[-*+]\\s+(.*)$" options:0 error:NULL];

    NSArray *rawLines = [(markdown ?: @"") componentsSeparatedByString:@"\n"];
    for (NSString *rawLine in rawLines) {
        NSString *line = [rawLine stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        // 对应 Kotlin 的 trimEnd 更宽松, 这里直接 trim 两端再 strip html 后再 trim, 效果一致
        NSString *stripped = SLStripRawHtmlTags(line);
        NSString *t = [stripped stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

        if (t.length == 0) {
            flushAll();
            continue;
        }
        NSTextCheckingResult *hm = [headingRe firstMatchInString:t options:0 range:NSMakeRange(0, t.length)];
        if (hm && hm.range.location == 0 && hm.range.length == t.length) {
            flushAll();
            NSString *hashes = [t substringWithRange:[hm rangeAtIndex:1]];
            NSString *htext = [[t substringWithRange:[hm rangeAtIndex:2]]
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            [blocks addObject:@{@"type": @"heading", @"level": @(hashes.length), @"text": htext}];
            continue;
        }
        NSTextCheckingResult *bm = [bulletRe firstMatchInString:t options:0 range:NSMakeRange(0, t.length)];
        if (bm && bm.range.location == 0 && bm.range.length == t.length) {
            flushParagraph();
            NSString *item = [t substringFromIndex:1]; // 去掉 -/*/+
            item = [item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            [listItems addObject:item];
            continue;
        }
        flushList();
        [paragraphLines addObject:t];
    }
    flushAll();
    return blocks;
}

+ (NSArray *)parseInline:(NSString *)text {
    NSMutableArray *spans = [NSMutableArray array];
    NSString *s = text ?: @"";

    static NSRegularExpression *boldRe, *codeRe, *linkRe;
    if (!boldRe) boldRe = [NSRegularExpression regularExpressionWithPattern:@"\\*\\*(.+?)\\*\\*" options:0 error:NULL];
    if (!codeRe) codeRe = [NSRegularExpression regularExpressionWithPattern:@"`([^`]+)`" options:0 error:NULL];
    if (!linkRe) linkRe = [NSRegularExpression regularExpressionWithPattern:@"\\[([^\\]]+)]\\(([^)]+)\\)" options:0 error:NULL];
    NSRegularExpression *tagRe = SLRawHtmlTagRegex();
    NSArray *patterns = @[boldRe, codeRe, linkRe, tagRe];

    NSUInteger i = 0;
    NSUInteger len = s.length;
    while (i < len) {
        NSTextCheckingResult *bestMatch = nil;
        NSInteger bestKind = -1;
        for (NSUInteger kind = 0; kind < patterns.count; kind++) {
            NSRegularExpression *re = patterns[kind];
            NSTextCheckingResult *m = [re firstMatchInString:s options:0 range:NSMakeRange(i, len - i)];
            if (m && (!bestMatch || m.range.location < bestMatch.range.location)) {
                bestMatch = m;
                bestKind = (NSInteger)kind;
            }
        }
        if (!bestMatch) {
            NSString *tail = [s substringFromIndex:i];
            if (tail.length > 0) [spans addObject:@{@"type": @"text", @"text": tail}];
            break;
        }
        if (bestMatch.range.location > i) {
            NSString *lead = [s substringWithRange:NSMakeRange(i, bestMatch.range.location - i)];
            if (lead.length > 0) [spans addObject:@{@"type": @"text", @"text": lead}];
        }
        switch (bestKind) {
            case 0:
                [spans addObject:@{@"type": @"bold", @"text": [s substringWithRange:[bestMatch rangeAtIndex:1]]}];
                break;
            case 1:
                [spans addObject:@{@"type": @"code", @"text": [s substringWithRange:[bestMatch rangeAtIndex:1]]}];
                break;
            case 2:
                [spans addObject:@{@"type": @"link",
                                    @"text": [s substringWithRange:[bestMatch rangeAtIndex:1]],
                                    @"url": [s substringWithRange:[bestMatch rangeAtIndex:2]]}];
                break;
            default:
                break; // raw html tag: 不产生文本
        }
        i = bestMatch.range.location + bestMatch.range.length;
    }
    return spans;
}

@end
