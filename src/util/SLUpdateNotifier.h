#import <Foundation/Foundation.h>
#import "SLUpdateInfo.h"

extern NSString * const SLUpdateNoticeChangedNotification;

// 冷启动拉一次 release 信息, 进程内缓存结果给「关于」页用（对应安卓 UpdateNotifier.kt）。
// - dismiss 按版本持久化(存 SLAppPrefs); 新版本自然重新显示
// - 同一进程内只查一次, 避免「关于」页重进或多次启动拉 N 次
// - 用户关闭更新检查开关时不发起请求, 高亮也不显示
@interface SLUpdateNotifier : NSObject

+ (instancetype)shared;

/** 远端有更新时非空; nil = 没查到 / 没新版本 / 用户关闭了检查。*/
@property (nonatomic, retain, readonly) SLUpdateInfo *updateAvailable;

/** updateAvailable 非空且其版本未被用户 dismiss 时为 YES。*/
- (BOOL)noticeVisible;

- (void)dismissVersion:(NSString *)version;

/** 应用启动时调用一次。 */
- (void)maybeCheckOnStart;

/** 用户在「关于」页关闭自动检查开关时调用, 立即清空高亮并中断正在进行的请求。 */
- (void)clearCache;

@end
