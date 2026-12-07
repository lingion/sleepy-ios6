#import "SLWebDAVService.h"
#import "SLAppPrefs.h"
#import "SLDatabase.h"
#import "SLLocalize.h"

@implementation SLWebDAVRemoteBackup
- (void)dealloc {
    [_fileName release];
    [_modified release];
    [super dealloc];
}
@end

@interface SLWebDAVXMLParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, retain) NSMutableArray *entries;
@property (nonatomic, retain) NSMutableDictionary *current;
@property (nonatomic, retain) NSMutableString *textBuf;
@property (nonatomic, assign) BOOL inResponse;
@property (nonatomic, assign) BOOL inResourceType;
@end

@implementation SLWebDAVXMLParser
- (instancetype)init {
    self = [super init];
    if (self) {
        _entries = [[NSMutableArray alloc] init];
        _textBuf = [[NSMutableString alloc] init];
    }
    return self;
}
- (void)dealloc {
    [_entries release];
    [_current release];
    [_textBuf release];
    [super dealloc];
}
- (NSString *)localName:(NSString *)elementName {
    NSRange r = [elementName rangeOfString:@":"];
    return r.location != NSNotFound ? [elementName substringFromIndex:r.location + 1] : elementName;
}
- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName attributes:(NSDictionary *)attributeDict {
    NSString *local = [[self localName:elementName] lowercaseString];
    [self.textBuf setString:@""];
    if ([local isEqualToString:@"response"]) {
        self.inResponse = YES;
        self.current = [NSMutableDictionary dictionary];
    } else if (self.inResponse && [local isEqualToString:@"resourcetype"]) {
        self.inResourceType = YES;
    } else if (self.inResourceType && [local isEqualToString:@"collection"]) {
        self.current[@"isCollection"] = @YES;
    }
}
- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string {
    [self.textBuf appendString:string];
}
- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName {
    NSString *local = [[self localName:elementName] lowercaseString];
    if ([local isEqualToString:@"response"]) {
        if (self.current) [self.entries addObject:self.current];
        self.current = nil;
        self.inResponse = NO;
    } else if ([local isEqualToString:@"resourcetype"]) {
        self.inResourceType = NO;
    } else if (self.inResponse && self.current) {
        NSString *val = [self.textBuf stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([local isEqualToString:@"href"]) self.current[@"href"] = val;
        else if ([local isEqualToString:@"getcontentlength"]) self.current[@"size"] = @([val longLongValue]);
        else if ([local isEqualToString:@"getlastmodified"]) self.current[@"modified"] = val;
    }
}
@end

@implementation SLWebDAVService

+ (NSURL *)directoryURLWithServer:(NSString *)server directory:(NSString *)dir {
    NSString *s = [server stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([s hasSuffix:@"/"]) s = [s substringToIndex:s.length - 1];
    NSString *d = [dir stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/ \t\r\n"]];
    NSString *full = d.length > 0 ? [NSString stringWithFormat:@"%@/%@/", s, d] : [NSString stringWithFormat:@"%@/", s];
    return [NSURL URLWithString:full];
}

+ (NSMutableURLRequest *)requestWithMethod:(NSString *)method
                                       url:(NSURL *)url
                                  username:(NSString *)user
                                  password:(NSString *)pass
                                      body:(NSData *)body
                                     depth:(NSString *)depth {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = method;
    req.timeoutInterval = 25.0;
    if (body) req.HTTPBody = body;
    if (depth) [req setValue:depth forHTTPHeaderField:@"Depth"];
    if (user.length > 0 || pass.length > 0) {
        NSString *cred = [NSString stringWithFormat:@"%@:%@", user ?: @"", pass ?: @""];
        NSString *b64 = [[cred dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
        [req setValue:[NSString stringWithFormat:@"Basic %@", b64] forHTTPHeaderField:@"Authorization"];
    }
    return req;
}

+ (NSArray *)parseMultiStatusXML:(NSData *)xmlData targetDirectory:(NSString *)dir {
    if (!xmlData || xmlData.length == 0) return @[];
    SLWebDAVXMLParser *delegate = [[[SLWebDAVXMLParser alloc] init] autorelease];
    NSXMLParser *parser = [[[NSXMLParser alloc] initWithData:xmlData] autorelease];
    parser.delegate = delegate;
    [parser parse];

    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *entry in delegate.entries) {
        if ([entry[@"isCollection"] boolValue]) continue;
        NSString *href = entry[@"href"];
        if (!href || href.length == 0) continue;
        NSString *decoded = [href stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: href;
        NSString *name = [decoded lastPathComponent];
        if (!name || name.length == 0 || [name isEqualToString:@"/"]) continue;
        NSString *lower = [name lowercaseString];
        if (!([lower hasSuffix:@".sleepybackup"] || [lower hasSuffix:@".json"] || [lower hasSuffix:@".txt"] || [lower hasPrefix:@"sleepy"])) {
            continue;
        }
        if ([seen containsObject:name]) continue;
        [seen addObject:name];

        SLWebDAVRemoteBackup *b = [[[SLWebDAVRemoteBackup alloc] init] autorelease];
        b.fileName = name;
        b.sizeBytes = [entry[@"size"] longLongValue];
        b.modified = entry[@"modified"] ?: @"";
        [out addObject:b];
    }
    [out sortUsingComparator:^NSComparisonResult(SLWebDAVRemoteBackup *a, SLWebDAVRemoteBackup *b) {
        return [b.fileName compare:a.fileName];
    }];
    return out;
}

+ (void)testAndCreateDirectoryWithURL:(NSString *)serverURL
                            directory:(NSString *)directory
                             username:(NSString *)username
                             password:(NSString *)password
                           completion:(SLWebDAVBoolBlock)completion {
    NSURL *dirURL = [self directoryURLWithServer:serverURL directory:directory];
    if (!dirURL) {
        if (completion) completion(NO, [NSError errorWithDomain:@"SLWebDAV" code:-1 userInfo:@{NSLocalizedDescriptionKey: SLL(@"WebDAV 服务器地址无效")}]);
        return;
    }
    SLWebDAVBoolBlock cb = [[completion copy] autorelease];
    NSData *propBody = [@"<?xml version=\"1.0\" encoding=\"utf-8\"?><d:propfind xmlns:d=\"DAV:\"><d:prop><d:resourcetype/></d:prop></d:propfind>" dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableURLRequest *req = [self requestWithMethod:@"PROPFIND" url:dirURL username:username password:password body:propBody depth:@"0"];
    [req setValue:@"application/xml; charset=utf-8" forHTTPHeaderField:@"Content-Type"];

    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{ if (cb) cb(NO, error); });
            return;
        }
        if (code == 207) {
            dispatch_async(dispatch_get_main_queue(), ^{ if (cb) cb(YES, nil); });
            return;
        }
        if (code == 404) {
            NSMutableURLRequest *mk = [self requestWithMethod:@"MKCOL" url:dirURL username:username password:password body:nil depth:nil];
            [NSURLConnection sendAsynchronousRequest:mk queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *r2, NSData *d2, NSError *e2) {
                NSInteger c2 = [(NSHTTPURLResponse *)r2 statusCode];
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!e2 && (c2 == 201 || c2 == 200 || c2 == 405)) {
                        if (cb) cb(YES, nil);
                    } else {
                        NSError *err = e2 ?: [NSError errorWithDomain:@"SLWebDAV" code:c2 userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:SLL(@"创建目录失败 (HTTP %ld)"), (long)c2]}];
                        if (cb) cb(NO, err);
                    }
                });
            }];
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *msg = code == 401 ? SLL(@"认证失败，请检查用户名与密码") : [NSString stringWithFormat:SLL(@"连接失败 (HTTP %ld)"), (long)code];
            if (cb) cb(NO, [NSError errorWithDomain:@"SLWebDAV" code:code userInfo:@{NSLocalizedDescriptionKey: msg}]);
        });
    }];
}

