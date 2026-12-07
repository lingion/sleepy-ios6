#import <Foundation/Foundation.h>
#import "SLModels.h"

@interface SLConflictCluster : NSObject
@property (nonatomic, assign) NSInteger day;
@property (nonatomic, assign) NSInteger startNode;
@property (nonatomic, assign) NSInteger endNode;
@property (nonatomic, retain) NSArray *courses; // NSArray<SLCourse *>
@end

@interface SLConflictLayoutEngine : NSObject
+ (NSArray *)clustersForCourses:(NSArray *)courses;
+ (NSArray *)laneRowsForCourses:(NSArray *)courses timeJson:(NSString *)timeJson;
+ (NSArray *)chainGroupsForCluster:(NSArray *)courses;
@end
