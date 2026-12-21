# AGENTS.md

> 给 AI agent 与人类开发者的项目手册：先读本文，再按 §13 的顺序看代码。
>
> 基线：**BrowserCatSum / 冲浪喵**，HarmonyOS NEXT 浏览器，单模块 `home`，单页面 `pages/Index.ets`。本文基于当前源码整理，版本号、SDK/构建配置以仓库文件为准；与代码不一致时以代码为准并更新本文。已知问题见 §12，修复后请同步删条目。

## 1. 项目速览

一个 HarmonyOS NEXT 浏览器。关键词：

- **单页**：唯一页面 `pages/Index.ets`，无 Router/Navigation；设置、书签、历史、下载、权限、Web 弹窗全部是 `@CustomDialog`。
- **V2**：全量 `@ObservedV2` + `@Trace` + `@ComponentV2`；无 V1 装饰器；无 Redux/ViewModel/DI。
- **Host 中心**：`@ObservedV2` host 持有状态与业务方法；UI 直接读 host 字段；`meowUiHost` 管单窗口，`meowAppHost` 管跨窗口。
- **每 tab 独立 Web**：`BuilderNode` + `NodeController` 包一个 `<Web>`；只把当前 tab 的节点挂进 `NodeContainer`。
- **文件持久化**：不用 Preferences/RelationalStore/分布式 KV；设置、书签、历史、WebState、背景图、备份都是 `fileIo` 自管文件。
- **集中式对话框**：`Woof*` 对话框结构由 `MeowPlaceForDialogs` + `meowDialogManager` 统一管理。

| 项 | 事实 |
|---|---|
| 包名 | `meow.liny.browser.cat.uwu`（应用版本以 `AppScope/app.json5` 为准） |
| 产品 / 构建 | **仅 `default` 产品**（无 `ohos`）；仅 `home` entry HAP；target/compatible SDK 以 `build-profile.json5` 为准 |
| 设备 / 窗口 | phone/tablet/2in1；最小 320×180；`launchType: specified`；`backgroundModes: dataTransfer`；支持 `appClone` |
| 架构 | 全量 `@ObservedV2` + `@Trace` + `@ComponentV2`；无 V1 装饰器 |
| 性能与依赖 | 无运行时三方依赖，devDeps 仅 hypium/hamock；广泛使用 `import lazy`、`TaskPool`、`fastbuffer`；动画统一 `animateToImmediately`（不写裸 `animateTo`）；测试目前仅模板测试，无 CI，`devecocli` 无 test 命令 |

**当前缺口**：无无痕模式、代理、扩展、自定义错误页、阅读模式/翻译/密码管理；历史无容量上限；下载列表只在内存、无恢复下载；猫抓板不持久化；部分设置不即时生效；HarmonyOS 接续/分享未完成。

## 2. 构建、运行、测试

当前 `devecocli` 使用 **`--build-mode`**（旧文档的 `--config-name` 已失效）：

```bash
devecocli build --product default --build-mode debug
devecocli build --product default --build-mode release
devecocli run --product default --build-mode debug   # 可选 --device <serial> --module home@default --skip-build
```

- 配置：根 `build-profile.json5`、`home/build-profile.json5`、`home/hvigorfile.ts`。构建产物在 `home/build/default/outputs/default/`（`home-default-signed.hap` 等；按最后一次构建的 mode 生成）。
- **签名**：根 `build-profile.json5` 提交了签名口令字段和本机证书路径；release 复用 `default`/`debugKey`，混淆关闭。**不要打印/提交密钥；发布前拆分 release 签名。**
- `home/hvigorfile.ts` 每次构建注入当前时间作为 `LINYS_BUILD_TIME`，构建不可复现。
- 测试：目前只有 `home/src/ohosTest/ets/test/Ability.test.ets` 的模板断言；`ohosTest` 未接入根 `modules.targets`，无 lint/CI 自动执行。纯逻辑（URL/Punycode、书签解析、历史索引、settings 编解码）最值得补测试；ArkUI/ArkWeb 行为必须真机回归，广告过滤仅 release 包生效。
- 调试：设置 → 关于 → 连点版本号 **7 次**（每次点击后 2 秒内继续）开 `DEV_MODE`（settings[74]）→ Dev 面板（原始 settings、强制宽屏/自由窗口、GC、故意崩溃）；更多面板可开资源监视器（75）；崩溃日志在 `filesDir/faultlogs/`（无清理）。

## 3. 架构与代码地图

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

**必须先接受的关键事实**

1. **`flows.ets` 是 composition root，不是“底层框架”**。`catstypicalframework/utils` 会反向依赖 hosts/components（如 `ui.ets` → `meowUiHost`/`settings`）；依赖图存在较大的强连通分量，没有严格分层。
2. **Host 是状态与业务中心**；UI 直接读 host 的 `@Trace` 字段；没有 store/DI/ViewModel。改状态优先走 host 方法（`myUi.submitSearchOrLoad`、`myTabs.switchTo` 等），不要在 UI 层拼装。
3. **没有 router 页面**。新增“页面”做对话框、侧栏面板或 tab；**不要新增 `pages/*` 或引入 Router/Navigation**。
4. **每 tab 独立 Web 节点**。空 URL 时 `NodeContainer` 不挂载，露出底层首页（壁纸+快捷方式）。
5. **数据全部自管文件**。只有 `saveHybridSafe` 原子（temp+rename，默认不 fsync）；其余 `saveHybrid`/`fileCopy` 等不是。没有 schema 版本/统一迁移。

**目录地图**

