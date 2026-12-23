# 对话框与 Web 弹窗

> 文档导航：[文档索引](../README.md) · [模块索引](README.md) · [工程指南](../guides/README.md) · [AGENTS.md](../../AGENTS.md)

非 Web 的全局 `Woof*` 对话框（每窗口只保留最新值）与 Web 页面来源的卡片队列（每个 tab 的请求在 web 区域内展示）是两套独立体系，不要混用。新增对话框见 [recipes.md](../guides/recipes.md)。相关：[architecture.md](../guides/architecture.md) · [tabs-and-web.md](tabs-and-web.md) · [ui.md](ui.md) · [data-and-settings.md](data-and-settings.md)

## 权限术语

**Protected Resources** 指 MIDI、视频、音频、传感器四项；**Extra Policies** 指 SSL、定位、录屏三项；两者合称 **Web Permissions**。

- 只涉及 Protected Resources 的标识符用 `ProtectedResource(s)`；只涉及 Extra Policies 的用 `ExtraPolicy` / `ExtraPolicies`；只有同时覆盖两类时才能用 `WebPermission(s)`。

## 全局（窗口级）对话框

```
requestDialog(myUi.myDialog, type, param, ignoreOpened)
 → meowDialogManager.requestOpen()  // 仅 ignoreOpened || isEmpty() 时写 @Trace lastRequest
 → MeowPlaceForDialogs @Monitor('myUi.myDialog.lastRequest')
 → switch(target) → controller.open()
 → 对话框 aboutToAppear() 读 lastRequest.param
```

- 所有全局 `@CustomDialog` 都包 `WoofUniFrame`；`MeowPlaceForDialogs` 持有 controller（`WoofBookmarksDialog` 复用普通/选择模式）；`openDialogRequestType` 与 `OPEN_DIALOG_REQUEST_TYPE_VALUES` 手工同步；白名单只包含全局类型，不含 Web 来源类型。
- **只保留最新值、无队列**：不满足条件时静默丢弃；`lastRequest` 不清空；并发仍可能覆盖。`requestDialog` 只用于全局类型；Web 来源弹窗走 `myWebDialog` 队列。
- `requestDialogOnMostRecent` 面向最新聚焦窗口（后台任务、错误提示、Zones）。
- `MeowPlaceForDialogs` 在 `render=true` 后才挂载；冷启动早期请求有极小丢失窗口。
- `WoofUniFrame` 必填：`controller`、`myUi`、`title`、`contentsBuilder`；可选教程/确认/取消/`doubleConfirm`/`shiftBackgroundColor`/`aboutToClose`。appear 自动注册 controller，disappear 先 `aboutToClose()` 再注销；未传 `@Event` 编译层会注入空函数（安全）。
- 标题栏无拖拽；`shortMode` 下隐藏标题栏（含 ×），无 confirm/cancel 的弹窗只能靠返回键/Esc/外部关闭。关闭由各 dialog 自己 `controller.close()`。
- 返回：`goBackUni` 先用 `myDialog.isEmpty()` 判断并 `requestCloseTop()`；`closeAll()` 遍历 `openedDialogs` 时若 `close()` 同步触发 splice 可能跳过元素（待确认），批量关闭建议复制数组。
- `lastRequest.param` 是 `string|number|boolean|object` 无类型；改参数形状要同步请求方、对话框、分发处。
- 新增全局对话框必须同步：枚举、`OPEN_DIALOG_REQUEST_TYPE_VALUES`、`MeowPlaceForDialogs`（controller 字段 + switch）；再加 `WoofUniFrame` 包装的 dialog/panel 与请求调用点。

## Web 来源弹窗（web 区域内队列）

```
meowTabInfo Web 回调
 → myUi.myWebDialog.requestOpen(type, param, this, origin, domain)
 → meowWebDialogManager.requests（每窗口，按到达倒序）
 → MeowWebDialogLayer（Index web Stack 内，只显示 currentTab 的请求）
 → WoofXxxCard（无 CustomDialogController，WoofWebCardFrame）
 → 确认/允许路径调用 ArkWeb 回调；X/Cancel/Back/Esc 走 request.dismissFromUser() → manager.dismissFromUser
 → 完成后 request.removeFromQueue()
```

