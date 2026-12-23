# AGENTS.md

> AI agent 与开发者的入口：按任务查阅本文与 [docs/](docs/README.md)。
>
> 基线：**BrowserCatSum / 冲浪喵**，HarmonyOS NEXT 浏览器，单模块 `home`，单页面 `pages/Index.ets`。版本号、SDK 与构建配置以仓库文件为准；与代码不一致时以代码和可复现结果为准并修正文档。

## 文档地图

| 类别 | 主题 | 文档 | 何时查阅 |
|---|---|---|---|
| 入口 | 文档索引与维护约定 | [docs/README.md](docs/README.md) | 写/改文档前 |
| 指南 | 工程指南索引 | [docs/guides/README.md](docs/guides/README.md) | 查找指南时 |
| 指南 | 架构、启动、窗口、Host、状态与消息 | [docs/guides/architecture.md](docs/guides/architecture.md) | 改启动、窗口、Host、状态或消息 |
| 指南 | 工程规范、提交、设备操作与文档维护 | [docs/guides/engineering.md](docs/guides/engineering.md) | 提交、协作或改文档前 |
| 指南 | 构建、调试、测试现状、性能、日志 | [docs/guides/development.md](docs/guides/development.md) | 构建、排查性能或错误 |
| 指南 | 常见改动配方与排查入口 | [docs/guides/recipes.md](docs/guides/recipes.md) | 开始具体改动 |
| 模块 | 模块索引 | [docs/modules/README.md](docs/modules/README.md) | 定位模块细节时 |
| 模块 | 页面、布局、主题、设置 UI、按钮、组件约定 | [docs/modules/ui.md](docs/modules/ui.md) | 改页面、布局或视觉 |
| 模块 | 拖拽状态机、落点、书签面板、标签页接手、提示 | [docs/modules/drag-and-drop.md](docs/modules/drag-and-drop.md) | 改拖拽、落点或标签栏提示 |
| 模块 | Tab/Web 挂载、WebState、导航、UA/UA-CH、Web 能力 | [docs/modules/tabs-and-web.md](docs/modules/tabs-and-web.md) | 改标签页或 Web 引擎 |
| 模块 | 磁盘地图、设置读写与注册表、数据层、原子性 | [docs/modules/data-and-settings.md](docs/modules/data-and-settings.md) | 改设置、持久化或文件格式 |
| 模块 | 全局对话框、Web 弹窗队列、Web Permissions | [docs/modules/dialogs.md](docs/modules/dialogs.md) | 改弹窗或权限流程 |

## 项目速览

- **单页**：唯一页面 `pages/Index.ets`，无 Router/Navigation；设置、书签、历史、下载、权限设置等使用 `@CustomDialog`；Web 页面来源的 alert/confirm/prompt/SSL/权限/定位/录屏/HTTP Auth 在 web 区域内以卡片列表展示。
- **V2**：全量 `@ObservedV2` + `@Trace` + `@ComponentV2`；无 Redux/ViewModel/DI。
- **Host 中心**：`@ObservedV2` host 持有状态与业务方法；UI 直接读 host 字段；`meowUiHost` 管单窗口，`meowAppHost` 管跨窗口。
- **每 tab 独立 Web**：`BuilderNode` + `NodeController` 包一个 `<Web>`；只把当前 tab 的节点挂进 `NodeContainer`。
- **文件持久化**：不用 Preferences/RelationalStore/分布式 KV；设置、书签、历史、WebState、背景图与备份都由 `fileIo` 自行管理。
- **集中式对话框**：非 Web 的全局 `Woof*` 对话框由 `MeowPlaceForDialogs` + `meowDialogManager` 管理；Web 来源弹窗由每窗口 `meowWebDialogManager` 队列 + `MeowWebDialogLayer` 在 web 区域内展示。

