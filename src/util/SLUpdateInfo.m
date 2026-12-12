#import "SLUpdateInfo.h"
#import "SLVersionUtils.h"

static NSString * const kForceFlag = @"SLEEPY_FORCE_UPDATE=true";
// 镜像下载前缀 — 目录结构与 github.com 1:1, 直接字符串替换即可改写。
static NSString * const kMirrorHost = @"https://gh.qdp.qzz.io";
static NSString * const kGithubDownloadHost = @"https://github.com";
static NSString * const kMirrorDownloadPrefix = @"https://gh.qdp.qzz.io/lingion/sleepy-ios6/releases/download/";
static NSString * const kGithubDownloadPrefix = @"https://github.com/lingion/sleepy-ios6/releases/download/";

@implementation SLUpdateInfo

static NSString *SLHtmlToMarkdown(NSString *html);

- (instancetype)initWithVersion:(NSString *)version
                       changelog:(NSString *)changelog
                     downloadUrl:(NSString *)downloadUrl
                 updateAvailable:(BOOL)updateAvailable {
    self = [super init];
    if (self) {
        _version = [version copy];
        _changelog = [changelog copy];
        _downloadUrl = [downloadUrl copy];
        _updateAvailable = updateAvailable;
    }
    return self;
}

- (void)dealloc {
    [_version release];
    [_changelog release];
    [_downloadUrl release];
    [super dealloc];
}

+ (NSString *)toMirrorDownloadUrl:(NSString *)url {
    if ([url hasPrefix:kGithubDownloadPrefix]) {
        return [kMirrorHost stringByAppendingString:[url substringFromIndex:kGithubDownloadHost.length]];
    }
    return url;
}

+ (NSString *)toDirectGithubUrl:(NSString *)url {
    if ([url hasPrefix:kMirrorDownloadPrefix]) {
        return [kGithubDownloadHost stringByAppendingString:[url substringFromIndex:kMirrorHost.length]];
    }
    return url;
}

+ (SLUpdateInfo *)parseReleaseJson:(NSString *)json
                     currentVersion:(NSString *)currentVersion
                   assetCandidates:(NSArray *)assetCandidates {
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *release = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![release isKindOfClass:[NSDictionary class]]) {
        return [[[SLUpdateInfo alloc] initWithVersion:@"" changelog:@"" downloadUrl:@"" updateAvailable:NO] autorelease];
    }
    NSString *tagName = [release[@"tag_name"] isKindOfClass:[NSString class]] ? release[@"tag_name"] : @"";
    NSString *version = [tagName hasPrefix:@"v"] ? [tagName substringFromIndex:1] : tagName;
    NSString *body = [release[@"body"] isKindOfClass:[NSString class]] ? release[@"body"] : @"";
    NSArray *assetsJson = [release[@"assets"] isKindOfClass:[NSArray class]] ? release[@"assets"] : nil;

    NSString *versionForCompare = version.length > 0 ? version : @"0";
    BOOL newer = [SLVersionUtils compare:versionForCompare to:currentVersion] == NSOrderedDescending;

    if (!assetsJson) {
        return [[[SLUpdateInfo alloc] initWithVersion:version changelog:body downloadUrl:@"" updateAvailable:newer] autorelease];
    }

    NSString *downloadUrl = @"";
    for (NSDictionary *asset in assetsJson) {
        if (![asset isKindOfClass:[NSDictionary class]]) continue;
        NSString *name = asset[@"name"];
        if ([assetCandidates containsObject:name]) {
            NSString *browserUrl = asset[@"browser_download_url"];
            if ([browserUrl isKindOfClass:[NSString class]]) {
                downloadUrl = [self toMirrorDownloadUrl:browserUrl];
            }
            break;
        }
    }
    BOOL force = [body rangeOfString:kForceFlag].location != NSNotFound;
    BOOL isUpdateAvailable = force || newer;
    return [[[SLUpdateInfo alloc] initWithVersion:version changelog:body downloadUrl:downloadUrl updateAvailable:isUpdateAvailable] autorelease];
}

#pragma mark - HTML -> Markdown (mirror release page)

