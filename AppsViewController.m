#import "AppsViewController.h"
#import "FileBrowserViewController.h"
#import "SSInstaller.h"

@implementation AppsViewController {
    NSArray<SSAppInfo *> *_apps;
    UIAlertController *_hud;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStylePlain];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Apps";
    self.tableView.rowHeight = 64;
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addTapped:)];
    self.refreshControl = [UIRefreshControl new];
    [self.refreshControl addTarget:self action:@selector(reload) forControlEvents:UIControlEventValueChanged];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)reload {
    _apps = [SSInstaller installedUserApps];
    [self.tableView reloadData];
    [self.refreshControl endRefreshing];
}

#pragma mark - Add menu

- (void)addTapped:(UIBarButtonItem *)sender {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Install IPA File" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [self pickFile];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Install from URL" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [self askForURL];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.barButtonItem = sender;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)pickFile {
    FileBrowserViewController *browser = [[FileBrowserViewController alloc] initWithPath:nil];
    __weak typeof(self) weakSelf = self;
    browser.onPick = ^(NSString *path) {
        [weakSelf dismissViewControllerAnimated:YES completion:^{
            [weakSelf installFileAtPath:path deleteAfter:NO];
        }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:browser];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)askForURL {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Install from URL"
                                                                   message:@"Direct link to an .ipa file"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"https://example.com/app.ipa";
        tf.keyboardType = UIKeyboardTypeURL;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        NSString *clip = [UIPasteboard generalPasteboard].string;
        if ([clip hasPrefix:@"http"]) tf.text = clip;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Download" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSURL *url = [NSURL URLWithString:[alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
        if (url.scheme) [self downloadURL:url];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)downloadURL:(NSURL *)url {
    [self showHUD:@"Downloading…"];
    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession] downloadTaskWithURL:url
        completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        NSString *dest = nil;
        if (location && !error) {
            dest = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
            dest = [dest stringByAppendingPathExtension:@"ipa"];
            [[NSFileManager defaultManager] moveItemAtPath:location.path toPath:dest error:nil];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self hideHUD:^{
                if (dest) [self installFileAtPath:dest deleteAfter:YES];
                else [self showMessage:@"Download Failed" text:error.localizedDescription];
            }];
        });
    }];
    [task resume];
}

#pragma mark - Install flow

- (void)installFileAtPath:(NSString *)path deleteAfter:(BOOL)deleteAfter {
    void (^cleanup)(void) = ^{
        if (deleteAfter) [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    };

    NSString *error = nil;
    SSAppInfo *info = [SSInstaller infoForIPA:path error:&error];
    if (!info) {
        cleanup();
        [self showMessage:@"Can't Install" text:error];
        return;
    }

    NSMutableString *msg = [NSMutableString stringWithFormat:@"%@\nVersion %@", info.bundleID, info.version];
    if (info.minimumOS && [info.minimumOS compare:[UIDevice currentDevice].systemVersion options:NSNumericSearch] == NSOrderedDescending) {
        [msg appendFormat:@"\n\n⚠️ Requires iOS %@. It will probably not run on this device.", info.minimumOS];
    }

    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Install \"%@\"?", info.name]
                                                                     message:msg
                                                              preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) { cleanup(); }]];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Install" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [self showHUD:[NSString stringWithFormat:@"Installing %@…", info.name]];
        [SSInstaller installIPA:path bundleID:info.bundleID completion:^(BOOL ok, NSString *message) {
            cleanup();
            [self hideHUD:^{
                [self reload];
                if (ok) [self showInstalled:info];
                else [self showMessage:@"Install Failed" text:message];
            }];
        }];
    }]];
    [self presentOnTop:confirm];
}

- (void)showInstalled:(SSAppInfo *)info {
    UIAlertController *done = [UIAlertController alertControllerWithTitle:@"Installed"
                                                                  message:[NSString stringWithFormat:@"%@ is on your Home screen.", info.name]
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [done addAction:[UIAlertAction actionWithTitle:@"Done" style:UIAlertActionStyleCancel handler:nil]];
    [done addAction:[UIAlertAction actionWithTitle:@"Open" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [SSInstaller openBundleID:info.bundleID];
    }]];
    [self presentOnTop:done];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _apps.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (_apps.count == 0) return @"No apps yet. Tap + to install an IPA, or use \"Open in SyncStore\" from Safari or Filza.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"app"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"app"];
    SSAppInfo *app = _apps[indexPath.row];
    cell.textLabel.text = app.name;
    cell.detailTextLabel.text = app.version.length ? [NSString stringWithFormat:@"%@ • %@", app.version, app.bundleID] : app.bundleID;
    cell.detailTextLabel.textColor = [UIColor grayColor];
    cell.imageView.image = [SSInstaller iconForBundleID:app.bundleID];
    cell.imageView.layer.cornerRadius = 9;
    cell.imageView.clipsToBounds = YES;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SSAppInfo *app = _apps[indexPath.row];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:app.name message:app.bundleID
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Open" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [SSInstaller openBundleID:app.bundleID];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Uninstall" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [self confirmUninstall:app];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return @"Uninstall";
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style == UITableViewCellEditingStyleDelete) [self confirmUninstall:_apps[indexPath.row]];
}

- (void)confirmUninstall:(SSAppInfo *)app {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Uninstall \"%@\"?", app.name]
                                                                   message:@"The app and its data will be removed."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        [self.tableView setEditing:NO animated:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Uninstall" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [self showHUD:@"Uninstalling…"];
        [SSInstaller uninstallBundleID:app.bundleID completion:^(BOOL ok, NSString *message) {
            [self hideHUD:^{
                [self reload];
                if (!ok) [self showMessage:@"Uninstall Failed" text:message];
            }];
        }];
    }]];
    [self presentOnTop:alert];
}

#pragma mark - Alerts

- (void)presentOnTop:(UIViewController *)vc {
    UIViewController *top = self.tabBarController ?: self;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:vc animated:YES completion:nil];
}

- (void)showHUD:(NSString *)text {
    _hud = [UIAlertController alertControllerWithTitle:text message:@"\n\n" preferredStyle:UIAlertControllerStyleAlert];
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [spinner startAnimating];
    [_hud.view addSubview:spinner];
    [_hud.view addConstraint:[NSLayoutConstraint constraintWithItem:spinner attribute:NSLayoutAttributeCenterX relatedBy:NSLayoutRelationEqual
                                                             toItem:_hud.view attribute:NSLayoutAttributeCenterX multiplier:1 constant:0]];
    [_hud.view addConstraint:[NSLayoutConstraint constraintWithItem:spinner attribute:NSLayoutAttributeBottom relatedBy:NSLayoutRelationEqual
                                                             toItem:_hud.view attribute:NSLayoutAttributeBottom multiplier:1 constant:-20]];
    [self presentOnTop:_hud];
}

- (void)hideHUD:(void (^)(void))then {
    UIAlertController *hud = _hud;
    _hud = nil;
    if (hud.presentingViewController) [hud dismissViewControllerAnimated:YES completion:then];
    else if (then) then();
}

- (void)showMessage:(NSString *)title text:(NSString *)text {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:text preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentOnTop:alert];
}

@end
