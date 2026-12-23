# 拖拽与拖放

> 文档导航：[文档索引](../README.md) · [模块索引](README.md) · [工程指南](../guides/README.md) · [AGENTS.md](../../AGENTS.md)

相关：[architecture.md](../guides/architecture.md) · [ui.md](ui.md) · [tabs-and-web.md](tabs-and-web.md) · [recipes.md](../guides/recipes.md)


## 状态模型与拖拽接口

- 每窗口的拖拽 UI 状态统一放在 `meowUiHost`：`dropHover`、`sideAreaShrinkBlock_drag`、`bookmarkDragHover`（当前 hover 的书签列）、`tabBarDragHover`（标签页悬停在标签栏时的提示），以及 `dropHoverFlipTimeoutId`、`sideAreaHoverTimeoutId`、`dragUiWatchdogTimeoutId`。不要在组件里另建并行的拖拽 hover 布尔状态，也不要自己用 `setTimeout` 管理拖拽 hover。
- **组件优先用拖拽接口**：`meowDragArea`（`ROOT`、`SIDE_AREA`、`ADDRESS_BAR`、`HORIZONTAL_TABS`、`VERTICAL_TABS`、`BOOKMARK_COLUMN_IN_DIALOG`、`BOOKMARK_COLUMN_IN_SIDE`、`PLAIN_SIDEAREA_OUTSIDE`、`PLAIN_SIDEAREA_INSIDE`）描述区域；组件调 `myUi.dragAreaEnter/Move/Leave(area, bookmarkFolder?)`、`dragAreaDrop(area)`，由 host 组合 hover、侧区 block、书签 hover、全窗口清理与收缩预期。
- **源端与低层清理**：源端在侧区内调 `startDragFromSideArea()`；root/地址栏进入、离开侧区、进入书签弹窗列时调 `resumeSideAreaAutoShrink()`（不依赖 `animateToImmediately` 闭包同步；move 不重复排期）；侧区 Row `onHover` 调 `setSideAreaHover(isHover)`。`dragAreaDrop` 先 `endDragUiInAllWindows(reason, this.windowId)` 清其他窗口，再对本窗口清一次 `clearDragUi(reason, keepSideAreaExpanded)`（`SIDE_AREA`/`VERTICAL_TABS`/`BOOKMARK_COLUMN_IN_SIDE`/`PLAIN_SIDEAREA_INSIDE` 保持展开），避免先收后展。新增落点先声明 area，不要复制底层状态组合；`clearDragUi`/`clearDragHover`/`endDragUiInAllWindows` 只留给 host、没有 `myUi` 的组件（`MooTextInputV2`/`MooTextAreaV2`、Dev 输入框）和源端 `endDrag`/`sendFinish`。

## 落点角色与业务入口

