#import "SSInstaller.h"
#import <spawn.h>
#import <sys/wait.h>
#import <fcntl.h>

extern char **environ;

// Private LaunchServices API (MobileCoreServices, iOS 8+). Looked up at runtime.
@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)installApplication:(NSURL *)url withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)uninstallApplication:(NSString *)bundleID withOptions:(NSDictionary *)options;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleID;
- (NSArray *)allInstalledApplications;
@end

@interface UIImage (SSPrivate)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleID format:(int)format scale:(CGFloat)scale;
@end

static NSString *const kUnzip = @"/usr/bin/unzip";
static NSString *const kStaging = @"/var/mobile/Media/PublicStaging";

static LSApplicationWorkspace *SSWorkspace(void) {
    Class cls = NSClassFromString(@"LSApplicationWorkspace");
    return cls ? [cls defaultWorkspace] : nil;
}

@implementation SSAppInfo
@end

@implementation SSInstaller

+ (BOOL)appSyncInstalled {
    NSString *dir = @"/Library/MobileSubstrate/DynamicLibraries";
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil]) {
        if ([name rangeOfString:@"appsync" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    }
    return NO;
}

+ (BOOL)unzipInstalled {
    return [[NSFileManager defaultManager] isExecutableFileAtPath:kUnzip];
}

+ (int)runCommand:(NSArray<NSString *> *)args output:(NSData **)output {
    int fds[2];
    if (pipe(fds) != 0) return -1;

    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, fds[1], STDOUT_FILENO);
    posix_spawn_file_actions_addclose(&actions, fds[0]);
    posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0);

    char **argv = calloc(args.count + 1, sizeof(char *));
    for (NSUInteger i = 0; i < args.count; i++) argv[i] = strdup(args[i].UTF8String);

    pid_t pid = 0;
    int rc = posix_spawn(&pid, argv[0], &actions, NULL, argv, environ);
    posix_spawn_file_actions_destroy(&actions);
    close(fds[1]);

    NSMutableData *data = [NSMutableData data];
    if (rc == 0) {
        char buf[16384];
        ssize_t n;
        while ((n = read(fds[0], buf, sizeof(buf))) > 0) [data appendBytes:buf length:n];
    }
    close(fds[0]);

    int status = -1;
    if (rc == 0) {
        waitpid(pid, &status, 0);
        status = WIFEXITED(status) ? WEXITSTATUS(status) : -1;
    }
    for (NSUInteger i = 0; i < args.count; i++) free(argv[i]);
    free(argv);

    if (output) *output = data;
    return status;
}

+ (SSAppInfo *)infoForIPA:(NSString *)path error:(NSString **)error {
    if (![self unzipInstalled]) {
        if (error) *error = @"\"unzip\" is not installed. Install it from Cydia.";
        return nil;
    }

    // List entries and find exactly Payload/<Name>.app/Info.plist
    NSData *listing = nil;
    if ([self runCommand:@[kUnzip, @"-Z1", path] output:&listing] != 0) {
        if (error) *error = @"This file is not a valid IPA (could not read the archive).";
        return nil;
    }
    NSString *list = [[NSString alloc] initWithData:listing encoding:NSUTF8StringEncoding] ?: @"";
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^Payload/[^/]+\\.app/Info\\.plist$" options:0 error:nil];
    NSString *entry = nil;
    for (NSString *line in [list componentsSeparatedByString:@"\n"]) {
        if ([re numberOfMatchesInString:line options:0 range:NSMakeRange(0, line.length)]) { entry = line; break; }
    }
    if (!entry) {
        if (error) *error = @"No app found inside this IPA (missing Payload/*.app).";
        return nil;
    }

    // unzip treats names as wildcard patterns: escape '['
    NSString *pattern = [entry stringByReplacingOccurrencesOfString:@"[" withString:@"[[]"];
    NSData *plistData = nil;
    [self runCommand:@[kUnzip, @"-p", path, pattern] output:&plistData];
    NSDictionary *plist = plistData.length
        ? [NSPropertyListSerialization propertyListWithData:plistData options:0 format:NULL error:nil]
        : nil;
    if (![plist isKindOfClass:[NSDictionary class]] || !plist[@"CFBundleIdentifier"]) {
        if (error) *error = @"Could not read the app's Info.plist.";
        return nil;
    }

    SSAppInfo *info = [SSAppInfo new];
    info.bundleID = plist[@"CFBundleIdentifier"];
    info.name = plist[@"CFBundleDisplayName"] ?: plist[@"CFBundleName"] ?: info.bundleID;
    info.version = plist[@"CFBundleShortVersionString"] ?: plist[@"CFBundleVersion"] ?: @"?";
    info.minimumOS = plist[@"MinimumOSVersion"];
    return info;
}

