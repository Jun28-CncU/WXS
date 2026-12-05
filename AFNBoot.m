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

#define STATE_PATH @"/var/mobile/Library/Preferences/com.afnlite.state.plist"

static NSInteger AFNLoadFailCount(void) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:STATE_PATH];
    return [d[@"bootFailCount"] integerValue];
}

static void AFNStoreFailCount(NSInteger n) {
    [@{@"bootFailCount": @(n)} writeToFile:STATE_PATH atomically:YES];
}

// 启动即置脏标记，10 秒后清掉；若中途崩溃（标记没被清），下次计数 +1
static void AFNArmCrashGuard(void) {
    AFNStoreFailCount(AFNLoadFailCount() + 1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        AFNStoreFailCount(0);
        AFNLog(@"boot ok, crash counter cleared");
    });
}

__attribute__((constructor))
static void AFNBoot(void) {
    @autoreleasepool {
        AFNLog(@"==== AFNLite load, failCount=%ld ====", (long)AFNLoadFailCount());
        NSInteger fails = AFNLoadFailCount();
        if (fails >= 2) {
            AFNLog(@"!! 连续启动崩溃，已自动停用全部 hook。删掉 %@ 可恢复。", STATE_PATH);
            return;
        }
        AFNArmCrashGuard();

        if (fails == 1) {
            // 上次启动崩过 → 只装最稳的一批，保证微信能用
            AFNLog(@"!! 进入安全模式：只加载批次 1");
            AFNInstallBatch1();
        } else {
            AFNInstallBatch1();
            AFNInstallBatch2();
            AFNInstallBatch3();
            AFNInstallBatch4();
        }

        AFNRegisterConfigObserver();
        AFNLog(@"==== all batches installed ====");
    }
}