- 落点角色：**猫抓板入口**为 root、侧区、地址栏，显示提示并接受数据；**业务落点**为横向标签栏、竖向标签栏、书签列；**普通落点**为主 Web 与文本输入框。
- 侧区折叠阻断（`sideAreaShrinkBlock_drag`）：进入侧区（含空白区）或侧区内的书签列、竖向标签栏、`MooSoloWeb`、带 hook 的侧栏输入时保留 block，防止拖拽中折叠。`MooSoloWeb.inSideArea`（仅侧栏 `true`）决定 `PLAIN_SIDEAREA_INSIDE`/`OUTSIDE`；`PLAIN_SIDEAREA_INSIDE` 的 enter/move 设置 block 并取消待触发折叠，leave 释放并恢复（子目标命中时侧区 Row 不一定收到 enter，需落点自身设置）。`BOOKMARK_COLUMN_IN_DIALOG` enter 释放 block 并恢复收缩（move 只释放），`BOOKMARK_COLUMN_IN_SIDE` enter/move 设置 block。
- 文本输入：`MooTextInputV2` 的 `onDragEnterMe`/`onDragLeaveMe` 供侧栏输入调用 `dragAreaEnter/Leave(PLAIN_SIDEAREA_INSIDE)`（历史搜索、下载 URL、书签编辑输入、侧栏按钮 ID）；`HistoryPanel`/`DownloadsPanel` 透传同名事件，`BookmarksColumn` 在 `inSidebar` 时经 `MooStringItem.onFieldDragEnter/Leave` 调用。未传 hook 的 `MooTextInputV2` 与 `MooTextAreaV2` 只清 hover、保留 block；Dev 面板的裸原生输入框没有拖拽回调，不主动清 hover/block，可能暂留到侧区 `dragAreaLeave(SIDE_AREA)` 或其他目标 enter。主 Web（`inSideArea=false`）、横向标签栏、书签弹窗列通过各自的 `dragAreaEnter` 清 block。
- 竖排标签栏保留侧区 block、不显示猫抓板提示（标签页拖拽时仍显示接手提示）；书签列只显示自身 hover。block 由 `dragAreaLeave(SIDE_AREA)`（离开侧区）、root enter/move、地址栏进入、侧区外目标 enter、drop/end、窗口关闭或 watchdog 清除。
- **地址栏是特殊落点**：它不接受地址栏内容。拖拽进入地址栏 TextInput 时，`MeowAddressBar` 主动置 `dropHover=true`（释放侧区 block、清书签 hover），使地址栏隐藏并显示“拖入猫抓板”提示；隐藏后由 root 接管拖拽。若释放时地址栏仍是目标，`addressBarOnDrop` 会把普通数据导入猫抓板并 `setResult(DRAG_SUCCESSFUL)`；标签页数据按接手结果设置 `DRAG_SUCCESSFUL`/`DRAG_FAILED`。因此地址栏不会插入文本，也不会出现“松手无反应”。root 与地址栏共用 `hosts/app/scratchingboard/scripts/drop.ets` 的 `dropEventToScratchingBoard`。
- **猫抓板统一入口**：root/侧区/地址栏均通过 `dropEventToScratchingBoard` 导入；导入后调 `myUi.showScratchingBoardIfConfigured()`，settings[81] 含 `SCRATCHING_BOARD` 时把当前窗口 `sidebarPage` 切到猫抓板面板（不写 settings[83]）。
- **标签页拖到猫抓板入口**（`dataTunnelForTabs` 与 `meowTabInfoUnifiedType` record 同在）：不导入，改调 `myUi.myTabs.receiveTabFromMyAppTunnel()`——同窗口移到末尾并切换、跨窗口移动并切换；不调 `showScratchingBoardIfConfigured()`，返回 `false` 时 `DRAG_FAILED`；返回 boolean，源窗口找不到该 tab 时拒绝（避免 `splice(-1)` 误删）；进入即清 `dataTunnelForTabs`，成功、拒绝或后续拖拽都不复用残留值。`dropHoverIsTabDrag` 还要求源窗口在 `windowIds` 且 tab 在源 tabs；窗口关闭、猫抓板 drop 读到非 tab records 时清 `dataTunnelForTabs`。
- **标签栏接手**：标签栏 onDrop 用 `receiveTabFromDragEvent(event)`：读 record，明确非 tab 时清 `dataTunnelForTabs` 并忽略，读取失败才回退到 `dataTunnelForTabs`；按返回值设 `DRAG_SUCCESSFUL`/`DRAG_FAILED`。
- **标签页悬停提示**：`dropHover` 提示按 `dropHoverIsTabDrag` 用 `ScratchingBoard_drop_tab`（Index 窄屏、MeowTitleBar 宽屏、ScratchingBoardPanel）。悬停横/竖标签栏也显示它：`meowUiHost.tabBarDragHover`（仅 `dropHoverIsTabDrag` 为 true 时置位，计入 `hasDragUiState`，由 `dragAreaEnter/Move(HORIZONTAL_TABS/VERTICAL_TABS)` 置位，其他区域/离开/drop/结束/watchdog 清除）。根节点用 `Stack` 包裹以叠加提示；内容容器保留拖拽处理器/尺寸/裁剪/对齐（竖排栏 Stack/根 Column 均用动态宽度，内部列表仍为原宽；收起时 + 按钮与睡眠按钮按现有逻辑布局，标题栏在底部且开启收缩按钮时的裁剪见「已知限制」），悬停时内容降为 0.5 透明度；提示与猫抓板同款 `MooTextModifier(mooTextType.TITLE)`（22 号 Medium、FONT 色、居中、`hitTestBehavior` Transparent；竖排 `standardSpacing` 自然换行，水平仅左右、`maxLines(1)`）。

