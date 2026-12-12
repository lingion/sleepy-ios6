# Sleepy iOS 6 v1.0.1

> Update check now reads this repository's releases: iOS 6 users get iOS 6 updates, not Android version prompts.

## Fixes

- The in-app update check, the mirror fallback, the download URL conversion and the update banner all pointed at the Android repository (lingion/sleepy). On iOS 6 that meant an update prompt for the Android version and a banner opening an Android release page. All six endpoints now point at lingion/sleepy-ios6, so the check compares against this app's releases and downloads Sleepy-iOS6-unsigned.ipa from here.

## Known Limitations

- Builds of v1.0.0 still check the Android repository; install v1.0.1 once and later update checks stay on this repository.
- Widgets and educational-administration (jw) import remain out of scope.
- The IPA carries an ldid fake signature only: on jailbroken devices install AppSync Unified and install via Filza or the command line; non-jailbroken installation requires re-signing.

## Verification

- Tests: ./scripts/run-tests.sh, 12 test groups, output ALL SLEEPY-IOS6 TESTS PASSED (0 failures). The update-info test now asserts the full repository path in both mirror and direct URLs, with a round-trip check.
- Build: ./scripts/build-ipa.sh, armv7, -mios-version-min=6.0, 14 warnings, 0 errors.
- IPA: Sleepy-iOS6-unsigned.ipa, 459,184 bytes.
- SHA-256: 44db4c04038821205febb7726b1d6662985e4dbd0e9e74367ad405b69768046e
- Bundle: com.lingion.sleepy.ios6, version 1.0.1 (build 2), MinimumOSVersion 6.0 (read back from the packaged Info.plist).

---

# Sleepy iOS 6 v1.0.1

> 更新检查改为读取本仓库的 Releases：iOS 6 用户收到的是 iOS 6 更新，不再是 Android 版本提示。

## 修复

- 应用内更新检查、镜像回退、下载链接转换与更新横幅此前全部指向 Android 仓库（lingion/sleepy），在 iOS 6 上表现为提示更新安卓版本、横幅点开安卓 Release 页。六处端点统一改为 lingion/sleepy-ios6：检查对照本应用的 Releases，下载的是本仓的 Sleepy-iOS6-unsigned.ipa。

## 已知限制

- v1.0.0 的包仍会查 Android 仓库；装一次 v1.0.1 后，后续更新检查即留在本仓。
- 小组件与教务系统导入仍不在范围内。
- IPA 仅含 ldid 伪签名：越狱设备装 AppSync Unified 后用 Filza 或命令行安装；未越狱安装需要自签。

## 验证

- 测试：./scripts/run-tests.sh，12 组用例，输出 ALL SLEEPY-IOS6 TESTS PASSED（0 失败）。更新信息用例改为对镜像与直连 URL 的仓库段做全等断言，并含双向往返校验。
- 构建：./scripts/build-ipa.sh，armv7，-mios-version-min=6.0，14 警告，0 错误。
- IPA：Sleepy-iOS6-unsigned.ipa，459,184 字节。
- SHA-256：44db4c04038821205febb7726b1d6662985e4dbd0e9e74367ad405b69768046e
- 包信息：com.lingion.sleepy.ios6，版本 1.0.1（build 2），MinimumOSVersion 6.0（从包内 Info.plist 回读）。