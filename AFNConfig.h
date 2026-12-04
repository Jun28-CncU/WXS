#import <Foundation/Foundation.h>

#define PREFS_PATH @"/var/mobile/Library/Preferences/com.afnlite.plist"
#define PREFS_DOMAIN @"com.afnlite"

@interface AFNConfig : NSObject
@property (nonatomic, strong) NSMutableDictionary *store;
+ (instancetype)shared;
- (BOOL)on:(NSString *)key;
- (NSInteger)int:(NSString *)key def:(NSInteger)d;
- (NSString *)str:(NSString *)key def:(NSString *)d;
- (void)reload;
@end
