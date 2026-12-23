# 开发、构建与测试

> 文档导航：[文档索引](../README.md) · [工程指南](README.md) · [模块细节](../modules/README.md) · [AGENTS.md](../../AGENTS.md)

工程规范与提交信息见 [engineering.md](engineering.md)；文档约定见 [docs/README.md](../README.md)；相关：[architecture.md](architecture.md) · [drag-and-drop.md](../modules/drag-and-drop.md) · [recipes.md](recipes.md)

## 构建与运行

当前 `devecocli` 使用 **`--build-mode`**：

```bash
devecocli build --product default --build-mode debug
devecocli build --product default --build-mode release
devecocli run --product default --build-mode debug   # 可选 --device <serial> --module home@default --skip-build
```

- 配置：根 `build-profile.json5`、`home/build-profile.json5`、`home/hvigorfile.ts`。构建产物在 `home/build/default/outputs/default/`（`home-default-signed.hap` 等；按最后一次构建的 mode 生成）。
- **签名**：根 `build-profile.json5` 提交了签名口令字段和本机证书路径；release 复用 `default`/`debugKey`，混淆关闭。**发布前拆分 release 签名。**
- `home/hvigorfile.ts` 每次构建注入当前时间作为 `LINYS_BUILD_TIME`，构建不可复现。
- 调试：设置 → 关于 → 连点版本号 **7 次**（每次点击后 2 秒内继续）开 `DEV_MODE`（settings[74]）→ Dev 面板（原始 settings、强制宽屏/自由窗口、GC、故意崩溃）；更多面板可开资源监视器（75）；崩溃日志在 `filesDir/faultlogs/`（无清理）。
- 只改文档时通常不需要重新构建；涉及 `.ets`、资源、`module.json5` 或构建配置的改动可用 `devecocli build ...` 验证。

## 测试现状

- 测试：`home/src/ohosTest/ets/test/` 目前为模板测试（`Ability.test.ets` 的 `assertContain`/`assertEqual` 断言，`List.test.ets` 汇总）；`home/build-profile.json5` 声明了 `ohosTest` target，但根 `build-profile.json5` 的 `modules.targets` 只把 `default` 映射到 `default` 产品；仓库未配置 CI 自动执行，`devecocli` 也没有 test 命令。
- Lint：仓库有 `code-linter.json5`，可手动运行 `devecocli check lint`；未接入 CI 自动执行。
- 最值得补自动化测试的是纯逻辑：URL/Punycode、书签解析、历史索引、settings 编解码；ArkUI/ArkWeb 行为不能只靠自动化测试确认。
- 广告过滤仅在 release 包生效，相关行为需要 release 构建才能包含。
- 本地可用 `devecocli build --product default --build-mode debug` 与 `git diff --check` 做基础检查。

## 性能约定

- 动画统一 `animateToImmediately(defaultAnimation(), ...)`；不要裸 `animateTo()`。`defaultAnimation()` 读 settings[39/40] 并缓存。
- 保留 `import lazy`，不要改 eager；新模块较重时可用 lazy；避免让 constants/settings/uiHost 更 eager。
- 列表 `Repeat` + key + `virtualScroll()`；Web 弹窗卡片列表用 `ForEach`（见 [dialogs.md](../modules/dialogs.md)，数量少且需要新请求创建新组件）；大文件/JSON/HTML/索引/解析放 TaskPool（`@Concurrent` + `@Sendable`）；二进制用 `fastbuffer`。
- 防抖：设置 250/500ms、书签 500ms、历史/WebState 500ms、页面备份 1.5s；不要轻易改立即写盘。
- 启动关键路径不加同步 I/O；共享数据加载已放在 80ms/300ms 延迟。
- 关闭标签与窗口销毁会销毁节点并调用全应用级 `trimMemoryByPressureLevel(CRITICAL)`；睡眠标签只销毁节点。

## 日志与错误

- 优先 `meow(message, tag, level)`（`catsLogger.ets`）；部分代码仍使用 `console.*`；新增代码统一 `meow`。
- 文件/系统 API 常返回 undefined/false/BusinessError；picker 取消、读盘失败、TaskPool 异常要显式处理，避免 unhandled rejection 或卡 loading。
- 不要信任目录文件名、settings JSON 类型、数组长度；至少 `meow(..., ERROR)` 并给恢复路径。

## 相关源码

- 构建配置：[`build-profile.json5`](../../build-profile.json5)、[`home/build-profile.json5`](../../home/build-profile.json5)、[`home/hvigorfile.ts`](../../home/hvigorfile.ts)、[`home/src/main/module.json5`](../../home/src/main/module.json5)
- 日志工具：[`catsLogger.ets`](../../home/src/main/ets/catstypicalframework/utils/catsLogger.ets)
- 存储与 TaskPool 工具：[`storage.ets`](../../home/src/main/ets/catstypicalframework/utils/storage.ets)
- 模板测试：[`Ability.test.ets`](../../home/src/ohosTest/ets/test/Ability.test.ets)
