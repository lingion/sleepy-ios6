#import "SLAppPrefs.h"
#import "SLUndoManager.h"

NSString * const SLPrefsChangedNotification = @"SLPrefsChangedNotification";

@interface SLAppPrefs ()
@property (nonatomic, retain) NSUserDefaults *defaults;
@end

@implementation SLAppPrefs

+ (instancetype)shared {
    static SLAppPrefs *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[SLAppPrefs alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _defaults = [[NSUserDefaults standardUserDefaults] retain];
    }
    return self;
}

- (void)dealloc {
    [_defaults release];
    [super dealloc];
}

- (void)notify {
    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:self];
}

- (NSString *)strForKey:(NSString *)k def:(NSString *)def {
    NSString *v = [self.defaults stringForKey:k];
    return v ? v : def;
}
- (void)setStr:(NSString *)v forKey:(NSString *)k {
    [self.defaults setObject:(v ?: @"") forKey:k];
    [self.defaults synchronize];
    [self notify];
}
- (BOOL)boolForKey:(NSString *)k def:(BOOL)def {
    if ([self.defaults objectForKey:k] == nil) return def;
    return [self.defaults boolForKey:k];
}
- (void)setBool:(BOOL)v forKey:(NSString *)k {
    [self.defaults setBool:v forKey:k];
    [self.defaults synchronize];
    [self notify];
}
- (double)dblForKey:(NSString *)k def:(double)def {
    if ([self.defaults objectForKey:k] == nil) return def;
    return [self.defaults doubleForKey:k];
}
- (void)setDbl:(double)v forKey:(NSString *)k {
    [self.defaults setDouble:v forKey:k];
    [self.defaults synchronize];
    [self notify];
}
- (NSInteger)intForKey:(NSString *)k def:(NSInteger)def {
    if ([self.defaults objectForKey:k] == nil) return def;
    return [self.defaults integerForKey:k];
}
- (void)setInt:(NSInteger)v forKey:(NSString *)k {
    [self.defaults setInteger:v forKey:k];
    [self.defaults synchronize];
    [self notify];
}

- (NSString *)startView { return [self strForKey:@"start_view" def:@"grid"]; }
- (void)setStartView:(NSString *)v { [self setStr:v forKey:@"start_view"]; }

- (NSString *)displayMode { return [self strForKey:@"display_mode" def:@"time"]; }
- (void)setDisplayMode:(NSString *)v { [self setStr:v forKey:@"display_mode"]; }

- (NSString *)gridSubInfo { return [self strForKey:@"grid_sub_info" def:@"room"]; }
- (void)setGridSubInfo:(NSString *)v { [self setStr:v forKey:@"grid_sub_info"]; }

- (NSString *)conflictStyle { return [self strForKey:@"conflict_style" def:@"rail"]; }
- (void)setConflictStyle:(NSString *)v { [self setStr:v forKey:@"conflict_style"]; }

- (BOOL)showDate { return [self boolForKey:@"show_date" def:YES]; }
- (void)setShowDate:(BOOL)v { [self setBool:v forKey:@"show_date"]; }

- (NSString *)visibleDays { return [self strForKey:@"visible_days" def:@"1,2,3,4,5,6,7"]; }
- (void)setVisibleDays:(NSString *)v { [self setStr:v forKey:@"visible_days"]; }

- (BOOL)weekHideEmptyDays { return [self boolForKey:@"week_hide_empty_days" def:NO]; }
- (void)setWeekHideEmptyDays:(BOOL)v { [self setBool:v forKey:@"week_hide_empty_days"]; }

- (BOOL)weekUseAlias { return [self boolForKey:@"week_use_alias" def:NO]; }
- (void)setWeekUseAlias:(BOOL)v { [self setBool:v forKey:@"week_use_alias"]; }

- (BOOL)gridUseAlias { return [self boolForKey:@"grid_use_alias" def:NO]; }
- (void)setGridUseAlias:(BOOL)v { [self setBool:v forKey:@"grid_use_alias"]; }

- (BOOL)gridShowSeparators { return [self boolForKey:@"grid_show_separators" def:NO]; }
- (void)setGridShowSeparators:(BOOL)v { [self setBool:v forKey:@"grid_show_separators"]; }

