#import <UIKit/UIKit.h>

@interface ZonePickerViewController : UITableViewController
// zoneId = nil nghia la "tu dong"
@property (nonatomic, copy) void (^onPick)(NSString *zoneId);
@end
