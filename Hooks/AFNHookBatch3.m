#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
#import "AFNSubstrate.h"
#import "AFNConfig.h"
#import "AFNHookKit.h"

// ===== 批次 3：消息链路 / 系统能力 =====
// 后台常驻(实现) / 系统相机(半自动) / 语音转发(探测式) / 消息直达(探测式)

static inline BOOL ON3(NSString *k) { return [[AFNConfig shared] on:k]; }

#pragma mark - 1 后台常驻（静音音频 + 后台任务续期）

static AVAudioPlayer *gSilentPlayer;
static UIBackgroundTaskIdentifier gBgTask;
static BOOL gBgTaskActive = NO;

static void AFNStartKeepAlive(void) {
    if (gSilentPlayer) return;
    NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:@"afn_silent.wav"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:p]) {
        uint32_t dataLen = 16000 * 2;
        NSMutableData *d = [NSMutableData data];
        uint32_t riffLen = 36 + dataLen;
        [d appendBytes:"RIFF" length:4]; [d appendBytes:&riffLen length:4];
        [d appendBytes:"WAVEfmt " length:8];
        uint32_t fmtLen = 16; uint16_t fmt = 1, ch = 1, bits = 16;
        uint32_t rate = 16000, byteRate = 32000; uint16_t align = 2;
        [d appendBytes:&fmtLen length:4]; [d appendBytes:&fmt length:2];
        [d appendBytes:&ch length:2];     [d appendBytes:&rate length:4];
        [d appendBytes:&byteRate length:4]; [d appendBytes:&align length:2];
        [d appendBytes:&bits length:2];
        [d appendBytes:"data" length:4]; [d appendBytes:&dataLen length:4];
        [d appendData:[NSMutableData dataWithLength:dataLen]];
        [d writeToFile:p atomically:YES];
    }
    NSError *err = nil;
    AVAudioSession *s = [AVAudioSession sharedInstance];
    [s setCategory:AVAudioSessionCategoryPlayback
       withOptions:AVAudioSessionCategoryOptionMixWithOthers error:&err];
    [s setActive:YES error:&err];
    gSilentPlayer = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:p] error:&err];
    gSilentPlayer.numberOfLoops = -1;
    gSilentPlayer.volume = 0.0;
    [gSilentPlayer play];
    AFNLog(@"[B3] keepalive started err=%@", err);
}

static void AFNRenewBgTask(void) {
    if (gBgTaskActive) {
        [[UIApplication sharedApplication] endBackgroundTask:gBgTask];
        gBgTaskActive = NO;
    }
    gBgTask = [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:^{
        AFNRenewBgTask();
    }];
    gBgTaskActive = YES;
}

static void (*o_appDidEnterBackground)(id, SEL, UIApplication *);
static void h_appDidEnterBackground(id self, SEL _cmd, UIApplication *app) {
    if (o_appDidEnterBackground) o_appDidEnterBackground(self, _cmd, app);
    if (ON3(@"keepAlive")) { AFNStartKeepAlive(); AFNRenewBgTask(); }
}

#pragma mark - 2 系统相机

@interface AFNCameraPicker : NSObject <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
+ (instancetype)shared;
- (void)present;
@end

@implementation AFNCameraPicker
+ (instancetype)shared {
    static AFNCameraPicker *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [AFNCameraPicker new]; });
    return s;
}
- (void)present {
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        AFNLog(@"[B3] camera unavailable"); return;
    }
    UIImagePickerController *pc = [UIImagePickerController new];
    pc.sourceType = UIImagePickerControllerSourceTypeCamera;
    pc.delegate = self;
    [AFNRootVC() presentViewController:pc animated:YES completion:nil];
}
- (void)imagePickerController:(UIImagePickerController *)picker
didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey,id> *)info {
    [picker dismissViewControllerAnimated:YES completion:nil];
    UIImage *img = info[UIImagePickerControllerOriginalImage];
    if (img) UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil);
    AFNLog(@"[B3] camera shot saved");
}
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}
@end

