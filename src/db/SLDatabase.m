#import "SLDatabase.h"
#import "SLDateUtils.h"
#import "SLHolidayManager.h"
#import <sqlite3.h>

@interface SLDatabase () {
    sqlite3 *_db;
    dispatch_queue_t _queue;
    BOOL _initializing;
}
@end

@implementation SLDatabase

+ (instancetype)shared {
    static SLDatabase *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
        NSString *path = [[paths firstObject] stringByAppendingPathComponent:@"sleepy.db"];
        inst = [[SLDatabase alloc] initWithPath:path];
    });
    return inst;
}

- (instancetype)initWithPath:(NSString *)path {
    self = [super init];
    if (self) {
        _queue = dispatch_queue_create("com.lingion.sleepy.ios6.db", DISPATCH_QUEUE_SERIAL);
        if (sqlite3_open([path UTF8String], &_db) != SQLITE_OK) {
            NSLog(@"Sleepy SQLite open failed: %@", path);
            if (_db) { sqlite3_close(_db); _db = NULL; }
        } else {
            [self migrate];
            [self ensureDefaultTableExists];
        }
    }
    return self;
}

- (void)dealloc {
    if (_db) { sqlite3_close(_db); _db = NULL; }
    if (_queue) { dispatch_release(_queue); _queue = NULL; }
    [super dealloc];
}

- (void)execSQL:(const char *)sql {
    char *err = NULL;
    if (sqlite3_exec(_db, sql, NULL, NULL, &err) != SQLITE_OK) {
        NSLog(@"Sleepy SQLite err: %s", err ? err : "unknown");
        if (err) sqlite3_free(err);
    }
}

- (void)migrate {
    [self execSQL:"PRAGMA foreign_keys = ON;"];
    [self execSQL:
        "CREATE TABLE IF NOT EXISTS period_tables ("
        "id INTEGER PRIMARY KEY AUTOINCREMENT,"
        "name TEXT NOT NULL,"
        "nodesPerDay INTEGER NOT NULL DEFAULT 12,"
        "timeJson TEXT NOT NULL,"
        "smartConfigJson TEXT NOT NULL DEFAULT '',"
        "isDefault INTEGER NOT NULL DEFAULT 0,"
        "createdAt INTEGER NOT NULL"
        ");"
    ];
    [self execSQL:
        "CREATE TABLE IF NOT EXISTS time_tables ("
        "id INTEGER PRIMARY KEY AUTOINCREMENT,"
        "name TEXT NOT NULL,"
        "startDate TEXT NOT NULL,"
        "maxWeek INTEGER NOT NULL DEFAULT 20,"
        "nodesPerDay INTEGER NOT NULL DEFAULT 12,"
        "timeJson TEXT NOT NULL,"
        "color TEXT NOT NULL DEFAULT '#FF6750A4',"
        "isDefault INTEGER NOT NULL DEFAULT 0,"
        "smartConfigJson TEXT NOT NULL DEFAULT '',"
        "createdAt INTEGER NOT NULL,"
        "periodTableId INTEGER NOT NULL DEFAULT 0,"
        "preBindSnapshotJson TEXT NOT NULL DEFAULT '',"
        "reminderEnabled INTEGER NOT NULL DEFAULT 1"
        ");"
    ];
    [self execSQL:
        "CREATE TABLE IF NOT EXISTS courses ("
        "id INTEGER PRIMARY KEY AUTOINCREMENT,"
        "groupId TEXT NOT NULL,"
        "tableId INTEGER NOT NULL REFERENCES time_tables(id) ON DELETE CASCADE,"
        "courseName TEXT NOT NULL,"
        "teacher TEXT NOT NULL DEFAULT '',"
        "room TEXT NOT NULL DEFAULT '',"
        "note TEXT NOT NULL DEFAULT '',"
        "day INTEGER NOT NULL,"
        "startNode INTEGER NOT NULL,"
        "step INTEGER NOT NULL,"
        "startWeek INTEGER NOT NULL,"
        "endWeek INTEGER NOT NULL,"
        "type INTEGER NOT NULL DEFAULT 0,"
        "color TEXT NOT NULL DEFAULT '#FF6750A4',"
        "colorMode INTEGER NOT NULL DEFAULT 0,"
        "isIrregularNode INTEGER NOT NULL DEFAULT 0,"
        "isIrregularTime INTEGER NOT NULL DEFAULT 0,"
        "ownTime INTEGER NOT NULL DEFAULT 0,"
        "startTime TEXT NOT NULL DEFAULT '',"
        "endTime TEXT NOT NULL DEFAULT '',"
        "alias TEXT NOT NULL DEFAULT '',"
        "credit REAL NOT NULL DEFAULT 0,"
        "level INTEGER NOT NULL DEFAULT 0,"
        "fixedDate TEXT,"
        "selectedWeeks TEXT NOT NULL DEFAULT ''"
        ");"
    ];
    [self execSQL:"CREATE INDEX IF NOT EXISTS idx_courses_table ON courses(tableId);"];
    [self execSQL:
        "CREATE TABLE IF NOT EXISTS calendar_import_records ("
        "id INTEGER PRIMARY KEY AUTOINCREMENT,"
        "tableId INTEGER NOT NULL REFERENCES time_tables(id) ON DELETE CASCADE,"
        "calendarId TEXT NOT NULL,"
        "eventId TEXT NOT NULL,"
        "courseGroupId TEXT NOT NULL DEFAULT ''"
        ");"
    ];
}

