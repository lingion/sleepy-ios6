#import <UIKit/UIKit.h>
#import "SLThemeTableViewController.h"

@interface SLImportViewController : UIViewController
- (void)importExternalText:(NSString *)text;
@end

@interface SLExportViewController : UIViewController
@end

@interface SLWebDAVViewController : SLThemeTableViewController
@end
