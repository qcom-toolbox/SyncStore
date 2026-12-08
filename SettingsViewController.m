#import "SettingsViewController.h"
#import "SSInstaller.h"

@implementation SettingsViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Settings";
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 2 : section == 1 ? 2 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"Status", @"Tools", @"About"][section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"SyncStore needs AppSync Unified (repo: cydia.akemi.ai) and unzip from Cydia.\n\nAfter a reboot, re-run your jailbreak app before opening installed apps.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    if (indexPath.section == 0) {
        BOOL ok = indexPath.row == 0 ? [SSInstaller appSyncInstalled] : [SSInstaller unzipInstalled];
        cell.textLabel.text = indexPath.row == 0 ? @"AppSync Unified" : @"unzip";
        cell.detailTextLabel.text = ok ? @"✅ Installed" : @"❌ Not found";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.section == 1) {
        cell.textLabel.text = indexPath.row == 0 ? @"Refresh Icon Cache" : @"Clear Temporary Files";
        cell.textLabel.textColor = self.view.tintColor;
    } else {
        cell.textLabel.text = @"Version";
        cell.detailTextLabel.text = [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;

    NSString *message;
    if (indexPath.row == 0) {
        int status = [SSInstaller runCommand:@[@"/usr/bin/uicache"] output:NULL];
        message = status == 0 ? @"Icon cache refreshed." : @"uicache failed or is not installed.";
    } else {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        NSArray *dirs = @[NSTemporaryDirectory(), [docs stringByAppendingPathComponent:@"Inbox"]];
        for (NSString *dir in dirs) {
            for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:nil]) {
                [fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:nil];
            }
        }
        for (NSString *name in [fm contentsOfDirectoryAtPath:@"/var/mobile/Media/PublicStaging" error:nil]) {
            if ([name hasPrefix:@"SyncStore-"]) [fm removeItemAtPath:[@"/var/mobile/Media/PublicStaging" stringByAppendingPathComponent:name] error:nil];
        }
        message = @"Temporary files cleared.";
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:nil message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
