#import "AppDelegate.h"
#import "AppsViewController.h"
#import "SettingsViewController.h"

@implementation AppDelegate {
    AppsViewController *_apps;
    UITabBarController *_tabs;
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];

    _apps = [AppsViewController new];
    UINavigationController *appsNav = [[UINavigationController alloc] initWithRootViewController:_apps];
    appsNav.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemDownloads tag:0];
    appsNav.tabBarItem.title = @"Apps";

    UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:[SettingsViewController new]];
    settingsNav.tabBarItem = [[UITabBarItem alloc] initWithTabBarSystemItem:UITabBarSystemItemMore tag:1];
    settingsNav.tabBarItem.title = @"Settings";

    _tabs = [UITabBarController new];
    _tabs.viewControllers = @[appsNav, settingsNav];
    self.window.tintColor = [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1];
    self.window.rootViewController = _tabs;
    [self.window makeKeyAndVisible];

    NSURL *url = launchOptions[UIApplicationLaunchOptionsURLKey];
    if (url.isFileURL) [self handleIncomingFile:url];
    return YES;
}

// "Open in SyncStore" from Safari, Mail, Filza, etc.
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options {
    return [self handleIncomingFile:url];
}

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url sourceApplication:(NSString *)source annotation:(id)annotation {
    return [self handleIncomingFile:url];
}

- (BOOL)handleIncomingFile:(NSURL *)url {
    if (!url.isFileURL) return NO;
    _tabs.selectedIndex = 0;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_apps installFileAtPath:url.path deleteAfter:YES];
    });
    return YES;
}

@end
