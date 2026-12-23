# 工程规范

> 文档导航：[文档索引](../README.md) · [工程指南](README.md) · [模块细节](../modules/README.md) · [AGENTS.md](../../AGENTS.md)

规则摘要见 [AGENTS.md](../../AGENTS.md)；构建与测试见 [development.md](development.md)；文档约定见 [docs/README.md](../README.md)；常见任务见 [recipes.md](recipes.md)。

## Git 操作

- Git 授权规则见 [AGENTS.md](../../AGENTS.md) 的「工程规则」；提交前说明范围与拟用 message。

## Commit message

- 一条消息可以包含一个或多个变更片段，格式为 `<type>: <description>`；`type` 小写，冒号后一个空格。
- 多个 type 时要分行写，每行直接以 `type:` 开头；不要写在同一行，也不要加 `-`、`*` 等列表符号。
- 可用 `type`：`feat`（新功能）、`fix`（修 bug）、`improve`（优化/重构）、`code`（内部代码细节）、`other`（杂项）、`version`（版本号变化）、`api`（对鸿蒙 API 版本要求的变化）。少用 `ai`、`docs`。
- `description` 用英文，首字母小写，简洁说明行为或结果。不使用 `(scope)`、footer，不使用 Markdown、反引号、代码块或列表格式。
- 示例：

  ```
  improve: safer history system.
  fix: title display in non-free-window mode too low.
  ```

- 版本号和 API 要求变化可以各自单独占一行：

  ```
  feat: add a new feature.
  version: 2.1.1(1000032) => 2.2.0(1000033).
  api: now requires 26.0.1.
  ```

- 单行末尾可以省略句号；多行时每行以句号结尾。

## 签名与密钥

- 签名与密钥规则见 [AGENTS.md](../../AGENTS.md)；签名配置与发布前拆分见 [development.md](development.md) 的「构建与运行」。

## 设备操作

- 规则见 [AGENTS.md](../../AGENTS.md) 的「工程规则」。
- 需要设备验证时先说明操作范围；默认只做本地构建与工作树修改。

## 文档同步

- 文档约定见 [docs/README.md](../README.md)；代码、行为或配置变化时同步更新对应 `guides/` 与 `modules/` 页。