- (void)ensureDefaultTableExists {
    _initializing = YES;
    if ([self allPeriodTables].count == 0) {
        SLPeriodTable *pt = [[[SLPeriodTable alloc] init] autorelease];
        pt.isDefault = YES;
        [self savePeriodTable:pt];
    }
    if ([self allTimeTables].count == 0) {
        SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
        t.isDefault = YES;
        [self saveTimeTable:t];
    }
    _initializing = NO;
}

static NSString *slColText(sqlite3_stmt *s, int c) {
    const unsigned char *t = sqlite3_column_text(s, c);
    return t ? [NSString stringWithUTF8String:(const char *)t] : @"";
}

#pragma mark - TimeTables

- (SLTimeTable *)tableFromStmt:(sqlite3_stmt *)s {
    SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
    t.tableId = sqlite3_column_int64(s, 0);
    t.name = slColText(s, 1);
    t.startDate = slColText(s, 2);
    t.maxWeek = sqlite3_column_int(s, 3);
    t.nodesPerDay = sqlite3_column_int(s, 4);
    t.timeJson = slColText(s, 5);
    t.color = slColText(s, 6);
    t.isDefault = sqlite3_column_int(s, 7) != 0;
    t.smartConfigJson = slColText(s, 8);
    t.createdAt = sqlite3_column_int64(s, 9);
    t.periodTableId = sqlite3_column_int64(s, 10);
    t.preBindSnapshotJson = slColText(s, 11);
    t.reminderEnabled = sqlite3_column_int(s, 12) != 0;
    return t;
}

- (NSArray *)allTimeTables {
    __block NSMutableArray *list = nil;
    dispatch_block_t work = ^{
        list = [[NSMutableArray alloc] init];
        sqlite3_stmt *s = NULL;
        // Android 的「所有课表」/「查看全部」列表固定 ORDER BY createdAt DESC。
        const char *sql = "SELECT id,name,startDate,maxWeek,nodesPerDay,timeJson,color,isDefault,smartConfigJson,createdAt,periodTableId,preBindSnapshotJson,reminderEnabled FROM time_tables ORDER BY createdAt DESC, id DESC;";
        if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
            while (sqlite3_step(s) == SQLITE_ROW) {
                [list addObject:[self tableFromStmt:s]];
            }
            sqlite3_finalize(s);
        }
    };
    if (_initializing) work(); else dispatch_sync(_queue, work);
    return [list autorelease];
}

