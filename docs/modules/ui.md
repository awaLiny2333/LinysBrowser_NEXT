# 页面、布局与视觉

> 文档导航：[文档索引](../README.md) · [模块索引](README.md) · [工程指南](../guides/README.md) · [AGENTS.md](../../AGENTS.md)

设置项与 settings 索引见 [data-and-settings.md](data-and-settings.md)；拖拽见 [drag-and-drop.md](drag-and-drop.md)。

## Index 层次

`pages/Index.ets` 的根是 `RelativeContainer`，层次如下：

1. `MeowPlaceForDialogs`（无 UI，注册 controller + 监听 `lastRequest`）
2. `MeowPlaceForKeyShortcuts`（隐藏 Row + `Blank().keyboardShortcut`）
3. 主框架 Stack：背景图 → `MeowShortcutsPanel` → `NodeContainer(currentNode)` → `MeowWebDialogLayer`（当前 tab 的 Web 弹窗卡片）→ `MooProgress` → 窗口化全屏 `MeowOverlays`
4. 侧区 Row：`MeowTabsVertical` + `MeowSidebar`（`visibility` 保留节点/动画）
5. 标题/地址区 Scroll：横向标签、`MeowTitleBar`、地址栏（宽屏内嵌，窄屏独立行）、`MeowDestination`、`MeowSuggestions`、`morePanel`
6. `MeowTitleTop`、`MeowSearchInPage`、巨型窗口标题

- 首帧 `render` 门控，1ms 后置 true；`MeowPlaceForDialogs`/快捷键晚一点挂载（冷启动 `meowTarget` 有极小竞态窗口）。
- `morePanel()` 是标题区内联展开（页面信息、按钮槽 80、`MeowWindowInfoBar`、可选资源监控），不是对话框。

## 首页（Home）

- 不是独立页面：新标签 URL 默认 settings[31]（空串）；空 URL 时 Index 不渲染 `NodeContainer`，露出壁纸 + 书签快捷方式。
- `goHome()` 默认加载 `resource://rawfile/Meow.html`（0 字节）；`getUrlTitleFromController` 会清空 `resource://` URL，再次隐藏 Web。改 `NodeContainer` 条件或 `getUrlTitleFromController` 时同时检查首页。
- 壁纸来自全局 `meowResources.backgroundImage`；点击背景开 Homepage 设置。

## 布局与窗口形态

- 宽屏 `width > 700`，短屏 `height < 400`（`utils/ui.ets`）；最小 320×180；设置/Zone 瀑布流最小卡宽 520。
- 标题栏位置由 settings[1] 决定（top/bottom）；建议/目标/更多面板顺序镜像。侧区宽：垂直标签 260/收缩 32；侧栏 376/收缩 32；窄屏取宽 90%。自动收缩/拖拽阻断/不推挤由 settings[14]/[15]/[84] 与 `sideAreaShrink*` 控制。
- 宽屏下垂直标签与侧栏可同时显示；窄屏互斥（`MeowButton` 会关另一个；快捷键路径不做同样互斥）。
- `outerFrameSpace`、`mainFrameSpace`、`maxHeightTitleArea` 是几何核心；`maxHeightTitleArea` getter 内写 `myLayout.heightTitleArea/heightTitleBar`（有副作用，注意求值顺序与首帧抖动）。
- 2in1 自由窗口在 `MeowTitleTop` 显示 zones/pin/new-window；窗口化全屏显示 `MeowOverlays`；`shortMode` 下 `WoofUniFrame` 隐藏标题栏。

## 主题与 effects

- 颜色：`PRIMARY/SECONDARY/FONT`；普通模式读 settings[62–67]（light 62–64，dark 65–67）；`getColor()` 在 effects 下返回 `blur_background`/`background_tertiary` 等资源色，`FONT` 回落用户色。
- `useEffects()`（settings[7]）不只是皮肤，还参与圆角/边框/间距/高度/避让/按钮反相/菜单模糊；大量 `useEffects()` 是布局逻辑。
- 节点必须挂 `.useEffect(useEffects(), EffectType.WINDOW_EFFECT)` 才呈现毛玻璃；换色与挂 effect 成对。背景图在 effects 下 `opacity(0.5)` + `grayscale(1)`。
- 深色：`Configuration` → `myApp.dark`；`onConfigUpdate` 刷新窗口背景；Web `WebDarkMode.Auto` + 站点 `forceDarkAccess`。

