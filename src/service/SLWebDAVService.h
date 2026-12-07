#import <Foundation/Foundation.h>

@interface SLWebDAVRemoteBackup : NSObject
@property (nonatomic, copy) NSString *fileName;
@property (nonatomic, assign) long long sizeBytes;
@property (nonatomic, copy) NSString *modified;
@end

typedef void (^SLWebDAVBoolBlock)(BOOL success, NSError *error);
typedef void (^SLWebDAVListBlock)(NSArray *backups, NSError *error);
typedef void (^SLWebDAVDataBlock)(NSData *data, NSError *error);

@interface SLWebDAVService : NSObject

+ (void)testAndCreateDirectoryWithURL:(NSString *)serverURL
                            directory:(NSString *)directory
                             username:(NSString *)username
                             password:(NSString *)password
                           completion:(SLWebDAVBoolBlock)completion;

+ (void)listBackupsWithCompletion:(SLWebDAVListBlock)completion;
+ (void)uploadFullArchiveWithCompletion:(SLWebDAVBoolBlock)completion;
+ (void)downloadBackupFile:(NSString *)fileName completion:(SLWebDAVDataBlock)completion;

// Full multi-table archive helpers
+ (NSData *)buildFullBackupArchiveData;
+ (BOOL)restoreFullBackupArchiveData:(NSData *)data summary:(NSString **)outSummary error:(NSError **)error;

// Exposed for unit testing
+ (NSArray *)parseMultiStatusXML:(NSData *)xmlData targetDirectory:(NSString *)dir;

@end

@interface SLWakeUpShareService : NSObject
+ (void)fetchShareCode:(NSString *)code completion:(void (^)(NSString *rawJsonOrText, NSError *error))completion;
@end
