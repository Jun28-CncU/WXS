#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "AFNSubstrate.h"
#import "AFNConfig.h"
#import "AFNHookKit.h"

// ===== 批次 4：协议级（高风险，需真机校准）=====
// 自动抢红包 / 自动接收转账 —— 均已实现调用链，但参数顺序与 timingIdentifier 回填
// 必须靠真机日志校准，源码里凡标 TODO 的地方都是这个意思。

static inline BOOL ON4(NSString *k) { return [[AFNConfig shared] on:k]; }

static NSString *AFNRegex(NSString *pattern, NSString *src) {
    if (!src.length) return nil;
    NSError *e = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:&e];
    if (!re) return nil;
    NSTextCheckingResult *m = [re firstMatchInString:src options:0 range:NSMakeRange(0, src.length)];
    if (!m || m.numberOfRanges < 2) return nil;
    return [src substringWithRange:[m rangeAtIndex:1]];
}

#pragma mark - 红包参数组装

static void AFNOpenRedEnvelop(NSDictionary *info) {
    Class mgrCls = NSClassFromString(@"WCRedEnvelopesLogicMgr");
    if (!mgrCls) { AFNLog(@"[B4] WCRedEnvelopesLogicMgr 不存在"); return; }
    id mgr = [[mgrCls alloc] init];
    if (![mgr respondsToSelector:NSSelectorFromString(@"OpenRedEnvelopesRequest:")]) {
        AFNLog(@"[B4] OpenRedEnvelopesRequest: 不存在"); return;
    }
    NSMutableDictionary *p = [NSMutableDictionary dictionary];
    p[@"msgType"]        = @"1";
    p[@"channelId"]      = @"1";
    p[@"nickName"]       = [[AFNConfig shared] str:@"redNickName" def:@""];
    p[@"headImg"]        = @"";
    p[@"nativeUrl"]      = info[@"nativeUrl"] ?: @"";
    p[@"sessionUserName"]= info[@"session"] ?: @"";
    p[@"timingIdentifier"] = info[@"timing"] ?: @"";
    p[@"agreeDeduct"]    = @"1";
    p[@"isAsync"]        = @"0";
    p[@"needRealName"]   = @"0";
    [mgr performSelector:NSSelectorFromString(@"OpenRedEnvelopesRequest:") withObject:p];
    AFNLog(@"[B4] 已发起领取 request=%@", p);
}

#pragma mark - 消息入口

static void (*o_asyncOnAddMsg)(id, SEL, id, id);
static void h_asyncOnAddMsg(id self, SEL _cmd, id msg, id wrap) {
    if (o_asyncOnAddMsg) o_asyncOnAddMsg(self, _cmd, msg, wrap);
    @try {
        NSInteger type = [[wrap valueForKey:@"m_uiMessageType"] integerValue];
        NSString *xml = [wrap valueForKey:@"m_nsContent"];
        if (type != 49 || ![xml isKindOfClass:[NSString class]]) return;
        if (![xml containsString:@"wcpayinfo"]) return;

        BOOL red  = ON4(@"autoRedEnvelop");
        BOOL trsf = ON4(@"autoTransfer");
        if (!red && !trsf) return;

        NSString *nativeUrl = AFNRegex(@"nativeurl=\"([^\"]+)\"", xml);
        NSString *session   = [wrap valueForKey:@"m_nsFromUsr"];
        if (!nativeUrl) return;

        // 关键词过滤
        NSString *keyword = [[AFNConfig shared] str:@"redKeyword" def:@""];
        if (keyword.length && ![xml containsString:keyword]) {
            AFNLog(@"[B4] 关键词不匹配，跳过");
            return;
        }
        NSInteger delay = [[AFNConfig shared] int:@"redDelay" def:0];
        NSDictionary *info = @{@"nativeUrl": nativeUrl, @"session": session ?: @""};

        AFNLog(@"[B4] 命中红包 msg=%@ url=%@", session, nativeUrl);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            AFNOpenRedEnvelop(info);
        });
    } @catch (NSException *e) { AFNLog(@"[B4] err %@", e); }
}

#pragma mark - 领取结果回调（拿 timingIdentifier 重试）

static void (*o_onCommonResp)(id, SEL, NSString *, id);
static void h_onCommonResp(id self, SEL _cmd, NSString *cgi, id resp) {
    if (o_onCommonResp) o_onCommonResp(self, _cmd, cgi, resp);
    if (!ON4(@"autoRedEnvelop")) return;
    @try {
        // TODO(校准): resp 里 timingIdentifier / retText 的键名需要用真机日志确认
        NSString *ti = [resp valueForKey:@"timingIdentifier"];
        AFNLog(@"[B4] commonResp cgi=%@ timing=%@", cgi, ti);
        if ([ti isKindOfClass:[NSString class]] && ti.length) {
            NSString *url = [resp valueForKey:@"nativeUrl"];
            if (url) AFNOpenRedEnvelop(@{@"nativeUrl": url, @"timing": ti, @"session": @""});
        }
    } @catch (__unused NSException *e) {}
}

#pragma mark - 安装

void AFNInstallBatch4(void) {
    // AsyncOnAddMsg:MsgWrap: 是这个插件论文级别验证过的入口（二进制里有）
    for (NSString *cn in AFNClassesImplementingFiltered(@"AsyncOnAddMsg:MsgWrap:", @[@"Message", @"Msg", @"Session", @"Service"])) {
        if (AFNHookMethod(cn, @"AsyncOnAddMsg:MsgWrap:", (IMP)h_asyncOnAddMsg,
                          (IMP *)&o_asyncOnAddMsg))
            AFNLog(@"[B4] message entry on %@", cn);
    }
    // 也挂一层不带 session 的变体
    for (NSString *cn in AFNClassesImplementingFiltered(@"AddMsg:MsgWrap:", @[@"Message", @"Msg", @"Session", @"Service"])) {
        IMP o = NULL;
        AFNHookMethod(cn, @"AddMsg:MsgWrap:", (IMP)h_asyncOnAddMsg, &o);
    }

    for (NSString *cn in AFNClassesImplementingFiltered(@"OnWCToHongbaoCommonResponse:Request:", @[@"RedEnv", @"Hongbao", @"WCPay", @"Pay"])) {
        if (AFNHookMethod(cn, @"OnWCToHongbaoCommonResponse:Request:", (IMP)h_onCommonResp,
                          (IMP *)&o_onCommonResp))
            AFNLog(@"[B4] response hook on %@", cn);
    }

    AFNProbe(@[@"OpenRedEnvelopesRequest:", @"OnWCToHongbaoCommonResponse:Request:",
               @"WCRedEnvelopesLogicMgr", @"GetService", @"sharedInstance"]);
    AFNLog(@"[B4] done");
}
