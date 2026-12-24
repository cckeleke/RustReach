# RustReach

> Windows 优先的 RustDesk 衍生远程桌面客户端 / A Windows-first remote desktop client based on RustDesk

## 中文

RustReach 是一个面向 Windows 的 RustDesk 非官方衍生项目，重点是将 RustDesk 的真实远程桌面能力与更清晰、紧凑、可操作的 Flutter 桌面界面结合起来。

### 当前状态

- 基于 RustDesk，保留原生 RustDesk P2P 与中继连接能力
- Windows 优先的 Stage 1 Flutter 桌面界面
- 已完成一批首页、连接、文件传输、会话工具栏和设置界面对齐
- 远控工具栏支持自由浮动：顶部留出间距、箭头在下方原位开合、九点手柄在最右
- Windows x64 便携候选包已构建，专项组件测试通过
- 当前版本尚未完成安装、双机和真实远控实机验收，不应视为稳定发行版

### 候选构建与验证

Windows x64 便携候选包已在本地构建，尚未通过 GitHub Releases 发布。

当前候选包 SHA-256：
`556ceb5421e7611b23d1d8617723beaaee92f2ae86e645bead3c98e437af0983`

构建结果：Windows release 构建退出 0；21 项相关 Flutter 组件测试通过；候选包恢复核验 111 个清单文件、91 个构建输出，15 个 PE 文件和 123 个静态导入无未解析项。

### 上游与许可证

RustReach 基于 [RustDesk](https://github.com/rustdesk/rustdesk)，不是 RustDesk 官方版本。RustDesk 及本项目遵循仓库中 [AGPL-3.0 许可证](LICENCE) 和适用的上游版权声明。分发修改后的二进制时，请同时提供对应的源代码和许可证信息。

## English

RustReach is an unofficial, Windows-first derivative of RustDesk. It keeps RustDesk’s real remote desktop capabilities while focusing on a clearer, compact and more usable Flutter desktop experience.

### Current status

- Based on RustDesk, retaining native RustDesk P2P and relay connectivity
- Windows-first Stage 1 Flutter desktop UI
- A set of home, connection, file-transfer, session-toolbar and settings UI improvements
- A freely floating remote toolbar with top spacing, an in-place expand arrow below the bar, and a nine-dot handle on the right
- A Windows x64 portable candidate has been built and component-tested
- Installation, two-machine testing and real remote-session acceptance are still pending; this is not a stable release

### Candidate build and verification

The Windows x64 portable candidate was built locally and has not been published on GitHub Releases.

Candidate SHA-256:
`556ceb5421e7611b23d1d8617723beaaee92f2ae86e645bead3c98e437af0983`

Build result: Windows release build exited 0; 21 related Flutter component tests passed; archive restore verification covered 111 manifest files and 91 build outputs, with no unresolved imports among 15 PE files and 123 static imports.

### Upstream and license

RustReach is based on [RustDesk](https://github.com/rustdesk/rustdesk) and is not an official RustDesk release. RustDesk and this project are covered by the [AGPL-3.0 license](LICENCE) in this repository and applicable upstream copyright notices. When distributing modified binaries, provide the corresponding source code and license information as required.

## Disclaimer

This repository is an amateur personal development project. Do not use it for unattended production access without independent security, compatibility and operational review.
