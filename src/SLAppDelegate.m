#import "SLAppDelegate.h"
#import "SLScheduleViewController.h"
#import "SLSettingsViewControllers.h"
#import "SLImportExportViewControllers.h"
#import "SLManagementViewControllers.h"
#import "SLPillTabBarController.h"
#import "SLCourseColorUtil.h"
#import "SLDatabase.h"
#import "SLCourseEditViewController.h"
#import "SLAppPrefs.h"
#import "SLDateUtils.h"
#import "SLUndoManager.h"
#import "SLIcons.h"
#import "SLLocalize.h"
#import "SLUpdateManager.h"
#import "SLUpdateNotifier.h"

@interface SLAppDelegate ()
@property (nonatomic, retain) SLPillTabBarController *tabBarController;
- (UINavigationController *)slManageNavigationController;
- (NSString *)slSleepyDeepLinkTokenForURL:(NSURL *)url;
@end

@implementation SLAppDelegate

- (void)dealloc {
    [_tabBarController release];
    [_window release];
    [super dealloc];
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [SLDatabase shared];
    [[SLUndoManager shared] applyMaxDepth:[SLAppPrefs shared].undoDepth];
    self.window = [[[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]] autorelease];
    self.window.backgroundColor = [UIColor whiteColor];

    SLScheduleViewController *sched = [[[SLScheduleViewController alloc] init] autorelease];
    UINavigationController *nav1 = [[[UINavigationController alloc] initWithRootViewController:sched] autorelease];
    [nav1 setNavigationBarHidden:YES animated:NO];
    nav1.tabBarItem = [[[UITabBarItem alloc] initWithTitle:SLL(@"课表") image:[SLIcons tabScheduleIcon] tag:0] autorelease];

    SLTodayViewController *today = [[[SLTodayViewController alloc] init] autorelease];
    UINavigationController *nav2 = [[[UINavigationController alloc] initWithRootViewController:today] autorelease];
    [nav2 setNavigationBarHidden:YES animated:NO];
    nav2.tabBarItem = [[[UITabBarItem alloc] initWithTitle:SLL(@"今日") image:[SLIcons tabTodayIcon] tag:1] autorelease];

    SLManagePageViewController *manage = [[[SLManagePageViewController alloc] init] autorelease];
    UINavigationController *nav3 = [[[UINavigationController alloc] initWithRootViewController:manage] autorelease];
    [nav3 setNavigationBarHidden:YES animated:NO];
    nav3.tabBarItem = [[[UITabBarItem alloc] initWithTitle:SLL(@"课表管理") image:[SLIcons tabManageIcon] tag:2] autorelease];

    SLMineViewController *mine = [[[SLMineViewController alloc] init] autorelease];
    UINavigationController *nav4 = [[[UINavigationController alloc] initWithRootViewController:mine] autorelease];
    [nav4 setNavigationBarHidden:YES animated:NO];
    nav4.tabBarItem = [[[UITabBarItem alloc] initWithTitle:SLL(@"我的") image:[SLIcons tabMineIcon] tag:3] autorelease];

    self.tabBarController = [[[SLPillTabBarController alloc] init] autorelease];
    self.tabBarController.viewControllers = @[nav1, nav2, nav3, nav4];
    self.window.rootViewController = self.tabBarController;
    [self.window makeKeyAndVisible];
    return YES;
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url sourceApplication:(NSString *)sourceApplication annotation:(id)annotation {
    // Every deep link below used to assume the tab controller was already fully
    // built and that index 2 was always a UINavigationController rooted at
    // SLManagePageViewController. On a cold start the file/URL handler can fire
    // before that is true, and the unconditional casts crashed the app.
    if (!url) return NO;

    BOOL isFile = [url isFileURL];

    // NIL-HOST TRAP (fixed here): the old test was
    //   [url.host caseInsensitiveCompare:@"add-course"] == NSOrderedSame
    // For `sleepy://` the host is nil, a message to nil returns 0, and
    // NSOrderedSame == 0, so a plain `sleepy://` launch was misread as the
    // add-course deep link and pushed the editor on top of the home page.
    // The token is now extracted explicitly and must be non-empty before it is
    // ever compared, and `sleepy://` falls through to a no-op launch.
    BOOL isAddCourse = NO;
    if (!isFile) {
        NSString *token = [self slSleepyDeepLinkTokenForURL:url];
        isAddCourse = (token.length > 0 &&
                       [token caseInsensitiveCompare:@"add-course"] == NSOrderedSame);
        if (!isAddCourse) {
            // sleepy://tab/0..3 — first-level tab deep link (Android has the same
            // root-route navigation; also used to drive on-device verification).
            if ([token hasPrefix:@"tab/"]) {
                NSInteger idx = [[token substringFromIndex:4] integerValue];
                if (idx >= 0 && idx < (NSInteger)self.tabBarController.viewControllers.count) {
                    self.tabBarController.selectedIndex = (NSUInteger)idx;
                    return YES;
                }
                return NO;
            }
            if ([token hasPrefix:@"usetable/"]) {
                NSInteger idx = [[token substringFromIndex:9] integerValue];
                NSArray *tables = [[SLDatabase shared] allTimeTables];
                if (idx >= 0 && idx < (NSInteger)tables.count) {
                    SLTimeTable *t = [tables objectAtIndex:idx];
                    [[SLDatabase shared] setDefaultTimeTableId:t.tableId];
                    [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
                    self.tabBarController.selectedIndex = 0;
                    return YES;
                }
                return NO;
            }
            if ([token hasPrefix:@"open/reminder"]) {
                UINavigationController *nav = (UINavigationController *)[self.tabBarController.viewControllers objectAtIndex:3];
                self.tabBarController.selectedIndex = 3;
                if (nav.viewControllers.count > 1) [nav popToRootViewControllerAnimated:NO];
                if ([token isEqualToString:@"open/reminder-on"]) {
                    SLAppPrefs *p = [SLAppPrefs shared];
                    p.reminderMaster = YES;
                    p.dailyReminderEnabled = YES;
                    p.tomorrowReminderEnabled = YES;
                    p.beforeClassEnabled = YES;
                    p.holidayReminderRulesEnabled = NO;
                } else if ([token isEqualToString:@"open/reminder-off"]) {
                    SLAppPrefs *p = [SLAppPrefs shared];
                    p.reminderMaster = NO;
                    p.holidayReminderRulesEnabled = NO;
                }
                [nav pushViewController:[[[SLReminderSettingsViewController alloc] init] autorelease] animated:NO];
                return YES;
            }
            if ([token hasPrefix:@"open/import"]) {
                UINavigationController *inav = [self slManageNavigationController];
                if (!inav) return NO;
                SLImportViewController *imp = [[[SLImportViewController alloc] init] autorelease];
                [inav pushViewController:imp animated:YES];
                return YES;
            }
            // 页面级深链：只用于装机后逐页截图核对（不改变 UI）。
            if ([token hasPrefix:@"open/"]) {
                NSString *key = [token substringFromIndex:5];
                if ([key isEqualToString:@"manage"]) {
                    return [self slManageNavigationController] != nil;
                }
                NSArray *manageKeys = @[@"addtable", @"addcourse", @"alltables",
                                        @"periods", @"export", @"courselist",
                                        @"periodedit", @"tableedit", @"courseedit"];
                UIViewController *vc = nil;
                if ([manageKeys containsObject:key]) {
                    UINavigationController *mnav = [self slManageNavigationController];
                    if (!mnav) return NO;
                    if ([key isEqualToString:@"addtable"]) vc = [[[SLAddTableChoiceViewController alloc] init] autorelease];
                    else if ([key isEqualToString:@"addcourse"]) vc = [[[SLAddCourseChoiceViewController alloc] init] autorelease];
                    else if ([key isEqualToString:@"alltables"]) vc = [[[SLAllTablesViewController alloc] initWithStyle:UITableViewStylePlain] autorelease];
                    else if ([key isEqualToString:@"periods"]) vc = [[[SLPeriodTablesViewController alloc] initWithStyle:UITableViewStylePlain] autorelease];
                    else if ([key isEqualToString:@"export"]) vc = [[[SLExportViewController alloc] init] autorelease];
                    else if ([key isEqualToString:@"courselist"]) vc = [[[SLCourseListViewController alloc] init] autorelease];
                    else if ([key isEqualToString:@"periodedit"]) {
                        NSArray *pts = [[SLDatabase shared] allPeriodTables];
                        SLPeriodTable *pt = pts.count ? [pts objectAtIndex:0] : nil;
                        if (!pt) { pt = [[[SLPeriodTable alloc] init] autorelease]; pt.name = SLL(@"默认作息"); }
                        vc = [[[SLPeriodTableEditViewController alloc] initWithPeriodTable:pt] autorelease];
                    } else if ([key isEqualToString:@"tableedit"]) {
                        SLTimeTable *t = [[SLDatabase shared] defaultTimeTable];
                        if (!t) return NO;
                        vc = [[[SLTableEditViewController alloc] initWithTable:t] autorelease];
                    } else if ([key isEqualToString:@"courseedit"]) {
                        SLTimeTable *t = [[SLDatabase shared] defaultTimeTable];
                        if (!t) return NO;
                        NSArray *cs = [[SLDatabase shared] coursesForTableId:t.tableId];
                        SLCourse *c = cs.count ? [cs objectAtIndex:0] : [[[SLCourse alloc] init] autorelease];
                        if (!cs.count) { c.tableId = t.tableId; c.endWeek = t.maxWeek; }
                        vc = [[[SLCourseEditViewController alloc] initWithCourse:c table:t] autorelease];
                    }
                    if (!vc) return NO;
                    [mnav pushViewController:vc animated:NO];
                    return YES;
                }
                NSArray *mineKeys = @[@"appearance", @"schedule-settings", @"general",
                                      @"backup", @"about", @"holiday"];
                if ([mineKeys containsObject:key]) {
                    self.tabBarController.selectedIndex = 3;
                    UINavigationController *nav = (UINavigationController *)[self.tabBarController.viewControllers objectAtIndex:3];
                    if (nav.viewControllers.count > 1) [nav popToRootViewControllerAnimated:NO];
                    if ([key isEqualToString:@"appearance"]) vc = [[[SLAppearanceViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
                    else if ([key isEqualToString:@"schedule-settings"]) vc = [[[SLDisplaySettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
                    else if ([key isEqualToString:@"general"]) vc = [[[SLGeneralSettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
                    else if ([key isEqualToString:@"backup"]) vc = [[[SLWebDAVViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
                    else if ([key isEqualToString:@"about"]) vc = [[[SLAboutViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
                    else if ([key isEqualToString:@"holiday"]) vc = [[[SLHolidaySettingsViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
                    if (!vc) return NO;
                    [nav pushViewController:vc animated:NO];
                    return YES;
                }
            }
        }
    }

    // Anything that is neither the add-course deep link nor a file URL is a
    // plain launch: no tab switch, no push.
    if (!isAddCourse && !isFile) return NO;

    UINavigationController *nav = [self slManageNavigationController];
    if (!nav) return NO;

    if (isAddCourse) {
        SLTimeTable *table = [[SLDatabase shared] defaultTimeTable];
        if (!table) {
            table = [[[SLTimeTable alloc] init] autorelease];
            table.name = SLL(@"我的课表");
            table.startDate = [SLDateUtils formatDate:[NSDate date]];
            table.maxWeek = 20;
            table.nodesPerDay = 12;
            table.isDefault = YES;
            [[SLDatabase shared] saveTimeTable:table];
            [[SLDatabase shared] setDefaultTimeTableId:table.tableId];
            [[NSNotificationCenter defaultCenter] postNotificationName:SLPrefsChangedNotification object:nil];
        }
        SLCourse *course = [[[SLCourse alloc] init] autorelease];
        course.tableId = table.tableId;
        course.endWeek = table.maxWeek;
        SLCourseEditViewController *editor = [[[SLCourseEditViewController alloc] initWithCourse:course table:table] autorelease];
        if (!editor) return NO;
        [nav pushViewController:editor animated:NO];
        return YES;
    }

    NSString *txt = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
    if (txt.length == 0) return NO;
    SLImportViewController *imp = [[[SLImportViewController alloc] init] autorelease];
    if (!imp) return NO;
    [nav pushViewController:imp animated:YES];
    [imp importExternalText:txt];
    return YES;
}

// Returns the single path token of a `sleepy:` URL, or nil when the URL is not
// a sleepy deep link or carries no token at all (`sleepy://`).
// Handles both `sleepy://add-course` (host) and `sleepy:add-course`
// (no authority, token lives in resourceSpecifier), plus an extra leading-slash
// tolerant path fallback.
- (NSString *)slSleepyDeepLinkTokenForURL:(NSURL *)url {
    if (!url) return nil;
    NSString *scheme = url.scheme;
    if (scheme.length == 0) return nil;
    if ([scheme caseInsensitiveCompare:@"sleepy"] != NSOrderedSame) return nil;

    NSString *host = url.host;
    NSString *path = url.path;
    while (path.length > 0 && [path hasPrefix:@"/"]) path = [path substringFromIndex:1];

    // `sleepy://tab/0` arrives as host=@"tab", path=@"/0"; `sleepy://open/import`
    // arrives as host=@"open", path=@"/import". Return host and path together so
    // the prefix checks below can see the full token.
    if (host.length > 0) {
        if (path.length > 0) return [NSString stringWithFormat:@"%@/%@", host, path];
        return host;
    }
    if (path.length > 0) return path;

    NSString *spec = url.resourceSpecifier;
    while (spec.length > 0 && [spec hasPrefix:@"/"]) spec = [spec substringFromIndex:1];
    if (spec.length > 0) {
        NSRange slash = [spec rangeOfString:@"/"];
        if (slash.location != NSNotFound) spec = [spec substringToIndex:slash.location];
        if (spec.length > 0) return spec;
    }
    return nil;
}

// Returns the 管理 tab's navigation controller, already reset to its manage
// root page, or nil when the tab structure is not (yet) usable.
- (UINavigationController *)slManageNavigationController {
    SLPillTabBarController *tabs = self.tabBarController;
    if (!tabs) return nil;
    NSArray *vcs = tabs.viewControllers;
    if (vcs.count <= 2) return nil;
    id third = vcs[2];
    if (![third isKindOfClass:[UINavigationController class]]) return nil;
    UINavigationController *nav = (UINavigationController *)third;

    // Select the 管理 tab; SLPillTabBarController pops it back to its root so
    // the bottom bar is guaranteed visible on the root page.
    tabs.selectedIndex = 2;

    UIViewController *root = nav.viewControllers.count > 0 ? [nav.viewControllers objectAtIndex:0] : nil;
    if (![root isKindOfClass:[SLManagePageViewController class]]) {
        [nav popToRootViewControllerAnimated:NO];
        root = nav.viewControllers.count > 0 ? [nav.viewControllers objectAtIndex:0] : nil;
        if (![root isKindOfClass:[SLManagePageViewController class]]) return nil;
    }
    if (nav.viewControllers.count > 1) [nav popToRootViewControllerAnimated:NO];
    return nav;
}

@end
