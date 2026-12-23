# 常见任务配方

> 文档导航：[文档索引](../README.md) · [工程指南](README.md) · [模块细节](../modules/README.md) · [AGENTS.md](../../AGENTS.md)

步骤供参考；具体行为与约束以对应文档和代码为准，设备操作边界见 [engineering.md](engineering.md)。相关：[architecture.md](architecture.md) · [ui.md](../modules/ui.md) · [drag-and-drop.md](../modules/drag-and-drop.md) · [tabs-and-web.md](../modules/tabs-and-web.md) · [data-and-settings.md](../modules/data-and-settings.md) · [dialogs.md](../modules/dialogs.md)

## 新增设置

① `defaultSettingsEntries.ets` 末尾追加（不调整已有条目顺序）→ ② `components/settings.ets` 或 host `settings.ets` 加 getter，必要时 `constants.ets` 加枚举 → ③ `WoofSettings/parts/*` 接控件，标量用 `setByIndex`，数组改 `.value` + `requestSaveToDisk` → ④ 明确生效点并写 apply/跨窗口刷新 → ⑤ 考虑导入/重置/迁移；数组/PAIR 编解码统一走 `settings/scripts/valueFormat.ets` → ⑥ 确认 settings 索引/注册表约定。

注意：设置索引只增不改；生效点、导入/导出与跨窗口刷新不能漏。参考 [data-and-settings.md](../modules/data-and-settings.md) 与 [ui.md](../modules/ui.md) 的设置 UI 部分。

## 新增全局对话框

① `openDialogRequestType` 与 `OPEN_DIALOG_REQUEST_TYPE_VALUES` 加枚举 → ② `MeowPlaceForDialogs` 加 controller 字段 + switch case（lazy import）→ ③ 新建 `WoofXxx`（`@CustomDialog` 包 `WoofUniFrame`，内部 `@ComponentV2` Panel，`aboutToAppear` 读 `lastRequest.param`）→ ④ 调用 `requestDialog`/`requestDialogOnMostRecent` → ⑤ 处理取消/关闭后的清理 → ⑥ 检查只保留最新值、shortMode、返回键。

不要走 Web 弹窗队列；参考 [dialogs.md](../modules/dialogs.md) 的全局对话框部分。

## 新增 Web 弹窗

① `openDialogRequestType` 加类型 → ② `meowWebDialogRequest` 若需要输入状态则加 `@Trace` 字段 → ③ `meowTabInfo` Web 回调调 `myWebDialog.requestOpen(..., this, origin, domain)`（origin 用事件自带值或 `originOf(url)`，domain 用 `domainOf(origin)`）→ ④ 新建无 `CustomDialogController` 的 `WoofXxxCard`（用 `WoofWebCardFrame`，并传入 `request.origin` / `request.domain` 供信息按钮显示），确认后调用原 ArkWeb 事件回调并用 `request.removeFromQueue()`；X/Cancel 走 `request.dismissFromUser()` → ⑤ `MeowWebDialogLayer` 加 lazy 分支，`meowWebDialogManager.cancel`（tab 睡眠、tab 关闭、窗口关闭）和 `dismissFromUser`（用户关闭卡片）加取消逻辑；`PROTECTED_RESOURCES` 用 `WoofProtectedResourcesCard` 和 `meowTabInfo.completeProtectedResourceRequest`，定位和录屏由各自卡片完成回调；Protected Resources 分类在入队前用 `classifyProtectedResources` 完成并写入 request，关闭时用 `getAllowedProtectedResourcesFor` 重判剩余项；Web Permissions 状态/持久化按请求 `origin`/`domain` 处理，仅 domain 非空且等于当前 tab 时更新内存 session；空 domain 不更新 session、不持久化，只回答本次回调 → ⑥ 检查 tab 生命周期、返回键、`WoofWebCardFrame` 标题栏 ×；跨域导航不自动取消先前页面的卡片，自动策略路径的异常由各自方法内部处理回调；确认类回调抛异常时只移除卡片，不补第二个回调。

核心是“单请求生命周期 + origin/domain 归属”，详见 [dialogs.md](../modules/dialogs.md) 的 Web 来源弹窗部分。

## 新增按钮