+ (void)listBackupsWithCompletion:(SLWebDAVListBlock)completion {
    SLAppPrefs *p = [SLAppPrefs shared];
    NSURL *dirURL = [self directoryURLWithServer:p.webdavURL directory:p.webdavDirectory];
    if (!dirURL) {
        if (completion) completion(nil, [NSError errorWithDomain:@"SLWebDAV" code:-1 userInfo:@{NSLocalizedDescriptionKey: SLL(@"请先配置并测试 WebDAV")}]);
        return;
    }
    SLWebDAVListBlock cb = [[completion copy] autorelease];
    NSData *propBody = [@"<?xml version=\"1.0\" encoding=\"utf-8\"?><d:propfind xmlns:d=\"DAV:\"><d:prop><d:resourcetype/><d:getcontentlength/><d:getlastmodified/></d:prop></d:propfind>" dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableURLRequest *req = [self requestWithMethod:@"PROPFIND" url:dirURL username:p.webdavUser password:p.webdavPass body:propBody depth:@"1"];
    [req setValue:@"application/xml; charset=utf-8" forHTTPHeaderField:@"Content-Type"];

    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || code != 207) {
                NSError *err = error ?: [NSError errorWithDomain:@"SLWebDAV" code:code userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:SLL(@"列举备份失败 (HTTP %ld)"), (long)code]}];
                if (cb) cb(nil, err);
                return;
            }
            NSArray *list = [self parseMultiStatusXML:data targetDirectory:p.webdavDirectory];
            if (cb) cb(list, nil);
        });
    }];
}