- (BOOL)gridAutoHideEmptyEvening { return [self boolForKey:@"grid_auto_hide_empty_evening" def:NO]; }
- (void)setGridAutoHideEmptyEvening:(BOOL)v { [self setBool:v forKey:@"grid_auto_hide_empty_evening"]; }

- (double)gridScale { return [self dblForKey:@"grid_scale" def:1.0]; }
- (void)setGridScale:(double)v { [self setDbl:v forKey:@"grid_scale"]; }

- (double)weekScale { return [self dblForKey:@"week_scale" def:1.0]; }
- (void)setWeekScale:(double)v { [self setDbl:MAX(0.7, MIN(1.3, v)) forKey:@"week_scale"]; }

- (double)gridCornerRatio { return [self dblForKey:@"grid_corner_ratio" def:1.0]; }
- (void)setGridCornerRatio:(double)v { [self setDbl:MAX(0.0, MIN(2.0, v)) forKey:@"grid_corner_ratio"]; }

- (double)conflictStackInset { return [self dblForKey:@"conflict_stack_inset" def:7.0]; }
- (void)setConflictStackInset:(double)v { [self setDbl:MAX(4.0, MIN(20.0, v)) forKey:@"conflict_stack_inset"]; }

- (double)conflictRailInset { return [self dblForKey:@"conflict_rail_inset" def:7.0]; }
- (void)setConflictRailInset:(double)v { [self setDbl:MAX(4.0, MIN(20.0, v)) forKey:@"conflict_rail_inset"]; }

- (double)conflictFoldSize { return [self dblForKey:@"conflict_fold_size" def:16.0]; }
- (void)setConflictFoldSize:(double)v { [self setDbl:MAX(8.0, MIN(28.0, v)) forKey:@"conflict_fold_size"]; }

- (BOOL)showViewSwitcher { return [self boolForKey:@"show_view_switcher" def:YES]; }
- (void)setShowViewSwitcher:(BOOL)v { [self setBool:v forKey:@"show_view_switcher"]; }

- (BOOL)nearestBusyDay { return [self boolForKey:@"nearest_busy_day" def:NO]; }
- (void)setNearestBusyDay:(BOOL)v { [self setBool:v forKey:@"nearest_busy_day"]; }

- (NSString *)nearestBusyDayTrigger { return [self strForKey:@"nearest_busy_day_trigger" def:@"after_classes"]; }
- (void)setNearestBusyDayTrigger:(NSString *)v { [self setStr:v forKey:@"nearest_busy_day_trigger"]; }

- (BOOL)nearestBusyDaySchedule { return [self boolForKey:@"nearest_busy_day_schedule" def:YES]; }
- (void)setNearestBusyDaySchedule:(BOOL)v { [self setBool:v forKey:@"nearest_busy_day_schedule"]; }

- (BOOL)nearestBusyDayToday { return [self boolForKey:@"nearest_busy_day_today" def:YES]; }
- (void)setNearestBusyDayToday:(BOOL)v { [self setBool:v forKey:@"nearest_busy_day_today"]; }

- (BOOL)gridAdaptiveHeight { return [self boolForKey:@"grid_adaptive_height" def:NO]; }
- (void)setGridAdaptiveHeight:(BOOL)v { [self setBool:v forKey:@"grid_adaptive_height"]; }

- (BOOL)gridPinchZoom { return [self boolForKey:@"grid_pinch_zoom" def:NO]; }
- (void)setGridPinchZoom:(BOOL)v { [self setBool:v forKey:@"grid_pinch_zoom"]; }

- (BOOL)gridLongBreakSpacing { return [self boolForKey:@"grid_long_break_spacing" def:NO]; }
- (void)setGridLongBreakSpacing:(BOOL)v { [self setBool:v forKey:@"grid_long_break_spacing"]; }

- (NSString *)gridEveningStart { return [self strForKey:@"grid_evening_start" def:@"18:00"]; }
- (void)setGridEveningStart:(NSString *)v { [self setStr:v forKey:@"grid_evening_start"]; }

- (NSString *)themeKey { return [self strForKey:@"theme_key" def:@"purple"]; }
- (void)setThemeKey:(NSString *)v { [self setStr:v forKey:@"theme_key"]; }

- (BOOL)darkMode { return [self boolForKey:@"dark_mode" def:NO]; }
- (void)setDarkMode:(BOOL)v { [self setBool:v forKey:@"dark_mode"]; }

