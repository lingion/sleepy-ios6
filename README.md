# Sleepy iOS 6

Native iOS 6 port of Sleepy 课程表, implemented in Objective-C against the Android version.

- Minimum deployment target: iOS 6.0
- Source: `src/`
- Resources: `resources/`
- Build: `./scripts/build-ipa.sh`
- Unit tests: `./scripts/run-tests.sh`
- UI/functional parity notes: `PARITY-GAPS.md`

Widgets and educational administration import are intentionally excluded from the parity scope.

The iOS 6 target uses UIKit APIs available on iOS 6. The project intentionally avoids Auto Layout, `tintColor`, `UIAlertController`, and `UIFont` weight helpers introduced in later iOS versions.
