#import <UIKit/UIKit.h>

// 更新日志弹窗（对应安卓 UpdateChangelogDialog.kt）。手写排版 MarkdownBlocks 的块结构:
// 标题/列表/粗体/代码/链接都有确定的视觉结果，不依赖任何第三方渲染。
//
// 用一个状态切换同一个卡片内容区, 和安卓的 sealed UpdateUiState 对应:
// UpdateAvailable / Downloading / Installing / Failed。
@interface SLUpdateDialogViewController : UIViewController

@property (nonatomic, copy) void (^onDownload)(NSString *version, NSString *changelog, NSString *url);
@property (nonatomic, copy) void (^onCancelDownload)(void);
@property (nonatomic, copy) void (^onRetry)(NSString *version, NSString *changelog, NSString *url);
@property (nonatomic, copy) void (^onDismiss)(void);

- (void)showUpdateAvailableVersion:(NSString *)version changelog:(NSString *)changelog url:(NSString *)url;
- (void)showDownloadingProgress:(NSInteger)percent;
- (void)showInstalling;
- (void)showFailedMessage:(NSString *)message version:(NSString *)version changelog:(NSString *)changelog url:(NSString *)url;

@end
