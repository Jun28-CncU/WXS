#import "AFNHookKit.h"
#import "AFNConfig.h"
#import <dlfcn.h>

typedef void (*AFNMSHookMsgFn)(Class, SEL, IMP, IMP *);
static AFNMSHookMsgFn gMSHookMsg = NULL;

BOOL AFNHookMsg(Class cls, SEL sel, IMP rep, IMP *orig) {
    if (!gMSHookMsg) gMSHookMsg = (AFNMSHookMsgFn)dlsym(RTLD_DEFAULT, "MSHookMessageEx");
    if (!gMSHookMsg) { AFNLog(@"!! 找不到 MSHookMessageEx：没装 CydiaSubstrate/ElleKit"); return NO; }
    gMSHookMsg(cls, sel, rep, orig);
    return YES;
}

static NSMutableDictionary<NSString *, id> *gOrig;
static NSString *gLogPath = @"/var/mobile/Library/Logs/AFNLite.log";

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

NSArray<NSString *> *AFNClassesImplementing(NSString *selName) {
    SEL sel = NSSelectorFromString(selName);
    NSMutableArray *out = [NSMutableArray array];
    int n = objc_getClassList(NULL, 0);
    if (n <= 0) return out;
    Class *buf = (Class *)malloc(sizeof(Class) * n);
    n = objc_getClassList(buf, n);
    for (int i = 0; i < n; i++) {
        if (class_getInstanceMethod(buf[i], sel)) [out addObject:NSStringFromClass(buf[i])];
    }
    free(buf);
    return out;
}

BOOL AFNHookMethod(NSString *clsName, NSString *selName, IMP replacement, IMP *orig) {
    Class c = NSClassFromString(clsName);
    if (!c) return NO;
    SEL sel = NSSelectorFromString(selName);
    Method m = class_getInstanceMethod(c, sel);
    if (!m) return NO;
    if (!gOrig) gOrig = [NSMutableDictionary dictionary];
    IMP o = method_getImplementation(m);
    AFNHookMsg(c, sel, replacement, &o);
    gOrig[[NSString stringWithFormat:@"%@|%@", clsName, selName]] = [NSValue valueWithPointer:o];
    if (orig) *orig = o;
    return YES;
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
