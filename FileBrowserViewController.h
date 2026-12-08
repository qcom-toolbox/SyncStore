#import <UIKit/UIKit.h>

@interface FileBrowserViewController : UITableViewController
// path nil = list of common locations.
- (instancetype)initWithPath:(NSString *)path;
@property (nonatomic, copy) void (^onPick)(NSString *path);
@end
