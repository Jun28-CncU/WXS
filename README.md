# AFNLite

从 AFN（微信越狱插件）逆向提取 hook 点后**重写**的自用插件：无授权校验、无联网、无卡密。

## 四批全部已写入

| 批次 | 功能 | 状态 |
|---|---|---|
| 1 | 消息防撤回（静默） | ✅ 可直接用 |
| 1 | 屏蔽输入状态 | ✅ 可直接用 |
| 1 | 选图不限张数 | ✅ 可直接用 |
| 1 | 隐藏列表分割线 | ✅ 可直接用 |
| 1 | 广告净化（小程序/公众号/朋友圈） | ✅ 可直接用 |
| 2 | 纯色背景 | ✅ 可直接用 |
| 2 | 列表分组（底栏滑动 + 类型过滤） | ⚠️ 依赖会话数组 ivar 名，需日志确认 |
| 2 | 小工具栏 | ⚠️ 输入栏类名需日志确认 |
| 2 | 详情卡片 | ⚠️ 分区追加，需真机验证 |
| 2 | 禁用热更新 | ✅ 只 chmod 锁目录，不删文件 |
| 2 | 删除会话撤销提示 | ⚠️ 走 showToast: 匹配 |
| 3 | 后台常驻 | ✅ 静音音频 + 后台任务续期 |
| 3 | 系统相机 | ⚠️ 入口 selector 需确认 |
| 3 | 语音转发 | ⚠️ 探测式，日志会打出真实方法名 |
| 3 | 消息直达 | ⚠️ 通知 userInfo 键名需确认 |
| 4 | 自动抢红包 | ⚠️ 调用链完整，参数/timingIdentifier 需真机校准 |
| 4 | 自动接收转账 | ⚠️ 同上 |

### 没写的三个（`—`）

| 功能 | 原因 |
|---|---|
| 集赞助手 | 本质是**伪造好友给你点赞/评论**，属于冒用他人身份，不写 |
| 好友检测 | 靠批量发转账探测别人状态，会真实骚扰对方账号，不写 |
| 游戏辅助 | 篡改骰子/猜拳结果，属于对局作弊，不写 |

## 崩溃熔断

首次启动写入计数，10 秒后清零。若微信启动即崩溃，计数到 2 就**自动停用全部 hook**。
恢复：删掉 `/var/mobile/Library/Preferences/com.afnlite.state.plist`。

## 编译

```bash
THEOS=~/theos make package FINALPACKAGE=1
```
或推到 GitHub，`.github/workflows/build.yml` 在 macos-14 上自动出 deb。

## 校准流程（重要）

1. 装上后先在设置里打开「写日志」。
2. 重启微信，正常用一会儿。
3. 取 `/var/mobile/Library/Logs/AFNLite.log`。
4. 日志里 `[B2]/[B3]/[B4]` 开头的行会告诉你：哪些 hook 挂上了、哪些 selector 不存在、真实类名是什么。
5. 把日志贴回来，我按真实类名把 `⚠️` 全部改成硬 hook。

## 目录

```
Tweak.xm              注入入口 + 崩溃熔断
AFNConfig.h/.m        配置读写（/var/mobile/Library/Preferences/com.afnlite.plist）
AFNHookKit.h/.m       运行时找类、挂 hook、日志、视图查找
Hooks/AFNHookBatch1.m 防撤回/输入状态/分割线/选图上限/去广告
Hooks/AFNHookBatch2.m 纯色背景/列表分组/小工具栏/详情卡片/热更新/撤销提示
Hooks/AFNHookBatch3.m 后台常驻/系统相机/语音转发/消息直达
Hooks/AFNHookBatch4.m 抢红包/收转账
prefs/                设置界面（PSListController 纯代码，无 xib）
REPORT.md             19 项功能 → hook 点对照表
```
Sat Dec  5 00:15:49 LCL 2026

## 构建状态

CI 已在 GitHub Actions（ubuntu-latest）跑通，产物：
- `out/AFNLite_0.1.0_iphoneos-arm64.deb`（rootless，/var/jb）
- `out/AFNLite.dylib`（可配合 TrollFools 注入）

编译链：clang -target arm64-apple-ios15.0 + theos/sdks(iPhoneOS16.5) + ld64.lld + ldid。
不使用 Theos（本仓库的 GitHub 组织下 macOS runner 被禁用，1 秒即取消）。
