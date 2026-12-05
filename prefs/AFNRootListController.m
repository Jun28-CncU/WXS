#import <Preferences/PSListController.h>

// 设置界面完全由 Root.plist 驱动，不在代码里构造 PSSpecifier，
// 避免依赖 Preferences 私有枚举值（不同 iOS 版本数值会变）。
@interface AFNRootListController : PSListController
@end

static NSArray *gSpecs;

@implementation AFNRootListController

- (id)specifiers {
    if (!gSpecs) {
        @try {
            gSpecs = [self loadSpecifiersFromPlistName:@"Root" target:self];
        } @catch (NSException *e) {
            NSLog(@"[AFNLite] load specifiers failed: %@", e);
            gSpecs = @[];
        }
    }
    return gSpecs;
}

@end
