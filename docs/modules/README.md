# 模块细节（modules）

本目录存放**各模块/子系统**的细节：状态模型、数据流、交互规则与已知限制。跨模块的架构、流程、协作规范与配方放在 [guides/](../guides/README.md)。

上级索引与文档维护约定见 [docs/README.md](../README.md)；全局架构与生命周期见 [guides/architecture.md](../guides/architecture.md)。

## 模块列表

| 文档 | 覆盖范围 | 何时查阅 |
|---|---|---|
| [ui.md](ui.md) | `Index` 页面层次、首页、布局与窗口形态、主题/effects、设置 UI、按钮/侧栏/快捷键、命名与组件约定 | 改页面、布局、视觉、设置 UI 或按钮 |
| [drag-and-drop.md](drag-and-drop.md) | 拖拽 UI 状态机、`meowDragArea` 与 `dragArea*` 方法、落点角色、地址栏/猫抓板入口、标签页接手与提示、书签面板路由、清理与 watchdog、已知限制与待设备验证项 | 改拖拽、落点、书签拖拽或标签栏提示 |
| [tabs-and-web.md](tabs-and-web.md) | 每 tab 独立 Web 的挂载、WebState、导航管线、UA/UA-CH、Cookie/内容控制、Web Permissions 入口 | 改标签页、Web 引擎、UA 或页面导航 |
| [data-and-settings.md](data-and-settings.md) | 设置的读写/生效、磁盘地图、settings 注册表、书签/历史/下载/猫抓板/备份/快捷键数据层、原子性与生命周期 | 改设置、持久化、文件格式或数据层 |
| [dialogs.md](dialogs.md) | 全局 `Woof*` 对话框、Web 来源弹窗队列、Web Permissions/Protected Resources/Extra Policies、权限术语 | 改弹窗、Web 权限或弹窗生命周期 |

## 说明

- 模块页描述当前行为与边界，关键实现链接源码；细节以代码为准。
- 模块间的交互见相关模块页与 [guides/architecture.md](../guides/architecture.md)；文档约定见 [docs/README.md](../README.md)。
