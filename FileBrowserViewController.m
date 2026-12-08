#import "FileBrowserViewController.h"

@interface SSEntry : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *path;
@property (nonatomic) BOOL isDir;
@property (nonatomic, copy) NSString *detail;
@end
@implementation SSEntry
@end

@implementation FileBrowserViewController {
    NSString *_path;
    NSArray<SSEntry *> *_entries;
}

- (instancetype)initWithPath:(NSString *)path {
    if ((self = [super initWithStyle:path ? UITableViewStylePlain : UITableViewStyleGrouped])) _path = [path copy];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _path ? (_path.lastPathComponent.length ? _path.lastPathComponent : @"/") : @"Choose IPA";
    if (!_path) {
        self.navigationItem.leftBarButtonItem =
            [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    }
    [self load];
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (SSEntry *)dir:(NSString *)path title:(NSString *)title {
    SSEntry *e = [SSEntry new];
    e.path = path; e.title = title; e.isDir = YES;
    return e;
}

- (void)load {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray *entries = [NSMutableArray array];

    if (!_path) {
        // Quick locations, plus any loose IPAs found in them.
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        NSArray *places = @[
            @[@"/var/mobile/Media/Downloads", @"Downloads"],
            @[@"/var/mobile/Documents", @"Documents (Filza)"],
            @[docs ?: @"/var/mobile/Documents", @"SyncStore Documents (iTunes File Sharing)"],
            @[@"/var/mobile/Media", @"Media"],
            @[@"/var/mobile", @"Mobile Home"],
            @[@"/", @"Root /"],
        ];
        for (NSArray *p in places) {
            BOOL isDir = NO;
            if ([fm fileExistsAtPath:p[0] isDirectory:&isDir] && isDir) [entries addObject:[self dir:p[0] title:p[1]]];
        }
    } else {
        NSArray *names = [fm contentsOfDirectoryAtPath:_path error:nil];
        for (NSString *name in names) {
            if ([name hasPrefix:@"."]) continue;
            NSString *full = [_path stringByAppendingPathComponent:name];
            BOOL isDir = NO;
            if (![fm fileExistsAtPath:full isDirectory:&isDir]) continue;
            BOOL isIPA = [name.pathExtension caseInsensitiveCompare:@"ipa"] == NSOrderedSame;
            if (!isDir && !isIPA) continue;

            SSEntry *e = [SSEntry new];
            e.title = name; e.path = full; e.isDir = isDir;
            if (!isDir) {
                unsigned long long size = [[fm attributesOfItemAtPath:full error:nil] fileSize];
                e.detail = [NSByteCountFormatter stringFromByteCount:size countStyle:NSByteCountFormatterCountStyleFile];
            }
            [entries addObject:e];
        }
        [entries sortUsingComparator:^NSComparisonResult(SSEntry *a, SSEntry *b) {
            if (a.isDir != b.isDir) return a.isDir ? NSOrderedDescending : NSOrderedAscending; // IPAs first
            return [a.title localizedCaseInsensitiveCompare:b.title];
        }];
    }
    _entries = entries;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _entries.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (!_path) return @"Only folders and .ipa files are shown.";
    return _entries.count ? nil : @"No .ipa files or folders here.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"f"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"f"];
    SSEntry *e = _entries[indexPath.row];
    cell.textLabel.text = e.isDir ? [@"📁 " stringByAppendingString:e.title] : [@"📦 " stringByAppendingString:e.title];
    cell.textLabel.font = e.isDir ? [UIFont systemFontOfSize:17] : [UIFont boldSystemFontOfSize:17];
    cell.detailTextLabel.text = e.detail;
    cell.accessoryType = e.isDir ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SSEntry *e = _entries[indexPath.row];
    if (e.isDir) {
        FileBrowserViewController *next = [[FileBrowserViewController alloc] initWithPath:e.path];
        next.onPick = self.onPick;
        [self.navigationController pushViewController:next animated:YES];
    } else if (self.onPick) {
        self.onPick(e.path);
    }
}

@end
