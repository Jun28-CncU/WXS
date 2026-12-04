# AFN.dylib 逆向笔记 & 复刻对照表

文件：Mach-O arm64，8.08 MB，CydiaSubstrate 注入（非 Theos 编译产物，内核段带 `QM*`/`XMConfig` 混淆）
元数据：309 个 ObjC 类、8367 个 method name、350 个 class name
目标 App：微信（`com.tencent.xin`）

## 一、你开关的 19 项 → hook 点对照

| 你开启的功能 | 逆向得到的 hook 点 / 实现依据 | 批次 |
|---|---|---|
| 消息防撤回（静默） | `-[? onRevokeMsg:]`；内部解析 `<sysmsg type="revokemsg">`、`<revokemsg>`，自建链接 `AFNRevokeFrom://LocalID=%u` 用于点击回跳 | ✅1 |
| 屏蔽输入状态 | `-[? trySendTyping:]`（`setBlockTypingStateEnable:`） | ✅1 |
| 选图超 9 张 | `-[? setMaxCount:]`（`resetDisplayItemsLimit`、`imageSizeLimit`） | ✅1 |
| 隐藏分割线 | `-[UITableView setSeparatorStyle:]` / `setSeparatorColor:` / `setSeparatorInset:` | ✅1 |
| 去广告 ×3 | `getAdvertiseInfoForItem:`、`IsAdvertiseDataValid:dataItem:`、`getInsertedAdCardListWithLimit:`、`MagicAdPushMgrService` | ✅1 |
| 纯色背景 | `AFNPureColorBackgroundSettingController` + 背景视图替换（UI 级，无协议） | 2 |
| 列表分组 | `MMSessionListViewController` / `ChatBoxSessionListViewController` 数据源过滤 + 底栏手势 | 2 |
| 小工具栏 | 输入栏 `ChatBox` 容器注入 `AFNSmallToolbarView` | 2 |
| 详情卡片 | `ContactInfoViewController` / `ChatRoomInfoViewController` 追加 cell | 2 |
| 禁用热更新 | 清理并锁定微信热更新目录（`AFNDisableMisc`） | 2 |
| 禁用删除会话撤销提示 | 拦截删除会话后的 toast（UI 级） | 2 |
| 语音转发 / 收藏语音转发 | `ForwardMsgList:ToContact:batchRevokeScene:`、`MMMessageMgr`、`MMNewUploadVoiceMgr` | 3 |
| 消息直达 | `AFNMessageDirectManager` + 通知点击重定向，`AFNMDHalfSheetContainerController`（半屏） | 3 |
| 系统相机 | `MMImagePickerController` + `cameraScanEnabled`、`OpenCameraController` | 3 |
| 后台常驻 | `AFNKeepAliveSettingController`（后台保活） | 3 |
| 自动抢红包 / 转账 | `WeChatRedEnvelopParam`、`WBReceiveRedEnvelopOperation`、`AFNRedEnvelopTaskManager`、`AFNRedEnvelopQueue` | 4 |
| 集赞助手 | `AFNLikeAssistant`（点赞后遍历好友补赞） | 4 |
| 好友检测 | `AFNFriendDetectManager`（转账探测法判断拉黑/删除） | 4 |
| 游戏辅助 | `AFNGameHelper`（骰子/剪刀石头布结果重写） | 4 |

## 二、批次说明

- **批次 1（已实现，本工程）**：纯本地 UI 行为，不碰微信协议，零封号风险。
- **批次 2（纯 UI 注入）**：要写视图层代码，工作量大但不碰协议。
- **批次 3（消息链路）**：要理解微信消息模型（`CMessageWrap`），中等风险。
- **批次 4（协议级）**：红包/转账/检测都是服务端交互，取决于微信私有协议，**版本一变就废，且明确违反微信用户协议**，建议不要做。

## 三、原插件的授权机制（不建议仿）

`AFNVersionSpoof`、`checkAndRequireFollow:`、`AFNAuthorRewardHelper`、`com.afn_([0-9.]+).deb` 自动更新正则 —— 它靠关注公众号 + 卡密做授权。
本工程**不包含**任何授权/联网逻辑，纯本地开关。
