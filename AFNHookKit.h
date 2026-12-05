#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "AFNSubstrate.h"

void AFNLog(NSString *fmt, ...);
NSArray<NSString *> *AFNClassesImplementing(NSString *selName);
// hints 为类名子串白名单（空=全量，很慢，避免在主线程用）
NSArray<NSString *> *AFNClassesImplementingFiltered(NSString *selName, NSArray<NSString *> *hints);
BOOL AFNClassHasMethod(Class c, SEL sel);
int  AFNHookNamed(NSArray<NSString *> *names, NSString *selName, IMP imp);
int  AFNHookAll(NSString *selName, IMP replacement);
IMP  AFNOrigIMP(id self, SEL sel);
void AFNProbe(NSArray<NSString *> *selNames);
void AFNRegisterConfigObserver(void);
BOOL AFNSubstrateAvailable(void);
extern int gAFNHookCount;
NSString *AFNHookedNames(void);
// 通过 dlsym 运行时解析 MSHookMessageEx，没有 CydiaSubstrate 时不会崩
BOOL AFNHookMsg(Class cls, SEL sel, IMP rep, IMP *orig);

// 单类单方法 hook（类或方法不存在时静默跳过，返回 NO）
BOOL AFNHookMethod(NSString *clsName, NSString *selName, IMP replacement, IMP *orig);
// 在类上新增/覆盖无参实例方法
BOOL AFNAddMethod(NSString *clsName, SEL sel, IMP imp, const char *types);

// 取当前 key window 的根控制器（注入 UI 用）
UIViewController *AFNRootVC(void);
// 取某个控制器里第一个 UITableView（按 ivar 名猜 + 视图树兜底）
UITableView *AFNFindTableView(id vc);
