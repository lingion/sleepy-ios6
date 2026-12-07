#import <Foundation/Foundation.h>

// 语言支持基础设施（对应安卓 LocaleHelper + values-*/strings.xml 多语言体系）。
// SLAppPrefs.language 取值："system"（跟随系统，走原生 NSLocalizedString 的
// CFBundleLocalizations 自动匹配）或显式 "zh-Hans"/"zh-Hant"/"en"/"ja"/"es"
// （强制加载对应 .lproj bundle，不依赖系统语言设置，与安卓应用内语言切换行为一致）。

// 语言偏好变化后清掉缓存的 bundle（设置页切换语言时调用）。
void SLLocalizeInvalidateCache(void);

// 按 key 查表，等价于 NSLocalizedString(key, nil)，但遵循用户的语言强制选择。
NSString *SLL(NSString *key);