static void (*o_openCamera)(id, SEL, id);
static void h_openCamera(id self, SEL _cmd, id sender) {
    if (ON3(@"systemCamera")) { [[AFNCameraPicker shared] present]; return; }
    if (o_openCamera) o_openCamera(self, _cmd, sender);
}

#pragma mark - 3 语音转发

static BOOL (*o_canForward)(id, SEL);
static BOOL h_canForward(id self, SEL _cmd) {
    if (ON3(@"voiceForward")) {
        @try {
            NSInteger t = [[self valueForKey:@"m_uiMessageType"] integerValue];
            if (t == 34) return YES;
        } @catch (__unused NSException *e) {}
    }
    return o_canForward ? o_canForward(self, _cmd) : NO;
}

#pragma mark - 4 消息直达

static void (*o_didReceiveResp)(id, SEL, UNUserNotificationCenter *, UNNotificationResponse *,
                                void (^)(void));
static void h_didReceiveResp(id self, SEL _cmd, UNUserNotificationCenter *c,
                             UNNotificationResponse *resp, void (^completion)(void)) {
    if (ON3(@"messageDirect") && resp) {
        NSDictionary *ui = resp.notification.request.content.userInfo;
        NSString *un = ui[@"sessionUserName"] ?: ui[@"username"] ?: ui[@"m_nsUserName"];
        if ([un isKindOfClass:[NSString class]] && un.length) {
            AFNLog(@"[B3] direct open %@", un);
            Class chat = NSClassFromString(@"BaseMsgContentViewController");
            if (chat) {
                @try {
                    id vc = [[chat alloc] performSelector:NSSelectorFromString(@"initWithUserName:")
                                              withObject:un];
                    if (vc) [AFNRootVC().navigationController pushViewController:vc animated:YES];
                } @catch (__unused NSException *e) { AFNLog(@"[B3] direct open failed"); }
            }
        }
    }
    if (o_didReceiveResp) o_didReceiveResp(self, _cmd, c, resp, completion);
    else if (completion) completion();
}

#pragma mark - 安装

void AFNInstallBatch3(void) {
    for (NSString *cn in @[@"MMAppDelegate", @"WXAppDelegate"]) {
        if (AFNHookMethod(cn, @"applicationDidEnterBackground:", (IMP)h_appDidEnterBackground,
                          (IMP *)&o_appDidEnterBackground)) {
            AFNLog(@"[B3] keepalive hooked on %@", cn);
            break;
        }
    }

    for (NSString *sel in @[@"onTapCameraButton:", @"openCamera:", @"onCameraButtonClicked:"])
        for (NSString *cn in AFNClassesImplementingFiltered(sel, @[@"Chat", @"Msg", @"Message", @"Camera"]))
            AFNHookMethod(cn, sel, (IMP)h_openCamera, NULL);

    for (NSString *sel in @[@"canForward", @"isVoiceMsgCanForward", @"canForwardMessage"]) {
        NSArray *cs = AFNClassesImplementingFiltered(sel, @[@"Message", @"Msg", @"Wrap"]);
        for (NSString *cn in cs) AFNHookMethod(cn, sel, (IMP)h_canForward, NULL);
        if (cs.count) break;
    }

    for (NSString *cn in @[@"MMAppDelegate", @"WXAppDelegate"]) {
        if (AFNHookMethod(cn, @"userNotificationCenter:didReceiveNotificationResponse:withCompletionHandler:",
                          (IMP)h_didReceiveResp, (IMP *)&o_didReceiveResp)) break;
    }

    AFNProbe(@[@"openAlbum:", @"openLocation:", @"openRedEnvelop:", @"openTransfer:",
               @"isVoiceMsgCanForward", @"canForward", @"OnWCToHongbaoCommonResponse:Request:"]);
    AFNLog(@"[B3] done");
}