- (SLTimeTable *)defaultTimeTable {
    NSArray *all = [self allTimeTables];
    for (SLTimeTable *t in all) {
        if (t.isDefault) return [self hydratedTimeTableWithId:t.tableId];
    }
    SLTimeTable *first = [all firstObject];
    return first ? [self hydratedTimeTableWithId:first.tableId] : nil;
}

- (SLTimeTable *)timeTableWithId:(long long)tableId {
    __block SLTimeTable *res = nil;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        const char *sql = "SELECT id,name,startDate,maxWeek,nodesPerDay,timeJson,color,isDefault,smartConfigJson,createdAt,periodTableId,preBindSnapshotJson,reminderEnabled FROM time_tables WHERE id=?;";
        if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, tableId);
            if (sqlite3_step(s) == SQLITE_ROW) res = [[self tableFromStmt:s] retain];
            sqlite3_finalize(s);
        }
    });
    return [res autorelease];
}

- (SLTimeTable *)hydratedTimeTableWithId:(long long)tableId {
    SLTimeTable *t = [self timeTableWithId:tableId];
    if (!t) return nil;
    if (t.periodTableId > 0) {
        SLPeriodTable *pt = [self periodTableWithId:t.periodTableId];
        return [t hydratedWithPeriodTable:pt];
    }
    return t;
}

