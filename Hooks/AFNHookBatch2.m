#import <Foundation/Foundation.h>
#include <sys/stat.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "AFNSubstrate.h"
#import "AFNConfig.h"
#import "AFNHookKit.h"

// ===== 批次 2：界面层 =====
// 纯色背景 / 列表分组 / 小工具栏 / 详情卡片 / 禁用热更新 / 删除会话撤销提示

static inline BOOL ON2(NSString *k) { return [[AFNConfig shared] on:k]; }

#pragma mark - 1 纯色背景

static void (*o_viewDidLoad)(id, SEL);
static void h_viewDidLoad(id self, SEL _cmd) {
    if (o_viewDidLoad) o_viewDidLoad(self, _cmd);
    if (!ON2(@"pureColorBackground")) return;
    NSString *cn = NSStringFromClass([self class]);
    if (![cn hasPrefix:@"MM"] && ![cn hasPrefix:@"New"] && ![cn hasPrefix:@"Chat"]) return;
    @try {
        UIViewController *vc = (UIViewController *)self;
        if (vc.isViewLoaded) vc.view.backgroundColor = [UIColor systemBackgroundColor];
        UITableView *tv = AFNFindTableView(self);
        if (tv) tv.backgroundColor = [UIColor systemBackgroundColor];
    } @catch (__unused NSException *e) {}
}

#pragma mark - 2 列表分组

static NSInteger gGroupIdx = 0;                                      // 0全部 1私聊 2群聊 3公众号
static NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *gRowMap;

static BOOL AFNSessionMatches(NSString *un, NSInteger g) {
    if (!un.length) return YES;
    BOOL isGroup = [un hasSuffix:@"@chatroom"];
    BOOL isMP    = [un hasPrefix:@"gh_"] || [un containsString:@"@app"];
    switch (g) {
        case 1: return !isGroup && !isMP;
        case 2: return isGroup;
        case 3: return isMP;
        default: return YES;
    }
}

static NSArray *AFNSessionArray(id vc) {
    for (NSString *k in @[@"m_arrSession", @"m_sessionList", @"m_sessions",
                          @"m_arrSessionData", @"sessionList", @"_sessionList"]) {
        @try {
            id v = [vc valueForKey:k];
            if ([v isKindOfClass:[NSArray class]] && [v count]) return v;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}

static NSInteger h_numRows(id self, SEL _cmd, UITableView *tv, NSInteger section) {
    IMP op = AFNOrigIMP(self, _cmd);
    NSInteger n = op ? ((NSInteger (*)(id, SEL, UITableView *, NSInteger))op)(self, _cmd, tv, section) : 0;
    if (gGroupIdx == 0 || !ON2(@"listGrouping") || section != 0) return n;
    NSArray *arr = AFNSessionArray(self);
    if (!arr || (NSInteger)arr.count != n) return n;
    NSMutableArray *map = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)arr.count; i++) {
        id s = arr[i];
        NSString *un = nil;
        @try { un = [s valueForKey:@"m_nsUserName"] ?: [s valueForKey:@"userName"]; }
        @catch (__unused NSException *e) {}
        if ([un isKindOfClass:[NSString class]] && AFNSessionMatches(un, gGroupIdx))
            [map addObject:@(i)];
    }
    gRowMap[NSStringFromClass([self class])] = map;
    return (NSInteger)map.count;
}

static id h_cellForRow(id self, SEL _cmd, UITableView *tv, NSIndexPath *ip) {
    IMP op = AFNOrigIMP(self, _cmd);
    if (!op) return nil;
    NSArray *map = gRowMap[NSStringFromClass([self class])];
    if (gGroupIdx == 0 || !ON2(@"listGrouping") || !map
        || ip.section != 0 || ip.row >= (NSInteger)map.count) {
        return ((id (*)(id, SEL, UITableView *, NSIndexPath *))op)(self, _cmd, tv, ip);
    }
    NSIndexPath *real = [NSIndexPath indexPathForRow:[map[ip.row] integerValue] inSection:0];
    return ((id (*)(id, SEL, UITableView *, NSIndexPath *))op)(self, _cmd, tv, real);
}

@interface AFNGroupGesture : NSObject
@property (nonatomic, weak) UIViewController *vc;
- (void)onPan:(UIPanGestureRecognizer *)g;
@end

