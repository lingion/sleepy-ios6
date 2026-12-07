#import <Foundation/Foundation.h>

extern NSString * const SLPrefsChangedNotification;

@interface SLAppPrefs : NSObject

+ (instancetype)shared;

// Display & Navigation
@property (nonatomic, copy) NSString *startView;        // "grid", "cards", "today"
@property (nonatomic, copy) NSString *displayMode;      // "node", "time"
@property (nonatomic, copy) NSString *gridSubInfo;      // "room", "teacher", "none"
@property (nonatomic, copy) NSString *conflictStyle;    // "rail", "stack", "fold"
@property (nonatomic, assign) BOOL showDate;
@property (nonatomic, copy) NSString *visibleDays;      // "1,2,3,4,5,6,7"
@property (nonatomic, assign) BOOL weekHideEmptyDays;
@property (nonatomic, assign) BOOL weekUseAlias;
@property (nonatomic, assign) BOOL gridUseAlias;
@property (nonatomic, assign) BOOL gridShowSeparators;
@property (nonatomic, assign) BOOL gridAutoHideEmptyEvening;
@property (nonatomic, assign) double gridScale;         // 0.7..1.3
@property (nonatomic, assign) double weekScale;         // 0.7..1.3
@property (nonatomic, assign) double gridCornerRatio;   // 0..2
@property (nonatomic, assign) double conflictStackInset;  // 4..20
@property (nonatomic, assign) double conflictRailInset;   // 4..20
@property (nonatomic, assign) double conflictFoldSize;    // 8..28
@property (nonatomic, assign) BOOL showViewSwitcher;
@property (nonatomic, assign) BOOL nearestBusyDay;
@property (nonatomic, copy) NSString *nearestBusyDayTrigger; // "after_classes", "empty_day"
@property (nonatomic, assign) BOOL nearestBusyDaySchedule;
@property (nonatomic, assign) BOOL nearestBusyDayToday;
@property (nonatomic, assign) BOOL gridAdaptiveHeight;
@property (nonatomic, assign) BOOL gridPinchZoom;
@property (nonatomic, assign) BOOL gridLongBreakSpacing;
@property (nonatomic, copy) NSString *gridEveningStart; // "HH:mm"

// Theme & Appearance
@property (nonatomic, copy) NSString *themeKey;         // "purple","blue","green","pink","orange","custom:<id>"
@property (nonatomic, assign) BOOL darkMode;
@property (nonatomic, assign) BOOL navDock;             // NO=docked pill bar, YES=floating capsule
@property (nonatomic, assign) BOOL courseColorless;
@property (nonatomic, assign) NSInteger courseColorMode; // 0=classic, 1=followTheme, 2=customSeed
@property (nonatomic, assign) double courseColorSeedHue; // -1 unset
@property (nonatomic, copy) NSString *customThemesJson;
@property (nonatomic, copy) NSString *conflictDefaultTopJson;

// Period Header
@property (nonatomic, copy) NSString *periodHeaderStyle; // "arabic","chinese","circled","roman"
@property (nonatomic, assign) BOOL periodHeaderHideTime;

// Holidays
@property (nonatomic, assign) BOOL holidayGreyHoliday;
@property (nonatomic, assign) BOOL holidayGreyWeekend;
@property (nonatomic, copy) NSString *holidayStyle;     // "grey","strikethrough"
@property (nonatomic, assign) BOOL holidayIgnoreWorkday;
@property (nonatomic, copy) NSString *holidayOverridesJson;
@property (nonatomic, copy) NSString *holidayTransfersJson;

// Reminders
@property (nonatomic, assign) BOOL reminderMaster;
@property (nonatomic, assign) BOOL dailyReminderEnabled;
@property (nonatomic, copy) NSString *dailyReminderTime; // "07:00"
@property (nonatomic, assign) BOOL tomorrowReminderEnabled;
@property (nonatomic, copy) NSString *tomorrowReminderTime; // "22:00"
@property (nonatomic, assign) BOOL beforeClassEnabled;
@property (nonatomic, assign) NSInteger beforeClassMinutes; // 10
// 假日提醒规则（对应安卓 ReminderScreen 的 reminder_date_rules_* 四开关）
@property (nonatomic, assign) BOOL holidayReminderRulesEnabled;   // 总开关：默认不启用细分
@property (nonatomic, assign) BOOL reminderOnHoliday;             // 法定节假日是否提醒
@property (nonatomic, assign) BOOL reminderOnTransferHoliday;     // 调休放假日是否提醒
@property (nonatomic, assign) BOOL reminderOnMakeupWorkday;       // 调休补班日是否提醒
@property (nonatomic, assign) BOOL reminderOnNormalWeekend;       // 普通周末是否提醒

// Language & Backup
@property (nonatomic, copy) NSString *language;         // "system","zh-Hans","zh-Hant","en","ja","es"
@property (nonatomic, copy) NSString *webdavURL;
@property (nonatomic, copy) NSString *webdavDirectory;
@property (nonatomic, copy) NSString *webdavUser;
@property (nonatomic, copy) NSString *webdavPass;

// Undo/Redo (对应安卓 GeneralSettingsScreen 撤回深度设置)
@property (nonatomic, assign) NSInteger undoDepth;      // -1=无限, 0=关闭, N>0=保留最近N步; 默认5

// Update Check
@property (nonatomic, assign) BOOL updateCheckEnabled;        // 默认 YES
@property (nonatomic, copy) NSString *updateNoticeDismissedVersion;

- (NSArray *)visibleDayNumbers; // NSArray<NSNumber *> sorted 1..7

@end
