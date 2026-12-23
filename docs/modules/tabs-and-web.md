# 标签页与 Web 引擎

> 文档导航：[文档索引](../README.md) · [模块索引](README.md) · [工程指南](../guides/README.md) · [AGENTS.md](../../AGENTS.md)

Web 弹窗与 Web Permissions 见 [dialogs.md](dialogs.md)；WebState 与磁盘文件见 [data-and-settings.md](data-and-settings.md)。相关：[architecture.md](../guides/architecture.md) · [drag-and-drop.md](drag-and-drop.md) · [dialogs.md](dialogs.md)

## 对象关系与挂载

- `meowTabsBunch`：每窗口 `tabs`、`currentTab`；newTab/switchTo/close/sleep/拖拽/缩放/页内搜索的统一入口；`static init()` 进程级一次应用 UA/Cookie/AdBlock 例外。
- `meowTabInfo`：单 tab 全部状态与 Web 回调（controller/node/webStateId/restoringWebState/title/url/progress/UA/权限/搜索/右键/popup）。
- `TabNodeController`：`NodeController` + `BuilderNode<[meowTabInfo]>`；`MeowWeb` 是 `WebNode.ets` 内的 `<Web>` 组件。
- 新建：`newTabBare` 建 `meowTabInfo` + `WebviewController` + `TabNodeController`，push 后 `switchTo`。
- Index 仅在 `currentNode && currentTab?.url` 时渲染 `NodeContainer`。`switchTo`：当前节点 `detachWeb()+rebuild()` → 设新 `currentTab` → 确保 controller/node → `attachWeb()+rebuild()` → 同步 UA/缩放/地址栏/搜索条/stat。
- `onControllerAttached`：UA、广告拦截、错误页、ITP（Intelligent Tracking Prevention）、下载委托、`restoreWebState()`。
- 睡眠：`meowTabInfo.requestSleep()` 先置 `sleepPending=true`，用 try/finally 覆盖异步保存与销毁，finally 必清；完成后由 `controller/node` 为空表示已睡眠，`restoringWebState=true`。`loadOnCurrentTab` 对 `controller` 为空或 `sleepPending` 的当前标签新建标签。`meowTabsBunch.requestSleep(idx)` 若睡当前标签则在完成后延迟 `switchTo(undefined)`，并用同一个标签身份 + controller 仍为空校验，避免清掉期间新开/切换/唤醒的当前标签。睡眠状态只在内存。
- 关闭：`closeTab` 删 WebState、dispose 节点，切最后一个标签或 undefined。
- 跨窗口拖标签：`dataTunnelForTabs` + `UnifiedData`；接收窗口 splice 源 tab 并 switch；拖到猫抓板的 root/侧区/地址栏落点也按标签栏行为接手标签（见 [drag-and-drop.md](drag-and-drop.md)）。复用原窗口 `BuilderNode`/`WebviewController`，待设备验证；Web 弹窗请求（含异步处理中的）通过 `myWebDialog.transferForTab(tab, destination)` 随 tab 迁移到目标窗口队列。
- 弹窗：JS `window.open` 非 alert → 预建 controller 打开新 tab；alert → 标签内 `MooSoloWeb` overlay；`onWindowExit` 关标签/隐藏弹窗。Web 页面来源的 alert/confirm/prompt/SSL/权限/定位/录屏/HTTP Auth 走 `myWebDialog` 队列并在 `MeowWebDialogLayer` 内展示；`JUMP`、`DOWNLOAD_ASK` 走全局。

## WebState 与目录