+ (NSData *)buildFullBackupArchiveData {
    SLDatabase *db = [SLDatabase shared];
    NSArray *tables = [db allTimeTables];
    NSArray *pts = [db allPeriodTables];

    NSMutableArray *ptArr = [NSMutableArray array];
    for (SLPeriodTable *pt in pts) {
        [ptArr addObject:@{
            @"id": @(pt.periodTableId),
            @"name": pt.name ?: @"",
            @"nodesPerDay": @(pt.nodesPerDay),
            @"timeJson": pt.timeJson ?: @"",
            @"isDefault": @(pt.isDefault)
        }];
    }

    NSMutableArray *tblArr = [NSMutableArray array];
    NSMutableArray *crsArr = [NSMutableArray array];
    for (SLTimeTable *t in tables) {
        [tblArr addObject:@{
            @"id": @(t.tableId),
            @"name": t.name ?: @"",
            @"startDate": t.startDate ?: @"",
            @"maxWeek": @(t.maxWeek),
            @"nodesPerDay": @(t.nodesPerDay),
            @"timeJson": t.timeJson ?: @"",
            @"color": t.color ?: @"#FF6750A4",
            @"isDefault": @(t.isDefault),
            @"periodTableId": @(t.periodTableId),
            @"reminderEnabled": @(t.reminderEnabled)
        }];
        for (SLCourse *c in [db coursesForTableId:t.tableId]) {
            [crsArr addObject:@{
                @"tableId": @(c.tableId),
                @"groupId": c.groupId ?: @"",
                @"courseName": c.courseName ?: @"",
                @"teacher": c.teacher ?: @"",
                @"room": c.room ?: @"",
                @"note": c.note ?: @"",
                @"day": @(c.day),
                @"startNode": @(c.startNode),
                @"step": @(c.step),
                @"startWeek": @(c.startWeek),
                @"endWeek": @(c.endWeek),
                @"type": @(c.type),
                @"color": c.color ?: @"#FF6750A4",
                @"colorMode": @(c.colorMode),
                @"ownTime": @(c.ownTime),
                @"startTime": c.startTime ?: @"",
                @"endTime": c.endTime ?: @"",
                @"alias": c.alias ?: @"",
                @"selectedWeeks": c.selectedWeeks ?: @"",
                @"fixedDate": c.fixedDate ?: @""
            }];
        }
    }

    NSDictionary *archive = @{
        @"format": @"sleepy-ios6-backup",
        @"version": @1,
        @"exportedAt": @((long long)[[NSDate date] timeIntervalSince1970]),
        @"periodTables": ptArr,
        @"timeTables": tblArr,
        @"courses": crsArr
    };
    return [NSJSONSerialization dataWithJSONObject:archive options:NSJSONWritingPrettyPrinted error:nil];
}