+ (NSString *)parseMirrorPageHtml:(NSString *)pageHtml tag:(NSString *)tag {
    if (pageHtml.length == 0) return @"";
    NSRegularExpression *openRe = [NSRegularExpression regularExpressionWithPattern:@"<div\\b[^>]*class=\"[^\"]*markdown-body[^\"]*\"[^>]*>" options:0 error:NULL];
    NSTextCheckingResult *open = [openRe firstMatchInString:pageHtml options:0 range:NSMakeRange(0, pageHtml.length)];
    if (!open) return @"";
    NSUInteger start = open.range.location + open.range.length;
    NSString *rest = [pageHtml substringFromIndex:start];
    NSRange closeRange = [rest rangeOfString:@"</div>"];
    if (closeRange.location == NSNotFound) return @"";
    NSString *inner = [rest substringToIndex:closeRange.location];
    NSString *md = SLHtmlToMarkdown(inner);
    return [md stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *SLRegexReplace(NSString *s, NSString *pattern, NSRegularExpressionOptions opts, NSString *(^block)(NSTextCheckingResult *m, NSString *s)) {
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:opts error:NULL];
    NSMutableString *out = [NSMutableString string];
    NSUInteger last = 0;
    NSArray *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
    for (NSTextCheckingResult *m in matches) {
        [out appendString:[s substringWithRange:NSMakeRange(last, m.range.location - last)]];
        [out appendString:block(m, s)];
        last = m.range.location + m.range.length;
    }
    [out appendString:[s substringFromIndex:last]];
    return out;
}

static NSString *SLDecodeEntities(NSString *s) {
    s = [s stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
    s = [s stringByReplacingOccurrencesOfString:@"&lt;" withString:@"<"];
    s = [s stringByReplacingOccurrencesOfString:@"&gt;" withString:@">"];
    s = [s stringByReplacingOccurrencesOfString:@"&quot;" withString:@"\""];
    s = [s stringByReplacingOccurrencesOfString:@"&#39;" withString:@"'"];
    s = [s stringByReplacingOccurrencesOfString:@"&apos;" withString:@"'"];
    s = [s stringByReplacingOccurrencesOfString:@"&nbsp;" withString:@" "];
    return s;
}

/** 块级 + 行内两级 HTML→Markdown。只覆盖 GitHub release notes 用到的标签。 */
static NSString *SLHtmlToMarkdown(NSString *html) {
    NSRegularExpressionOptions dotAll = NSRegularExpressionDotMatchesLineSeparators;
    NSString *s = html ?: @"";

    s = SLRegexReplace(s, @"<h([1-6])[^>]*>(.*?)</h\\1>", dotAll, ^NSString *(NSTextCheckingResult *m, NSString *src) {
        NSString *level = [src substringWithRange:[m rangeAtIndex:1]];
        NSString *txt = [[src substringWithRange:[m rangeAtIndex:2]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *hashes = [@"" stringByPaddingToLength:level.integerValue withString:@"#" startingAtIndex:0];
        return [NSString stringWithFormat:@"\n\n%@ %@\n\n", hashes, txt];
    });
    s = SLRegexReplace(s, @"<li[^>]*>(.*?)</li>", dotAll, ^NSString *(NSTextCheckingResult *m, NSString *src) {
        NSString *txt = [[src substringWithRange:[m rangeAtIndex:1]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return [NSString stringWithFormat:@"\n- %@", txt];
    });
    s = SLRegexReplace(s, @"</?[uo]l[^>]*>", 0, ^NSString *(NSTextCheckingResult *m, NSString *src) { return @"\n"; });
    s = SLRegexReplace(s, @"<p[^>]*>(.*?)</p>", dotAll, ^NSString *(NSTextCheckingResult *m, NSString *src) {
        NSString *txt = [[src substringWithRange:[m rangeAtIndex:1]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return [NSString stringWithFormat:@"\n\n%@\n\n", txt];
    });
    // 行内: 加粗、斜体、代码、链接(链接必须在其它行内标签之后, 避免 href 里的 ** 被误转)
    s = SLRegexReplace(s, @"<(strong|b)[^>]*>(.*?)</\\1>", dotAll, ^NSString *(NSTextCheckingResult *m, NSString *src) {
        NSString *txt = [[src substringWithRange:[m rangeAtIndex:2]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return [NSString stringWithFormat:@"**%@**", txt];
    });
    s = SLRegexReplace(s, @"<(em|i)[^>]*>(.*?)</\\1>", dotAll, ^NSString *(NSTextCheckingResult *m, NSString *src) {
        NSString *txt = [[src substringWithRange:[m rangeAtIndex:2]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return [NSString stringWithFormat:@"*%@*", txt];
    });
    s = SLRegexReplace(s, @"<code[^>]*>(.*?)</code>", dotAll, ^NSString *(NSTextCheckingResult *m, NSString *src) {
        NSString *txt = [[src substringWithRange:[m rangeAtIndex:1]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return [NSString stringWithFormat:@"`%@`", txt];
    });
    s = SLRegexReplace(s, @"<a\\b[^>]*href=\"([^\"]*)\"[^>]*>(.*?)</a>", dotAll, ^NSString *(NSTextCheckingResult *m, NSString *src) {
        NSString *href = [src substringWithRange:[m rangeAtIndex:1]];
        NSString *txt = [[src substringWithRange:[m rangeAtIndex:2]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        return [NSString stringWithFormat:@"[%@](%@)", txt, href];
    });
    // 剥掉剩余任何标签(div/span/hr/br/img/svg...), 保留文本
    s = SLRegexReplace(s, @"<[^>]+>", 0, ^NSString *(NSTextCheckingResult *m, NSString *src) { return @""; });
    s = SLDecodeEntities(s);
    // 压掉多余空行(转换产生的 \n\n\n... 收敛到最多两个)
    s = SLRegexReplace(s, @"\\n{3,}", 0, ^NSString *(NSTextCheckingResult *m, NSString *src) { return @"\n\n"; });
    return s;
}

@end