- 普通窗口 `filesDir/continues/<windowId>/`，Zone `filesDir/zones/<alias>/`。
- 每 tab：`<webStateId>`、`_label`、`_url`、`_ua`；窗口 `stat` 存当前下标。`webStateId = 'meow_' + Date.now().toString(16).padStart(16, '0')`（同毫秒建多 tab 有低概率冲突）。
- 恢复：先读 `_ua` 覆盖；WebState 小于 512000 字节 → `restoreWebState`，否则退回 `_url` + `loadUrl`（丢前进/后退栈）。
- 保存触发：空新 tab 立即；`onPageBegin` 起 1.5s 备份；`onPageEnd/onLoadFinished` 起 500ms 历史+WebState；`onTitle` 在 5s 内再触发；睡眠/移动/覆盖 UA 立即。
- **窗口关闭不统一刷盘**（`reportWindowClose` 中保存被注释）；只靠事件/定时器，关窗瞬间可能丢最后状态。
- `loadAllStatesFromDir` 只接受 `^meow_[0-9a-f]+$` 状态文件名（`_label`/`_url`/`_ua`、`stat`、`.tmp.*` 等不会被当成 tab）；恢复时会把 `stat` 下标 clamp 到合法范围；`stat` 写未 await。

## 导航管线

1. 地址栏输入 → `setAddressBarContent`（关键词条目 + 目标 URL）+ `setCurrentFieldContent`（60ms 防抖建议）。
2. `unifyDestination`：合法且带 scheme → 原样；合法无 scheme → 补 `http(s)://`；否则按搜索引擎模板拼（默认 Bing；settings[43]/[44]）。
3. 建议：历史 `lookUpHistoryEntries` + 书签 `lookUpBookmarksEntries`，generation id 丢弃过期结果。
4. 关键词视图：解析 URL query，偏好 key 排序，自动切 SHIFTED，可改 query 重组 URL。
5. 提交：`submitSearchOrLoad` → `loadOnCurrentTab`；有可加载当前标签（`currentTab` 有 controller 且非 `sleepPending`）则加载，否则新建标签（无标签、全部睡眠或正在睡眠）。
6. 外部协议：`viewableSchemes = http/https/resource/file/data/blob`；其他 scheme 由 `onLoadIntercept` 拦截并弹 JUMP；确认后 http(s) 回本应用，其他交系统。
7. 后退/前进基于 `accessBackward/accessForward`；无历史时是否关闭当前标签取决于 settings[10]/[11] 的返回设置（见 [architecture.md](../guides/architecture.md) 的返回键顺序）；无 `currentTab` 或其 controller 时不让 `goBackWeb` 吞掉返回键。

## Web 能力概览

### UA（User-Agent）与 UA-CH（User-Agent Client Hints）

- **UA 选择**：全局 app UA + 每 tab `lockedOverrideUA` > 域名规则 > Slim UA > 全局；`_ua` 持久化；QuickUA 可 `runJavaScript('navigator.userAgent')`。
- **UA-CH 启用与读取**：ArkWeb 默认关闭；`syncUserAgentClientHintsEnabled()` 在首个 controller attach 后启用（必须在 ArkWeb 引擎初始化后；放到 `applyUserAgentFromSettings()` 里太早，且会被缓存误判）；`applyUserAgentClientHints(controller)` 读取 controller 实际生效 UA（per-controller custom → app-level → system default；空 custom 表示继承 app-level）。
- **metadata 生成**：Chrome/Edge、Opera/Opera GX、Samsung Browser、Yandex Browser、Vivaldi（UA 带对应 token 时）、Android WebView（wv 标记）以及 OpenHarmony（默认 ArkWeb 或 HuaweiBrowser）按 UA 生成 metadata（platform、平台版本、架构/位数、品牌、移动端、Android 机型、OpenHarmony 设备形态；Linux 平台版本用固定值，Linux 架构按 UA 约定，macOS 架构取实际 ABI（ARM 设备报 arm/64）；Windows UA 含 `WOW64` 时 `wow64=true`（`bitness` 仍取 OS/CPU 架构位数）；OpenHarmony 默认品牌为 Chromium+ArkWeb，HuaweiBrowser 品牌为 Chromium+HuaweiBrowser；Samsung 按版本使用 Samsung Browser/Samsung Internet 并保留主次版本号，Yandex 使用 Chromium+YaBrowser+Yandex 并保留主次版本号，Opera GX 使用 Opera GX 品牌，Android WebView 使用 Chromium+Android WebView）。
- **metadata 回退**：Firefox 及其他未识别 UA 回退真实 HarmonyOS metadata（OpenHarmony、Chromium+ArkWeb、真实 ABI、`deviceInfo.productModel`、ArkWeb full version）；Brave/Arc 等没有独立 UA token 的 Chromium 浏览器会按 Google Chrome 处理。
- **桌面 profile 与 model**：Windows/Linux/macOS 桌面 profile 不覆盖 `model`，按产品决定保留 ArkWeb 默认值；手机上的默认值就是真实 `productModel`。
- **UA-CH 策略**：UA-CH 策略由 General → Surf 的 UA-CH strategy 分段控件控制（settings[90]）：`default` 真实环境、`auto` 按 UA 生成、`off` 全局关闭；初始值 `auto`。
- **生效范围与刷新**：该开关是进程级，不能按 tab 切换；覆盖主 tab、`MooSoloWeb`、锁定 override；`setCustomUserAgent` 失败后仍按实际 UA 注册；`SETTINGS_UA_REFRESH` 时主 tab 与 `MooSoloWeb` 立即重算/重注册，UA 列表的编辑/增删也会重新应用 app-level UA。`navigator.platform`/`vendor` 不在 UA-CH API 内（当前引擎返回 Linux x86_64 / Google Inc.，待设备验证）。

