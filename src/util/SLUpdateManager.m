#import "SLUpdateManager.h"
#import <UIKit/UIKit.h>
#import "SLVersionUtils.h"
#import "SLLocalize.h"

static NSString * const kGithubApi = @"https://api.github.com/repos/lingion/sleepy-ios6/releases/latest";
static NSString * const kMirrorRelease = @"https://gh.qdp.qzz.io/lingion/sleepy-ios6/releases/latest";
static NSString * const kMirrorPrefix = @"https://gh.qdp.qzz.io/lingion/sleepy-ios6/releases/download/";
static NSString * const kIpaFilePrefix = @"sleepy-update-";

#pragma mark - 下载任务(带进度, 支持取消/回退直连)

@interface SLUpdateDownload : NSObject
@property (nonatomic, retain) NSURLConnection *connection;
@property (nonatomic, retain) NSFileHandle *fileHandle;
@property (nonatomic, copy) NSString *targetPath;
@property (nonatomic, assign) long long expectedLength;
@property (nonatomic, assign) long long received;
@property (nonatomic, copy) void (^progressBlock)(NSInteger percent);
@property (nonatomic, copy) void (^completionBlock)(NSString *filePath, NSError *error);
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, copy) NSString *fallbackUrl; // 失败后尝试的 github 直连
@end

static NSMutableSet *sActiveDownloads = nil;

@implementation SLUpdateDownload

- (void)dealloc {
    [_connection release];
    [_fileHandle release];
    [_targetPath release];
    [_progressBlock release];
    [_completionBlock release];
    [_fallbackUrl release];
    [super dealloc];
}

- (void)startWithUrl:(NSString *)urlString {
    [[NSFileManager defaultManager] createFileAtPath:self.targetPath contents:nil attributes:nil];
    self.fileHandle = [NSFileHandle fileHandleForWritingAtPath:self.targetPath];
    self.received = 0;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]];
    req.timeoutInterval = 60.0;
    [req setValue:[NSString stringWithFormat:@"Sleepy/%@", [SLUpdateManager currentVersionString]] forHTTPHeaderField:@"User-Agent"];
    self.connection = [[[NSURLConnection alloc] initWithRequest:req delegate:self startImmediately:YES] autorelease];
}

- (void)cancel {
    self.cancelled = YES;
    [self.connection cancel];
    [self.fileHandle closeFile];
    [[NSFileManager defaultManager] removeItemAtPath:self.targetPath error:NULL];
    [sActiveDownloads removeObject:self];
}

- (void)connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)response {
    self.expectedLength = response.expectedContentLength;
}

- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data {
    [self.fileHandle writeData:data];
    self.received += (long long)data.length;
    if (self.expectedLength > 0 && self.progressBlock) {
        NSInteger pct = (NSInteger)((self.received * 100) / self.expectedLength);
        if (pct < 0) pct = 0;
        if (pct > 100) pct = 100;
        self.progressBlock(pct);
    }
}

- (void)connectionDidFinishLoading:(NSURLConnection *)connection {
    [self.fileHandle closeFile];
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:self.targetPath error:NULL];
    unsigned long long size = [attrs[NSFileSize] unsignedLongLongValue];
    [sActiveDownloads removeObject:self];
    if (size == 0) {
        [[NSFileManager defaultManager] removeItemAtPath:self.targetPath error:NULL];
        NSError *err = [NSError errorWithDomain:@"SLUpdateManager" code:-2 userInfo:@{NSLocalizedDescriptionKey: SLL(@"下载文件为空")}];
        if (self.completionBlock) self.completionBlock(nil, err);
        return;
    }
    if (self.completionBlock) self.completionBlock(self.targetPath, nil);
}

- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error {
    [self.fileHandle closeFile];
    if (self.cancelled) { return; } // 主动取消, 不回调
    if (self.fallbackUrl.length > 0) {
        NSString *direct = self.fallbackUrl;
        self.fallbackUrl = nil;
        [[NSFileManager defaultManager] removeItemAtPath:self.targetPath error:NULL];
        [self startWithUrl:direct];
        return;
    }
    [[NSFileManager defaultManager] removeItemAtPath:self.targetPath error:NULL];
    [sActiveDownloads removeObject:self];
    if (self.completionBlock) self.completionBlock(nil, error);
}

@end

#pragma mark - SLUpdateManager

@implementation SLUpdateManager

+ (NSArray *)candidatesForVersion:(NSString *)version {
    return @[
        @"Sleepy-iOS6-unsigned.ipa",
        @"Sleepy-iOS6.ipa",
        [NSString stringWithFormat:@"Sleepy-v%@-iOS6.ipa", version],
    ];
}

+ (NSString *)currentVersionString {
    NSString *v = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    return v.length > 0 ? v : @"0";
}

+ (void)fetchUpdateInfoWithCompletion:(void (^)(SLUpdateInfo *, NSError *))completion {
    void (^cb)(SLUpdateInfo *, NSError *) = [completion copy];
    NSString *currentVersion = [self currentVersionString];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kGithubApi]];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [req setValue:[NSString stringWithFormat:@"Sleepy/%@", currentVersion] forHTTPHeaderField:@"User-Agent"];
    req.timeoutInterval = 15.0;

    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (!error && data && status >= 200 && status < 300) {
            NSString *json = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
            SLUpdateInfo *info = [SLUpdateInfo parseReleaseJson:json currentVersion:currentVersion assetCandidates:[self candidatesForVersion:currentVersion]];
            if (cb) cb(info, nil);
            [cb release];
            return;
        }
        // 主站不通 -> 回退镜像
        [self fetchViaMirrorWithCurrentVersion:currentVersion completion:^(SLUpdateInfo *info, NSError *mirrorError) {
            if (cb) cb(info, mirrorError);
            [cb release];
        }];
    }];
}

