#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "AFNSubstrate.h"
#import "AFNConfig.h"
#import "AFNHookKit.h"

// ===== 批次 1：纯本地 UI，零协议 =====

static void (*o_onRevokeMsg)(id, SEL, id);
static void h_onRevokeMsg(id self, SEL _cmd, id arg) {
    if ([[AFNConfig shared] on:@"preventRevoke"]) { AFNLog(@"revoke blocked"); return; }
    if (o_onRevokeMsg) o_onRevokeMsg(self, _cmd, arg);
}

static BOOL (*o_trySendTyping)(id, SEL, id);
static BOOL h_trySendTyping(id self, SEL _cmd, id arg) {
    if ([[AFNConfig shared] on:@"blockTypingState"]) return NO;
    return o_trySendTyping ? o_trySendTyping(self, _cmd, arg) : NO;
}

static void (*o_setSeparatorStyle)(id, SEL, NSInteger);
static void h_setSeparatorStyle(id self, SEL _cmd, NSInteger style) {
    if ([[AFNConfig shared] on:@"hideSeparatorLine"]) style = 0;
    if (o_setSeparatorStyle) o_setSeparatorStyle(self, _cmd, style);
}

static void (*o_setMaxCount)(id, SEL, NSInteger);
static void h_setMaxCount(id self, SEL _cmd, NSInteger n) {
    NSString *cn = NSStringFromClass([self class]);
    BOOL picker = [cn containsString:@"ImagePicker"] || [cn containsString:@"AssetPicker"]
               || [cn containsString:@"PhotoPicker"] || [cn containsString:@"Album"];
    if ([[AFNConfig shared] on:@"overLimitPhotos"] && picker)
        n = [[AFNConfig shared] int:@"imageMaxCount" def:30000];
    if (o_setMaxCount) o_setMaxCount(self, _cmd, n);
}

static id (*o_getAdvertiseInfo)(id, SEL, id);
static id h_getAdvertiseInfo(id self, SEL _cmd, id arg) {
    if ([[AFNConfig shared] on:@"adsEnabled"]) return nil;
    return o_getAdvertiseInfo ? o_getAdvertiseInfo(self, _cmd, arg) : nil;
}

static BOOL (*o_isAdvertiseValid)(id, SEL, id, id);
static BOOL h_isAdvertiseValid(id self, SEL _cmd, id a, id b) {
    if ([[AFNConfig shared] on:@"adsEnabled"]) return NO;
    return o_isAdvertiseValid ? o_isAdvertiseValid(self, _cmd, a, b) : NO;
}

void AFNInstallBatch1(void) {
    IMP o = NULL;
    for (NSString *cn in AFNClassesImplementing(@"onRevokeMsg:")) {
        if (AFNHookMethod(cn, @"onRevokeMsg:", (IMP)h_onRevokeMsg, &o)) {
            o_onRevokeMsg = (void (*)(id, SEL, id))o;
            AFNLog(@"[B1] -[%@ onRevokeMsg:]", cn);
        }
    }
    for (NSString *cn in AFNClassesImplementing(@"trySendTyping:")) {
        if (AFNHookMethod(cn, @"trySendTyping:", (IMP)h_trySendTyping, &o)) {
            o_trySendTyping = (BOOL (*)(id, SEL, id))o;
            AFNLog(@"[B1] -[%@ trySendTyping:]", cn);
        }
    }
    MSHookMessageEx([UITableView class], @selector(setSeparatorStyle:),
                    (IMP)h_setSeparatorStyle, (IMP *)&o_setSeparatorStyle);

    for (NSString *cn in AFNClassesImplementing(@"setMaxCount:")) {
        if (AFNHookMethod(cn, @"setMaxCount:", (IMP)h_setMaxCount, &o)) {
            o_setMaxCount = (void (*)(id, SEL, NSInteger))o;
            AFNLog(@"[B1] -[%@ setMaxCount:]", cn);
        }
    }
    for (NSString *cn in AFNClassesImplementing(@"getAdvertiseInfoForItem:")) {
        if (AFNHookMethod(cn, @"getAdvertiseInfoForItem:", (IMP)h_getAdvertiseInfo, &o))
            o_getAdvertiseInfo = (id (*)(id, SEL, id))o;
    }
    for (NSString *cn in AFNClassesImplementing(@"IsAdvertiseDataValid:dataItem:")) {
        if (AFNHookMethod(cn, @"IsAdvertiseDataValid:dataItem:", (IMP)h_isAdvertiseValid, &o))
            o_isAdvertiseValid = (BOOL (*)(id, SEL, id, id))o;
    }
    AFNLog(@"[B1] done");
}
