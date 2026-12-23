# 架构、启动与窗口生命周期

> 文档导航：[文档索引](../README.md) · [工程指南](README.md) · [模块细节](../modules/README.md) · [AGENTS.md](../../AGENTS.md)

关键约束见 [AGENTS.md](../../AGENTS.md) 的「关键事实」与「红线」。

相关：[ui.md](../modules/ui.md) · [drag-and-drop.md](../modules/drag-and-drop.md) · [tabs-and-web.md](../modules/tabs-and-web.md) · [data-and-settings.md](../modules/data-and-settings.md) · [dialogs.md](../modules/dialogs.md)

## 代码地图

```
EntryAbilityStage.onAcceptWant → EntryAbility.onCreate → earlyOnCreate
  → onWindowStageCreate → earlyOnWindowStageCreate → loadContent('pages/Index')
  → onLoadContent → Index
Index（唯一页面）
  ├─ components/{parts,common}、dialogs/Woof* + WoofUniFrame
  ├─ hosts/system/windows：meowAppHost、meowUiHost、焦点/避让/多窗口/消息
  ├─ hosts/app：meowTabsBunch → meowTabInfo → TabNodeController/MeowWeb（ArkWeb）、downloads、scratchboard
  ├─ hosts/userdata：settings、bookmarks、history、keyshortcuts
  ├─ hosts/system：dialogs、resources、performance
  └─ catstypicalframework：flows、utils、meowLayout/Avoid/Misc
```

目录地图（`home/src/main/ets/` 下）：

| 路径 | 作用 / 关键文件 |
|---|---|
| `entryabilitystage/`、`entryability/` | AbilityStage 指定实例路由；UIAbility 薄壳 |
| `catstypicalframework/` | `flows.ets` 生命周期编排；`utils/*` 通用工具；`hosts/meow{Layout,Avoid,Misc}` |
| `hosts/system/windows/` | `meowAppHost`、`meowUiHost`、焦点/避让/多窗口、`scripts/messaging`、`scripts/multiwindows` |
| `hosts/system/dialogs/` | `meowDialogManager`、`meowWebDialogManager`、`scripts/dialog` |
| `hosts/system/resources/` | `meowResources`、备份/导入导出、缓存 |
| `hosts/system/performance/` | 进程 CPU、内存、显存采集（Dev 资源监视器） |
| `hosts/app/tabs/` | `meowTabsBunch`、`meowTabInfo`、`WebNode.ets`（导出 `TabNodeController`，无 `WebNode` 类）、`scripts/zones` 等 |
| `hosts/app/downloads/`、`hosts/app/scratchingboard/` | 下载委托与后台任务；纯内存猫抓板 |
| `hosts/userdata/settings/` | 注册表：`scripts/defaultSettingsEntries.ets`、`...Values.ets`；`scripts/valueFormat.ets` 负责数组/PAIR 值编解码；`classes/meowManagedSettings.ets`、`meowSettingsEntry.ets` |
| `hosts/userdata/bookmarks/`、`history/`、`keyshortcuts/` | Netscape HTML 书签 + TaskPool；月度分块历史 + v2 索引；快捷键 |
| `pages/Index.ets` | 唯一页面 |
| `components/parts/`、`components/common/` | 功能 UI（首页/地址栏/侧栏/标签/按钮/Zone/Web 右键）与通用原语（`Moo*`/`Uni*`/`SlotEditButton`/`MooSoloWeb`） |
| `components/settings.ets`、`components/constants.ets` | UI 语义 getter；UI 常量、按钮/权限枚举 |
| `dialogs/` | `WoofUniFrame`、`WoofWebCardFrame`；`parts/WoofSettings`、`settings/`、`web/`、`public/` |
| 根配置 | `build-profile.json5`、`AppScope/app.json5`、`home/src/main/module.json5`、`README.md`、`AGENTS.md`、`docs/` |

## 启动链

