# 数据、持久化与设置

> 文档导航：[文档索引](../README.md) · [模块索引](README.md) · [工程指南](../guides/README.md) · [AGENTS.md](../../AGENTS.md)

不使用 Preferences/RelationalStore/分布式 KV：设置、书签、历史、WebState、背景图与备份都由 `fileIo` 自行管理。新增设置见 [recipes.md](../guides/recipes.md)，设置 UI 见 [ui.md](ui.md)。相关：[architecture.md](../guides/architecture.md) · [tabs-and-web.md](tabs-and-web.md) · [dialogs.md](dialogs.md)

## 设置的读写与生效

- 读取 `settingsData[N].value as T`；语义 getter 在 `components/settings.ets` 与各 host 的 `settings.ets`。
- 标量：`getMySettings().setByIndex(N, v)`（校验下标/标量类型，防抖保存）；数组：直接改 `.value` 后 `requestSaveToDisk()`。BOOL 防抖 250ms，其他 500ms；数组的 `===` 去重无效，`setByIndex` 对数组只告警后照写。
- **Web 设置生效**：第三方 Cookie 在启动、Security 开关切换和 `importSettings` 设置导入后应用；Intelligent Tracking Prevention（ITP）与 `enableAdsBlock` 只在 Web attach 时设置，已有 Web 不随开关更新；AdBlock 例外与 EasyList 规则修改后立即全局生效（启动时重设例外，`applyAdBlockerExceptions()`/`applyEasyListFromDisk()`）；主标签页 JS/图片/强制深色经 `updateWebSettings()` 重算，通常下次加载/刷新才生效（`MooSoloWeb` 在 build 中实时计算）；没有统一的设置应用流程。
- **广告过滤**：`AdsBlockManager.setAdsBlockRules()` 解析后的规则会持久化（冷启动无需重设），域名例外列表不持久化；`enableAdsBlock` 仅 release 包生效；自定义规则以 `replace=true` 应用（不使用内置规则）。
- `components/settings.ets` 头部约定只有少数位置访问 `meowManagedSettings`；settings UI 以及 `flows`、`MeowButton`、`WebNode`、`MooSoloWeb`、`permissions.ets` 等仍直接读 `settingsData[N]`。新代码尽量通过 getter 访问。

## 磁盘地图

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

## Settings 注册表

- index 0 是哨兵 `...meow`。**加载按 key，运行按硬编码 index**：绝不能重排/插入/改 key；新增只能追加尾部。改 key 会让已有值静默回落默认，并在下次保存时被覆盖。
- 类型：`STRING`/`NUMBER`/`BOOLEAN`/`STRING_ARRAY`（`\n` 分隔）/`STRING_ARRAY_PAIR`（两行一对）。数组/PAIR 编解码集中在 `settings/scripts/valueFormat.ets`：`STRING_ARRAY` 空数组编码为空串（单个空字符串也编码为空串，解码为 `[]`）；`STRING_ARRAY_PAIR` 每对固定写两行，空字段保留；读取时逐项 trim，元素必须是单行。导入比较会先用同一 codec 把新值规范化成编码片段，再与当前 `valueToString()` 结果比较。`setByIndex` 只校验下标与标量类型；数组落到 default 仅告警后照写；无 NaN/范围/枚举校验。
- 保存：`requestSaveToDisk` 防抖 → `saveHybridSafe`；`ready` 前拒绝。`applyPatches` 是唯一迁移入口。
- 部分 settings 已失效或只读（例如 `direct_download`），不要依赖；新增条目只能追加尾部，具体索引以当前注册表顺序为准。

## 其他数据层

