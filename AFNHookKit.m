#import "AFNHookKit.h"
#import "AFNConfig.h"
#import <dlfcn.h>
#include <string.h>

static NSMutableDictionary<NSString *, id> *gOrig;
static NSString *gLogPath = @"/var/mobile/Library/Logs/AFNLite.log";

typedef void (*AFNMSHookMsgFn)(Class, SEL, IMP, IMP *);
static AFNMSHookMsgFn gMSHookMsg = NULL;
int gAFNHookCount = 0;
static NSMutableArray<NSString *> *gHookNames = nil;

BOOL AFNHookMsg(Class cls, SEL sel, IMP rep, IMP *orig) {
    if (!gMSHookMsg) gMSHookMsg = (AFNMSHookMsgFn)dlsym(RTLD_DEFAULT, "MSHookMessageEx");
    if (!gMSHookMsg) { AFNLog(@"!! 找不到 MSHookMessageEx：没装 CydiaSubstrate/ElleKit"); return NO; }
    IMP o = orig ? *orig : NULL;
    gMSHookMsg(cls, sel, rep, &o);
    if (orig) *orig = o;
    if (!gOrig) gOrig = [NSMutableDictionary dictionary];
    gOrig[[NSString stringWithFormat:@"%@|%@", NSStringFromClass(cls), NSStringFromSelector(sel)]]
        = [NSValue valueWithPointer:o];
    gAFNHookCount++;
    if (!gHookNames) gHookNames = [NSMutableArray array];
    [gHookNames addObject:[NSString stringWithFormat:@"%@.%@",
        NSStringFromClass(cls), NSStringFromSelector(sel)]];
    return YES;
}

void AFNLog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[AFNLite] %@", s);
    if ([[AFNConfig shared] on:@"debugLog"]) {
        [[NSFileManager defaultManager] createDirectoryAtPath:@"/var/mobile/Library/Logs"
                                  withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], s];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:gLogPath];
        if (!fh) [line writeToFile:gLogPath atomically:NO encoding:NSUTF8StringEncoding error:nil];
        else { [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile]; }
    }
}

// 注意：不能用 class_getInstanceMethod 来做存在性判断！
// 它会对每一个类触发 +initialize，而早期（dyld 初始化阶段）大量系统类
// 的 +initialize 会抛异常 → objc_terminate → SIGABRT（实测崩溃点）。
// class_copyMethodList 只读方法列表，不会初始化类。
BOOL AFNClassHasMethod(Class c, SEL sel) {
    for (Class k = c; k; k = class_getSuperclass(k)) {
        unsigned int n = 0;
        Method *ms = class_copyMethodList(k, &n);
        BOOL found = NO;
        for (unsigned int i = 0; i < n; i++) {
            if (method_getName(ms[i]) == sel) { found = YES; break; }
        }
        if (ms) free(ms);
        if (found) return YES;
    }
    return NO;
}

// 带类名预筛：全量扫 3 万个类会阻塞主线程，先用名字缩小范围
NSArray<NSString *> *AFNClassesImplementingFiltered(NSString *selName, NSArray<NSString *> *hints) {
    SEL sel = NSSelectorFromString(selName);
    NSMutableArray *out = [NSMutableArray array];
    int n = objc_getClassList(NULL, 0);
    if (n <= 0) return out;
    Class *buf = (Class *)malloc(sizeof(Class) * n);
    n = objc_getClassList(buf, n);
    for (int i = 0; i < n; i++) {
        const char *nm = class_getName(buf[i]);
        if (!nm) continue;
        BOOL skip = NO;
        if (hints.count) {
            skip = YES;
            for (NSString *h in hints) {
                if (strstr(nm, h.UTF8String)) { skip = NO; break; }
            }
        }
        if (skip) continue;
        if (AFNClassHasMethod(buf[i], sel)) [out addObject:NSStringFromClass(buf[i])];
    }
    free(buf);
    return out;
}

NSArray<NSString *> *AFNClassesImplementing(NSString *selName) {
    SEL sel = NSSelectorFromString(selName);
    NSMutableArray *out = [NSMutableArray array];
    int n = objc_getClassList(NULL, 0);
    if (n <= 0) return out;
    Class *buf = (Class *)malloc(sizeof(Class) * n);
    n = objc_getClassList(buf, n);
    for (int i = 0; i < n; i++) {
        if (AFNClassHasMethod(buf[i], sel)) [out addObject:NSStringFromClass(buf[i])];
    }
    free(buf);
    return out;
}

BOOL AFNHookMethod(NSString *clsName, NSString *selName, IMP replacement, IMP *orig) {
    Class c = NSClassFromString(clsName);
    if (!c) return NO;
    SEL sel = NSSelectorFromString(selName);
    if (!AFNClassHasMethod(c, sel)) return NO;
    Method m = class_getInstanceMethod(c, sel);
    if (!m) return NO;
    if (!gOrig) gOrig = [NSMutableDictionary dictionary];
    IMP o = method_getImplementation(m);
    if (!AFNHookMsg(c, sel, replacement, &o)) return NO;   // 计数/记录由 AFNHookMsg 统一处理
    gOrig[[NSString stringWithFormat:@"%@|%@", clsName, selName]] = [NSValue valueWithPointer:o];
    if (orig) *orig = o;
    return YES;
}