1. `EntryAbilityStage.onAcceptWant`：有 `parameters.instanceKey` → 采用；有 parameters 无 `instanceKey` → 已有窗口复用 `lastFocusedWindowId`，否则生成；无 parameters → 生成。写 `meowAppHost.lastCreatedInstanceKey`；返回已有 key 会把 Want 路由到已有实例的 `onNewWant`，否则新建窗口。
2. `EntryAbility.onCreate → earlyOnCreate`：`windowId = lastCreatedInstanceKey || generate...`；首窗口初始化全局 host，后续窗口跳过；按 `want.parameters.zoneAlias` 设 `workingDir = filesDir/zones/<alias>` 或 `filesDir/continues/<windowId>`；创建 `meowUiHost`、`meowDialogManager`、`meowWebDialogManager`、`meowMisc`、`meowAvoid`。**`meowLayout`、`meowTabsBunch` 不在这里创建**。
3. `onWindowStageCreate → earlyOnWindowStageCreate`：仅首窗口（`windowIds.length == 1`）`Promise.all` 读 settings、建运行目录；只有**非 Zone 首窗**才处理 continues（`continue` 时抢占 `continues/` 的 `files[0]` 为 `workingDir` 并删除其余，源码注释说明会丢数据；其他启动项清空 `continues/`）；该步骤在 `loadContent` 前，属首屏关键路径。
4. `loadContent → onLoadContent`：绑定窗口/焦点/沉浸式/布局/避让；连接 `meowTabsBunch_${id}`；**140ms** 后 `initWorkingDir()` → `onWant`；**300ms** 后窗口状态/焦点/避让监听、键盘、decor、导航指示器、背景/标题；首窗口另 **80ms** 读书签、**300ms** 初始化 historian/键盘/全局监听。延迟用于避开首屏。
5. `Index`：`myWindowId = getLastWindowId()`，连接 `meowUiHost_${id}`；`render` 初始 false，`onAppear` 后 1ms 置 true；`onBackPress` → `goBackUni(BACK)`。

## Host 范围与键

| 范围 | Host | 创建 | 清理 |
|---|---|---|---|
| 全局 | `meowAppHost`、`meowManagedSettings`、`meowBookmarkStash`、`meowHistorian`、`meowKeyboardMan`、`meowBoardHolder`、`meowDawnloada`、`meowResources` | 首窗口 `earlyOnCreate`（`meowAppHost` 也可由 `getCreateMyApp()` 首次调用创建） | **进程存活期间不清理** |
| 每窗口 | `meowUiHost`、`meowDialogManager`、`meowWebDialogManager`、`meowMisc`、`meowAvoid`、`meowLayout`、`meowTabsBunch` | `meowUiHost`、`meowDialogManager`、`meowWebDialogManager`、`meowMisc`、`meowAvoid` 在 `earlyOnCreate`；`meowLayout`、`meowTabsBunch` 在 `onLoadContent` | `meowUiHost.reportWindowClose()` 中移除对应窗口级 host 的 key |

- 全局键为类型名；窗口键为 `meowXxx_${windowId}`。新增 host：先分清共享/窗口级，创建处与 `reportWindowClose()` 成对登记；不要照抄“所有 host 都在 earlyOnCreate”。
- `meowUiHost` 用懒 getter 缓存 `myDialog/myWebDialog/myTabs/myLayout/myAvoid/myMisc`；窗口关闭后这些 key 被 remove，不要跨窗口复用这些引用。

## Zone、continue 与多窗口

- 窗口 ID `meow_<hex时间戳>_<uuid>`；`newOrCallWindow(context, id?, zoneAlias?)` 发起新窗口；**新窗口只传 `instanceKey`/`zoneAlias`，不传 URL/meowTarget**。
- Zone = 整个窗口的持久化标签组（`filesDir/zones/<alias>`），同 alias 只开一个；`enZone`/`deZone` 通过移动目录切换；打开已有 Zone 复用其窗口。Zone 打开时**始终恢复自身标签，忽略 `start_up_option`**；空 Zone 保持空窗口；首窗为 Zone 时跳过 continues 接管/清空。
- 关闭：Zone 永远保留；普通窗口仅“最后关闭且启动项为 `continue`”保留；多窗口先关闭的普通窗口标签集直接删除；普通首窗只把 `continues/` 第一个目录作为本窗口目录，并删除其余。
- 焦点：`windowFocusHistory` → `lastFocusedWindowId`；`requestDialogOnMostRecent`、通知/外链路由依赖它。
- 2in1 直接强制 `freeWindow=true`；其他设备读 `window_pcmode_switch_status` + 监听。自由窗口 decor 高 52、底部 avoid 0。
- 关闭清理：`onWindowStageWillDestroy` 按 `windowStage` 匹配 `myUi`，off 监听、清 windowIds、调用 async `reportWindowClose()`（未 await；AppStorage remove 在 `await removeDir` 之后）。窗口在 `onLoadContent` 前销毁可能找不到 `myUi` 而泄漏。
- 返回键（`goBackUni`）顺序：关闭最上层全局对话框 → 当前 tab 最上层 Web 弹窗卡片 → 退出全屏 → Web 后退（仅当 settings[10]（返回键）或 settings[11]（Esc）允许时：`goBackWeb()` 有 controller 时先尝试后退，无历史则关闭当前标签；无 controller 时返回 false 并继续后续判断）→ 地址栏失焦 → 更多面板 → 侧区自动收起 → 页内搜索；以上均未处理时返回 `false`，由系统处理返回或退出。`Index.onBackPress` 直接返回 `goBackUni(BACK)` 的结果。全屏状态：`NONE / FULLSCREEN_WINDOWED / FULLSCREEN_FULL`；只有 NONE 渲染侧区/标题区；视频全屏进 `FULLSCREEN_FULL`。

