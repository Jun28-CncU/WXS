#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "AFNSubstrate.h"
#import "AFNConfig.h"
#import "AFNHookKit.h"

// 批次 1：纯本地 UI。可用 -DAFN_B1=<位掩码> 单独编译某个功能做二分。
// bit0 防撤回  bit1 屏蔽输入  bit2 隐藏分割线  bit3 选图上限  bit4 去广告
#ifndef AFN_B1
#define AFN_B1 31
#endif

static inline BOOL ON1(NSString *k) { return [[AFNConfig shared] on:k]; }

#pragma mark bit0 防撤回

#if AFN_B1 & 1
static void h_onRevokeMsg(id self, SEL _cmd, id arg) {
    if (ON1(@"preventRevoke")) { AFNLog(@"revoke blocked"); return; }
    IMP op = AFNOrigIMP(self, _cmd);
    if (op) ((void (*)(id, SEL, id))op)(self, _cmd, arg);
}
#endif

// 消息入口拦截：撤回是通过 <sysmsg type="revokemsg"> 下发的，
// 在这里吞掉比 hook onRevokeMsg: 更可靠（原插件也是这个路子）
void AFNRedEnvelopHandle(id wrap);   // 批次4 提供

static void h_messageEntry(id self, SEL _cmd, id msg, id wrap) {
    if (ON1(@"preventRevoke")) {
        NSString *content = nil;
        @try { content = [wrap valueForKey:@"m_nsContent"]; } @catch (__unused NSException *e) {}
        if ([content isKindOfClass:[NSString class]] && [content containsString:@"revokemsg"]) {
            AFNLog(@"[B1] 已拦截撤回系统消息");
            return;
        }
    }
    if (wrap) AFNRedEnvelopHandle(wrap);
    IMP op = AFNOrigIMP(self, _cmd);
    if (op) ((void (*)(id, SEL, id, id))op)(self, _cmd, msg, wrap);
}

#pragma mark bit1 屏蔽输入状态

#if AFN_B1 & 2
static BOOL h_trySendTyping(id self, SEL _cmd, id arg) {
    if (ON1(@"blockTypingState")) return NO;
    IMP op = AFNOrigIMP(self, _cmd);
    return op ? ((BOOL (*)(id, SEL, id))op)(self, _cmd, arg) : NO;
}
#endif

#pragma mark bit2 隐藏分割线

#if AFN_B1 & 4
static void h_setSeparatorStyle(id self, SEL _cmd, NSInteger style) {
    if (ON1(@"hideSeparatorLine")) style = 0;
    IMP op = AFNOrigIMP(self, _cmd);
    if (op) ((void (*)(id, SEL, NSInteger))op)(self, _cmd, style);
}
#endif

#pragma mark bit3 选图上限

#if AFN_B1 & 8
static void h_setMaxCount(id self, SEL _cmd, NSInteger n) {
    NSString *cn = NSStringFromClass([self class]);
    BOOL picker = [cn containsString:@"ImagePicker"] || [cn containsString:@"AssetPicker"]
               || [cn containsString:@"PhotoPicker"] || [cn containsString:@"Album"];
    if (ON1(@"overLimitPhotos") && picker)
        n = [[AFNConfig shared] int:@"imageMaxCount" def:30000];
    IMP op = AFNOrigIMP(self, _cmd);
    if (op) ((void (*)(id, SEL, NSInteger))op)(self, _cmd, n);
}
#endif

#pragma mark bit4 去广告

#if AFN_B1 & 16
static id h_getAdvertiseInfo(id self, SEL _cmd, id arg) {
    if (ON1(@"adsEnabled")) return nil;
    IMP op = AFNOrigIMP(self, _cmd);
    return op ? ((id (*)(id, SEL, id))op)(self, _cmd, arg) : nil;
}

static BOOL h_isAdvertiseValid(id self, SEL _cmd, id a, id b) {
    if (ON1(@"adsEnabled")) return NO;
    IMP op = AFNOrigIMP(self, _cmd);
    return op ? ((BOOL (*)(id, SEL, id, id))op)(self, _cmd, a, b) : NO;
}
#endif

#pragma mark 安装

void AFNInstallBatch1(void) {
    // 精确类名白名单：类名来自原插件二进制里读到的真实微信类
    NSArray *msgCls   = @[@"CMessageMgr", @"MMMessageMgr", @"MMMsgLogicMgr",
                          @"CMessageService", @"MMMessageService", @"MessageService"];
    NSArray *inputCls = @[@"CMessageMgr", @"MMMessageMgr", @"MMSessionService",
                          @"MMSessionMgr", @"SessionService"];
    NSArray *pickerCls= @[@"MMImagePickerController", @"MMAssetPickerController",
                          @"MMImagePickerViewController", @"MMAssetPickerViewController"];
    NSArray *adCls    = @[@"MagicAdPushMgrService", @"MMAdvertiseMgr", @"MMAdvertiseLogic",
                          @"MMAdLogic", @"AdvertiseMgr"];

#if AFN_B1 & 1
    AFNHookNamed(msgCls, @"onRevokeMsg:", (IMP)h_onRevokeMsg);
    AFNHookNamed(msgCls, @"AsyncOnAddMsg:MsgWrap:", (IMP)h_messageEntry);
    AFNHookNamed(msgCls, @"AddMsg:MsgWrap:", (IMP)h_messageEntry);
#endif
#if AFN_B1 & 2
    AFNHookNamed(inputCls, @"trySendTyping:", (IMP)h_trySendTyping);
#endif
#if AFN_B1 & 4
    AFNHookMsg([UITableView class], @selector(setSeparatorStyle:), (IMP)h_setSeparatorStyle, NULL);
#endif
#if AFN_B1 & 8
    AFNHookNamed(pickerCls, @"setMaxCount:", (IMP)h_setMaxCount);
#endif
#if AFN_B1 & 16
    AFNHookNamed(adCls, @"getAdvertiseInfoForItem:", (IMP)h_getAdvertiseInfo);
    AFNHookNamed(adCls, @"IsAdvertiseDataValid:dataItem:", (IMP)h_isAdvertiseValid);
#endif

    AFNLog(@"[B1] done (mask=%d, hooks=%d)", AFN_B1, gAFNHookCount);
}