NSString *AFNHookedNames(void) {
    if (!gHookNames.count) return @"(未挂到任何 hook)";
    NSUInteger n = MIN(gHookNames.count, (NSUInteger)6);
    NSString *head = [[gHookNames subarrayWithRange:NSMakeRange(0, n)] componentsJoinedByString:@", "];
    return [NSString stringWithFormat:@"%@%@", head,
            gHookNames.count > n ? [NSString stringWithFormat:@" …(+%lu)", (unsigned long)(gHookNames.count - n)] : @""];
}

int AFNHookAll(NSString *selName, IMP replacement) {
    SEL sel = NSSelectorFromString(selName);
    if (!gOrig) gOrig = [NSMutableDictionary dictionary];
    int count = 0;
    for (NSString *cn in AFNClassesImplementing(selName)) {
        Class c = NSClassFromString(cn);
        Method m = class_getInstanceMethod(c, sel);
        if (!m) continue;
        IMP orig = method_getImplementation(m);
        AFNHookMsg(c, sel, replacement, &orig);
        gOrig[[NSString stringWithFormat:@"%@|%@", cn, selName]] = [NSValue valueWithPointer:orig];
        count++;
        AFNLog(@"hooked -[%@ %@]", cn, selName);
    }
    if (!count) AFNLog(@"WARN none implements %@", selName);
    return count;
}

// 按精确类名挂 hook（类不存在或方法不存在则跳过），返回成功数
int AFNHookNamed(NSArray<NSString *> *names, NSString *selName, IMP imp) {
    int n = 0;
    for (NSString *cn in names) {
        if (AFNHookMethod(cn, selName, imp, NULL)) { n++; AFNLog(@"hook -[%@ %@]", cn, selName); }
    }
    return n;
}

IMP AFNOrigIMP(id self, SEL sel) {
    NSString *k = [NSString stringWithFormat:@"%@|%@", NSStringFromClass([self class]), NSStringFromSelector(sel)];
    NSValue *v = gOrig[k];
    if (v) return [v pointerValue];
    Class c = object_getClass(self);
    while (c) {
        v = gOrig[[NSString stringWithFormat:@"%@|%@", NSStringFromClass(c), NSStringFromSelector(sel)]];
        if (v) return [v pointerValue];
        c = class_getSuperclass(c);
    }
    return NULL;
}

void AFNProbe(NSArray<NSString *> *selNames) {
    for (NSString *s in selNames) {
        NSArray *cs = AFNClassesImplementing(s);
        AFNLog(@"probe %@ -> %@", s, cs.count ? [cs componentsJoinedByString:@","] : @"(none)");
    }
}

BOOL AFNAddMethod(NSString *clsName, SEL sel, IMP imp, const char *types) {
    Class c = NSClassFromString(clsName);
    if (!c) return NO;
    return class_addMethod(c, sel, imp, types);
}

static void AFNOnConfigChanged(CFNotificationCenterRef c, void *obs, CFStringRef name,
                               const void *obj, CFDictionaryRef info) {
    [[AFNConfig shared] reload];
    AFNLog(@"config reloaded");
}

BOOL AFNSubstrateAvailable(void) {
    if (!gMSHookMsg) gMSHookMsg = (AFNMSHookMsgFn)dlsym(RTLD_DEFAULT, "MSHookMessageEx");
    return gMSHookMsg != NULL;
}

void AFNRegisterConfigObserver(void) {
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
        AFNOnConfigChanged, CFSTR("com.afnlite.changed"), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
}

UIViewController *AFNRootVC(void) {
    UIWindow *w = nil;
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if ([sc isKindOfClass:[UIWindowScene class]]) {
            for (UIWindow *x in ((UIWindowScene *)sc).windows) {
                if (x.isKeyWindow) { w = x; break; }
            }
        }
    }
    return w.rootViewController ?: [UIApplication sharedApplication].keyWindow.rootViewController;
}

UITableView *AFNFindTableView(id vc) {
    for (NSString *k in @[@"m_tableView", @"_tableView", @"tableView", @"m_table", @"table"]) {
        @try {
            id t = [vc valueForKey:k];
            if ([t isKindOfClass:[UITableView class]]) return t;
        } @catch (__unused NSException *e) {}
    }
    UIView *v = nil;
    if ([vc isKindOfClass:[UIViewController class]]) v = ((UIViewController *)vc).view;
    else if ([vc isKindOfClass:[UIView class]]) v = (UIView *)vc;
    if (!v) return nil;
    if ([v isKindOfClass:[UITableView class]]) return (UITableView *)v;
    for (UIView *s in v.subviews) {
        UITableView *t = AFNFindTableView(s);
        if (t) return t;
    }
    return nil;
}