| 路径（`home/src/main/ets/` 下） | 作用 / 关键文件 |
|---|---|
| `entryabilitystage/`、`entryability/` | AbilityStage 指定实例路由；UIAbility 薄壳 |
| `catstypicalframework/` | `flows.ets` 生命周期编排；`utils/*` 通用工具；`hosts/meow{Layout,Avoid,Misc}` |
| `hosts/system/windows/` | `meowAppHost`、`meowUiHost`、焦点/避让/多窗口、`scripts/messaging|multiwindows` |
| `hosts/system/dialogs/` | `meowDialogManager`、`scripts/dialog` |
| `hosts/system/resources/` | `meowResources`、备份/导入导出、缓存、性能 |
| `hosts/app/tabs/` | `meowTabsBunch`、`meowTabInfo`、`WebNode.ets`（导出 `TabNodeController`，无 `WebNode` 类）、`scripts/zones` 等 |
| `hosts/app/downloads/`、`hosts/app/scratchingboard/` | 下载委托与后台任务；纯内存猫抓板 |
| `hosts/userdata/settings/` | 注册表：`scripts/defaultSettingsEntries.ets`、`...Values.ets`；`scripts/valueFormat.ets` 负责数组/PAIR 值编解码；`classes/meowManagedSettings.ets`、`meowSettingsEntry.ets` |
| `hosts/userdata/bookmarks/`、`history/`、`keyshortcuts/` | Netscape HTML 书签 + TaskPool；月度分块历史 + v2 索引；快捷键 |
| `pages/Index.ets` | 唯一页面 |
| `components/parts/`、`components/common/` | 功能 UI（首页/地址栏/侧栏/标签/按钮/Zone/Web 右键）与通用原语（`Moo*`/`Uni*`/`SlotEditButton`/`MooSoloWeb`） |
| `components/settings.ets`、`components/constants.ets` | UI 语义 getter；UI 常量、按钮/权限枚举 |
| `dialogs/` | `WoofUniFrame`；`parts/WoofSettings`、`settings/`、`web/`、`public/` |
| 根配置 | `build-profile.json5`、`AppScope/app.json5`、`home/src/main/module.json5`、`README.md`、`AGENTS.md` |

## 4. 启动、窗口与生命周期

**启动链**

1. `EntryAbilityStage.onAcceptWant`：有 `parameters.instanceKey` → 采用；有 parameters 无 `instanceKey` → 已有窗口复用 `lastFocusedWindowId`，否则生成；无 parameters → 生成。写 `meowAppHost.lastCreatedInstanceKey`；返回已有 key 会把 Want 路由到已有实例的 `onNewWant`，否则新建窗口。
2. `EntryAbility.onCreate → earlyOnCreate`：`windowId = lastCreatedInstanceKey || generate...`；首窗口初始化全局 host，后续窗口跳过；按 `want.parameters.zoneAlias` 设 `workingDir = filesDir/zones/<alias>` 或 `filesDir/continues/<windowId>`；创建 `meowUiHost`、`meowDialogManager`、`meowMisc`、`meowAvoid`。**`meowLayout`、`meowTabsBunch` 不在这里创建**。
3. `onWindowStageCreate → earlyOnWindowStageCreate`：仅首窗口（`windowIds.length == 1`）`Promise.all` 读 settings、建运行目录；只有**非 Zone 首窗**才处理 continues（`continue` 时抢占 `continues/` 的 `files[0]` 为 `workingDir` 并删除其余，源码自注会丢数据；其他启动项清空 `continues/`）；该步骤在 `loadContent` 前，属首屏关键路径。
4. `loadContent → onLoadContent`：绑定窗口/焦点/沉浸式/布局/避让；连接 `meowTabsBunch_${id}`；**140ms** 后 `initWorkingDir()` → `onWant`；**300ms** 后窗口状态/焦点/避让监听、键盘、decor、导航指示器、背景/标题；首窗口另 **80ms** 读书签、**300ms** 初始化 historian/键盘/全局监听。延迟用于避开首屏。
5. `Index`：`myWindowId = getLastWindowId()`，连接 `meowUiHost_${id}`；`render` 初始 false，`onAppear` 后 1ms 置 true；`onBackPress` → `goBackUni(BACK)`。

**Host 范围与键**

| 范围 | Host | 创建 | 清理 |
|---|---|---|---|
| 全局 | `meowAppHost`、`meowManagedSettings`、`meowBookmarkStash`、`meowHistorian`、`meowKeyboardMan`、`meowBoardHolder`、`meowDawnloada`、`meowResources` | 首窗口 `earlyOnCreate`（`meowAppHost` 也可由 `getCreateMyApp()` 首次调用创建） | **进程存活期间不清理** |
| 每窗口 | `meowUiHost`、`meowDialogManager`、`meowMisc`、`meowAvoid`、`meowLayout`、`meowTabsBunch` | `meowUiHost`、`meowDialogManager`、`meowMisc`、`meowAvoid` 在 `earlyOnCreate`；`meowLayout`、`meowTabsBunch` 在 `onLoadContent` | `meowUiHost.reportWindowClose()` 中 移除对应窗口级 host 的 key |

- 全局键为类型名；窗口键为 `meowXxx_${windowId}`。新增 host：先分清共享/窗口级，创建处与 `reportWindowClose()` 成对登记；不要照抄“所有 host 都在 earlyOnCreate”。
- `meowUiHost` 用懒 getter 缓存 `myDialog/myTabs/myLayout/myAvoid/myMisc`；窗口关闭后这些 key 被 remove，旧引用不应跨窗口复用。

**Zone、continue、多窗口**

- 窗口 ID `meow_<hex时间戳>_<uuid>`；`newOrCallWindow(context, id?, zoneAlias?)` 发起新窗口；**新窗口只传 `instanceKey`/`zoneAlias`，不传 URL/meowTarget**。
- Zone = 整个窗口的持久化标签组（`filesDir/zones/<alias>`），同 alias 只开一个；`enZone`/`deZone` 通过移动目录切换；打开已有 Zone 复用其窗口。Zone 打开时**始终恢复自身标签，忽略 `start_up_option`**；空 Zone 保持空窗口；首窗为 Zone 时跳过 continues 接管/清空。
- 关闭：Zone 永远保留；普通窗口仅“最后关闭且启动项为 `continue`”保留；多窗口先关闭的普通窗口标签集直接删除；普通首窗只认领 `continues/` 第一个目录并删其余。
- 焦点：`windowFocusHistory` → `lastFocusedWindowId`；`requestDialogOnMostRecent`、通知/外链路由依赖它。
- 2in1 直接强制 `freeWindow=true`；其他设备读 `window_pcmode_switch_status` + 监听。自由窗口 decor 高 52、底部 avoid 0。
- 关闭清理：`onWindowStageWillDestroy` 按 `windowStage` 匹配 `myUi`，off 监听、清 windowIds、调用 async `reportWindowClose()`（未 await；AppStorage remove 在 `await removeDir` 之后）。窗口在 `onLoadContent` 前销毁可能找不到 `myUi` 而泄漏。
- 返回键优先级：关最上层对话框 → 退全屏 → Web 后退（settings[10]/[11]）→ 地址栏失焦 → 更多面板 → 侧区自动收起 → 页内搜索 → 关当前标签/退出。全屏状态：`NONE / FULLSCREEN_WINDOWED / FULLSCREEN_FULL`；只有 NONE 渲染侧区/标题区；视频全屏进 `FULLSCREEN_FULL`。

**Want 与外部入口**