## Want 与外部入口

- `want.parameters?.url` 优先于 `want.uri`（桌面快捷方式用 `url`）。
- `want.parameters?.meowTarget` 必须是 `openDialogRequestType` 的**大写值**，如 `'DOWNLOADS'`，不是 `'downloads'`；后台下载通知用它打开下载对话框。
- `want.parameters.instanceKey` 用于 `specified` 实例路由。`onWant` 目前固定把 URL/dialog 送给 `lastFocusedWindowId`；显式指向非焦点窗口有路由风险。
- 冷启动 `onWant` 在 140ms + `initWorkingDir()` 后执行；`new tab`/`home` 启动会先建启动页标签，再把 Want URL 开成额外标签。
- 技能声明：home、browsable（file/html/xhtml/mht/http/https）。

## 状态管理（V2）

- Host、对话框请求、消息对象 `@ObservedV2`；UI 会读取的字段加 `@Trace`，不读取的定时器、自增 ID 等通常不加。不要按类型推断：`workingDir`、`windowStage` 等也标了 `@Trace`。新增字段漏加 `@Trace` 会导致界面不刷新。
- 组件 `@ComponentV2`：`@Local`、`@Param`、`@Once`、`@Event`、`@BuilderParam`、`@Monitor`、`@Computed`。
- 在 `build()` 中读到 `@Trace` 字段（含 `getColor()`、`useEffects()`、`settingsData[N].value`）即自动订阅；不要额外包中间层状态。
- `@Once` 只初始化一次；部分 `UniContentCard.expanded` 等用它，跨窗口/导入后可能过期。`MooTabSegmentV2` 使用受控 `selectedIndex`，父级更新只改显示，`onSelected` 只由用户点击的 `onItemClicked` 触发。`@Monitor` 不会因初始值触发。
- 全局 `@Builder`（`MeowTitleBar`、`MeowTitleTop`、`MeowButtonsSlot`、`MeowOverlays` 等）无独立刷新域，需要内部状态时用 `@ComponentV2`。
- `@Sendable` DTO（书签、历史 entry/chunk/indexBundle）**不是** `@ObservedV2`；通过 `refreshFlag`、替换 root、全局广播刷新。

### 接线与缓存

```typescript
@Local myApp: meowAppHost = getCreateMyApp();
@Local myUi: meowUiHost = AppStorageV2.connect(meowUiHost, `meowUiHost_${this.myWindowId}`)!;
```

- `getCreateMyApp()`、`getMySettings()`、`getMyDawn()`、`getMyBoard()`、`getMyResource()` 是模块级缓存；不要依赖清缓存做状态重置。
- `myUi` 作为 `@Param` 下传；子组件也可自行连接全局 host。没有 Provide/Consume、没有 store。
- `MeowSidebar.theList` 等 `@Local` 直接持有 settings 数组引用（有意高效）；嵌套修改的响应式行为需验证。

## 消息总线

- 全局 `crossAppMessageTunnel`（`globalMessage`）；局部 `localMessageTunnel`（`localMessage`）；消息类型在 `scripts/messaging.ets`。
- 专用数据通道：`meowAppHost.dataTunnelForTabs`、`dataTunnelForBookmarks`（跨窗口拖拽）。
- **只保留最新值**：不清理、不入队、无确认与重放；短时间连续发送可能只保留末值；未挂载组件收不到消息。不要把可靠数据放消息里。
- 常见监听：Index、BookmarksColumn、MeowShortcuts、History/Panel、MeowZones、Settings General、ColorDemoBlock、WoofHomepage、WoofKeyShortcuts。

## 相关源码

- 生命周期编排：[`flows.ets`](../../home/src/main/ets/catstypicalframework/flows.ets)、[`EntryAbility.ets`](../../home/src/main/ets/entryability/EntryAbility.ets)、[`EntryAbilityStage.ets`](../../home/src/main/ets/entryabilitystage/EntryAbilityStage.ets)
- 窗口与多窗口：[`meowUiHost.ets`](../../home/src/main/ets/hosts/system/windows/classes/meowUiHost.ets)、[`meowAppHost.ets`](../../home/src/main/ets/hosts/system/windows/classes/meowAppHost.ets)、[`multiwindows.ets`](../../home/src/main/ets/hosts/system/windows/scripts/multiwindows.ets)
- 页面与 Tab/Web：[`Index.ets`](../../home/src/main/ets/pages/Index.ets)、[`meowTabsBunch.ets`](../../home/src/main/ets/hosts/app/tabs/classes/meowTabsBunch.ets)、[`meowTabInfo.ets`](../../home/src/main/ets/hosts/app/tabs/classes/meowTabInfo.ets)
