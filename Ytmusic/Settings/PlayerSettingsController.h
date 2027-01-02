#import <UIKit/UIKit.h>
#import "Ytmusic.h"

@interface PlayerSettingsController : UIViewController <UITableViewDelegate, UITableViewDataSource, UITextFieldDelegate>
@property (nonatomic, strong) UITableView* tableView;
- (UIView *)KBToolbar:(UITextField *)textField;
@end