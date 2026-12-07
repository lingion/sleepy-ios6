#import <Foundation/Foundation.h>

extern const NSInteger SLUndoDefaultMaxDepth;

@interface SLUndoManager : NSObject
+ (instancetype)shared;
- (BOOL)canUndo;
- (void)applyMaxDepth:(NSInteger)maxDepth;
- (BOOL)canRedo;
- (void)recordSnapshotForTableId:(long long)tableId;
- (BOOL)undoForTableId:(long long)tableId;
- (BOOL)redoForTableId:(long long)tableId;
@end