- `want.parameters?.url` 优先于 `want.uri`（桌面快捷方式用 `url`）。
- `want.parameters?.meowTarget` 必须是 `openDialogRequestType` 的**大写值**，如 `'DOWNLOADS'`，不是 `'downloads'`；后台下载通知用它打开下载对话框。
- `want.parameters.instanceKey` 用于 `specified` 实例路由。`onWant` 目前固定把 URL/dialog 送给 `lastFocusedWindowId`；显式指向非焦点窗口有路由风险。
- 冷启动 `onWant` 在 140ms + `initWorkingDir()` 后执行；`new tab`/`home` 启动会先建启动页标签，再把 Want URL 开成额外标签。
- 技能声明：home、browsable（file/html/xhtml/mht/http/https）。

## 5. 状态、消息与设置

**V2 规则**

- Host、对话框请求、消息对象 `@ObservedV2`；UI 读取的字段加 `@Trace`（路径/定时器/句柄/缓存不用）。新增字段忘 `@Trace` 是最常见的“不刷新”来源。
- 组件 `@ComponentV2`：`@Local`、`@Param`、`@Once`、`@Event`、`@BuilderParam`、`@Monitor`、`@Computed`。
- 在 `build()` 中读到 `@Trace` 字段（含 `getColor()`、`useEffects()`、`settingsData[N].value`）即自动订阅；不要额外包中间层状态。
- `@Once` 只初始化一次；部分 `UniContentCard.expanded` 等用它，跨窗口/导入后可能过期。`MooTabSegmentV2` 使用受控 `selectedIndex`，父级更新只改显示，`onSelected` 只由用户点击的 `onItemClicked` 触发。`@Monitor` 不会因初始值触发。
- 全局 `@Builder`（`MeowTitleBar`、`MeowTitleTop`、`MeowButtonsSlot`、`MeowOverlays` 等）无独立刷新域，需要内部状态时用 `@ComponentV2`。
- `@Sendable` DTO（书签、历史 entry/chunk/indexBundle）**不是** `@ObservedV2`；通过 `refreshFlag`、替换 root、全局广播刷新。

**接线与缓存**

```typescript
@Local myApp: meowAppHost = getCreateMyApp();
@Local myUi: meowUiHost = AppStorageV2.connect(meowUiHost, `meowUiHost_${this.myWindowId}`)!;
```

- `getCreateMyApp()`、`getMySettings()`、`getMyDawn()`、`getMyBoard()`、`getMyResource()` 是模块级缓存；不要依赖清缓存做状态重置。
- `myUi` 作为 `@Param` 下传；子组件也可自行连接全局 host。没有 Provide/Consume、没有 store。
- `MeowSidebar.buttons` 等 `@Local` 直接持有 settings 数组引用（有意高效）；嵌套修改的响应式行为需验证。

**消息总线**

- 全局 `crossAppMessageTunnel`（`globalMessage`）；局部 `localMessageTunnel`（`localMessage`）；消息类型在 `scripts/messaging.ets`。
- 专用数据隧道：`meowAppHost.dataTunnelForTabs`、`dataTunnelForBookmarks`（跨窗口拖拽）。
- **单槽“最新值”**：不清理、不入队、无 ack/重放；同 tick 连发可能只看到末值；未挂载组件收不到历史消息。不要把可靠数据放消息里。
- 常见监听：Index、BookmarksColumn、MeowShortcuts、History/Panel、MeowZones、Settings General、ColorDemoBlock、WoofHomepage、WoofKeyShortcuts。

**设置的读写与生效**

- 读取 `settingsData[N].value as T`；语义 getter 在 `components/settings.ets` 与各 host 的 `settings.ets`。
- 标量：`getMySettings().setByIndex(N, v)`（校验下标/标量类型，防抖保存）；数组：直接改 `.value` 后 `requestSaveToDisk()`。BOOL 防抖 250ms，其他 500ms；数组的 `===` 去重无效，`setByIndex` 对数组只告警后照写。
- **分层生效**：第三方 Cookie 在启动、Security 开关切换和 `importSettings` 设置导入后应用；ITP/AdBlock 仅在 Web attach 时设置，已有 Web 不随开关更新；主标签页 JS/图片/强制深色经 `updateWebSettings()` 重算，通常下次加载/刷新才生效（`MooSoloWeb` 在 build 中实时计算）；无统一 apply 管线。
- `components/settings.ets` 头部说只允许少数位置访问 `meowManagedSettings`，但 `flows`、`MeowButton`、`WebNode`、`MooSoloWeb`、`MeowSidebar`、`WoofHomepage`、`MeowPlaceForKeyShortcuts` 等都直接读 index；新代码尽量走 getter。

## 6. 页面、布局与视觉

**Index 层次**（`pages/Index.ets`，根 `RelativeContainer`）

1. `MeowPlaceForDialogs`（无 UI，注册 controller + 监听 `lastRequest`）
2. `MeowPlaceForKeyShortcuts`（隐藏 Row + `Blank().keyboardShortcut`）
3. 主框架 Stack：背景图 → `MeowShortcutsPanel` → `NodeContainer(currentNode)` → `MooProgress` → 窗口化全屏 `MeowOverlays`
4. 侧区 Row：`MeowTabsVertical` + `MeowSidebar`（`visibility` 保留节点/动画）
5. 标题/地址区 Scroll：横向标签、`MeowTitleBar`、地址栏（宽屏内嵌，窄屏独立行）、`MeowDestination`、`MeowSuggestions`、`morePanel`
6. `MeowTitleTop`、`MeowSearchInPage`、巨型窗口标题

- 首帧 `render` 门控，1ms 后置 true；`MeowPlaceForDialogs`/快捷键晚一点挂载（冷启动 `meowTarget` 有极小竞态窗口）。
- `morePanel()` 是标题区内联展开（页面信息、按钮槽 80、`MeowWindowInfoBar`、可选资源监控），不是对话框。

**首页（Home）**

- 不是独立页面：新标签 URL 默认 settings[31]（空串）；空 URL 时 Index 不渲染 `NodeContainer`，露出壁纸 + 书签快捷方式。
- `goHome()` 默认加载 `resource://rawfile/Meow.html`（0 字节）；`getUrlTitleFromController` 会清空 `resource://` URL，再次隐藏 Web。改 `NodeContainer` 条件或 `getUrlTitleFromController` 时同时检查首页。
- 壁纸来自全局 `meowResources.backgroundImage`；点击背景开 Homepage 设置。

**布局与窗口形态**