+ (void)installIPA:(NSString *)path bundleID:(NSString *)bundleID completion:(SSCompletion)completion {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL ok = NO;
        NSString *message = nil;
        NSFileManager *fm = [NSFileManager defaultManager];

        // Stage a copy where installd can read it.
        [fm createDirectoryAtPath:kStaging withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *staged = [kStaging stringByAppendingPathComponent:
                            [NSString stringWithFormat:@"SyncStore-%@.ipa", [NSUUID UUID].UUIDString]];
        NSError *copyError = nil;
        if (![fm copyItemAtPath:path toPath:staged error:&copyError]) {
            message = [NSString stringWithFormat:@"Could not stage the IPA: %@", copyError.localizedDescription];
        } else {
            LSApplicationWorkspace *ws = SSWorkspace();
            NSError *err = nil;
            NSDictionary *options = @{ @"CFBundleIdentifier": bundleID,
                                       @"AllowInstallLocalProvisioned": @YES };
            @try {
                ok = [ws installApplication:[NSURL fileURLWithPath:staged] withOptions:options error:&err];
            } @catch (NSException *e) {
                err = [NSError errorWithDomain:@"SyncStore" code:1 userInfo:@{NSLocalizedDescriptionKey: e.reason ?: e.name}];
            }
            if (!ok) {
                message = err.localizedDescription ?: @"Installation failed.";
                if (![self appSyncInstalled]) message = [message stringByAppendingString:@"\n\nAppSync Unified was not found. Install it from Cydia."];
            }
            [fm removeItemAtPath:staged error:nil];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(ok, message); });
    });
}

+ (void)uninstallBundleID:(NSString *)bundleID completion:(SSCompletion)completion {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL ok = NO;
        @try { ok = [SSWorkspace() uninstallApplication:bundleID withOptions:nil]; } @catch (NSException *e) {}
        dispatch_async(dispatch_get_main_queue(), ^{ completion(ok, ok ? nil : @"Uninstall failed."); });
    });
}

+ (BOOL)openBundleID:(NSString *)bundleID {
    LSApplicationWorkspace *ws = SSWorkspace();
    return [ws respondsToSelector:@selector(openApplicationWithBundleID:)] && [ws openApplicationWithBundleID:bundleID];
}

+ (NSArray<SSAppInfo *> *)installedUserApps {
    NSMutableArray *apps = [NSMutableArray array];
    for (id proxy in [SSWorkspace() allInstalledApplications]) {
        @try {
            if (![[proxy valueForKey:@"applicationType"] isEqual:@"User"]) continue;
            SSAppInfo *info = [SSAppInfo new];
            info.bundleID = [proxy valueForKey:@"applicationIdentifier"];
            NSString *name = nil;
            if ([proxy respondsToSelector:NSSelectorFromString(@"localizedName")]) name = [proxy valueForKey:@"localizedName"];
            if (!name.length && [proxy respondsToSelector:NSSelectorFromString(@"itemName")]) name = [proxy valueForKey:@"itemName"];
            info.name = name.length ? name : info.bundleID;
            if ([proxy respondsToSelector:NSSelectorFromString(@"shortVersionString")]) info.version = [proxy valueForKey:@"shortVersionString"];
            if (info.bundleID) [apps addObject:info];
        } @catch (NSException *e) {}
    }
    [apps sortUsingComparator:^NSComparisonResult(SSAppInfo *a, SSAppInfo *b) {
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];
    return apps;
}

+ (UIImage *)iconForBundleID:(NSString *)bundleID {
    if ([UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
        return [UIImage _applicationIconImageForBundleIdentifier:bundleID format:0 scale:[UIScreen mainScreen].scale];
    }
    return nil;
}

@end
