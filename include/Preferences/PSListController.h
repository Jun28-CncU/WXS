#import <UIKit/UIKit.h>
// 只声明我们实际用到的接口；运行时由 Preferences.framework 提供真实实现。
@interface PSListController : UIViewController
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
@end