- 宽屏 `width > 700`，短屏 `height < 400`（`utils/ui.ets`）；最小 320×180；设置/Zone 瀑布流最小卡宽 520。
- 标题栏位置由 settings[1] 决定（top/bottom）；建议/目标/更多面板顺序镜像。侧区宽：垂直标签 260/收缩 32；侧栏 376/收缩 32；窄屏取宽 90%。自动收缩/拖拽阻断/不推挤由 settings[14]/[15]/[84] 与 `sideAreaShrink*` 控制。
- 宽屏下垂直标签与侧栏可同时显示；窄屏互斥（`MeowButton` 会关另一个；快捷键路径不做同样互斥）。
- `outerFrameSpace`、`mainFrameSpace`、`maxHeightTitleArea` 是几何核心；`maxHeightTitleArea` getter 内写 `myLayout.heightTitleArea/heightTitleBar`（有副作用，注意求值顺序与首帧抖动）。
- 2in1 自由窗口在 `MeowTitleTop` 显示 zones/pin/new-window；窗口化全屏显示 `MeowOverlays`；`shortMode` 下 `WoofUniFrame` 隐藏标题栏。

**主题与 effects**

- 颜色：`PRIMARY/SECONDARY/FONT`；普通模式读 settings[62–67]（light 62–64，dark 65–67）；`getColor()` 在 effects 下返回 `blur_background`/`background_tertiary` 等资源色，`FONT` 回落用户色。
- `useEffects()`（settings[7]）不只是皮肤，还参与圆角/边框/间距/高度/避让/按钮反相/菜单模糊；大量 `useEffects()` 是布局逻辑。
- 节点必须挂 `.useEffect(useEffects(), EffectType.WINDOW_EFFECT)` 才呈现毛玻璃；换色与挂 effect 成对。背景图在 effects 下 `opacity(0.5)` + `grayscale(1)`。
- 深色：`Configuration` → `myApp.dark`；`onConfigUpdate` 刷新窗口背景；Web `WebDarkMode.Auto` + 站点 `forceDarkAccess`。

**设置 UI**

- 不是 tab，而是 `Scroll > WaterFlow`（`dialogs/parts/WoofSettings/WoofSettings.ets`）：固定分区 + Dev 的 Deveowlopers；窄窗单列、宽窗多列。
- 控件：`MooSwitch`、`MooSlider`（默认锁，需点锁图标）、`MooTabSegmentV2`、`MooCapsuleButton`、`MooStringArrayList`、`MooStringPairArrayList`、`UniContentCard`、`ColorDemoBlock`。
- 跨窗口同步只有部分消息；`MooTabSegmentV2` 的 `selectedIndex` 是受控值，父级重渲染可更新显示，且不会因为程序化同步回调 `onSelected`。只有动画/颜色重置，无“恢复全部设置”。

**按钮、侧栏、快捷键**

- `UnifiedButtonsType` 是动作枚举；`MeowButton.myClickAction` 是分发器。槽位：76 控制区、77 地址栏聚焦、78 地址栏常驻、79 标题栏、80 更多面板、81 侧栏按钮（`[icon, type|url][]`）。
- `ButtonsManager` 要求任一槽位保留 `SETTINGS`，否则拒绝；不校验重复。
- 侧栏支持内建面板 + 任意 URL 自定义 Web；编辑态支持增删/排序/图标/URL。
- 快捷键在 `meowKeyboardMan`，持久化 settings[29]；默认绑定在构造器，设置默认为空；`MeowPlaceForKeyShortcuts` 用隐藏 `Blank().keyboardShortcut`。

**组件约定**

- 前缀：`meow*` host/模型/数据；`Moo*` 通用 UI；`Meow*` 功能 UI；`Woof*` 对话框；`Uni*`/`Slot*` 复合卡片/编辑单元。
- 文件名常不等于主符号（`WebNode.ets` 导出 `TabNodeController`；`Panel.ets`、`Card.ets` 很多）；搜索优先搜导出名/类名。
- 通用原语：`MooTextModifier`（字体/颜色）、`MooCapsuleButton`（`needDoubleConfirm` 2s 二次确认）、`UniContentCard`、`SlotEditButton`、`MooSoloWeb`。`MooSymbolButtonSmall` 是 Builder，注意 icon 更新不触发刷新。
- 部分生产组件引用 Dev 目录的 `SymbolButton`（`MeowSearchInPage`、`MeowDestination`、`SidebarShrinkButton`）；重构时别破坏。
- `MooSoloWeb` 没有权限/SSL/定位/alert/confirm/prompt/新窗口/全屏/右键处理；侧栏/预览/popup 不等同主 Web。

## 7. Tab 与 Web 引擎

**对象关系与挂载**

- `meowTabsBunch`：每窗口 `tabs`、`currentTab`；newTab/switchTo/close/sleep/拖拽/缩放/页内搜索门面；`static init()` 进程级一次应用 UA/Cookie/AdBlock 例外。
- `meowTabInfo`：单 tab 全部状态与 Web 回调（controller/node/webStateId/restoringWebState/title/url/progress/UA/权限/搜索/右键/popup）。
- `TabNodeController`：`NodeController` + `BuilderNode<[meowTabInfo]>`；`MeowWeb` 是 `WebNode.ets` 内的 `<Web>` 组件。
- 新建：`newTabBare` 建 `meowTabInfo` + `WebviewController` + `TabNodeController`，push 后 `switchTo`。
- Index 仅在 `currentNode && currentTab?.url` 时渲染 `NodeContainer`。`switchTo`：旧节点 `detachWeb()+rebuild()` → 设新 `currentTab` → 确保 controller/node → `attachWeb()+rebuild()` → 同步 UA/缩放/地址栏/搜索条/stat。
- `onControllerAttached`：UA、广告拦截、错误页、ITP、下载委托、`restoreWebState()`。
- 睡眠：`meowTabInfo.requestSleep()` 先置 `sleepPending=true`，用 try/finally 覆盖异步保存与销毁，finally 必清；完成后由 `controller/node` 为空表示已睡眠，`restoringWebState=true`。`loadOnCurrentTab` 对 `controller` 为空或 `sleepPending` 的当前标签新建标签。`meowTabsBunch.requestSleep(idx)` 若睡当前标签则在完成后延迟 `switchTo(undefined)`，并用同一个标签身份 + controller 仍为空校验，避免清掉期间新开/切换/唤醒的当前标签。睡眠状态只在内存。
- 关闭：`closeTab` 删 WebState、dispose 节点，切最后一个标签或 undefined。
- 跨窗口拖标签：`dataTunnelForTabs` + `UnifiedData`；接收窗口 splice 源 tab 并 switch。复用原窗口 `BuilderNode`/`WebviewController`，是待真机验证点。
- 弹窗：JS `window.open` 非 alert → 预建 controller 打开新 tab；alert → 标签内 `MooSoloWeb` overlay；`onWindowExit` 关标签/隐藏弹窗。