## 清理、watchdog 与边界

- 所有拖拽结束路径（drop、源 `onDragEnd`、取消、窗口关闭）最终都必须清理拖拽 UI。落点 `onDrop` 先清理（`dragAreaDrop(area)` 或基础组件的低层清理），再读取/写入业务数据；书签面板需要先解析目标列再清理，但仍在 `getData()`/写数据之前完成。源 `onDragEnd` 调 `sendFinish`/`endDrag`，窗口关闭走 `reportWindowClose`。这样即使后续业务逻辑抛错也不会留下状态。`dropEventToScratchingBoard` 已内置 `dragAreaDrop`，猫抓板落点只需调用它。
- `meowUiHost` 提供 8 秒 watchdog：`armDragUiWatchdog()` 在状态置位时启动；root/侧区/书签列/横竖标签栏的 `onDragMove` 续期，TextInput/TextArea 等普通落点 enter 只清 hover（若有 block 等状态会重新 arm），之后无 move 续期；`clearDragUi` 取消定时器并用 epoch 阻止迟到回调复活状态。watchdog 超时若原本有 `sideAreaShrinkBlock_drag`，会同时把 `sideAreaShrinkExpect` 置 false（避免拖拽中折叠），否则不改预期；`setSideAreaDragBlock` 不改 `sideAreaShrinkExpect`。`clearDragUi` 未显式重置且原本有 block、自动收缩开启时会把 expect 恢复 true；侧区内 drop 显式传 `resetSideAreaShrinkExpect=true` 保持展开。
- 书签列悬停统一读 `myUi.bookmarkDragHover === folder`，不使用组件本地 `somethingDraggingAboveMe`；由书签面板的 `dragAreaEnter/Move/Leave/Drop` 写入/清理，`BookmarksColumn.aboutToDisappear` 仍用 host 的文件夹身份检查避免卸列时误清；源 `endDrag` 仍走 `endDragUiInAllWindows`。书签列不负责 drop 业务；编辑输入框的 drop 通过 `MooStringItem.onFieldDrop` 交给 `MeowBookmarksPanel`，再处理侧区收缩预期。
- **书签面板：面板级落点 + 路由**：ArkUI 的拖拽目标查找不考虑祖先裁剪（见 `Panel.ets` 中 `getDragTargetLevel` 注释）；逐列挂 drop 会让被 Scroll 裁剪的列成为隐形目标（越深越向左延伸，提前展开侧区或吞掉 root/Web 的 drop）。因此列不挂拖拽处理器，由 `MeowBookmarksPanel` 横向 `Scroll` 挂 `onDragEnter/Move/Leave/Drop`，用 Row 的 `getRectangleById` 窗口坐标 + `getWindowX`、padding/列间距、`isPreferRightHand()` 与 `justifyContent` 算目标 `level`（`onDragMove` 约 32ms 节流；几何失败时 drop 回退 `bookmarkDragHover`），再调用 `BOOKMARK_COLUMN_IN_SIDE`/`IN_DIALOG` 的 `dragArea*` 接口。
- **书签面板：Drop 业务与 folder 绑定**：Drop 业务在 `hosts/userdata/bookmarks/scripts/drop.ets` 的 `receiveBookmarkDrop(folder, records, onChanged)`，由面板按目标 folder 直接调用，不依赖列实例回调；列只按 folder 注册/注销 scrollBottom（`aboutToAppear`/`@Monitor('folder')` 注册、`aboutToDisappear` 注销；节点复用换 folder 时重置 `inMore`/`inDragMode`/`expandedItems`），drop 后 10ms 确认 folder 仍在栈内再重新查回调；`folderKeys`/`columnScrollBottoms` 随 `openedStack` 变化（含 `Index` 的 `BOOKMARKS_DRAGGED` 裁剪）清理不在栈内的 folder。`Repeat(openedStack)` 用 folder 对象身份作 `.key()`；drop 始终从 `openedStack` 取 folder，不依赖节点复用，故不会投到非目标文件夹。`getRectangleById` 返回 px 布局坐标（不含 `.translate()`；Scroll 偏移已包含）；effects 下 `inSidebar` 时先扣 `±standardSpacing`；`getWindowX` 是 vp，用 `vp2px` 换算。相关已知限制见下节。
- `onDragLeave` 只在父子目标切换的部分场景默认触发（父 → 子不触发）；不要把它当作唯一清理入口。`onDrop`、源 `onDragEnd`、目标 `onDragEnter` 和对非目标区域的 enter 清理共同保证清理。