## 设置 UI

- 不是 tab，而是 `Scroll > WaterFlow`（`dialogs/parts/WoofSettings/WoofSettings.ets`）：固定分区 + Dev 的 Deveowlopers；窄窗单列、宽窗多列。
- 控件：`MooSwitch`、`MooSlider`（默认锁，需点锁图标）、`MooTabSegmentV2`、`MooCapsuleButton`、`MooStringArrayList`、`MooStringPairArrayList`、`UniContentCard`、`ColorDemoBlock`。
- 跨窗口同步只有部分消息；`MooTabSegmentV2` 的 `selectedIndex` 是受控值，父级重渲染可更新显示，且不会因为程序化同步回调 `onSelected`。只有动画/颜色重置，无“恢复全部设置”。

## 按钮、侧栏与快捷键

- `UnifiedButtonsType` 是动作枚举；`MeowButton.myClickAction` 是分发器。槽位：76 控制区、77 地址栏聚焦、78 地址栏常驻、79 标题栏、80 更多面板、81 侧栏按钮（`[icon, type|url][]`）。
- `ButtonsManager` 要求任一槽位保留 `SETTINGS`，否则拒绝；不校验重复。
- 侧栏支持内建面板 + 任意 URL 自定义 Web；编辑态支持增删/排序/图标/URL。
- 快捷键在 `meowKeyboardMan`，持久化 settings[29]；默认绑定在构造器，设置默认为空；`MeowPlaceForKeyShortcuts` 用隐藏 `Blank().keyboardShortcut`。

## 命名与组件约定

**命名**：`meow*` host/模型/数据；`Moo*` 通用 UI；`Meow*` 功能 UI；`Woof*` 对话框；`Uni*`/`Slot*` 复合单元。常量/按钮权限映射在 `components/constants.ets`；UI 语义 getter 在 `components/settings.ets`。少数偏差：`MeowScratchingBoardData`、`openDialogRequest`、`TabNodeController`。

- 文件名常不等于主符号（`WebNode.ets` 导出 `TabNodeController`；`Panel.ets`、`Card.ets` 很多）；搜索优先搜导出名/类名。
- 通用原语：`MooTextModifier`（字体/颜色）、`MooCapsuleButton`（`needDoubleConfirm` 2s 二次确认）、`UniContentCard`、`SlotEditButton`、`MooSoloWeb`。`MooSymbolButtonSmall` 是 Builder，注意 icon 更新不触发刷新。
- 部分生产组件引用 Dev 目录的 `SymbolButton`（`MeowSearchInPage`、`MeowDestination`、`SidebarShrinkButton`）；重构时别破坏。
- `MooSoloWeb` 没有权限/SSL/定位/alert/confirm/prompt/新窗口/全屏/右键处理；侧栏/预览/popup 不等同主 Web。
- 拖拽相关组件约定与源码见 [drag-and-drop.md](drag-and-drop.md)。权限术语（Protected Resources / Extra Policies / Web Permissions）见 [dialogs.md](dialogs.md)。

## 相关源码

- 页面与标题区：[`Index.ets`](../../home/src/main/ets/pages/Index.ets)、[`MeowTitleBar.ets`](../../home/src/main/ets/components/parts/Homepage/frame/MeowTitleBar.ets)
- 标签栏：[`Horizontal.ets`](../../home/src/main/ets/components/parts/Tabs/Horizontal.ets)、[`Vertical.ets`](../../home/src/main/ets/components/parts/Tabs/Vertical.ets)
- 设置 UI：[`WoofSettings.ets`](../../home/src/main/ets/dialogs/parts/WoofSettings/WoofSettings.ets)
- 常量与 UI getter：[`constants.ets`](../../home/src/main/ets/components/constants.ets)、[`settings.ets`](../../home/src/main/ets/components/settings.ets)
- 通用原语：[`components/common/`](../../home/src/main/ets/components/common)、[`MooSoloWeb.ets`](../../home/src/main/ets/components/common/MooSoloWeb.ets)
