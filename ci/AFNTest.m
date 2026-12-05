// 空壳 dylib：只验证「能不能被 TrollFools 注入而不崩」
#import <Foundation/Foundation.h>
__attribute__((constructor))
static void AFNTestLoad(void) {
    NSLog(@"[AFNTest] dylib loaded, nothing else");
}
