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
static void (*o_onRevokeMsg)(id, SEL, id);
static void h_onRevokeMsg(id self, SEL _cmd, id arg) {
    if (ON1(@"preventRevoke")) { AFNLog(@"revoke blocked"); return; }
    if (o_onRevokeMsg) o_onRevokeMsg(self, _cmd, arg);
}
#endif

#pragma mark bit1 屏蔽输入状态

#if AFN_B1 & 2
static BOOL (*o_trySendTyping)(id, SEL, id);
static BOOL h_trySendTyping(id self, SEL _cmd, id arg) {
    if (ON1(@"blockTypingState")) return NO;
    return o_trySendTyping ? o_trySendTyping(self, _cmd, arg) : NO;
}
#endif

#pragma mark bit2 隐藏分割线

#if AFN_B1 & 4
static void (*o_setSeparatorStyle)(id, SEL, NSInteger);
static void h_setSeparatorStyle(id self, SEL _cmd, NSInteger style) {
    if (ON1(@"hideSeparatorLine")) style = 0;
    if (o_setSeparatorStyle) o_setSeparatorStyle(self, _cmd, style);
}
#endif

#pragma mark bit3 选图上限

#if AFN_B1 & 8
static void (*o_setMaxCount)(id, SEL, NSInteger);
static void h_setMaxCount(id self, SEL _cmd, NSInteger n) {
    NSString *cn = NSStringFromClass([self class]);
    BOOL picker = [cn containsString:@"ImagePicker"] || [cn containsString:@"AssetPicker"]
               || [cn containsString:@"PhotoPicker"] || [cn containsString:@"Album"];
    if (ON1(@"overLimitPhotos") && picker)
        n = [[AFNConfig shared] int:@"imageMaxCount" def:30000];
    if (o_setMaxCount) o_setMaxCount(self, _cmd, n);
}
#endif

#pragma mark bit4 去广告

#if AFN_B1 & 16
static id (*o_getAdvertiseInfo)(id, SEL, id);
static id h_getAdvertiseInfo(id self, SEL _cmd, id arg) {
    if (ON1(@"adsEnabled")) return nil;
    return o_getAdvertiseInfo ? o_getAdvertiseInfo(self, _cmd, arg) : nil;
}

static BOOL (*o_isAdvertiseValid)(id, SEL, id, id);
static BOOL h_isAdvertiseValid(id self, SEL _cmd, id a, id b) {
    if (ON1(@"adsEnabled")) return NO;
    return o_isAdvertiseValid ? o_isAdvertiseValid(self, _cmd, a, b) : NO;
}
#endif

#pragma mark 安装

void AFNInstallBatch1(void) {
    IMP o = NULL;

#if AFN_B1 & 1
    for (NSString *cn in AFNClassesImplementing(@"onRevokeMsg:")) {
        if (AFNHookMethod(cn, @"onRevokeMsg:", (IMP)h_onRevokeMsg, &o)) {
            o_onRevokeMsg = (void (*)(id, SEL, id))o;
            AFNLog(@"[B1] -[%@ onRevokeMsg:]", cn);
        }
    }
#endif

#if AFN_B1 & 2
    for (NSString *cn in AFNClassesImplementing(@"trySendTyping:")) {
        if (AFNHookMethod(cn, @"trySendTyping:", (IMP)h_trySendTyping, &o)) {
            o_trySendTyping = (BOOL (*)(id, SEL, id))o;
            AFNLog(@"[B1] -[%@ trySendTyping:]", cn);
        }
    }
#endif

#if AFN_B1 & 4
    if (AFNHookMsg([UITableView class], @selector(setSeparatorStyle:),
                   (IMP)h_setSeparatorStyle, (IMP *)&o_setSeparatorStyle))
        AFNLog(@"[B1] UITableView setSeparatorStyle");
#endif

#if AFN_B1 & 8
    for (NSString *cn in AFNClassesImplementing(@"setMaxCount:")) {
        if (AFNHookMethod(cn, @"setMaxCount:", (IMP)h_setMaxCount, &o)) {
            o_setMaxCount = (void (*)(id, SEL, NSInteger))o;
            AFNLog(@"[B1] -[%@ setMaxCount:]", cn);
        }
    }
#endif

#if AFN_B1 & 16
    for (NSString *cn in AFNClassesImplementing(@"getAdvertiseInfoForItem:")) {
        if (AFNHookMethod(cn, @"getAdvertiseInfoForItem:", (IMP)h_getAdvertiseInfo, &o))
            o_getAdvertiseInfo = (id (*)(id, SEL, id))o;
    }
    for (NSString *cn in AFNClassesImplementing(@"IsAdvertiseDataValid:dataItem:")) {
        if (AFNHookMethod(cn, @"IsAdvertiseDataValid:dataItem:", (IMP)h_isAdvertiseValid, &o))
            o_isAdvertiseValid = (BOOL (*)(id, SEL, id, id))o;
    }
    AFNLog(@"[B1] ads hooks installed");
#endif

    AFNLog(@"[B1] done (mask=%d)", AFN_B1);
}
