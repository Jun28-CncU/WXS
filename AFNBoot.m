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

static void AFNInstallAll(void) {
    @autoreleasepool {
        if (gAFNInstalled) return;
        gAFNInstalled = YES;
        NSDate *t0 = [NSDate date];
        NSInteger fails = AFNLoadFailCount();
        if (fails >= 2) {
            AFNLog(@"!! 连续启动崩溃，已停用全部 hook。删掉 %@ 可恢复。", STATE_PATH);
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
        AFNLog(@"install done in %.2fs", -[t0 timeIntervalSinceNow]);

#if AFN_DIAG
        NSString *msg = [NSString stringWithFormat:
            @"substrate: %@\n已挂 hook: %d\n耗时: %.2fs\nstage: %ld",
            AFNSubstrateAvailable() ? @"可用" : @"不可用",
            gAFNHookCount, -[t0 timeIntervalSinceNow], (long)stage];
        dispatch_async(dispatch_get_main_queue(), ^{
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"AFNLite 诊断"
                message:msg preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
            [AFNRootVC() presentViewController:a animated:YES completion:nil];
        });
#endif
    }
}

// 关键：不能在 dyld 初始化阶段就遍历/初始化系统类。
// 推迟到 App 完成启动、主线程空闲后再装 hook，此时类的 +initialize
// 已经由微信自己按正确顺序跑过，不会再因过早初始化而抛异常。
__attribute__((constructor))
static void AFNBoot(void) {
    @autoreleasepool {
        AFNLog(@"==== AFNLite load, failCount=%ld ====", (long)AFNLoadFailCount());
        if (AFNLoadFailCount() >= 2) return;      // 熔断：连构造函数都不干活
        AFNStoreFailCount(AFNLoadFailCount() + 1); // 置脏，10 秒后清零
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            AFNStoreFailCount(0);
            AFNLog(@"boot ok, crash counter cleared");
        });
        // 扫描类表很重，放后台线程，绝不能卡主线程
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                AFNInstallAll();
            });
        });
    }
}
