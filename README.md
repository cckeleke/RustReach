# RustReach

Windows 优先的非官方 RustDesk 分支 · An unofficial Windows-first fork of [RustDesk](https://github.com/rustdesk/rustdesk)

## 中文

[测试版 3 下载与更新说明](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.3)

**Windows x64 便携测试版 · 构建 145300**

下载 **[RustReach-Windows-x64-v0.1.0-test.3.zip](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.3/RustReach-Windows-x64-v0.1.0-test.3.zip)**，完整解压后运行 `rustdesk.exe`。请保留同目录的 DLL 和 `data`。建议控制端和被控端都使用本版，部分功能需要双方支持。此版本沿用 RustDesk 的配置与服务名称，已有安装服务时请核对实际运行的版本。

## 和 RustDesk 原版有什么区别？

RustReach 是基于 [RustDesk 源码 51e3293](https://github.com/rustdesk/rustdesk/tree/51e32937abebe71d2c797188e14c411c8791a03b) 的非官方分支。以下对照采用这个开发起点。原版已有 P2P、中继、硬件编解码和 120 FPS 目标选项。

| 使用场景 | RustReach 的改动 |
| --- | --- |
| 远程拖动、滚动 | 兼容的 Windows H.264 / H.265 硬编路径可将采集与编码分到不同线程。编码跟不上时，只保留最新一张等待编码的画面，已编码的数据仍按序发送。增加 Intel Quick Sync 直通路径和失败回退。 |
| 短时卡顿 | 调整接收端追帧和限帧恢复。偶发积压已经清空时减少不必要的降档，持续积压时仍会限速。 |
| 高分屏或带宽有限 | 可单独设置传输画面的短边上限，提供原始、1440P、1080P、720P、540P。保持宽高比，保留被控电脑的桌面分辨率。自定义码率滑条下限从 10% 降至 5%。 |
| 临时切到其他工作 | 单人、单窗口、单屏且未录制时，最小化 2 秒后限制到 3 FPS，30 秒后限制到 1 FPS。支持动态码率的编码器同时降低码率，恢复窗口后解除后台限制。 |
| 查看卡顿原因 | 可拖动性能浮窗，查看帧率、网络延迟、目标码率和解码延迟的变化曲线。 |
| 局域网与反转连接 | 便携版支持局域网发现。单一有效地址可直接请求连接，保留对方授权。反转连接成功后才切换，拒绝或失败时保留原会话。 |
| 文件与桌面操作 | 支持在远控画面中双向拖放文件，进度显示在会话内。沿用文件权限，向软件投放仅支持接收 `WM_DROPFILES` 的 Windows 应用。统一首页、授权窗口和浮动工具栏样式，增加桌面小窗与双人指示功能。 |

## 从测试版 2 升级前请了解

- **帧率仍会波动。** 一组 H.264、1728×1080、目标 120 FPS 的双机测试中，同一测试窗口按相同速度移动，每秒更新 120 次和 30 次时，接收帧率中位数分别为 94.5 和 58 FPS。两组均使用本版，不能用来推算相对原版的提升。手动拖窗仍可能掉帧，120 FPS 是目标上限。
- **含性能诊断。** 本测试版正常启动即启用。已授权的单屏会话中，兼容的两端可交换屏幕序号、编解码格式、直连状态、帧率及上限、解码耗时和队列长度。性能报告保存在本机，每个目录最多保留 20 份，每份最近 600 条明细。该统计不包含屏幕内容、键入文字、密码或设备 ID。
- **验证范围。** 本次测试构建的原生专项测试 109 项通过、1 项忽略。已核验 Windows 构建的 91 个输出文件。不同显卡、驱动、网络环境和应用的拖放兼容性仍需验证。

## 源码与校验

[项目源码包](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.3/RustReach-source-v0.1.0-test.3.zip) 包含本版使用的 `hbb_common` 源码、生成的桥接文件和构建说明。GitHub 自动生成的 Source code 压缩包不包含子模块内容。下载后可用 `SHA256SUMS.txt` 核对两个 ZIP。沿用 [AGPL-3.0](https://github.com/cckeleke/RustReach/blob/v0.1.0-test.3/LICENCE) 及上游版权声明。

## English

[Windows x64 pre-release 3](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.3) · Extract the entire Windows ZIP and run `rustdesk.exe`. The application shares RustDesk configuration and service names. Use matching versions at both ends for the new session features.

Compared with the [upstream snapshot](https://github.com/rustdesk/rustdesk/tree/51e32937abebe71d2c797188e14c411c8791a03b), RustReach adds independent stream scaling, a 5% minimum custom bitrate setting, background throttling, and threaded capture and encoding on eligible Windows GPU paths. It also adds a movable performance graph, in-session file drops, a mini window and a refreshed desktop UI. Direct and relayed connections still use RustDesk technology.

The 120 FPS setting is a target. Real window dragging can still drop frames. This test build automatically writes local performance summaries and can exchange per-display video statistics with the authorized peer during a supported single-display session. These statistics exclude screen content, typed text, passwords and device IDs.

Use the attached RustReach-source archive for the patched submodule and bridge inputs. See [build notes](rustreach-build/README.md), [AGPL-3.0](LICENCE) and upstream copyright notices. This is an experimental personal project. Review security and compatibility independently before unattended production use.
