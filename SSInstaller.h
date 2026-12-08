#import <UIKit/UIKit.h>

typedef void (^SSCompletion)(BOOL ok, NSString *message);

@interface SSAppInfo : NSObject
@property (nonatomic, copy) NSString *bundleID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *minimumOS;
@end

@interface SSInstaller : NSObject
+ (BOOL)appSyncInstalled;
+ (BOOL)unzipInstalled;

// Reads Payload/*.app/Info.plist from an IPA. Returns nil and sets *error on failure.
+ (SSAppInfo *)infoForIPA:(NSString *)path error:(NSString **)error;

// Runs on a background queue, calls completion on the main queue.
+ (void)installIPA:(NSString *)path bundleID:(NSString *)bundleID completion:(SSCompletion)completion;
+ (void)uninstallBundleID:(NSString *)bundleID completion:(SSCompletion)completion;
+ (BOOL)openBundleID:(NSString *)bundleID;

// User-installed apps, sorted by name.
+ (NSArray<SSAppInfo *> *)installedUserApps;
+ (UIImage *)iconForBundleID:(NSString *)bundleID;

+ (int)runCommand:(NSArray<NSString *> *)args output:(NSData **)output;
@end