- 覆盖类型：ALERT/CONFIRM/PROMPT/SSL_ERROR/PROTECTED_RESOURCES/SCREEN_CAPTURE/WEB_GEOLOCATION/HTTP_AUTH；JUMP、DOWNLOAD_ASK 走全局；`MooSoloWeb` 不处理这些 Web 回调。
- `meowWebDialogRequest` 保存每个请求的参数、`origin`（发起请求的页面或 frame 来源）、`domain`（origin 的域名；只由传入值或 origin 推导，不回退到当前 tab；无法推导时为空），以及需要跨 tab 切换/窗口移动保留的 UI 状态（prompt 文本、HTTP Auth、Protected Resources 选择）。`origin` 用于卡片显示、Web Permissions 规则匹配与持久化；`domain` 用于确定 Web Permissions 状态与持久化归属。
- **队列与状态**：`removeFromQueue()` 和 `dismissFromUser()` 都通过 `tab.myUi` 定位 tab 当前所属窗口的队列，跨窗口迁移后仍能正确移除/关闭。`resolved` 表示卡片或 manager 已经开始处理，防止再次调用 ArkWeb 回调（异步调用未完成时也为 true），不是“ArkWeb 回调已经调用”；`cancelled` 由 manager 取消请求时设置，异步 Protected Resources/定位代码在回调前检查它。`aboutToDisappear` 不调用 ArkWeb 回调。请求 id 为进程级自增，保证跨窗口迁移后 key/移除仍唯一。
- 完成路径：用户主动关闭（X/Cancel/Back/Esc）统一走 `request.dismissFromUser()` → 所属窗口 `manager.dismissFromUser(id)`。Protected Resources 卡片在全部项已选择后调用 `meowTabInfo.completeProtectedResourceRequest`（内部会请求系统权限、`grant(allowed)`，失败时调用 `grant([])`）；若关闭时仍有剩余项，manager 用 `getAllowedProtectedResourcesFor(origin, domain)` 重判剩余项：允许的转入 allowed，其余转入 denied，再调用 `completeProtectedResourceRequest`，随后移除。
- **取消与返回键**：其余类型使用各自的取消回调。tab 关闭/睡眠/窗口关闭走 `cancelForTab`/`cancelAll`：尚未开始处理的 protected-resource 请求调用 `grant([])`，已经开始处理的请求只移除，异步操作完成后根据 `cancelled` 不再调用先前的 ArkWeb 回调。`closeTopForTab` 遇到顶部请求正在处理（`resolved`）时直接返回 true，不继续传递返回键，也不会跳过它去关下一张。
- Protected Resources 请求到达时先用 `classifyProtectedResources` 分类；只有 `remainingProtectedResources` 非空才入队，并直接把 allowed/denied/remaining 快照写入 request。`WoofProtectedResourcesCard` 只显示这些 remaining 项，不在 `aboutToAppear` 重新分类或自动完成；排队期间设置变化不会重新分类已入队请求。卡片尚未挂载就被 Back/Esc 关闭时，`dismissFromUser` 用 `getAllowedProtectedResourcesFor(origin, domain)` 重判剩余项：允许的转入 allowed，其余转入 denied，因此已允许项不会丢失。卡片自身完成路径用 `request.removeFromQueue()`；用户关闭走 `request.dismissFromUser()` → `manager.dismissFromUser(id)`，由 manager 处理并移除；两者都通过 `tab.myUi` 定位当前所属窗口队列，跨窗口迁移后也能正确处理。
- 请求不随顶层页面跨域导航自动取消：先前页面的卡片继续留在队列里，直到用户处理或 tab 关闭/睡眠/窗口关闭。卡片操作使用请求自身的 `origin` / `domain`，ArkWeb 回调始终调用原事件对象（`event.request.grant` / `event.geolocation.invoke` / `event.handler.*`），持久化写到请求 `domain`（通过 origin 匹配/日志）。只有请求 `domain` 非空且与当前 `tab.domain` 相同时才更新当前 tab 的内存 session 列表（`allowedProtectedResources`/`autoDenyProtectedResources` 与 SSL/定位/录屏 extra policies），先前页面请求不会污染新页面。请求 `domain` 为空（origin 为 `"null"` 或无法解析）时，不匹配当前页内存、不更新 session、不持久化；只按该 origin 的持久化规则分类（读不到就视为无规则），用户选择只回答本次 ArkWeb 回调。
- Protected Resources 分类在 `requestProtectedResources` 收到事件时通过 `classifyProtectedResources` 完成：请求 domain 非空且与当前 tab 相同时使用内存 session 列表，否则读取请求 origin 的持久化规则；`dismissFromUser` 重分类剩余项时使用 `getAllowedProtectedResourcesFor`，同样按请求 domain 取状态。`requestProtectedResources` 的自动直授和 `getAllowedProtectedResourcesFor` 按请求 origin/domain 判断；SSL/定位/录屏通过 `getWebExtraPoliciesFor` 按请求 origin/domain 读取 Extra Policies；`onProgressChange` 仅在顶层 domain 变化时、`onPageEndLoadFinished` 每次都会为当前页重新加载 Protected Resources 与 Extra Policies，但不会取消其他页面的请求。
- Web Permissions 纯函数集中在 `hosts/app/tabs/scripts/permissions.ets`：`readWebProtectedResourcesSettings`、`readWebExtraPoliciesSettings`、`classifyProtectedResources`、`getAllowedProtectedResourcesFor`、`getWebExtraPoliciesFor`、`rememberProtectedResource`、`denyProtectedResourceRequest`；`meowTabInfo` 只保留 tab 状态字段、事件入口（`requestProtectedResources`、`requestSslError`、`requestGeolocation`、`requestScreenCapture`）、`reloadWebPermissionSettings` 和 `completeProtectedResourceRequest`。
- `MeowWebDialogLayer` 放在 `Index` web Stack 的 `NodeContainer` 后；只用 web 区域遮罩压暗（不覆盖标题/侧栏），卡片列表居中且外侧只留一个 `standardSpacing`；`List`+`ForEach`+key，**不使用 Repeat/virtualScroll**（全量加载模式下 Repeat 仍会把已有节点更新给新键值，可能跳过 `aboutToAppear`；ForEach 会为新键创建新组件），List 视口用 `defaultRoundedRadius` 裁剪圆角；卡片在 `WoofWebCardFrame` 内，标题栏始终有 ×；卡片根节点 `clip(true)` 保证子背景不溢出圆角。队列增删用 `animateToImmediately(defaultAnimation(), ...)` 包裹；层按 `show` 控制 opacity，卡片按 `request.appeared` 在 `onAppear` 中用 `animateToImmediately` 淡入。
- `WoofWebCardFrame` 标题栏在 × 左侧有信息按钮（`questionmark_circle`）；点击后按 `WoofUniFrame` tutorial 的方式展开 `UniContentCard`，显示当前 request 的 Origin 和 Domain（空值显示空标记）。所有 Web 卡片都把 `request.origin` / `request.domain` 传给 frame；信息面板只读，不影响卡片操作与权限状态。
- 生命周期：`onClose`/`requestSleep` 调 `cancelForTab`；跨窗口拖拽在 `receiveTabFromMyAppTunnel` 中调 `transferForTab`，不取消；`reportWindowClose` 调 `cancelAll`；返回键在全局对话框之后调 `closeTopForTab(currentTab)`（对 Protected Resources 而言等价于 X，重判剩余项并保留已允许项）。当前 tab 的卡片随 tab 切换隐藏/显示，但请求不丢。
- 自动策略分支（`requestProtectedResources` 的已全部记住分支、SSL、定位和录屏的 `AUTO_PERMIT`/`AUTO_DENY`）不进入队列；Protected Resources 分类与 Extra Policies 都按请求 `origin`/`domain` 读取当前页内存状态或该 origin 的持久化规则；domain 为空时不匹配当前页内存。异常处理都在 `requestProtectedResources`、`requestGeolocation`、`requestScreenCapture`、`requestSslError` 方法内部完成（`grant([])` / `invoke(false)` / `deny()` / `handleCancel()`），`WebNode.ets` 只做事件转发。页面已销毁时，先前的回调可能不会生效或会抛异常，异常由方法内部捕获。
- Web 卡片不向 `myDialog.openedDialogs` 注册，也不参与 `myDialog.isEmpty()`；不要把它们塞进 `MeowPlaceForDialogs`。不要新增 `pages/*`。

## 相关源码

- 全局对话框：[`MeowPlaceForDialogs.ets`](../../home/src/main/ets/components/parts/MeowPlaceForDialogs.ets)、[`meowDialogManager.ets`](../../home/src/main/ets/hosts/system/dialogs/classes/meowDialogManager.ets)、[`WoofUniFrame.ets`](../../home/src/main/ets/dialogs/WoofUniFrame.ets)
- Web 弹窗：[`MeowWebDialogLayer.ets`](../../home/src/main/ets/components/parts/MeowWebDialogLayer.ets)、[`meowWebDialogManager.ets`](../../home/src/main/ets/hosts/system/dialogs/classes/meowWebDialogManager.ets)、[`WoofWebCardFrame.ets`](../../home/src/main/ets/dialogs/WoofWebCardFrame.ets)
- Web Permissions：[`permissions.ets`](../../home/src/main/ets/hosts/app/tabs/scripts/permissions.ets)、[`meowTabInfo.ets`](../../home/src/main/ets/hosts/app/tabs/classes/meowTabInfo.ets)、[`WebNode.ets`](../../home/src/main/ets/hosts/app/tabs/classes/WebNode.ets)
