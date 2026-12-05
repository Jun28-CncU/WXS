#import "AFNConfig.h"

// 默认值表：key -> 默认值（NO 表示关闭）
static NSDictionary *AFNDefaults(void) {
    return @{
        @"preventRevoke"      : @YES,
        @"blockTypingState"   : @YES,
        @"hideSeparatorLine"  : @YES,
        @"adsEnabled"         : @YES,
        @"overLimitPhotos"    : @YES,
        @"overLimitForward"   : @YES,
        @"pureColorBackground": @NO,
        @"hotfixLock"         : @NO,
        @"debugLog"           : @YES,
        @"imageMaxCount"      : @30000,
    };
}

@implementation AFNConfig

+ (instancetype)shared {
    static AFNConfig *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [AFNConfig new]; [s reload]; });
    return s;
}

- (void)reload {
    NSMutableDictionary *d = [AFNDefaults() mutableCopy];
    NSDictionary *disk = [NSDictionary dictionaryWithContentsOfFile:PREFS_PATH];
    if (disk.count) [d addEntriesFromDictionary:disk];
    // 允许插件的开关直接复用（AFN 原版写在同一个域里的情况）
    CFPreferencesAppSynchronize(CFSTR("com.afnlite"));
    NSArray *keys = @[@"preventRevoke", @"blockTypingState", @"hideSeparatorLine",
                      @"adsEnabled", @"overLimitPhotos", @"overLimitForward",
                      @"pureColorBackground", @"hotfixLock", @"debugLog"];
    for (NSString *k in keys) {
        CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)k, CFSTR("com.afnlite"));
        if (v) { d[k] = (__bridge_transfer id)v; }
    }
    self.store = d;
    [[NSNotificationCenter defaultCenter] postNotificationName:@"AFNLiteConfigChanged" object:nil];
}

- (BOOL)on:(NSString *)key { return [self.store[key] boolValue]; }
- (NSInteger)int:(NSString *)key def:(NSInteger)d {
    id v = self.store[key]; return v ? [v integerValue] : d;
}
- (NSString *)str:(NSString *)key def:(NSString *)d {
    id v = self.store[key]; return [v isKindOfClass:[NSString class]] ? v : d;
}

@end