① `UnifiedButtonsType` → ② `unifiedButtonIconMatches` → ③ `MeowButton.myClickAction`（必要时 showMe/myEnabled/myOnHold/myIcon）→ ④ `defaultSettingsValues.ets` 槽位 → ⑤ 侧栏看 `sidebarContentIconArray`/`MeowSidebar` → ⑥ 保留 `SETTINGS`。

参考 [ui.md](../modules/ui.md) 的按钮、侧栏与快捷键部分。

## 新增拖拽落点

① 在 `meowDragArea` 中为它选一个现有区域语义（或新增成员并在 `dragAreaEnter/Move/Leave/Drop` 中定义组合）；普通落点按“侧区内”选 `PLAIN_SIDEAREA_INSIDE`，否则 `PLAIN_SIDEAREA_OUTSIDE`，猫抓板入口用 `dropEventToScratchingBoard(event, uiContext, myUi, area, tag)` 并声明 `ROOT`/`SIDE_AREA`/`ADDRESS_BAR`；② 组件只调用 `dragAreaEnter/Move/Leave/Drop`；需要 hover 的落点在 `onDragMove` 调 `dragAreaMove`；③ 源端 `onDragStart` 若位于侧区内，调 `startDragFromSideArea()`，并保证 `onDragEnd` 调 `sendFinish`/`endDrag` 清理；④ 书签列按 `inSidebar` 选择 `BOOKMARK_COLUMN_IN_SIDE` / `BOOKMARK_COLUMN_IN_DIALOG`，不要新增事件透传层；⑤ 不要新增第二个拖拽 UI 状态源，也不要在组件里拼装底层 host 状态；⑥ 需要设备验证时先按 [engineering.md](engineering.md) 的「设备操作」取得授权。

参考 [drag-and-drop.md](../modules/drag-and-drop.md) 的状态模型、落点角色与已知限制。

## 新增 Host

先复用现有；共享 host 在首窗口 `earlyOnCreate` 初始化，不清理；每窗口在 `earlyOnCreate` 或 `onLoadContent` 创建，键 `meowXxx_${windowId}`，在 `meowUiHost.reportWindowClose()` remove；`@ObservedV2`+`@Trace`；同步更新相关文档。`meowLayout`/`meowTabsBunch` 是 onLoadContent 特例。

参考 [architecture.md](architecture.md) 的 Host 范围与键，并同步更新该表与 [AGENTS.md](../../AGENTS.md)（如涉及入口事实）。

## 新增 Web 能力

全局 attach → `onControllerAttached`；站点/页面状态 → `onPageBegin/onPageEndLoadFinished/onProgressChange`；Web 属性/回调 → `WebNode.ets` 的 `MeowWeb` + `meowTabInfo`；Web 弹窗 → `myWebDialog.requestOpen` + `Woof*Card`；仅需全局 app 弹窗时用 `requestDialog`；若侧栏/预览/popup 也要，同步 `MooSoloWeb`；考虑 UA/权限/WebState/`_ua`/睡眠恢复；新权限更新 `module.json5`、reason 字符串与运行时申请。

参考 [tabs-and-web.md](../modules/tabs-and-web.md) 与 [dialogs.md](../modules/dialogs.md)。

## 新增持久数据

放 `filesDir`，大文件/解析用 TaskPool+`@Concurrent`，小数据 `saveHybridSafe`；encode/decode 同一 codec，测 roundtrip、已有文件与损坏文件；加载放延迟任务并处理缺/空/损坏；更新 `backup.ets` 白名单与重启说明；评估多窗口/appClone 关系。

参考 [data-and-settings.md](../modules/data-and-settings.md) 的磁盘地图、原子性与生命周期。

## 排查入口

- 启动 → `flows.ets`
- 首页白屏 → Index 条件/`currentTab.url`/`getUrlTitleFromController`
- 标签/睡眠 → `meowTabsBunch`/`meowTabInfo`
- Web 设置 → attach/page 事件/`updateWebSettings`
- 弹窗 → manager/MeowPlaceForDialogs/MeowWebDialogLayer/goBackUni/WoofUniFrame/WoofWebCardFrame
- 设置不生效 → parts/getter/apply/消息
- 数据 → settings/bookmark/history/storage
- 多窗口 → EntryAbilityStage/continues/zones/multiwindows