- (long long)saveTimeTable:(SLTimeTable *)t {
    __block long long rowId = t.tableId;
    dispatch_block_t work = ^{
        sqlite3_stmt *s = NULL;
        if (t.tableId > 0) {
            const char *sql = "UPDATE time_tables SET name=?,startDate=?,maxWeek=?,nodesPerDay=?,timeJson=?,color=?,isDefault=?,smartConfigJson=?,periodTableId=?,preBindSnapshotJson=?,reminderEnabled=? WHERE id=?;";
            if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
                sqlite3_bind_text(s, 1, [t.name UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_text(s, 2, [t.startDate UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 3, (int)MAX(1, t.maxWeek));
                sqlite3_bind_int(s, 4, (int)MAX(1, t.nodesPerDay));
                sqlite3_bind_text(s, 5, [t.timeJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_text(s, 6, [t.color UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 7, t.isDefault ? 1 : 0);
                sqlite3_bind_text(s, 8, [t.smartConfigJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int64(s, 9, t.periodTableId);
                sqlite3_bind_text(s, 10, [t.preBindSnapshotJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 11, t.reminderEnabled ? 1 : 0);
                sqlite3_bind_int64(s, 12, t.tableId);
                sqlite3_step(s);
                sqlite3_finalize(s);
            }
        } else {
            const char *sql = "INSERT INTO time_tables (name,startDate,maxWeek,nodesPerDay,timeJson,color,isDefault,smartConfigJson,createdAt,periodTableId,preBindSnapshotJson,reminderEnabled) VALUES (?,?,?,?,?,?,?,?,?,?,?,?);";
            if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
                sqlite3_bind_text(s, 1, [t.name UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_text(s, 2, [t.startDate UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 3, (int)MAX(1, t.maxWeek));
                sqlite3_bind_int(s, 4, (int)MAX(1, t.nodesPerDay));
                sqlite3_bind_text(s, 5, [t.timeJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_text(s, 6, [t.color UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 7, t.isDefault ? 1 : 0);
                sqlite3_bind_text(s, 8, [t.smartConfigJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int64(s, 9, t.createdAt);
                sqlite3_bind_int64(s, 10, t.periodTableId);
                sqlite3_bind_text(s, 11, [t.preBindSnapshotJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 12, t.reminderEnabled ? 1 : 0);
                if (sqlite3_step(s) == SQLITE_DONE) {
                    rowId = sqlite3_last_insert_rowid(_db);
                    t.tableId = rowId;
                }
                sqlite3_finalize(s);
            }
        }
    };
    if (_initializing) work(); else dispatch_sync(_queue, work);
    return rowId;
}

- (BOOL)setDefaultTimeTableId:(long long)tableId {
    dispatch_sync(_queue, ^{
        [self execSQL:"UPDATE time_tables SET isDefault = 0;"];
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "UPDATE time_tables SET isDefault = 1 WHERE id = ?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, tableId);
            sqlite3_step(s);
            sqlite3_finalize(s);
        }
    });
    return YES;
}

- (BOOL)deleteTimeTableWithId:(long long)tableId {
    if ([self allTimeTables].count <= 1) return NO;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "DELETE FROM time_tables WHERE id = ?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, tableId);
            sqlite3_step(s);
            sqlite3_finalize(s);
        }
    });
    if (![self defaultTimeTable].isDefault) {
        SLTimeTable *first = [[self allTimeTables] firstObject];
        if (first) [self setDefaultTimeTableId:first.tableId];
    }
    return YES;
}

#pragma mark - PeriodTables

- (SLPeriodTable *)periodTableFromStmt:(sqlite3_stmt *)s {
    SLPeriodTable *pt = [[[SLPeriodTable alloc] init] autorelease];
    pt.periodTableId = sqlite3_column_int64(s, 0);
    pt.name = slColText(s, 1);
    pt.nodesPerDay = sqlite3_column_int(s, 2);
    pt.timeJson = slColText(s, 3);
    pt.smartConfigJson = slColText(s, 4);
    pt.isDefault = sqlite3_column_int(s, 5) != 0;
    pt.createdAt = sqlite3_column_int64(s, 6);
    return pt;
}

- (NSArray *)allPeriodTables {
    __block NSMutableArray *list = nil;
    dispatch_block_t work = ^{
        list = [[NSMutableArray alloc] init];
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "SELECT id,name,nodesPerDay,timeJson,smartConfigJson,isDefault,createdAt FROM period_tables ORDER BY isDefault DESC, id ASC;", -1, &s, NULL) == SQLITE_OK) {
            while (sqlite3_step(s) == SQLITE_ROW) [list addObject:[self periodTableFromStmt:s]];
            sqlite3_finalize(s);
        }
    };
    if (_initializing) work(); else dispatch_sync(_queue, work);
    return [list autorelease];
}

- (SLPeriodTable *)periodTableWithId:(long long)periodTableId {
    __block SLPeriodTable *res = nil;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "SELECT id,name,nodesPerDay,timeJson,smartConfigJson,isDefault,createdAt FROM period_tables WHERE id=?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, periodTableId);
            if (sqlite3_step(s) == SQLITE_ROW) res = [[self periodTableFromStmt:s] retain];
            sqlite3_finalize(s);
        }
    });
    return [res autorelease];
}

- (long long)savePeriodTable:(SLPeriodTable *)pt {
    __block long long rowId = pt.periodTableId;
    dispatch_block_t work = ^{
        sqlite3_stmt *s = NULL;
        if (pt.periodTableId > 0) {
            const char *sql = "UPDATE period_tables SET name=?,nodesPerDay=?,timeJson=?,smartConfigJson=?,isDefault=? WHERE id=?;";
            if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
                sqlite3_bind_text(s, 1, [pt.name UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 2, (int)pt.nodesPerDay);
                sqlite3_bind_text(s, 3, [pt.timeJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_text(s, 4, [pt.smartConfigJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 5, pt.isDefault ? 1 : 0);
                sqlite3_bind_int64(s, 6, pt.periodTableId);
                sqlite3_step(s);
                sqlite3_finalize(s);
            }
        } else {
            const char *sql = "INSERT INTO period_tables (name,nodesPerDay,timeJson,smartConfigJson,isDefault,createdAt) VALUES (?,?,?,?,?,?);";
            if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
                sqlite3_bind_text(s, 1, [pt.name UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 2, (int)pt.nodesPerDay);
                sqlite3_bind_text(s, 3, [pt.timeJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_text(s, 4, [pt.smartConfigJson UTF8String], -1, SQLITE_TRANSIENT);
                sqlite3_bind_int(s, 5, pt.isDefault ? 1 : 0);
                sqlite3_bind_int64(s, 6, pt.createdAt);
                if (sqlite3_step(s) == SQLITE_DONE) {
                    rowId = sqlite3_last_insert_rowid(_db);
                    pt.periodTableId = rowId;
                }
                sqlite3_finalize(s);
            }
        }
    };
    if (_initializing) work(); else dispatch_sync(_queue, work);
    return rowId;
}

- (BOOL)deletePeriodTableWithId:(long long)periodTableId {
    if ([self allPeriodTables].count <= 1) return NO;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "UPDATE time_tables SET periodTableId = 0 WHERE periodTableId = ?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, periodTableId);
            sqlite3_step(s);
            sqlite3_finalize(s);
        }
        if (sqlite3_prepare_v2(_db, "DELETE FROM period_tables WHERE id = ?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, periodTableId);
            sqlite3_step(s);
            sqlite3_finalize(s);
        }
    });
    return YES;
}

- (BOOL)bindTimeTableId:(long long)tableId toPeriodTableId:(long long)periodTableId {
    SLTimeTable *t = [self timeTableWithId:tableId];
    if (!t) return NO;
    t.periodTableId = periodTableId;
    [self saveTimeTable:t];
    return YES;
}

#pragma mark - Courses

- (SLCourse *)courseFromStmt:(sqlite3_stmt *)s {
    SLCourse *c = [[[SLCourse alloc] init] autorelease];
    c.courseId = sqlite3_column_int64(s, 0);
    c.groupId = slColText(s, 1);
    c.tableId = sqlite3_column_int64(s, 2);
    c.courseName = slColText(s, 3);
    c.teacher = slColText(s, 4);
    c.room = slColText(s, 5);
    c.note = slColText(s, 6);
    c.day = sqlite3_column_int(s, 7);
    c.startNode = sqlite3_column_int(s, 8);
    c.step = sqlite3_column_int(s, 9);
    c.startWeek = sqlite3_column_int(s, 10);
    c.endWeek = sqlite3_column_int(s, 11);
    c.type = (SLCourseWeekType)sqlite3_column_int(s, 12);
    c.color = slColText(s, 13);
    c.colorMode = (SLCourseColorMode)sqlite3_column_int(s, 14);
    c.isIrregularNode = sqlite3_column_int(s, 15) != 0;
    c.isIrregularTime = sqlite3_column_int(s, 16) != 0;
    c.ownTime = sqlite3_column_int(s, 17) != 0;
    c.startTime = slColText(s, 18);
    c.endTime = slColText(s, 19);
    c.alias = slColText(s, 20);
    c.credit = sqlite3_column_double(s, 21);
    c.level = sqlite3_column_int(s, 22);
    const unsigned char *fd = sqlite3_column_text(s, 23);
    c.fixedDate = fd ? [NSString stringWithUTF8String:(const char *)fd] : nil;
    c.selectedWeeks = slColText(s, 24);
    return c;
}

- (NSArray *)coursesForTableId:(long long)tableId {
    __block NSMutableArray *list = nil;
    dispatch_sync(_queue, ^{
        list = [[NSMutableArray alloc] init];
        sqlite3_stmt *s = NULL;
        const char *sql = "SELECT id,groupId,tableId,courseName,teacher,room,note,day,startNode,step,startWeek,endWeek,type,color,colorMode,isIrregularNode,isIrregularTime,ownTime,startTime,endTime,alias,credit,level,fixedDate,selectedWeeks FROM courses WHERE tableId=? ORDER BY day ASC, startNode ASC, id ASC;";
        if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, tableId);
            while (sqlite3_step(s) == SQLITE_ROW) [list addObject:[self courseFromStmt:s]];
            sqlite3_finalize(s);
        }
    });
    return [list autorelease];
}

- (NSArray *)coursesForTableId:(long long)tableId week:(NSInteger)week startDate:(NSString *)startDate {
    NSArray *all = [self coursesForTableId:tableId];
    NSDate *weekMon = [SLDateUtils dateForWeek:week dayOfWeek:1 startDate:startDate];
    NSDate *weekSun = [SLDateUtils dateForWeek:week dayOfWeek:7 startDate:startDate];
    NSString *monStr = [SLDateUtils formatDate:weekMon];
    NSString *sunStr = [SLDateUtils formatDate:weekSun];

    NSMutableArray *out = [NSMutableArray array];
    for (SLCourse *c in all) {
        if (c.fixedDate.length > 0) {
            if (monStr.length > 0 && [c.fixedDate compare:monStr] != NSOrderedAscending && [c.fixedDate compare:sunStr] != NSOrderedDescending) {
                [out addObject:c];
            }
        } else if ([c matchesWeek:week]) {
            [out addObject:c];
        }
    }
    return out;
}

- (NSArray *)coursesForTableId:(long long)tableId date:(NSDate *)date startDate:(NSString *)startDate {
    NSString *dateStr = [SLDateUtils formatDate:date];
    NSDate *courseDate = [SLHolidayManager courseDateForDate:date] ?: [SLDateUtils parseDate:dateStr];
    if (!courseDate) return @[];
    NSInteger dow = [SLDateUtils dayOfWeekForDate:courseDate];
    SLTimeTable *t = [self timeTableWithId:tableId];
    SLSemesterStatus st = [SLDateUtils semesterStatusForStartDate:startDate maxWeek:(t ? t.maxWeek : 20) today:courseDate];
    NSInteger week = [SLDateUtils currentWeekForStartDate:startDate today:courseDate];

    NSArray *all = [self coursesForTableId:tableId];
    NSMutableArray *out = [NSMutableArray array];
    for (SLCourse *c in all) {
        if (c.fixedDate.length > 0) {
            if ([c.fixedDate isEqualToString:dateStr]) [out addObject:c];
        } else if (st == SLSemesterStatusInRange && c.day == dow && [c matchesWeek:week]) {
            [out addObject:c];
        }
    }
    return out;
}

- (NSArray *)conflictingCoursesForCandidate:(SLCourse *)candidate {
    NSArray *all = [self coursesForTableId:candidate.tableId];
    NSMutableArray *conflicts = [NSMutableArray array];
    NSInteger candEnd = candidate.startNode + MAX(1, candidate.step) - 1;
    for (SLCourse *c in all) {
        if (candidate.courseId > 0 && c.courseId == candidate.courseId) continue;
        if (c.day != candidate.day) continue;
        NSInteger cEnd = c.startNode + MAX(1, c.step) - 1;
        if (c.startNode <= candEnd && cEnd >= candidate.startNode) {
            // Check week overlap
            BOOL overlap = NO;
            for (NSInteger w = MAX(c.startWeek, candidate.startWeek); w <= MIN(c.endWeek, candidate.endWeek); w++) {
                if ([c matchesWeek:w] && [candidate matchesWeek:w]) {
                    overlap = YES;
                    break;
                }
            }
            if (overlap) [conflicts addObject:c];
        }
    }
    return conflicts;
}

- (long long)saveCourse:(SLCourse *)c {
    if (c.groupId.length == 0) {
        c.groupId = c.courseName.length > 0 ? c.courseName : [[NSUUID UUID] UUIDString];
    }
    __block long long rowId = c.courseId;
    dispatch_sync(_queue, ^{
        [self saveCourseLocked:c outRowId:&rowId];
    });
    return rowId;
}

- (void)saveCourseLocked:(SLCourse *)c outRowId:(long long *)outRowId {
    sqlite3_stmt *s = NULL;
    if (c.courseId > 0) {
        const char *sql = "UPDATE courses SET groupId=?,tableId=?,courseName=?,teacher=?,room=?,note=?,day=?,startNode=?,step=?,startWeek=?,endWeek=?,type=?,color=?,colorMode=?,isIrregularNode=?,isIrregularTime=?,ownTime=?,startTime=?,endTime=?,alias=?,credit=?,level=?,fixedDate=?,selectedWeeks=? WHERE id=?;";
        if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_text(s, 1, [c.groupId UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_int64(s, 2, c.tableId);
            sqlite3_bind_text(s, 3, [c.courseName UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 4, [c.teacher UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 5, [c.room UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 6, [c.note UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_int(s, 7, (int)c.day);
            sqlite3_bind_int(s, 8, (int)c.startNode);
            sqlite3_bind_int(s, 9, (int)c.step);
            sqlite3_bind_int(s, 10, (int)c.startWeek);
            sqlite3_bind_int(s, 11, (int)c.endWeek);
            sqlite3_bind_int(s, 12, (int)c.type);
            sqlite3_bind_text(s, 13, [c.color UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_int(s, 14, (int)c.colorMode);
            sqlite3_bind_int(s, 15, c.isIrregularNode ? 1 : 0);
            sqlite3_bind_int(s, 16, c.isIrregularTime ? 1 : 0);
            sqlite3_bind_int(s, 17, c.ownTime ? 1 : 0);
            sqlite3_bind_text(s, 18, [c.startTime UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 19, [c.endTime UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 20, [c.alias UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_double(s, 21, c.credit);
            sqlite3_bind_int(s, 22, (int)c.level);
            if (c.fixedDate.length > 0) sqlite3_bind_text(s, 23, [c.fixedDate UTF8String], -1, SQLITE_TRANSIENT);
            else sqlite3_bind_null(s, 23);
            sqlite3_bind_text(s, 24, [c.selectedWeeks UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_int64(s, 25, c.courseId);
            sqlite3_step(s);
            sqlite3_finalize(s);
        }
    } else {
        const char *sql = "INSERT INTO courses (groupId,tableId,courseName,teacher,room,note,day,startNode,step,startWeek,endWeek,type,color,colorMode,isIrregularNode,isIrregularTime,ownTime,startTime,endTime,alias,credit,level,fixedDate,selectedWeeks) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);";
        if (sqlite3_prepare_v2(_db, sql, -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_text(s, 1, [c.groupId UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_int64(s, 2, c.tableId);
            sqlite3_bind_text(s, 3, [c.courseName UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 4, [c.teacher UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 5, [c.room UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 6, [c.note UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_int(s, 7, (int)c.day);
            sqlite3_bind_int(s, 8, (int)c.startNode);
            sqlite3_bind_int(s, 9, (int)c.step);
            sqlite3_bind_int(s, 10, (int)c.startWeek);
            sqlite3_bind_int(s, 11, (int)c.endWeek);
            sqlite3_bind_int(s, 12, (int)c.type);
            sqlite3_bind_text(s, 13, [c.color UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_int(s, 14, (int)c.colorMode);
            sqlite3_bind_int(s, 15, c.isIrregularNode ? 1 : 0);
            sqlite3_bind_int(s, 16, c.isIrregularTime ? 1 : 0);
            sqlite3_bind_int(s, 17, c.ownTime ? 1 : 0);
            sqlite3_bind_text(s, 18, [c.startTime UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 19, [c.endTime UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 20, [c.alias UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_double(s, 21, c.credit);
            sqlite3_bind_int(s, 22, (int)c.level);
            if (c.fixedDate.length > 0) sqlite3_bind_text(s, 23, [c.fixedDate UTF8String], -1, SQLITE_TRANSIENT);
            else sqlite3_bind_null(s, 23);
            sqlite3_bind_text(s, 24, [c.selectedWeeks UTF8String], -1, SQLITE_TRANSIENT);
            if (sqlite3_step(s) == SQLITE_DONE) {
                long long rid = sqlite3_last_insert_rowid(_db);
                c.courseId = rid;
                if (outRowId) *outRowId = rid;
            }
            sqlite3_finalize(s);
        }
    }
}

- (void)saveCourses:(NSArray *)courses replacingTableId:(long long)tableId {
    dispatch_sync(_queue, ^{
        [self execSQL:"BEGIN TRANSACTION;"];
        sqlite3_stmt *del = NULL;
        if (sqlite3_prepare_v2(_db, "DELETE FROM courses WHERE tableId = ?;", -1, &del, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(del, 1, tableId);
            sqlite3_step(del);
            sqlite3_finalize(del);
        }
        for (SLCourse *c in courses) {
            c.tableId = tableId;
            c.courseId = 0;
            if (c.groupId.length == 0) c.groupId = c.courseName;
            [self saveCourseLocked:c outRowId:NULL];
        }
        [self execSQL:"COMMIT;"];
    });
}

- (BOOL)deleteCourseWithId:(long long)courseId {
    __block BOOL ok = NO;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "DELETE FROM courses WHERE id = ?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, courseId);
            ok = (sqlite3_step(s) == SQLITE_DONE);
            sqlite3_finalize(s);
        }
    });
    return ok;
}

- (BOOL)deleteCoursesWithGroupId:(NSString *)groupId inTableId:(long long)tableId {
    __block BOOL ok = NO;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "DELETE FROM courses WHERE tableId = ? AND groupId = ?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, tableId);
            sqlite3_bind_text(s, 2, [groupId UTF8String], -1, SQLITE_TRANSIENT);
            ok = (sqlite3_step(s) == SQLITE_DONE);
            sqlite3_finalize(s);
        }
    });
    return ok;
}

- (BOOL)deleteAllCoursesInTableId:(long long)tableId {
    __block BOOL ok = NO;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "DELETE FROM courses WHERE tableId = ?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, tableId);
            ok = (sqlite3_step(s) == SQLITE_DONE);
            sqlite3_finalize(s);
        }
    });
    return ok;
}

#pragma mark - Calendar Records

- (NSArray *)calendarRecordsForTableId:(long long)tableId {
    __block NSMutableArray *list = nil;
    dispatch_sync(_queue, ^{
        list = [[NSMutableArray alloc] init];
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "SELECT id,tableId,calendarId,eventId,courseGroupId FROM calendar_import_records WHERE tableId=?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, tableId);
            while (sqlite3_step(s) == SQLITE_ROW) {
                SLCalendarImportRecord *r = [[[SLCalendarImportRecord alloc] init] autorelease];
                r.recordId = sqlite3_column_int64(s, 0);
                r.tableId = sqlite3_column_int64(s, 1);
                r.calendarId = slColText(s, 2);
                r.eventId = slColText(s, 3);
                r.courseGroupId = slColText(s, 4);
                [list addObject:r];
            }
            sqlite3_finalize(s);
        }
    });
    return [list autorelease];
}

- (long long)saveCalendarRecord:(SLCalendarImportRecord *)rec {
    __block long long rid = 0;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "INSERT INTO calendar_import_records (tableId,calendarId,eventId,courseGroupId) VALUES (?,?,?,?);", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, rec.tableId);
            sqlite3_bind_text(s, 2, [rec.calendarId UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 3, [rec.eventId UTF8String], -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(s, 4, [rec.courseGroupId UTF8String], -1, SQLITE_TRANSIENT);
            if (sqlite3_step(s) == SQLITE_DONE) {
                rid = sqlite3_last_insert_rowid(_db);
                rec.recordId = rid;
            }
            sqlite3_finalize(s);
        }
    });
    return rid;
}

- (BOOL)deleteCalendarRecordsForTableId:(long long)tableId {
    __block BOOL ok = NO;
    dispatch_sync(_queue, ^{
        sqlite3_stmt *s = NULL;
        if (sqlite3_prepare_v2(_db, "DELETE FROM calendar_import_records WHERE tableId=?;", -1, &s, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(s, 1, tableId);
            ok = (sqlite3_step(s) == SQLITE_DONE);
            sqlite3_finalize(s);
        }
    });
    return ok;
}

@end
