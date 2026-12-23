# 工程指南（guides）

本目录存放跨模块指南：项目架构、开发/测试流程、协作规范与常见改动配方。单个模块的行为、边界与已知限制放在 [modules/](../modules/README.md)。

上级索引与文档维护约定见 [docs/README.md](../README.md)；面向用户的介绍见 [README.md](../../README.md)。

## 指南列表

| 文档 | 内容 | 何时查阅 |
|---|---|---|
| [architecture.md](architecture.md) | 代码地图、启动链、窗口/生命周期、Host、Zone/continue、Want、V2 状态与消息 | 改启动、窗口、Host、状态或消息；需要理解全局结构时 |
| [engineering.md](engineering.md) | Git 授权、commit message、签名/密钥、设备操作边界、文档同步 | 提交、协作或改文档前 |
| [development.md](development.md) | 构建/运行/调试、测试现状、性能约定、日志/错误处理 | 构建、排查性能或错误 |
| [recipes.md](recipes.md) | 新增设置、全局对话框、Web 弹窗、按钮、拖拽落点、Host、Web 能力、持久数据的常见步骤；排查入口 | 开始具体改动或排查问题时 |