**WebState 与目录**

- 普通窗口 `filesDir/continues/<windowId>/`，Zone `filesDir/zones/<alias>/`。
- 每 tab：`<webStateId>`、`_label`、`_url`、`_ua`；窗口 `stat` 存当前下标。`webStateId = 'meow_' + Date.now().toString(16).padStart(16, '0')`（同毫秒建多 tab 有低概率冲突）。
- 恢复：先读 `_ua` 覆盖；WebState < 512KB → `restoreWebState`，否则退回 `_url` + `loadUrl`（丢前进/后退栈）。
- 保存触发：空新 tab 立即；`onPageBegin` 起 1.5s 备份；`onPageEnd/onLoadFinished` 起 500ms 历史+WebState；`onTitle` 在 5s 内再触发；睡眠/移动/覆盖 UA 立即。
- **窗口关闭不统一刷盘**（`reportWindowClose` 中保存被注释）；只靠事件/定时器，关窗瞬间可能丢最后状态。
- `loadAllStatesFromDir` 只接受 `^meow_[0-9a-f]+$` 状态文件名（`_label`/`_url`/`_ua`、`stat`、`.tmp.*` 等不会被当成 tab）；恢复时会把 `stat` 下标 clamp 到合法范围；`stat` 写未 await。

**导航管线**

1. 地址栏输入 → `setAddressBarContent`（关键词条目 + 目标 URL）+ `setCurrentFieldContent`（60ms 防抖建议）。
2. `unifyDestination`：合法且带 scheme → 原样；合法无 scheme → 补 `http(s)://`；否则按搜索引擎模板拼（默认 Bing；settings[43]/[44]）。
3. 建议：历史 `lookUpHistoryEntries` + 书签 `lookUpBookmarksEntries`，generation id 丢弃过期结果。
4. 关键词视图：解析 URL query，偏好 key 排序，自动切 SHIFTED，可改 query 重组 URL。
5. 提交：`submitSearchOrLoad` → `loadOnCurrentTab`；有可加载当前标签（`currentTab` 有 controller 且非 `sleepPending`）则加载，否则新建标签（无标签、全部睡眠或正在睡眠）。
6. 外部协议：`viewableSchemes = http/https/resource/file/data/blob`；其他 scheme 由 `onLoadIntercept` 拦截并弹 JUMP；确认后 http(s) 回本应用，其他交系统。
7. 后退/前进基于 `accessBackward/accessForward`；无历史时系统返回关闭当前标签（若允许）；无 `currentTab` 或其 controller 时不让 `goBackWeb` 吞掉返回键。

**Web 能力概览**

- UA：全局 app UA + 每 tab `lockedOverrideUA` > 域名规则 > Slim UA > 全局；`_ua` 持久化；QuickUA 可 `runJavaScript('navigator.userAgent')`。
- UA-CH：ArkWeb 默认关闭；`syncUserAgentClientHintsEnabled()` 在首个 controller attach 后启用（必须在 ArkWeb 引擎初始化后；放到 `applyUserAgentFromSettings()` 里太早，且会被缓存误判）；`applyUserAgentClientHints(controller)` 读取 controller 实际生效 UA（per-controller custom → app-level → system default；空 custom 表示继承 app-level）。Chrome/Edge、Opera/Opera GX、Samsung Browser、Yandex Browser、Vivaldi（UA 带对应 token 时）、Android WebView（wv 标记）以及 OpenHarmony（默认 ArkWeb 或 HuaweiBrowser）按 UA 生成 metadata（platform、平台版本、架构/位数、品牌、移动端、Android 机型、OpenHarmony 设备形态；Linux 平台版本用固定值，Linux 架构按 UA 约定，macOS 架构取实际 ABI（ARM 设备报 arm/64）；Windows UA 含 `WOW64` 时 `wow64=true`（`bitness` 仍取 OS/CPU 架构位数）；OpenHarmony 默认品牌为 Chromium+ArkWeb，HuaweiBrowser 品牌为 Chromium+HuaweiBrowser；Samsung 按版本使用 Samsung Browser/Samsung Internet 并保留主次版本号，Yandex 使用 Chromium+YaBrowser+Yandex 并保留主次版本号，Opera GX 使用 Opera GX 品牌，Android WebView 使用 Chromium+Android WebView）；Firefox 及其他未识别 UA 回退真实 HarmonyOS metadata（OpenHarmony、Chromium+ArkWeb、真实 ABI、`deviceInfo.productModel`、ArkWeb full version）；Brave/Arc 等没有独立 UA token 的 Chromium 浏览器会按 Google Chrome 处理。Windows/Linux/macOS 桌面 profile 不覆盖 `model`，按产品决定保留 ArkWeb 默认值；手机上的默认值就是真实 `productModel`。UA-CH 策略由 General → Surf 的 UA-CH strategy 分段控件控制（settings[90]）：`default` 真实环境、`auto` 按 UA 生成、`off` 全局关闭；初始值 `auto`。该开关是进程级，不能按 tab 切换；覆盖主 tab、`MooSoloWeb`、锁定 override；`setCustomUserAgent` 失败后仍按实际 UA 注册；`SETTINGS_UA_REFRESH` 时主 tab 与 `MooSoloWeb` 立即重算/重注册，UA 列表的编辑/增删也会重新应用 app-level UA。`navigator.platform`/`vendor` 不在 UA-CH API 内（当前引擎报 Linux x86_64 / Google Inc.）。
- Cookie/隐私：第三方 Cookie、ITP、Cookie 查看/清空、WebStorage 管理、缓存统计/清理。
- 内容控制：按站点/全站 JS、图片、强制深色；AdBlock + 例外站 + EasyList。
- **设置分层**：`AdsBlockManager.setAdsBlockRules()` 解析后的规则持久化（正常冷启动无需重设），域名例外列表不持久化；`enableAdsBlock`/ITP/下载委托是每个 Web 实例的运行时状态；`enableAdsBlock` 仅 release 包生效；自定义规则以 `replace=true` 应用（有意不使用内置规则）。
- 权限（MIDI/视频/音频/传感器/SSL/定位/截屏）按域 `P/D/A` 策略；支持本次/永久允许或拒绝；MIDI 未申请系统权限。
- 认证：HTTP Basic Auth、客户端证书（系统选择）、UKey PIN（系统弹窗）。
- JS 交互：alert/confirm/prompt、window.open、页内查找、右键菜单（链接/文本/图片预览、二维码、搜索、复制、访问、保存）；右键菜单受 settings[16] 控制，关闭时回退系统默认菜单。
- 文件上传：由 ArkWeb 默认文件选择器兜底，无需自定义 `onShowFileSelector`；功能正常。
- 媒体/下载：媒体播放、HTML5 全屏、下载委托、后台任务通知。
- 工具：缩放（AIPageCommand + Ctrl +/-）、打印、MHT 归档、桌面快捷方式（favicon 三层回退）。
- 安全：`mixedMode(All)`、`fileAccess/databaseAccess/domStorageAccess/geolocationAccess/multiWindowAccess` 均硬编码 true；边界主要靠权限弹窗与协议拦截。
- 对话桥接：Web 事件 `requestDialog(..., true)`；`param` 常为事件对象/元组，面板里强转；取消靠 `aboutToClose` 兜底。