+ (BOOL)restoreFullBackupArchiveData:(NSData *)data summary:(NSString **)outSummary error:(NSError **)error {
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (![obj isKindOfClass:[NSDictionary class]]) {
        if (error && !*error) *error = [NSError errorWithDomain:@"SLWebDAV" code:-2 userInfo:@{NSLocalizedDescriptionKey: SLL(@"备份格式无效")}];
        return NO;
    }
    NSDictionary *dict = (NSDictionary *)obj;
    NSArray *pts = [dict[@"periodTables"] isKindOfClass:[NSArray class]] ? dict[@"periodTables"] : @[];
    NSArray *tbls = [dict[@"timeTables"] isKindOfClass:[NSArray class]] ? dict[@"timeTables"] : @[];
    NSArray *crs = [dict[@"courses"] isKindOfClass:[NSArray class]] ? dict[@"courses"] : @[];
    if (tbls.count == 0) {
        if (error) *error = [NSError errorWithDomain:@"SLWebDAV" code:-3 userInfo:@{NSLocalizedDescriptionKey: SLL(@"备份中没有课表数据")}];
        return NO;
    }

    SLDatabase *db = [SLDatabase shared];
    NSMutableDictionary *ptIdMap = [NSMutableDictionary dictionary];
    for (NSDictionary *d in pts) {
        SLPeriodTable *pt = [[[SLPeriodTable alloc] init] autorelease];
        pt.name = d[@"name"] ?: SLL(@"导入作息");
        pt.nodesPerDay = [d[@"nodesPerDay"] integerValue] ?: 12;
        pt.timeJson = d[@"timeJson"] ?: pt.timeJson;
        long long oldId = [d[@"id"] longLongValue];
        long long newId = [db savePeriodTable:pt];
        if (oldId > 0) ptIdMap[@(oldId)] = @(newId);
    }

    NSMutableDictionary *tblIdMap = [NSMutableDictionary dictionary];
    long long newDefaultId = 0;
    for (NSDictionary *d in tbls) {
        SLTimeTable *t = [[[SLTimeTable alloc] init] autorelease];
        t.name = d[@"name"] ?: SLL(@"恢复课表");
        t.startDate = d[@"startDate"] ?: @"2026-09-07";
        t.maxWeek = [d[@"maxWeek"] integerValue] ?: 20;
        t.nodesPerDay = [d[@"nodesPerDay"] integerValue] ?: 12;
        t.timeJson = d[@"timeJson"] ?: t.timeJson;
        t.color = d[@"color"] ?: @"#FF6750A4";
        t.reminderEnabled = d[@"reminderEnabled"] ? [d[@"reminderEnabled"] boolValue] : YES;
        long long oldPt = [d[@"periodTableId"] longLongValue];
        t.periodTableId = ptIdMap[@(oldPt)] ? [ptIdMap[@(oldPt)] longLongValue] : 0;
        long long oldId = [d[@"id"] longLongValue];
        long long newId = [db saveTimeTable:t];
        if (oldId > 0) tblIdMap[@(oldId)] = @(newId);
        if ([d[@"isDefault"] boolValue] || newDefaultId == 0) newDefaultId = newId;
    }
    if (newDefaultId > 0) [db setDefaultTimeTableId:newDefaultId];

    NSInteger restoredCourses = 0;
    for (NSDictionary *d in crs) {
        long long oldTid = [d[@"tableId"] longLongValue];
        long long newTid = tblIdMap[@(oldTid)] ? [tblIdMap[@(oldTid)] longLongValue] : newDefaultId;
        if (newTid <= 0) continue;
        SLCourse *c = [[[SLCourse alloc] init] autorelease];
        c.tableId = newTid;
        c.groupId = d[@"groupId"] ?: @"";
        c.courseName = d[@"courseName"] ?: SLL(@"未命名");
        c.teacher = d[@"teacher"] ?: @"";
        c.room = d[@"room"] ?: @"";
        c.note = d[@"note"] ?: @"";
        c.day = [d[@"day"] integerValue] ?: 1;
        c.startNode = [d[@"startNode"] integerValue] ?: 1;
        c.step = [d[@"step"] integerValue] ?: 1;
        c.startWeek = [d[@"startWeek"] integerValue] ?: 1;
        c.endWeek = [d[@"endWeek"] integerValue] ?: 16;
        c.type = (SLCourseWeekType)[d[@"type"] integerValue];
        c.color = d[@"color"] ?: @"#FF6750A4";
        c.colorMode = (SLCourseColorMode)[d[@"colorMode"] integerValue];
        c.ownTime = [d[@"ownTime"] boolValue];
        c.isIrregularTime = c.ownTime;
        c.startTime = d[@"startTime"] ?: @"";
        c.endTime = d[@"endTime"] ?: @"";
        c.alias = d[@"alias"] ?: @"";
        c.selectedWeeks = d[@"selectedWeeks"] ?: @"";
        NSString *fd = d[@"fixedDate"];
        c.fixedDate = fd.length > 0 ? fd : nil;
        [db saveCourse:c];
        restoredCourses++;
    }

    if (outSummary) {
        *outSummary = [NSString stringWithFormat:SLL(@"已恢复 %lu 张课表、%ld 条课程、%lu 套作息表"),
                       (unsigned long)tbls.count, (long)restoredCourses, (unsigned long)pts.count];
    }
    return YES;
}

