#import <UIKit/UIKit.h>
#import "SLThemeTableViewController.h"
#import "SLModels.h"

@interface SLAllTablesViewController : SLThemeTableViewController
@end

@interface SLTableEditViewController : SLThemeTableViewController
- (instancetype)initWithTable:(SLTimeTable *)table;
@end

@interface SLPeriodTablesViewController : SLThemeTableViewController
@end

@interface SLPeriodTableEditViewController : SLThemeTableViewController
- (instancetype)initWithPeriodTable:(SLPeriodTable *)pt;
@end

@interface SLCourseListViewController : SLThemeTableViewController
@end
