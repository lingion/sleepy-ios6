#import "SLUndoManager.h"
#import "SLAppPrefs.h"
#import "SLDatabase.h"

const NSInteger SLUndoDefaultMaxDepth = 5;

@interface SLUndoManager ()
@property (nonatomic, retain) NSMutableArray *undoStack;
@property (nonatomic, retain) NSMutableArray *redoStack;
@property (nonatomic, assign) NSInteger maxDepth;
@end

@implementation SLUndoManager

+ (instancetype)shared {
    static SLUndoManager *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[SLUndoManager alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _undoStack = [[NSMutableArray alloc] init];
        _redoStack = [[NSMutableArray alloc] init];
        _maxDepth = SLUndoDefaultMaxDepth;
    }
    return self;
}

- (void)dealloc {
    [_undoStack release];
    [_redoStack release];
    [super dealloc];
}

- (NSArray *)cloneCourses:(NSArray *)src {
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:src.count];
    for (SLCourse *c in src) [arr addObject:[[c copy] autorelease]];
    return arr;
}

- (BOOL)canUndo { return self.undoStack.count > 0; }
- (BOOL)canRedo { return self.redoStack.count > 0; }

- (void)applyMaxDepth:(NSInteger)maxDepth {
    self.maxDepth = maxDepth;
    if (maxDepth == 0) {
        [self.undoStack removeAllObjects];
        [self.redoStack removeAllObjects];
    } else if (maxDepth > 0) {
        [self trimStack:self.undoStack];
        [self trimStack:self.redoStack];
    }
}

- (void)trimStack:(NSMutableArray *)stack {
    while (self.maxDepth > 0 && stack.count > (NSUInteger)self.maxDepth) {
        [stack removeObjectAtIndex:0];
    }
}

- (void)recordSnapshotForTableId:(long long)tableId {
    if (self.maxDepth == 0) return;
    NSArray *snap = [self cloneCourses:[[SLDatabase shared] coursesForTableId:tableId]];
    [self.undoStack addObject:snap];
    [self trimStack:self.undoStack];
    [self.redoStack removeAllObjects];
}

- (BOOL)undoForTableId:(long long)tableId {
    if (self.undoStack.count == 0) return NO;
    NSArray *cur = [self cloneCourses:[[SLDatabase shared] coursesForTableId:tableId]];
    [self.redoStack addObject:cur];
    NSArray *prev = [[[self.undoStack lastObject] retain] autorelease];
    [self.undoStack removeLastObject];
    [[SLDatabase shared] saveCourses:prev replacingTableId:tableId];
    [self trimStack:self.redoStack];
    return YES;
}

- (BOOL)redoForTableId:(long long)tableId {
    if (self.redoStack.count == 0) return NO;
    NSArray *cur = [self cloneCourses:[[SLDatabase shared] coursesForTableId:tableId]];
    [self.undoStack addObject:cur];
    NSArray *next = [[[self.redoStack lastObject] retain] autorelease];
    [self.redoStack removeLastObject];
    [[SLDatabase shared] saveCourses:next replacingTableId:tableId];
    [self trimStack:self.undoStack];
    return YES;
}

@end
