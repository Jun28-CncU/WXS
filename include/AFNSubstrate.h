#ifndef AFN_SUBSTRATE_H
#define AFN_SUBSTRATE_H
#import <objc/runtime.h>

// 只声明我们用到的两个符号，运行时由 CydiaSubstrate 提供。
// 这样 Linux 上也能编译（链接时 -Wl,-undefined,dynamic_lookup）。
extern void MSHookMessageEx(Class _class, SEL sel, IMP imp, IMP *result);
extern void MSHookFunction(void *symbol, void *hook, void **old);

#endif
