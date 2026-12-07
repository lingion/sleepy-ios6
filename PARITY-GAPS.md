# Sleepy iOS 6 vs Android Parity Gaps

Baseline: `/Users/lingion_k/sleepy`, branch `content/v1.0.69-faq-llms-refresh`.  
Excluded by user: widgets and educational-system import.

## Verified

- `MinimumOSVersion` is already `6.0`; build uses `-mios-version-min=6.0`.
- Unit tests and full iPhoneOS armv7 UI compile pass.

## Completed in this pass

- Undo depth now matches Android semantics: default 5; `-1` unlimited; `0` disables capture and clears both stacks; positive values trim both stacks.
- Undo depth is persisted and applied at launch.
- Added the Android `GeneralSettingsScreen` aggregate page with language entry and undo mode/depth controls.
- Added the missing `General` row to `Mine`.
- Added localization entries for the new controls.

## Remaining gap inventory

### Mine

Android `MineScreen` groups and rows:

- Schedule management: all tables, period tables, holidays.
- Application: reminders, appearance, schedule display, general, widgets.
- Data: backup and restore.
- About.

iOS6 currently merges holiday settings into schedule display, uses backup instead of the Android backup screen, omits general, and omits widget settings. General is now fixed. Widget remains excluded. The remaining structural gap is: split holidays from schedule display or preserve it as a separate explicit page and add a backup entry that opens the existing WebDAV page; Android names and grouping need exact UI alignment.

Android `GeneralSettingsScreen` has five supported languages: Simplified Chinese, Traditional Chinese, English, Japanese, Spanish. iOS6 currently enables system/Simplified Chinese/English and explicitly delays the other three. Language labels and grouping need alignment; translations are a separate localization gap.

Android `AboutScreen` has version detail, update check toggle and status, feedback email, GitHub feedback, QQ group copy, source, license, privacy, debug unlock, and update banner/changelog dialog. iOS6 already has update check/download/changelog and basic about rows; exact row set and visible metadata need one-to-one verification.

Android `BackupScreen` and `WebDavBackupControls` include complete backup creation/restoration, remote listing, naming, conflict handling, progress and error states. iOS6 has WebDAV backup list/restore/create; exact field-level parity needs verification.

Android `ExportScreen`, `ImportExportViewControllers`, `CalendarImportDialog`, `AllTablesScreen`, `CourseListScreen`, `EditTableScreen`, `PeriodTablesScreen`, `PeriodTableEditScreen` still need field-by-field comparison for controls, defaults, validations, actions, file formats, and edge cases.

### Schedule / Today / Manage / Course editing

- `ScheduleScreen` includes table pill, week title, current-week return, undo/redo, add, share, week pager, conflict handling, nearest-busy-day fallback, empty-table actions, scale control, edit policy, floating occurrence handling, and presentation cache. iOS6 covers table pill, week picker/pager, undo/redo, add/share, pinch scale, conflicts, and current-week return; Android-specific behaviors and exact visual structure remain to be checked.
- `TodayScreen` includes header, progress/status, agenda cards, tomorrow preview, empty state, and daily agenda route. iOS6 covers header, today agenda, tomorrow preview, and detail navigation; exact controls and states need comparison.
- `ManagementPage` has current-table card, all tables, import/new timetable, manual add, period tables, edit current table, export/backup, and view-all actions. iOS6 covers most actions but lacks exact Android labels, subtitles, grouping, and possibly a separate new-blank-timetable path.
- `AddCourseScreen` and occurrence editing include the full Android form, conflict dialogs, occurrence policies, custom time, week selection, color selection, and validation. iOS6 has the main form but lacks full Android field/occurrence parity.

## Platform constraints

- High-refresh rate is Android-specific and has no iOS 6/7 equivalent; recorded as an accepted difference.
- Liquid Glass cannot be reproduced with iOS 6/7 APIs. iOS6 uses opaque/rounded cards; visual parity is functional, not shader-level.