## 8. 数据与持久化

**磁盘地图**

| 路径 | 内容 / 负责 |
|---|---|
| `filesDir/settings.json.browsercatsettings.txt` | key→string JSON，按键排序（`meowManagedSettings`） |
| `filesDir/html_bookmarks.html` | Netscape HTML（书签 + TaskPool parser） |
| `filesDir/history/history_YYYY_MM.txt` | UTC 月分块，每条 3 行 title/url/ms（`meowHistorian`） |
| `filesDir/history-index/*.v2.{index,data}` | key/offset/count 文本 + Float64 时间戳（TaskPool） |
| `filesDir/continues/<windowId>/`、`zones/<alias>/` | WebState、label、url、ua、stat |
| `filesDir/easylist/*.txt`、`tempDir/easylist.txt` | 用户规则、合并规则 |
| `filesDir/faultlogs/` | 崩溃日志（无轮转/删除） |
| `filesDir/homepage_background_arrayBuffer` | 背景图原始字节 |
| `tempDir/scratching-board/`、`shortcut_*.png`、`archiveWeb_*.mht`、`import-everything-*` | 猫抓板图片；快捷方式图标；MHT 临时文件；备份解压目录（后两者不清理） |
| `cacheDir/web` | ArkWeb 缓存（仅统计/清理） |

**Settings 注册表**

- index 0 是哨兵 `...meow`。**加载按 key，运行按硬编码 index**：绝不能重排/插入/改 key；新增只能追加尾部。改 key 会让旧值静默回落默认并在下次保存覆盖。
- 类型：`STRING`/`NUMBER`/`BOOLEAN`/`STRING_ARRAY`（`\n` 分隔）/`STRING_ARRAY_PAIR`（两行一对）。数组/PAIR 编解码集中在 `settings/scripts/valueFormat.ets`（空串按空字段保留、PAIR 恒两列，读取时逐项 trim；元素必须是单行）。导入比较会先用同一 codec 把新值规范化成编码片段，再与当前 `valueToString()` 结果比较。`setByIndex` 只校验下标与标量类型；数组落到 default 仅告警后照写；无 NaN/范围/枚举校验。
- 保存：`requestSaveToDisk` 防抖 → `saveHybridSafe`；`ready` 前拒绝。`applyPatches` 是唯一迁移入口。
- 存在部分遗留、失效或只读的 settings（例如 `direct_download`），不要依赖；新增条目只能追加尾部，具体索引以当前注册表顺序为准。

**其他数据层**

- **书签**：`@Sendable meowBookmarkItem` 非响应式；替换 root/refreshFlag/全局广播刷新；HTML 解析与导出在 TaskPool；500ms 防抖保存；支持导入/导出 HTML。边界问题见 §12。
- **历史**：UTC 月分块 3 行/条；token→timestamp 索引 + Float64；查询按最近 5 chunk 并发；空查询返整块逆序；TaskPool 建索引；无容量上限/无 incognito。索引文本由 `history/scripts/indexFormat.ets` 统一编解码（写入端每个三元组以换行终止；读取端兼容旧的无尾换行索引并校验完整性）；chunk 文件名由 `history/scripts/chunkNames.ets` 解析/生成，`init` 过滤非法文件并忽略不删，`initialized`/`busy` 在 `finally` 释放。
- **下载**：`WebDownloadDelegate`；`onBeforeDownload` 一律 `DOWNLOAD_ASK`；确认后通过 `DocumentPickerMode.DOWNLOAD` 静默获取 `Download/包名/` 目录并 `item.start`（无用户选择/取消界面）；后台 `dataTransfer` 任务 + 实时通知；完成按 settings[73] 自动打开。列表只在内存，无恢复。
- **猫抓板**：纯内存 `meowBoardHolder`；文本/超链接/图片；文本拆 URL；图片复制到 tempDir；重启丢失；`clearBoard` 只释放 PixelMap，不删临时文件。
- **资源/备份**：背景图文件/图库选择；`exportSettings` 单 JSON；`exportEverything` 压缩整个 `filesDir`，`importEverything` 只覆盖预置的关键文件与目录；UI 提示可能需重启，代码不重载运行期 host。
- **快捷键**：settings[29]，`CTRL SHIFT A` 形式；未知 modifier 忽略；`fromArray([])` 解绑；导入不重载内存绑定。

**原子性与生命周期**

- 唯一原子写：`saveHybridSafe`（写 temp → `fileIo.rename`，默认不 fsync）。保存设置/书签/索引/WebState 优先用它。
- `saveHybrid` 默认 **`overwrite=false`**：文件存在时返回 `undefined` 且不写；需覆盖时显式传 `true` 或改用 `saveHybridSafe`。
- `readArrayBuffer` 单次 read、检测截断、上限约 2GB；大文件/TaskPool 用 `readArrayBufferConcurrent`；历史追加用 `appendTextToEndOfFile`（无 fsync）。历史写入/索引重建非事务。
- 防抖保存无退出/后台 flush；进程被杀可能丢最后 250–500ms；书签/历史/设置并发写无互斥（低概率旧 rename 覆盖新 rename）。

## 9. 对话框体系

```
requestDialog(myUi.myDialog, type, param, ignoreOpened)
 → meowDialogManager.requestOpen()  // 仅 ignoreOpened || isEmpty() 时写 @Trace lastRequest
 → MeowPlaceForDialogs @Monitor('myUi.myDialog.lastRequest')
 → switch(target) → controller.open()
 → 对话框 aboutToAppear() 读 lastRequest.param
```

