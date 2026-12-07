#import <Foundation/Foundation.h>

// 远端 release 信息（对应安卓 UpdateInfo.kt）。纯数据 + 纯解析函数，不含网络 IO，
// 由 SLUpdateManager 负责实际请求、本类只管解析。
@interface SLUpdateInfo : NSObject
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *changelog;
@property (nonatomic, copy) NSString *downloadUrl;
@property (nonatomic, assign) BOOL updateAvailable;

- (instancetype)initWithVersion:(NSString *)version
                       changelog:(NSString *)changelog
                     downloadUrl:(NSString *)downloadUrl
                 updateAvailable:(BOOL)updateAvailable;

/**
 * 解析 GitHub releases/latest 的 JSON。assetCandidates 是按优先级排列的资产文件名
 * （iOS6 对应安卓的 abi 候选: 新旧命名兼容）。找不到匹配资产时 downloadUrl 为空串,
 * 调用方走镜像回退。
 */
+ (SLUpdateInfo *)parseReleaseJson:(NSString *)json
                     currentVersion:(NSString *)currentVersion
                   assetCandidates:(NSArray *)assetCandidates;

/** github.com 下载地址 → 镜像地址; 非下载路径原样返回。 */
+ (NSString *)toMirrorDownloadUrl:(NSString *)url;

/** 镜像下载地址 → github.com 直连(下载失败的回退); 其余原样返回。 */
+ (NSString *)toDirectGithubUrl:(NSString *)url;

/**
 * 从镜像 release 页 HTML 提取 changelog, 转成 Markdown。
 * 找不到块(页面 404/结构变化)返回空串。
 */
+ (NSString *)parseMirrorPageHtml:(NSString *)pageHtml tag:(NSString *)tag;

@end
