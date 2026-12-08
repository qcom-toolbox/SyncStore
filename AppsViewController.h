#import <UIKit/UIKit.h>

@interface AppsViewController : UITableViewController
// Asks for confirmation, then installs. deleteAfter removes the file when done (for Inbox/downloads).
- (void)installFileAtPath:(NSString *)path deleteAfter:(BOOL)deleteAfter;
@end
