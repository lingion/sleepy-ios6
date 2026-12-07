#import <UIKit/UIKit.h>

@interface SLNotificationScheduler : NSObject
+ (void)rescheduleAll;
+ (void)cancelAll;
+ (void)sendTestNotification;
@end