@implementation AFNGroupGesture
- (void)onPan:(UIPanGestureRecognizer *)g {
    if (!ON2(@"listGrouping")) return;
    if (g.state != UIGestureRecognizerStateEnded) return;
    CGPoint t = [g translationInView:g.view];
    if (fabs(t.x) < 60) return;
    gGroupIdx = (gGroupIdx + (t.x < 0 ? 1 : 3)) % 4;
    UITableView *tv = AFNFindTableView(self.vc);
    [tv reloadData];
    AFNLog(@"[B2] group -> %ld", (long)gGroupIdx);
}
@end

static AFNGroupGesture *gGroupGesture;

static void AFNInstallGroupGesture(id self, SEL _cmd) {
    // 在会话列表出现后挂手势，避免在 root 上拦截正常滑动
    if (!ON2(@"listGrouping") || gGroupGesture) return;
    UIViewController *vc = (UIViewController *)self;
    gGroupGesture = [AFNGroupGesture new];
    gGroupGesture.vc = vc;
    UIPanGestureRecognizer *p = [[UIPanGestureRecognizer alloc]
        initWithTarget:gGroupGesture action:@selector(onPan:)];
    p.delegate = (id<UIGestureRecognizerDelegate>)gGroupGesture;
    p.cancelsTouchesInView = NO;
    [vc.view addGestureRecognizer:p];
    AFNLog(@"[B2] group gesture attached to %@", NSStringFromClass([self class]));
}

#pragma mark - 3 小工具栏

static UIView *gToolbar;

static UIView *AFNMakeToolbar(UIViewController *vc) {
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, vc.view.bounds.size.width, 46)];
    bar.backgroundColor = [UIColor clearColor];
    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:bar.bounds];
    sv.showsHorizontalScrollIndicator = NO;
    NSArray *items = @[@"相册", @"拍摄", @"位置", @"红包", @"转账", @"语音"];
    NSArray *sels  = @[@"openAlbum:", @"openCamera:", @"openLocation:", @"openRedEnvelop:", @"openTransfer:", @"openVoice:"];
    CGFloat x = 8;
    for (NSUInteger i = 0; i < items.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(x, 4, 56, 38);
        [b setTitle:items[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13];
        b.backgroundColor = [UIColor secondarySystemBackgroundColor];
        b.layer.cornerRadius = 8;
        [b addTarget:vc action:NSSelectorFromString(sels[i]) forControlEvents:UIControlEventTouchUpInside];
        b.tag = 1000 + i;
        [sv addSubview:b];
        x += 62;
    }
    sv.contentSize = CGSizeMake(x, 46);
    [bar addSubview:sv];
    return bar;
}

static void (*o_chatViewAppear)(id, SEL, BOOL);
static void h_chatViewAppear(id self, SEL _cmd, BOOL animated) {
    if (o_chatViewAppear) o_chatViewAppear(self, _cmd, animated);
    if (!ON2(@"smallToolbar") || gToolbar) return;
    UIViewController *vc = (UIViewController *)self;
    UIView *inputBar = nil;
    for (UIView *v in vc.view.subviews) {
        NSString *cn = NSStringFromClass([v class]);
        if ([cn containsString:@"InputTool"] || [cn containsString:@"ChatBox"]
            || [cn containsString:@"ToolView"]) { inputBar = v; break; }
    }
    if (!inputBar) { AFNLog(@"[B2] toolbar: input bar not found"); return; }
    gToolbar = AFNMakeToolbar(vc);
    gToolbar.frame = CGRectMake(0, inputBar.frame.origin.y - 46,
                                vc.view.bounds.size.width, 46);
    gToolbar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    [inputBar.superview insertSubview:gToolbar aboveSubview:inputBar];
    AFNLog(@"[B2] toolbar injected");
}

#pragma mark - 4 详情卡片