- 所有 `@CustomDialog` 都包 `WoofUniFrame`；`MeowPlaceForDialogs` 持有 controller（`WoofBookmarksDialog` 复用普通/选择模式）；`openDialogRequestType` 与 `OPEN_DIALOG_REQUEST_TYPE_VALUES` 手工同步。
- **单槽、无队列**：不满足条件时静默丢弃；`lastRequest` 不清空；Web 提示几乎都 `ignoreOpened=true`，并发可能覆盖。
- `requestDialogOnMostRecent` 面向最新聚焦窗口（后台任务、错误提示、Zones）。
- `MeowPlaceForDialogs` 在 `render=true` 后才挂载；冷启动早期请求有极小丢失窗口。
- `WoofUniFrame` 必填：`controller`、`myUi`、`title`、`contentsBuilder`；可选教程/确认/取消/`doubleConfirm`/`shiftBackgroundColor`/`aboutToClose`。appear 自动注册 controller，disappear 先 `aboutToClose()` 再注销；未传 `@Event` 编译层会注入空函数（安全）。
- 标题栏无拖拽；`shortMode` 下隐藏标题栏（含 ×），无 confirm/cancel 的弹窗只能靠返回键/Esc/外部关闭。关闭由各 dialog 自己 `controller.close()`。
- 返回：`goBackUni` 先用 `myDialog.isEmpty()` 判断并 `requestCloseTop()`；`closeAll()` 遍历 `openedDialogs` 时若 `close()` 同步触发 splice 可能跳过元素（待验证），批量关闭建议复制数组。
- `lastRequest.param` 是 `string|number|boolean|object` 无类型；改参数形状要同步请求方、对话框、分发处。
- 新增对话框必须同步：枚举、`OPEN_DIALOG_REQUEST_TYPE_VALUES`、`MeowPlaceForDialogs`（controller 字段 + switch）；再加 `WoofUniFrame` 包装的 dialog/panel 与请求调用点。

## 10. 约定、性能、质量

**命名**：`meow*` host/模型/数据；`Moo*` 通用 UI；`Meow*` 功能 UI；`Woof*` 对话框；`Uni*`/`Slot*` 复合单元。常量/按钮权限映射在 `components/constants.ets`；UI 语义 getter 在 `components/settings.ets`。少数偏差：`MeowScratchingBoardData`、`openDialogRequest`、`TabNodeController`。

**性能约定**

- 动画统一 `animateToImmediately(defaultAnimation(), ...)`；不要裸 `animateTo()`。`defaultAnimation()` 读 settings[39/40] 并缓存。
- 保留既有 `import lazy`，不要改 eager；新重模块可 lazy；避免让 constants/settings/uiHost 更 eager。
- 列表 `Repeat` + key + `virtualScroll()`；大文件/JSON/HTML/索引/解析放 TaskPool（`@Concurrent` + `@Sendable`）；二进制用 `fastbuffer`。
- 防抖：设置 250/500ms、书签 500ms、历史/WebState 500ms、页面备份 1.5s；不要轻易改立即写盘。
- 启动关键路径不加同步 I/O；共享数据加载已放在 80ms/300ms 延迟。
- 关闭/睡眠标签会销毁节点并调用全应用级 `trimMemoryByPressureLevel(CRITICAL)`。

**日志/错误**

- 优先 `meow(message, tag, level)`（`catsLogger.ets`）；旧代码仍有 `console.*`，新增代码统一 `meow`。
- 文件/系统 API 常返回 undefined/false/BusinessError；picker 取消、读盘失败、TaskPool 异常要显式处理，避免 unhandled rejection 或卡 loading。
- 不要信任目录文件名、settings JSON 类型、数组长度；至少 `meow(..., ERROR)` 并给恢复路径。

**红线**

- **Git 操作必须获得当次明确授权**：未经用户明确允许，禁止执行 `git commit`、`git push`，也禁止 `git reset`、`git rebase`、`git amend` 等改写历史或修改远程的操作。用户一次授权只对当次指定内容有效，不能推定为后续 commit 或 push 的授权；准备提交或推送前，必须先说明范围并取得明确同意。默认只修改工作树并向用户报告。
- 不新增 `pages/*`/Router/Navigation；不重排或改名 settings 条目；不删旧 index。
- 不删 `lazy`；不拆 effects 配对；不用 `animateTo()`；不在主线程重 I/O。
- 不打印/提交签名口令、私钥、证书路径。
- 不假设 `tabs.length > 0` 就有 `currentTab`；不把 `meowTarget` 写小写；不假设新窗口自动带 URL。
- 不在未理解 `NodeController` 生命周期时改 `attachWeb/detachWeb/rebuild`；不跨窗口复用失效的 host/node 引用；不把晚挂载 `@Monitor` 当可靠队列。
- 新 host：分清范围，创建处与 `reportWindowClose()` 成对，更新 `flows` 头注释与本文件。
- 新对话框：同步枚举/白名单/controller/switch/面板；用 `WoofUniFrame`；确认/取消/关闭要关闭自己。
- 新按钮：同步 `UnifiedButtonsType`/图标映射/`MeowButton` 分支/默认槽位，保留 `SETTINGS`。
- 新设置：追加条目 → getter → 明确生效时机 → 跨窗口刷新 → 考虑导入/重置/迁移。
- 新持久数据：`filesDir`、优先 `saveHybridSafe`、必要时 TaskPool、更新备份白名单/恢复流程。
- 改完架构/关键路径更新本文件；修完 §12 条目后删除对应行。

## 11. 常见任务配方

**新增设置**：① `defaultSettingsEntries.ets` 末尾追加（绝不动旧顺序）→ ② `components/settings.ets` 或 host `settings.ets` 加 getter，必要时 `constants.ets` 加枚举 → ③ `WoofSettings/parts/*` 接控件，标量用 `setByIndex`，数组改 `.value` + `requestSaveToDisk` → ④ 明确生效点并写 apply/跨窗口刷新 → ⑤ 考虑导入/重置/迁移；数组/PAIR 编解码统一走 `settings/scripts/valueFormat.ets` → ⑥ 确认 settings 索引/注册表约定。

**新增对话框**：① `openDialogRequestType` 与 `OPEN_DIALOG_REQUEST_TYPE_VALUES` 加枚举 → ② `MeowPlaceForDialogs` 加 controller 字段 + switch case（lazy import）→ ③ 新建 `WoofXxx`（`@CustomDialog` 包 `WoofUniFrame`，内部 `@ComponentV2` Panel，`aboutToAppear` 读 `lastRequest.param`）→ ④ 调用 `requestDialog`/`requestDialogOnMostRecent` → ⑤ 处理取消/关闭兜底（Web handler 必须 cancel/deny）→ ⑥ 检查单槽、shortMode、返回键。