## 已知限制与待设备验证项

当前已知限制（涉及 ArkUI/ArkWeb 的部分待设备验证）：

- **标签页拖到侧区嵌套落点**：侧栏书签面板、侧栏自定义 Web 会先作为自己的落点处理，不接手标签页；只有 root、侧区空白区、横/竖标签栏、地址栏按标签栏行为接手标签。书签面板对未知 app-defined record 仍可能报告成功。
- **UnifiedData（UDMF）读取失败**：`getData()` 失败或 records 为空时，猫抓板落点回退到普通猫抓板导入路径并可能切换侧栏；标签栏落点回退到 `dataTunnelForTabs`（保持标签栏现有行为）。当前没有异步重试。记录读取成功且明确非 tab 时，会清掉 `dataTunnelForTabs`。
- **竖排标签栏收起时的底部按钮**：标题栏在底部且开启收缩按钮时，收起态底部 Row 同时包含 shrink 按钮与 `+`，总宽可能超过 32vp 的裁剪宽度；该组合下 `+` 或 shrink 按钮会被裁剪，需要单独处理。默认（收缩按钮不在底部）时睡眠按钮在收起态隐藏、`+` 可见。
- **裁剪列内编辑态输入框**：`MooTextInputV2` 基线自带 `onDrop`，被 Scroll 裁剪的列中编辑态输入框仍可能被命中；未引入 `onVisibleAreaChange` 或隐藏内容机制。
- **跨文件夹复用**：内层 `MooStringItem` 的编辑态等跨文件夹复用残留待设备验证。
- **跨窗口标签复用**：跨窗口接手复用原窗口的 `BuilderNode`/`WebviewController`，Web 节点/弹窗迁移与源窗口切换待设备验证。
- **提示层与事件时序**：`HitTestMode.Transparent` 提示层理论上不拦截拖拽/触摸，但待在设备上验证提示出现后 `onDragMove`/`onDrop`/`onDragLeave` 仍到达内容容器；同窗口自拖依赖系统 `onDragEnter` 语义；`setTabBarDragHover` 在动画闭包延迟时首次 watchdog arm 可能被跳过（下一次 move 补上）。
- **watchdog 只保底**：8 秒 watchdog 防止状态永久残留，不替代 `onDragLeave`/`onDrop`/`onDragEnd` 的正常清理。

## 相关源码

- 拖拽 UI 状态与看门狗：[`meowUiHost.ets`](../../home/src/main/ets/hosts/system/windows/classes/meowUiHost.ets)
- 猫抓板落点与标签页接手：[`drop.ets`](../../home/src/main/ets/hosts/app/scratchingboard/scripts/drop.ets)、[`meowTabsBunch.ets`](../../home/src/main/ets/hosts/app/tabs/classes/meowTabsBunch.ets)
- 横/竖标签栏：[`Horizontal.ets`](../../home/src/main/ets/components/parts/Tabs/Horizontal.ets)、[`Vertical.ets`](../../home/src/main/ets/components/parts/Tabs/Vertical.ets)
- 地址栏与书签面板：[`MeowAddressBar.ets`](../../home/src/main/ets/components/parts/Homepage/addressBar/MeowAddressBar.ets)、[`bookmarks/scripts/drop.ets`](../../home/src/main/ets/hosts/userdata/bookmarks/scripts/drop.ets)
- 猫抓板面板：[`Panel.ets`](../../home/src/main/ets/components/parts/ScratchingBoard/Panel.ets)
