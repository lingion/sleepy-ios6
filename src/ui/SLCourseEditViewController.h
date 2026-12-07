#import <UIKit/UIKit.h>
#import "SLThemeTableViewController.h"
#import "SLModels.h"

@interface SLCourseEditViewController : UIViewController
- (instancetype)initWithCourse:(SLCourse *)course table:(SLTimeTable *)table;
@end

@interface SLCourseDetailViewController : SLThemeTableViewController
- (instancetype)initWithCourse:(SLCourse *)course table:(SLTimeTable *)table;
@end