+ (void)uploadFullArchiveWithCompletion:(SLWebDAVBoolBlock)completion {
    SLAppPrefs *p = [SLAppPrefs shared];
    NSURL *dirURL = [self directoryURLWithServer:p.webdavURL directory:p.webdavDirectory];
    if (!dirURL) {
        if (completion) completion(NO, [NSError errorWithDomain:@"SLWebDAV" code:-1 userInfo:@{NSLocalizedDescriptionKey: SLL(@"请先配置 WebDAV")}]);
        return;
    }
    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    df.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *fname = [NSString stringWithFormat:@"sleepy-backup-%@.sleepybackup", [df stringFromDate:[NSDate date]]];
    NSURL *fileURL = [dirURL URLByAppendingPathComponent:fname];
    NSData *payload = [self buildFullBackupArchiveData];

    SLWebDAVBoolBlock cb = [[completion copy] autorelease];
    NSMutableURLRequest *req = [self requestWithMethod:@"PUT" url:fileURL username:p.webdavUser password:p.webdavPass body:payload depth:nil];
    [req setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];

    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!error && (code == 200 || code == 201 || code == 204)) {
                if (cb) cb(YES, nil);
            } else {
                NSError *err = error ?: [NSError errorWithDomain:@"SLWebDAV" code:code userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:SLL(@"上传失败 (HTTP %ld)"), (long)code]}];
                if (cb) cb(NO, err);
            }
        });
    }];
}

+ (void)downloadBackupFile:(NSString *)fileName completion:(SLWebDAVDataBlock)completion {
    SLAppPrefs *p = [SLAppPrefs shared];
    NSURL *dirURL = [self directoryURLWithServer:p.webdavURL directory:p.webdavDirectory];
    if (!dirURL || fileName.length == 0) {
        if (completion) completion(nil, [NSError errorWithDomain:@"SLWebDAV" code:-1 userInfo:@{NSLocalizedDescriptionKey: SLL(@"参数无效")}]);
        return;
    }
    NSURL *fileURL = [dirURL URLByAppendingPathComponent:fileName];
    SLWebDAVDataBlock cb = [[completion copy] autorelease];
    NSMutableURLRequest *req = [self requestWithMethod:@"GET" url:fileURL username:p.webdavUser password:p.webdavPass body:nil depth:nil];

    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!error && code == 200 && data.length > 0) {
                if (cb) cb(data, nil);
            } else {
                NSError *err = error ?: [NSError errorWithDomain:@"SLWebDAV" code:code userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:SLL(@"下载失败 (HTTP %ld)"), (long)code]}];
                if (cb) cb(nil, err);
            }
        });
    }];
}

@end

@implementation SLWakeUpShareService

+ (void)fetchShareCode:(NSString *)code completion:(void (^)(NSString *, NSError *))completion {
    NSString *trimmed = [code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"[A-Za-z0-9]{12,32}" options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:trimmed options:0 range:NSMakeRange(0, trimmed.length)];
    NSString *key = m ? [trimmed substringWithRange:m.range] : trimmed;

    NSString *urlStr = [NSString stringWithFormat:@"https://i.wakeup.fun/share_schedule/get?key=%@", key];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    req.timeoutInterval = 20.0;

    void (^cb)(NSString *, NSError *) = [[completion copy] autorelease];
    [NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || !data) {
                if (cb) cb(nil, error ?: [NSError errorWithDomain:@"SLWakeUp" code:-1 userInfo:@{NSLocalizedDescriptionKey: SLL(@"网络请求失败")}]);
                return;
            }
            id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]] && [obj[@"data"] isKindOfClass:[NSString class]]) {
                if (cb) cb(obj[@"data"], nil);
                return;
            }
            NSString *raw = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
            if (cb) cb(raw, nil);
        });
    }];
}

@end
