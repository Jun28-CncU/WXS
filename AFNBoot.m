#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "AFNSubstrate.h"
#import "AFNConfig.h"
#import "AFNHookKit.h"

void AFNInstallBatch1(void);
void AFNInstallBatch2(void);
void AFNInstallBatch3(void);
void AFNInstallBatch4(void);

#ifndef AFN_STAGE
#define AFN_STAGE 4
#endif

#define STATE_PATH @"/var/mobile/Library/Preferences/com.afnlite.state.plist"

static NSInteger AFNLoadFailCount(void) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:STATE_PATH];
    return [d[@"bootFailCount"] integerValue];
}

static void AFNStoreFailCount(NSInteger n) {
    [@{@"bootFailCount": @(n)} writeToFile:STATE_PATH atomically:YES];
}

static BOOL gAFNInstalled = NO;


#if AFN_DIAG
static UIWindow *gAFNDiagWin;

@interface AFNDiagCloser : NSObject
+ (void)closeDiag;
@end
@implementation AFNDiagCloser
+ (void)closeDiag { gAFNDiagWin.hidden = YES; gAFNDiagWin = nil; }
@end
static UILabel *gAFNDiagLabel;
static int gAFNDiagTries = 0;

static void AFNShowDiag(NSString *msg) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!gAFNDiagWin) {
            UIWindowScene *ws = nil;
            for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                if ([sc isKindOfClass:[UIWindowScene class]]) { ws = (UIWindowScene *)sc; break; }
            }
            if (!ws) {
                if (gAFNDiagTries++ < 20) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_MSEC * 500),
                                                         dispatch_get_main_queue(), ^{ AFNShowDiag(msg); });
                return;
            }
            gAFNDiagWin = [[UIWindow alloc] initWithWindowScene:ws];
            gAFNDiagWin.windowLevel = UIWindowLevelAlert + 1000;
            gAFNDiagWin.frame = [UIScreen mainScreen].bounds;
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
                initWithTarget:[AFNDiagCloser class] action:@selector(closeDiag)];
            [gAFNDiagWin addGestureRecognizer:tap];
            gAFNDiagLabel = [[UILabel alloc] initWithFrame:gAFNDiagWin.bounds];
            gAFNDiagLabel.numberOfLines = 0;
            gAFNDiagLabel.textAlignment = NSTextAlignmentCenter;
            gAFNDiagLabel.font = [UIFont boldSystemFontOfSize:19];
            gAFNDiagLabel.textColor = [UIColor whiteColor];
            gAFNDiagLabel.backgroundColor = [UIColor colorWithRed:0.6 green:0 blue:0 alpha:0.92];
            [gAFNDiagWin addSubview:gAFNDiagLabel];
            UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
            close.frame = CGRectMake(0, 0, 160, 44);
            close.center = CGPointMake(gAFNDiagWin.bounds.size.width / 2,
                                       gAFNDiagWin.bounds.size.height - 80);
            [close setTitle:@"关闭" forState:UIControlStateNormal];
            [close setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
            close.titleLabel.font = [UIFont boldSystemFontOfSize:18];
            close.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
            close.layer.cornerRadius = 8;
            [close addTarget:[AFNDiagCloser class] action:@selector(closeDiag)
                    forControlEvents:UIControlEventTouchUpInside];
            [gAFNDiagWin addSubview:close];
            gAFNDiagWin.hidden = NO;
        }
        gAFNDiagLabel.text = msg;
    });
}
#endif

static void AFNInstallAll(void) {
    @autoreleasepool {
        if (gAFNInstalled) return;
        gAFNInstalled = YES;
        NSDate *t0 = [NSDate date];
        NSInteger failsReal = AFNLoadFailCount();
        NSInteger fails = failsReal;
#if AFN_DIAG
        fails = 0;   // 诊断版无条件安装
#endif
        if (fails >= 2) {
            AFNLog(@"!! 连续启动崩溃，已停用全部 hook。删掉 %@ 可恢复。", STATE_PATH);
            AFNStoreFailCount(0);
            return;
        }
        NSInteger stage = AFN_STAGE;
        if (fails == 1 && stage > 1) stage = 1;   // 上次崩过 → 只装批次 1
        AFNLog(@"install begin, stage=%ld, fails=%ld", (long)stage, (long)fails);
        if (stage >= 1) AFNInstallBatch1();
        if (stage >= 2) AFNInstallBatch2();
        if (stage >= 3) AFNInstallBatch3();
        if (stage >= 4) AFNInstallBatch4();
        AFNRegisterConfigObserver();
        AFNStoreFailCount(0);          // 安装成功即清零，不再依赖 10 秒计时
        AFNLog(@"install done in %.2fs", -[t0 timeIntervalSinceNow]);

#if AFN_DIAG
        AFNShowDiag([NSString stringWithFormat:
            @"AFNLite 诊断\n\nsubstrate: %@\n已挂 hook: %d\n耗时: %.2fs\nstage: %ld\nfails: %ld\n\n%@",
            AFNSubstrateAvailable() ? @"可用 ✅" : @"不可用 ❌",
            gAFNHookCount, -[t0 timeIntervalSinceNow], (long)stage, (long)failsReal,
            AFNHookedNames()]);
#endif
    }
}

// 关键：不能在 dyld 初始化阶段就遍历/初始化系统类。
// 推迟到 App 完成启动、主线程空闲后再装 hook，此时类的 +initialize
// 已经由微信自己按正确顺序跑过，不会再因过早初始化而抛异常。
__attribute__((constructor))
static void AFNBoot(void) {
    @autoreleasepool {
        NSInteger fails = AFNLoadFailCount();
        AFNLog(@"==== AFNLite load, failCount=%ld ====", (long)fails);
#if AFN_DIAG
        AFNShowDiag(@"AFNLite 已载入\n等待安装 hook…");
        fails = 0;                       // 诊断版无视熔断
#else
        if (fails >= 2) {                // 连续崩溃 → 完全停用
            AFNLog(@"!! 熔断中：删除 %@ 可恢复", STATE_PATH);
            return;
        }
#endif
        AFNStoreFailCount(fails + 1);     // 置脏；安装成功后由 AFNInstallAll 清零

        // 装 hook 可能触发类的 +initialize，必须放在 App 起来之后
        // 用 DEFAULT 优先级后台队列：既不会被启动期饿死（UTILITY 会），也不卡主线程
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
                AFNInstallAll();
            });
        });
    }
}
