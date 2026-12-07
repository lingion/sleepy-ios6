#import <Foundation/Foundation.h>
#import "SLModels.h"

typedef void (^SLCalendarSyncBlock)(BOOL success, NSInteger count, NSError *error);

@interface SLSystemCalendarManager : NSObject
+ (void)syncTable:(SLTimeTable *)table completion:(SLCalendarSyncBlock)completion;
+ (void)removeSyncedEventsForTable:(SLTimeTable *)table completion:(SLCalendarSyncBlock)completion;
@end