- **书签**：`@Sendable meowBookmarkItem` 非响应式；替换 root/refreshFlag/全局广播刷新；HTML 解析与导出在 TaskPool；500ms 防抖保存；支持导入/导出 HTML。
- **历史**：UTC 月分块 3 行/条；token→timestamp 索引 + Float64；查询按最近 5 chunk 并发；空查询返整块逆序；TaskPool 建索引；无容量上限/无 incognito。索引文本由 `history/scripts/indexFormat.ets` 统一编解码（写入端每个三元组以换行终止；读取端兼容旧的无尾换行索引并校验完整性）；chunk 文件名由 `history/scripts/chunkNames.ets` 解析/生成，`init` 过滤非法文件并忽略不删，`initialized`/`busy` 在 `finally` 释放。
- **下载**：`WebDownloadDelegate`；`onBeforeDownload` 一律 `DOWNLOAD_ASK`；确认后通过 `DocumentPickerMode.DOWNLOAD` 静默获取 `Download/包名/` 目录并 `item.start`（无用户选择/取消界面）；后台 `dataTransfer` 任务 + 实时通知；完成按 settings[73] 自动打开。列表只在内存，无恢复。
- **猫抓板**：纯内存 `meowBoardHolder`；文本/超链接/图片；文本拆 URL；图片复制到 tempDir；重启丢失；`clearBoard` 只释放 PixelMap，不删临时文件。除标签页拖拽会按标签栏行为接手标签外，所有拖入（root/侧区/地址栏）经 `dropEventToScratchingBoard` 导入，并在侧栏按钮配置了猫抓板时自动把侧栏切到猫抓板面板。
- **资源/备份**：背景图文件/图库选择；`exportSettings` 单 JSON；`exportEverything` 压缩整个 `filesDir`，`importEverything` 只覆盖预置的关键文件与目录；UI 提示可能需重启，代码不重载运行期 host。
- **快捷键**：settings[29]，`CTRL SHIFT A` 形式；未知 modifier 忽略；`fromArray([])` 解绑；导入不重载内存绑定。

## 原子性与生命周期

- 唯一原子写：`saveHybridSafe`（写 temp → `fileIo.rename`，默认不 fsync）。保存设置/书签/索引/WebState 优先用它。
- `saveHybrid` 默认 **`overwrite=false`**：文件存在时返回 `undefined` 且不写；需覆盖时显式传 `true` 或改用 `saveHybridSafe`。
- `readArrayBuffer` 单次 read、检测截断、上限约 2GB；大文件/TaskPool 用 `readArrayBufferConcurrent`；历史追加用 `appendTextToEndOfFile`（无 fsync）。历史写入/索引重建非事务。
- 防抖保存无退出/后台 flush；进程被杀可能丢最后 250–500ms；书签/历史/设置并发写无互斥，低概率相互覆盖。

## 相关源码

- 设置注册表与编解码：[`defaultSettingsEntries.ets`](../../home/src/main/ets/hosts/userdata/settings/scripts/defaultSettingsEntries.ets)、[`valueFormat.ets`](../../home/src/main/ets/hosts/userdata/settings/scripts/valueFormat.ets)、[`meowManagedSettings.ets`](../../home/src/main/ets/hosts/userdata/settings/classes/meowManagedSettings.ets)
- 书签与历史：[`meowBookmarkStash.ets`](../../home/src/main/ets/hosts/userdata/bookmarks/classes/meowBookmarkStash.ets)、[`meowHistorian.ets`](../../home/src/main/ets/hosts/userdata/history/classes/meowHistorian.ets)、[`bookmarks/scripts/drop.ets`](../../home/src/main/ets/hosts/userdata/bookmarks/scripts/drop.ets)
- 下载、猫抓板与资源：[`meowDawnloada.ets`](../../home/src/main/ets/hosts/app/downloads/classes/meowDawnloada.ets)、[`meowBoardHolder.ets`](../../home/src/main/ets/hosts/app/scratchingboard/classes/meowBoardHolder.ets)、[`meowResources.ets`](../../home/src/main/ets/hosts/system/resources/classes/meowResources.ets)、[`backup.ets`](../../home/src/main/ets/hosts/system/resources/scripts/backup.ets)
- 快捷键：[`meowKeyboardMan.ets`](../../home/src/main/ets/hosts/userdata/keyshortcuts/classes/meowKeyboardMan.ets)
