#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "SLUpdateInfo.h"

// 拉 GitHub/镜像 release 信息、下载 IPA、清理旧 IPA（对应安卓 UpdateManager.kt）。
//
// iOS 没有系统级 PackageInstaller：安卓侧「下载 APK 后用 FileProvider+ACTION_VIEW
// 弹系统安装器选择」在这里改为「下载未签名 IPA 到 Documents 后弹系统「打开方式」
// 菜单(UIDocumentInteractionController)，交给用户已安装的签装工具(如 TrollStore /
// AltStore / Filza)完成签名安装」——这是本机型(未越狱也不可能静默安装)下语义最接近
// 的系统级替代，不是"做不到就不做"。
@interface SLUpdateManager : NSObject

+ (NSString *)currentVersionString;

+ (void)fetchUpdateInfoWithCompletion:(void (^)(SLUpdateInfo *info, NSError *error))completion;

/** 下载 IPA 到 Documents, 带进度回调(0-100)。返回一个 token, 可传给 +cancelDownload: 中断。 */
+ (id)downloadIpaWithInfo:(SLUpdateInfo *)info
                   progress:(void (^)(NSInteger percent))progress
                 completion:(void (^)(NSString *filePath, NSError *error))completion;
+ (void)cancelDownload:(id)token;

/** 启动时清理 Documents 中旧安装包。 */
+ (void)cleanOldIpa;

/** 弹系统「打开方式」菜单, 交给已安装的签装工具安装。 */
+ (void)presentInstallForFile:(NSString *)filePath fromView:(UIView *)anchorView;

@end