### Cookie、内容控制与权限

- Cookie/隐私：第三方 Cookie、ITP、Cookie 查看/清空、WebStorage 管理、缓存统计/清理。
- 内容控制：按站点/全站 JS、图片、强制深色；AdBlock + 例外站 + EasyList。设置生效时机与广告过滤规则持久化见 [data-and-settings.md](data-and-settings.md) 的「设置的读写与生效」。
- Protected Resources（MIDI/视频/音频/传感器）和 Extra Policies（SSL/定位/录屏）按域设置 `P`（自动允许）/`D`（自动拒绝）/`A`（每次询问）策略；支持本次或永久允许、拒绝；MIDI 未申请系统权限。完整分类、队列与持久化规则见 [dialogs.md](dialogs.md)。

### 认证、JS 交互与媒体

- 认证：HTTP Basic Auth、客户端证书（系统选择）、UKey PIN（系统弹窗）。
- JS 交互：alert/confirm/prompt、window.open、页内查找、右键菜单（链接/文本/图片预览、二维码、搜索、复制、访问、保存）；右键菜单受 settings[16] 控制，关闭时回退系统默认菜单。
- 文件上传：由 ArkWeb 默认文件选择器处理，无需自定义 `onShowFileSelector`（待设备验证）。
- 媒体/下载：媒体播放、HTML5 全屏、下载委托、后台任务通知。下载数据层细节见 [data-and-settings.md](data-and-settings.md)。
- 工具：缩放（AIPageCommand + Ctrl +/-）、打印、MHT 归档、桌面快捷方式（favicon 三层回退）。
- 安全：`mixedMode(All)`、`fileAccess/databaseAccess/domStorageAccess/geolocationAccess/multiWindowAccess` 均硬编码 true；边界主要靠权限弹窗与协议拦截。
- 对话桥接：Web 事件 `myUi.myWebDialog.requestOpen(type, param, this, origin, domain)`；`param` 常为事件对象/元组，卡片里强转；关闭/取消/标签销毁时调用 ArkWeb 回调（`handleCancel`/`deny`/`grant([])` 等）。`JUMP`、`DOWNLOAD_ASK` 使用 `requestDialog`。

## 相关源码

- Tab 管理：[`meowTabsBunch.ets`](../../home/src/main/ets/hosts/app/tabs/classes/meowTabsBunch.ets)、[`meowTabInfo.ets`](../../home/src/main/ets/hosts/app/tabs/classes/meowTabInfo.ets)
- Web 节点与组件：[`WebNode.ets`](../../home/src/main/ets/hosts/app/tabs/classes/WebNode.ets)、[`MooSoloWeb.ets`](../../home/src/main/ets/components/common/MooSoloWeb.ets)
- Web Permissions 纯函数：[`permissions.ets`](../../home/src/main/ets/hosts/app/tabs/scripts/permissions.ets)
- 页面挂载：[`Index.ets`](../../home/src/main/ets/pages/Index.ets)