- (BOOL)navDock { return [self boolForKey:@"nav_dock" def:NO]; }
- (void)setNavDock:(BOOL)v { [self setBool:v forKey:@"nav_dock"]; }

- (BOOL)courseColorless { return [self boolForKey:@"course_colorless" def:NO]; }
- (void)setCourseColorless:(BOOL)v { [self setBool:v forKey:@"course_colorless"]; }

- (NSInteger)courseColorMode { return [self intForKey:@"course_color_mode" def:0]; }
- (void)setCourseColorMode:(NSInteger)v { [self setInt:v forKey:@"course_color_mode"]; }

- (double)courseColorSeedHue { return [self dblForKey:@"course_color_seed_hue" def:-1.0]; }
- (void)setCourseColorSeedHue:(double)v { [self setDbl:v forKey:@"course_color_seed_hue"]; }

- (NSString *)customThemesJson { return [self strForKey:@"custom_themes" def:@"[]"]; }
- (void)setCustomThemesJson:(NSString *)v { [self setStr:v forKey:@"custom_themes"]; }

- (NSString *)conflictDefaultTopJson { return [self strForKey:@"conflict_default_top_json" def:@"{}"]; }
- (void)setConflictDefaultTopJson:(NSString *)v { [self setStr:v forKey:@"conflict_default_top_json"]; }

- (NSString *)periodHeaderStyle { return [self strForKey:@"period_header_style" def:@"arabic"]; }
- (void)setPeriodHeaderStyle:(NSString *)v { [self setStr:v forKey:@"period_header_style"]; }

- (BOOL)periodHeaderHideTime { return [self boolForKey:@"period_header_hide_time" def:NO]; }
- (void)setPeriodHeaderHideTime:(BOOL)v { [self setBool:v forKey:@"period_header_hide_time"]; }

- (BOOL)holidayGreyHoliday { return [self boolForKey:@"holiday_grey_holiday" def:YES]; }
- (void)setHolidayGreyHoliday:(BOOL)v { [self setBool:v forKey:@"holiday_grey_holiday"]; }

- (BOOL)holidayGreyWeekend { return [self boolForKey:@"holiday_grey_weekend" def:YES]; }
- (void)setHolidayGreyWeekend:(BOOL)v { [self setBool:v forKey:@"holiday_grey_weekend"]; }

- (NSString *)holidayStyle { return [self strForKey:@"holiday_style" def:@"grey"]; }
- (void)setHolidayStyle:(NSString *)v { [self setStr:v forKey:@"holiday_style"]; }

- (BOOL)holidayIgnoreWorkday { return [self boolForKey:@"holiday_ignore_workday" def:YES]; }
- (void)setHolidayIgnoreWorkday:(BOOL)v { [self setBool:v forKey:@"holiday_ignore_workday"]; }

- (NSString *)holidayOverridesJson { return [self strForKey:@"holiday_overrides" def:@"[]"]; }
- (void)setHolidayOverridesJson:(NSString *)v { [self setStr:v forKey:@"holiday_overrides"]; }

- (NSString *)holidayTransfersJson { return [self strForKey:@"holiday_transfers" def:@"[]"]; }
- (void)setHolidayTransfersJson:(NSString *)v { [self setStr:v forKey:@"holiday_transfers"]; }

- (BOOL)reminderMaster { return [self boolForKey:@"reminder_master" def:NO]; }
- (void)setReminderMaster:(BOOL)v { [self setBool:v forKey:@"reminder_master"]; }

- (BOOL)dailyReminderEnabled { return [self boolForKey:@"daily_reminder" def:YES]; }
- (void)setDailyReminderEnabled:(BOOL)v { [self setBool:v forKey:@"daily_reminder"]; }

- (NSString *)dailyReminderTime { return [self strForKey:@"daily_reminder_time" def:@"07:00"]; }
- (void)setDailyReminderTime:(NSString *)v { [self setStr:v forKey:@"daily_reminder_time"]; }

- (BOOL)tomorrowReminderEnabled { return [self boolForKey:@"tomorrow_reminder" def:NO]; }
- (void)setTomorrowReminderEnabled:(BOOL)v { [self setBool:v forKey:@"tomorrow_reminder"]; }