+ (void)fetchViaMirrorWithCurrentVersion:(NSString *)currentVersion completion:(void (^)(SLUpdateInfo *, NSError *))completion {
    void (^cb)(SLUpdateInfo *, NSError *) = [completion copy];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kMirrorRelease]];
    req.timeoutInterval = 15.0;
    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (error || !data || status < 200 || status >= 300) {
            if (cb) cb(nil, error ?: [NSError errorWithDomain:@"SLUpdateManager" code:status userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"HTTP %ld", (long)status]}]);
            [cb release];
            return;
        }
        NSString *page = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
        NSRegularExpression *tagRe = [NSRegularExpression regularExpressionWithPattern:@"/lingion/sleepy-ios6/releases/tag/(v[0-9A-Za-z.+_-]+)" options:0 error:NULL];
        NSTextCheckingResult *m = [tagRe firstMatchInString:page options:0 range:NSMakeRange(0, page.length)];
        if (!m) {
            if (cb) cb(nil, [NSError errorWithDomain:@"SLUpdateManager" code:-3 userInfo:@{NSLocalizedDescriptionKey: SLL(@"主站和镜像都没找到最新版本")}]);
            [cb release];
            return;
        }
        NSString *tag = [page substringWithRange:[m rangeAtIndex:1]];
        NSString *version = [tag hasPrefix:@"v"] ? [tag substringFromIndex:1] : tag;
        NSString *changelog = [SLUpdateInfo parseMirrorPageHtml:page tag:tag];
        BOOL isUpdate = [SLVersionUtils compare:version to:currentVersion] == NSOrderedDescending;
        NSArray *candidates = [self candidatesForVersion:version];
        [self firstReachableUrlForTag:tag candidates:candidates index:0 completion:^(NSString *url) {
            SLUpdateInfo *info = [[[SLUpdateInfo alloc] initWithVersion:version changelog:changelog downloadUrl:url ?: @"" updateAvailable:isUpdate] autorelease];
            if (cb) cb(info, nil);
            [cb release];
        }];
    }];
}

+ (void)firstReachableUrlForTag:(NSString *)tag candidates:(NSArray *)candidates index:(NSUInteger)index completion:(void (^)(NSString *url))completion {
    if (index >= candidates.count) { completion(nil); return; }
    NSString *candidateUrl = [NSString stringWithFormat:@"%@%@/%@", kMirrorPrefix, tag, candidates[index]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:candidateUrl]];
    req.HTTPMethod = @"HEAD";
    req.timeoutInterval = 8.0;
    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (!error && status >= 200 && status < 300) {
            completion(candidateUrl);
        } else {
            [self firstReachableUrlForTag:tag candidates:candidates index:index + 1 completion:completion];
        }
    }];
}

+ (NSString *)documentsDirectory {
    return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
}

+ (id)downloadIpaWithInfo:(SLUpdateInfo *)info
                   progress:(void (^)(NSInteger percent))progress
                 completion:(void (^)(NSString *, NSError *))completion {
    if (!sActiveDownloads) sActiveDownloads = [[NSMutableSet alloc] init];
    NSString *target = [[self documentsDirectory] stringByAppendingPathComponent:
        [NSString stringWithFormat:@"%@%@.ipa", kIpaFilePrefix, [SLUpdateManager currentVersionString]]];
    SLUpdateDownload *dl = [[[SLUpdateDownload alloc] init] autorelease];
    dl.targetPath = target;
    dl.progressBlock = progress;
    dl.completionBlock = completion;
    NSString *direct = [SLUpdateInfo toDirectGithubUrl:info.downloadUrl];
    dl.fallbackUrl = [direct isEqualToString:info.downloadUrl] ? nil : direct;
    [sActiveDownloads addObject:dl];
    [dl startWithUrl:info.downloadUrl];
    return dl;
}

+ (void)cancelDownload:(id)token {
    if ([token isKindOfClass:[SLUpdateDownload class]]) {
        [(SLUpdateDownload *)token cancel];
    }
}

+ (void)cleanOldIpa {
    NSString *dir = [self documentsDirectory];
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL];
    for (NSString *f in files) {
        if ([f hasPrefix:kIpaFilePrefix]) {
            [[NSFileManager defaultManager] removeItemAtPath:[dir stringByAppendingPathComponent:f] error:NULL];
        }
    }
}

static UIDocumentInteractionController *sInstallController = nil;

+ (void)presentInstallForFile:(NSString *)filePath fromView:(UIView *)anchorView {
    [sInstallController release];
    sInstallController = [[UIDocumentInteractionController interactionControllerWithURL:[NSURL fileURLWithPath:filePath]] retain];
    CGRect rect = anchorView ? anchorView.bounds : CGRectMake(0, 0, 1, 1);
    [sInstallController presentOpenInMenuFromRect:rect inView:(anchorView ?: [[UIApplication sharedApplication].windows.lastObject rootViewController].view) animated:YES];
}

@end
