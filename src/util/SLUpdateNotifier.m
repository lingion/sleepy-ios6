#import "SLUpdateNotifier.h"
#import "SLUpdateManager.h"
#import "SLAppPrefs.h"

NSString * const SLUpdateNoticeChangedNotification = @"SLUpdateNoticeChangedNotification";

@interface SLUpdateNotifier ()
@property (nonatomic, retain) SLUpdateInfo *updateAvailable;
@property (nonatomic, assign) BOOL checking;
@end

@implementation SLUpdateNotifier

+ (instancetype)shared {
    static SLUpdateNotifier *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[self alloc] init]; });
    return s;
}

- (void)dealloc {
    [_updateAvailable release];
    [super dealloc];
}

- (BOOL)noticeVisible {
    if (!self.updateAvailable) return NO;
    NSString *dismissed = [SLAppPrefs shared].updateNoticeDismissedVersion;
    if (dismissed.length == 0) return YES;
    return ![dismissed isEqualToString:self.updateAvailable.version];
}

- (void)dismissVersion:(NSString *)version {
    if (version.length == 0) return;
    [SLAppPrefs shared].updateNoticeDismissedVersion = version;
    [[NSNotificationCenter defaultCenter] postNotificationName:SLUpdateNoticeChangedNotification object:self];
}

- (void)maybeCheckOnStart {
    if (![SLAppPrefs shared].updateCheckEnabled) return;
    if (self.checking || self.updateAvailable) return; // 同一进程只查一次
    self.checking = YES;
    [SLUpdateManager fetchUpdateInfoWithCompletion:^(SLUpdateInfo *info, NSError *error) {
        self.checking = NO;
        if (!error && info && info.updateAvailable) {
            self.updateAvailable = info;
            [[NSNotificationCenter defaultCenter] postNotificationName:SLUpdateNoticeChangedNotification object:self];
        }
        // 失败静默: 用户没要求弹错; cache 保持 nil
    }];
}

- (void)clearCache {
    self.updateAvailable = nil;
    [[NSNotificationCenter defaultCenter] postNotificationName:SLUpdateNoticeChangedNotification object:self];
}

@end