- (NSString *)tomorrowReminderTime { return [self strForKey:@"tomorrow_reminder_time" def:@"22:00"]; }
- (void)setTomorrowReminderTime:(NSString *)v { [self setStr:v forKey:@"tomorrow_reminder_time"]; }

- (BOOL)beforeClassEnabled { return [self boolForKey:@"before_class_enabled" def:NO]; }
- (void)setBeforeClassEnabled:(BOOL)v { [self setBool:v forKey:@"before_class_enabled"]; }

- (NSInteger)beforeClassMinutes { return [self intForKey:@"before_class_minutes" def:10]; }
- (void)setBeforeClassMinutes:(NSInteger)v { [self setInt:v forKey:@"before_class_minutes"]; }

- (BOOL)holidayReminderRulesEnabled { return [self boolForKey:@"holiday_reminder_rules" def:NO]; }
- (void)setHolidayReminderRulesEnabled:(BOOL)v { [self setBool:v forKey:@"holiday_reminder_rules"]; }

- (BOOL)reminderOnHoliday { return [self boolForKey:@"reminder_on_holiday" def:YES]; }
- (void)setReminderOnHoliday:(BOOL)v { [self setBool:v forKey:@"reminder_on_holiday"]; }

- (BOOL)reminderOnTransferHoliday { return [self boolForKey:@"reminder_on_transfer_holiday" def:YES]; }
- (void)setReminderOnTransferHoliday:(BOOL)v { [self setBool:v forKey:@"reminder_on_transfer_holiday"]; }

- (BOOL)reminderOnMakeupWorkday { return [self boolForKey:@"reminder_on_makeup" def:YES]; }
- (void)setReminderOnMakeupWorkday:(BOOL)v { [self setBool:v forKey:@"reminder_on_makeup"]; }

- (BOOL)reminderOnNormalWeekend { return [self boolForKey:@"reminder_on_weekend" def:YES]; }
- (void)setReminderOnNormalWeekend:(BOOL)v { [self setBool:v forKey:@"reminder_on_weekend"]; }

- (NSString *)language { return [self strForKey:@"language" def:@"system"]; }
- (void)setLanguage:(NSString *)v { [self setStr:v forKey:@"language"]; }

- (NSString *)webdavURL { return [self strForKey:@"webdav_url" def:@""]; }
- (void)setWebdavURL:(NSString *)v { [self setStr:v forKey:@"webdav_url"]; }

- (NSString *)webdavDirectory { return [self strForKey:@"webdav_directory" def:@"Sleepy"]; }
- (void)setWebdavDirectory:(NSString *)v { [self setStr:v forKey:@"webdav_directory"]; }

- (NSString *)webdavUser { return [self strForKey:@"webdav_user" def:@""]; }
- (void)setWebdavUser:(NSString *)v { [self setStr:v forKey:@"webdav_user"]; }

- (NSString *)webdavPass { return [self strForKey:@"webdav_pass" def:@""]; }
- (void)setWebdavPass:(NSString *)v { [self setStr:v forKey:@"webdav_pass"]; }

- (NSInteger)undoDepth { return [self intForKey:@"undo_depth" def:SLUndoDefaultMaxDepth]; }
- (void)setUndoDepth:(NSInteger)v { [self setInt:v forKey:@"undo_depth"]; }

- (BOOL)updateCheckEnabled { return [self boolForKey:@"update_check_enabled" def:YES]; }
- (void)setUpdateCheckEnabled:(BOOL)v { [self setBool:v forKey:@"update_check_enabled"]; }

- (NSString *)updateNoticeDismissedVersion { return [self strForKey:@"update_notice_dismissed_version" def:@""]; }
- (void)setUpdateNoticeDismissedVersion:(NSString *)v { [self setStr:v forKey:@"update_notice_dismissed_version"]; }

- (NSArray *)visibleDayNumbers {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *part in [self.visibleDays componentsSeparatedByString:@","]) {
        NSInteger d = [part integerValue];
        if (d >= 1 && d <= 7 && ![out containsObject:@(d)]) {
            [out addObject:@(d)];
        }
    }
    if (out.count == 0) {
        return @[@1, @2, @3, @4, @5, @6, @7];
    }
    [out sortUsingSelector:@selector(compare:)];
    return out;
}

@end
