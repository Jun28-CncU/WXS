#ifndef AFN_SUBSTRATE_H
#define AFN_SUBSTRATE_H
#import <objc/runtime.h>
// 故意不在链接期引用 MSHookMessageEx。
// 它通过 dlsym(RTLD_DEFAULT, ...) 在运行时解析（见 AFNHookKit.m 的 AFNHookMsg）。
// 这样即使设备没有 CydiaSubstrate / ElleKit，dyld 也不会因找不到符号而杀死微信。
#endif