| 项 | 事实 |
|---|---|
| 包名 | `meow.liny.browser.cat.uwu`（应用版本以 `AppScope/app.json5` 为准） |
| 产品 / 构建 | **仅 `default` 产品**（无 `ohos`）；仅 `home` entry HAP；target/compatible SDK 以 `build-profile.json5` 为准 |
| 设备 / 窗口 | phone/tablet/2in1；最小 320×180；`launchType: specified`；`backgroundModes: dataTransfer`；支持 `appClone` |
| 性能与依赖 | 无运行时三方依赖，devDeps 仅 hypium/hamock；广泛使用 `import lazy`、`TaskPool`、`fastbuffer` |

## 工程规则

- **Git**：任何 `git commit`、`git push`、`git reset`、`git rebase`、`git commit --amend` 都必须获得当次明确授权；一次授权不延续；默认只修改工作树并向用户报告。详见 [工程规范](docs/guides/engineering.md)。
- **设备**：未经用户当次明确授权，不安装/卸载、不启动或调试、不截图、不读取日志、不修改设备设置。详见 [工程规范](docs/guides/engineering.md)。
- **Commit message**：`<type>: <description>`；多个 type 分行，每行以 `type:` 开头，`type` 小写，description 用英文、首字母小写，不加 `-`、`*` 等列表符号，不用 `(scope)`、footer。类型与示例见 [工程规范](docs/guides/engineering.md)。
- **签名与密钥**：不打印、不提交签名口令、私钥、证书路径。
- **搜索**：优先使用 `rg`（ripgrep），不要用 `grep`。
- **文档**：源码是最终事实；行为、命令或配置变化时同步更新对应文档；本文只保留入口、规则与索引，细节写入 `docs/`；约定见 [docs/README.md](docs/README.md)。

## 架构速览

- 主要入口：[`pages/Index.ets`](home/src/main/ets/pages/Index.ets)、[`flows.ets`](home/src/main/ets/catstypicalframework/flows.ets)、[`meowUiHost.ets`](home/src/main/ets/hosts/system/windows/classes/meowUiHost.ets)、[`meowAppHost.ets`](home/src/main/ets/hosts/system/windows/classes/meowAppHost.ets)、[`meowTabsBunch.ets`](home/src/main/ets/hosts/app/tabs/classes/meowTabsBunch.ets)、`components/`、`dialogs/`。完整代码地图、目录表、启动链、窗口生命周期、Host、Zone/continue、Want、状态与消息见 [架构文档](docs/guides/architecture.md)。

**关键事实**

1. **`flows.ets` 是 composition root，不是“底层框架”**。`catstypicalframework/utils` 会反向依赖 hosts/components（如 `ui.ets` → `meowUiHost`/`settings`）；依赖图存在较大的强连通分量，没有严格分层。
2. **Host 是状态与业务中心**；UI 直接读 host 的 `@Trace` 字段；没有 store/DI/ViewModel。改状态优先走 host 方法（`myUi.submitSearchOrLoad`、`myTabs.switchTo` 等），不要在 UI 层拼装。
3. **没有 router 页面**。新增“页面”做对话框、侧栏面板或 tab；**不要新增 `pages/*` 或引入 Router/Navigation**。
4. **每 tab 独立 Web 节点**。空 URL 时 `NodeContainer` 不挂载，露出底层首页（壁纸+快捷方式）。
5. **数据由 `fileIo` 自行管理**。只有 `saveHybridSafe` 原子（temp+rename，默认不 fsync）；其余 `saveHybrid`/`fileCopy` 等不是。没有 schema 版本或统一迁移。

## 红线

- 不新增 `pages/*`/Router/Navigation；不重排、改名或删除已有 settings 条目。
- 不删 `lazy`；不拆 effects 配对；不用 `animateTo()`；不在主线程重 I/O。
- 不假设 `tabs.length > 0` 就有 `currentTab`；不把 `meowTarget` 写小写；不假设新窗口自动带 URL。
- 不在未理解 `NodeController` 生命周期时改 `attachWeb/detachWeb/rebuild`；不跨窗口复用失效的 host/node 引用；不把晚挂载 `@Monitor` 当可靠队列。

## 常见任务

常见改动步骤见 [常见任务配方](docs/guides/recipes.md)：新增设置、全局对话框、Web 弹窗、按钮、拖拽落点、Host、Web 能力、持久数据；排查入口也在该页。