static NSInteger h_numSections(id self, SEL _cmd, UITableView *tv) {
    IMP op = AFNOrigIMP(self, _cmd = @selector(numberOfSectionsInTableView:));
    NSInteger n = op ? ((NSInteger (*)(id, SEL, UITableView *))op)(self, @selector(numberOfSectionsInTableView:), tv) : 0;
    return ON2(@"detailCard") ? n + 1 : n;
}
static NSInteger h_detailRows(id self, SEL _cmd, UITableView *tv, NSInteger section) {
    NSInteger total = h_numSections(self, _cmd, tv);
    if (ON2(@"detailCard") && section == total - 1) return 2;
    IMP op = AFNOrigIMP(self, _cmd);
    return op ? ((NSInteger (*)(id, SEL, UITableView *, NSInteger))op)(self, _cmd, tv, section) : 0;
}
static id h_detailCell(id self, SEL _cmd, UITableView *tv, NSIndexPath *ip) {
    NSInteger total = h_numSections(self, _cmd, tv);
    if (ON2(@"detailCard") && ip.section == total - 1) {
        static NSString *cid = @"AFNDetailCell";
        UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:cid];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:cid];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        cell.textLabel.text = ip.row == 0 ? @"微信号" : @"备注";
        cell.detailTextLabel.text = @"—";
        return cell;
    }
    IMP op = AFNOrigIMP(self, _cmd);
    return op ? ((id (*)(id, SEL, UITableView *, NSIndexPath *))op)(self, _cmd, tv, ip) : nil;
}

#pragma mark - 5 禁用热更新（锁定目录，不删文件）

static void AFNInstallHotfixLock(void) {
    if (!ON2(@"hotfixLock")) return;
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSString *lib = [NSHomeDirectory() stringByAppendingPathComponent:@"Library"];
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *name in [fm contentsOfDirectoryAtPath:lib error:nil]) {
            if ([name.lowercaseString containsString:@"hotfix"]) {
                NSString *p = [lib stringByAppendingPathComponent:name];
                chmod(p.fileSystemRepresentation, 0555);
                AFNLog(@"[B2] hotfix locked: %@", p);
            }
        }
    });
}

#pragma mark - 6 删除会话撤销提示

static id (*o_showToast)(id, SEL, id);
static id h_showToast(id self, SEL _cmd, id arg) {
    if (ON2(@"disableDeleteUndoTip") && [arg isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)arg;
        if ([s containsString:@"撤销"] || [s containsString:@"已删除"]) {
            AFNLog(@"[B2] toast suppressed: %@", s);
            return nil;
        }
    }
    return o_showToast ? o_showToast(self, _cmd, arg) : nil;
}

#pragma mark - 安装

void AFNInstallBatch2(void) {
    gRowMap = [NSMutableDictionary dictionary];

    AFNHookMsg([UIViewController class], @selector(viewDidLoad),
                    (IMP)h_viewDidLoad, (IMP *)&o_viewDidLoad);

    for (NSString *cn in @[@"MMSessionListViewController", @"ChatBoxSessionListViewController"]) {
        Class c = NSClassFromString(cn);
        if (!c) continue;
        if (class_getInstanceMethod(c, @selector(tableView:numberOfRowsInSection:))) {
            AFNHookMethod(cn, @"tableView:numberOfRowsInSection:", (IMP)h_numRows, NULL);
            AFNHookMethod(cn, @"tableView:cellForRowAtIndexPath:", (IMP)h_cellForRow, NULL);
        }
        AFNHookMethod(cn, @"viewDidAppear:", (IMP)AFNInstallGroupGesture, NULL);
        AFNLog(@"[B2] grouping hooked on %@", cn);
    }

    for (NSString *cn in @[@"BaseMsgContentViewController", @"MMChatViewController",
                           @"ChatRoomViewController"]) {
        AFNHookMethod(cn, @"viewDidAppear:", (IMP)h_chatViewAppear, (IMP *)&o_chatViewAppear);
    }

    for (NSString *cn in @[@"ContactInfoViewController", @"ChatRoomInfoViewController"]) {
        Class c = NSClassFromString(cn);
        if (!c) continue;
        if (class_getInstanceMethod(c, @selector(numberOfSectionsInTableView:))) {
            AFNHookMethod(cn, @"numberOfSectionsInTableView:", (IMP)h_numSections, NULL);
            AFNHookMethod(cn, @"tableView:numberOfRowsInSection:", (IMP)h_detailRows, NULL);
            AFNHookMethod(cn, @"tableView:cellForRowAtIndexPath:", (IMP)h_detailCell, NULL);
            AFNLog(@"[B2] detail card on %@", cn);
        }
    }

    AFNInstallHotfixLock();
    AFNHookAll(@"showToast:", (IMP)h_showToast);
    for (NSString *s in @[@"showTip:", @"showToastMessage:", @"showErrorTip:"])
        AFNHookAll(s, (IMP)h_showToast);

    AFNLog(@"[B2] done");
}
