#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

#define P @"/var/mobile/Library/Preferences/com.afnlite.plist"

@interface AFNRootListController : PSListController
@end

@implementation AFNRootListController

- (PSSpecifier *)sw:(NSString *)key name:(NSString *)name def:(BOOL)def {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:name target:self
        set:@selector(setPref:forSpecifier:) get:@selector(getPref:)
        detail:nil cell:PSSwitchCell edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:@(def) forKey:@"default"];
    return sp;
}

- (NSArray *)specifiers {
    if (_specifiers) return _specifiers;
    NSMutableArray *s = [NSMutableArray array];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"消息"]];
    [s addObject:[self sw:@"preventRevoke"     name:@"消息防撤回（静默）" def:YES]];
    [s addObject:[self sw:@"blockTypingState"  name:@"屏蔽输入状态"     def:YES]];
    [s addObject:[self sw:@"overLimitPhotos"   name:@"选图不限张数"     def:YES]];
    [s addObject:[self sw:@"overLimitForward"  name:@"转发不限 9 人"    def:YES]];
    [s addObject:[self sw:@"voiceForward"      name:@"语音转发"         def:NO]];
    [s addObject:[self sw:@"messageDirect"     name:@"消息直达"         def:NO]];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"界面"]];
    [s addObject:[self sw:@"listGrouping"        name:@"列表分组"     def:NO]];
    [s addObject:[self sw:@"pureColorBackground" name:@"纯色背景"     def:NO]];
    [s addObject:[self sw:@"hideSeparatorLine"   name:@"隐藏分割线"   def:YES]];
    [s addObject:[self sw:@"smallToolbar"        name:@"小工具栏"     def:NO]];
    [s addObject:[self sw:@"detailCard"          name:@"详情卡片"     def:NO]];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"净化"]];
    [s addObject:[self sw:@"adsEnabled"           name:@"广告净化"         def:YES]];
    [s addObject:[self sw:@"hotfixLock"           name:@"禁用热更新"       def:NO]];
    [s addObject:[self sw:@"disableDeleteUndoTip" name:@"删除会话撤销提示" def:NO]];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"自动化（协议级·慎用）"]];
    [s addObject:[self sw:@"keepAlive"     name:@"后台常驻"     def:NO]];
    [s addObject:[self sw:@"systemCamera"  name:@"系统相机"     def:NO]];
    [s addObject:[self sw:@"autoRedEnvelop" name:@"自动抢红包"  def:NO]];
    [s addObject:[self sw:@"autoTransfer"  name:@"自动接收转账" def:NO]];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"调试"]];
    [s addObject:[self sw:@"debugLog" name:@"写日志到 /var/mobile/Library/Logs/AFNLite.log" def:NO]];

    _specifiers = s;
    return _specifiers;
}

- (id)getPref:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"key"];
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key, CFSTR("com.afnlite"));
    if (v) return (__bridge_transfer id)v;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:P];
    return d[key] ?: [spec propertyForKey:@"default"];
}

- (void)setPref:(id)value forSpecifier:(PSSpecifier *)spec {
    NSString *key = [spec propertyForKey:@"key"];
    NSMutableDictionary *d = [[NSDictionary dictionaryWithContentsOfFile:P] mutableCopy]
                           ?: [NSMutableDictionary dictionary];
    d[key] = value;
    [d writeToFile:P atomically:YES];
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
                             CFSTR("com.afnlite"));
    CFPreferencesAppSynchronize(CFSTR("com.afnlite"));
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.afnlite.changed"), NULL, NULL, true);
}

@end