**新增按钮**：① `UnifiedButtonsType` → ② `unifiedButtonIconMatches` → ③ `MeowButton.myClickAction`（必要时 showMe/myEnabled/myOnHold/myIcon）→ ④ `defaultSettingsValues.ets` 槽位 → ⑤ 侧栏看 `sidebarContentIconArray`/`MeowSidebar` → ⑥ 保留 `SETTINGS`。

**新增 Host**：先复用现有；共享 host 在首窗口 `earlyOnCreate` 初始化，不清理；每窗口在 `earlyOnCreate` 或 `onLoadContent` 创建，键 `meowXxx_${windowId}`，在 `meowUiHost.reportWindowClose()` remove；`@ObservedV2`+`@Trace`；更新 flows 头注释与本文件。`meowLayout`/`meowTabsBunch` 是 onLoadContent 特例。

**新增 Web 能力**：全局 attach → `onControllerAttached`；站点/页面状态 → `onPageBegin/onPageEndLoadFinished/onProgressChange`；Web 属性/回调 → `WebNode.ets` 的 `MeowWeb` + `meowTabInfo`；对话框交互 → `requestDialog(..., true)` + `Woof*` + `aboutToClose`；若侧栏/预览/popup 也要，同步 `MooSoloWeb`；考虑 UA/权限/WebState/`_ua`/睡眠恢复；新权限更新 `module.json5`、reason 字符串与运行时申请。

**新增持久数据**：放 `filesDir`，大文件/解析用 TaskPool+`@Concurrent`，小数据 `saveHybridSafe`；encode/decode 同一 codec，测 roundtrip/旧文件/损坏文件；加载放延迟任务并处理缺/空/损坏；更新 `backup.ets` 白名单与重启说明；评估多窗口/appClone 关系。

**排查入口**：启动 → `flows.ets`；首页白屏 → Index 条件/`currentTab.url`/`getUrlTitleFromController`；标签/睡眠 → `meowTabsBunch`/`meowTabInfo`；Web 设置 → attach/page 事件/`updateWebSettings`；弹窗 → manager/MeowPlaceForDialogs/goBackUni/WoofUniFrame；设置不生效 → parts/getter/apply/消息；数据 → settings/bookmark/history/storage；多窗口 → EntryAbilityStage/continues/zones/multiwindows。

## 12. 已知问题与风险

> 尚未修复；改相关模块前先复现/确认，修后删条目。编号沿用首次整理时的编号，删除条目不重排。下列问题已做静态核对；标“待验证”的依赖运行时/真机。

| # | 问题 | 位置与说明 |
|---|---|---|
| 8 | **Settings 导入/损坏文件抛异常** | `meowManagedSettings.initFrom` 假设 string→string；JSON null、非 string 可能抛错；启动链 await 无捕获，可能不执行 `loadContent`；导入 UI 可能卡 `isExportingData`。静态可证。 |
| 9 | **设置生效不一致 + 死开关** | AdBlock/ITP 仅在 controller attach 设置，已有 Web 不随切换/导入更新；主标签页 JS/图片/强制深色依赖 `updateWebSettings()`，通常下次加载/刷新生效（`MooSoloWeb` 实时计算）。静态可证。 |
| 10 | **全量备份导入不闭环** | 只复制文件、不重载 host；UI 提示可能需重启，但重启前操作可能用旧内存覆盖导入；picker 的 `fileSuffixFilters` 无点，匹配性待真机验证。 |
| 13 | **书签解析失败仍可保存覆盖** | 书签解析/导入路径对失败或异常 HTML 的判定不足，可能仍进入保存流程覆盖原文件。静态可证。 |
| 17 | **历史旧标题清理未检查 deleteHistory 结果** | `meowTabInfo.tryPunchHistoryWebState`：新记录已保存成功，但 `deleteHistory()` 返回 false 时仍会修改内存中的旧标题并广播；仅影响旧重复标题清理（best-effort）。静态可证。 |
| 18 | **UA-CH 与 UA 的剩余不一致** | Chrome/Edge、Opera/Opera GX、Samsung Browser、Yandex Browser、Vivaldi（带 UA token 时）、Android WebView 以及 OpenHarmony/HuaweiBrowser 的 UA 已按 UA 生成 UA-CH。仍存在：Firefox 及其他未适配 UA 回退真实 HarmonyOS metadata；Brave/Arc 等无独立 UA token 的 Chromium 浏览器只能按 Google Chrome 处理；Firefox/Safari 真实不发 UA-CH，但 ArkWeb 的 UA-CH 是进程级开关，只能通过策略设置 `off` 全局关闭，无法按 tab 关闭；`navigator.platform`/`vendor` 仍为 ArkWeb legacy 值；Linux 架构、Linux platformVersion、浏览器完整版本与 GREASE 品牌等只能约定或无法从 UA 精确推导；桌面 profile 的 `model` 按产品决定保留 ArkWeb 默认值（手机上是真实 `productModel`）（见 §7）。issue #125 的历史站点观测基于此前“全部如实报告”的行为，当前需重新回归。 |

**架构风险/待真机验证**：多窗口身份依赖 `lastCreatedInstanceKey`/`windowIds` 末项/`lastFocusedWindowId`/`Index.getLastWindowId()`，并发建窗或页面恢复可能串窗；`onWant` 固定投递 `lastFocusedWindowId`（显式 `instanceKey` 指向非焦点窗口时可能错）。关闭清理 async 未 await，早于 `onLoadContent` 关闭可能泄漏 key；140/300ms 定时器未随关闭取消。跨窗口拖标签复用原窗口 `BuilderNode`/`WebviewController`。对话框单槽、冷启动 `meowTarget` 竞态、`closeAll()` 同步 splice 风险。effects 与布局强耦合；`MooSoloWeb` 能力不完整；`listenPowerSave` 未调用（死代码）。

## 13. 维护与阅读顺序

**推荐阅读顺序**：`flows.ets` → `EntryAbilityStage`/`EntryAbility` → `meowAppHost`/`meowUiHost` → `pages/Index.ets`（先看 build 层次）→ `components/settings.ets`+`constants.ets` → `meowTabsBunch` → `meowTabInfo` → `WebNode.ets` → `defaultSettingsEntries`/`meowManagedSettings`/`meowSettingsEntry` → 书签/历史/下载 → `meowDialogManager`/`MeowPlaceForDialogs`/`WoofUniFrame` → 按需看 parts/dialogs 与 `utils/storage.ets`。

**维护**：本文件是 onboarding 与协作入口；架构、生命周期、host 清单、settings 索引约定、构建命令或已知问题变化时同步更新。保持简洁，细节链接源码；实际行为与本文不一致时以代码和可复现结果为准并修正文档。修复 §12 后请更新对应条目。
