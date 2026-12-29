# RustReach

面向 Windows 的 [RustDesk](https://github.com/rustdesk/rustdesk) 非官方分支，重点改进远控时的画面传输、文件拖放和桌面操作。

**[下载 Windows x64 便携测试版 3](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.3/RustReach-Windows-x64-v0.1.0-test.3.zip)** · [更新说明与校验文件](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.3) · [对应源码](https://github.com/cckeleke/RustReach/tree/v0.1.0-test.3) · [English](#english)

## 和 RustDesk 原版有什么区别？

以下对比的是 RustReach 测试版 3 和开发起点 [RustDesk 51e3293](https://github.com/rustdesk/rustdesk/tree/51e32937abebe71d2c797188e14c411c8791a03b)。原版已有 P2P 直连、中继、硬件编解码和 120 FPS 目标选项。

| 使用场景 | RustReach 做了哪些改进 |
| --- | --- |
| **拖动窗口、滚动页面** | 在支持的 Windows H.264 / H.265 硬件编码路径上，采集和编码可分线程运行。编码跟不上时只保留最新一帧等待编码，减少排队。新增 Intel Quick Sync 直通路径，失败时可回退。 |
| **短暂卡顿后恢复** | 接收端追上最新画面后，减少因偶发积压而降帧的情况。持续拥堵时仍会降低帧率。 |
| **高分屏远控** | 可以只调传输分辨率，保留对方电脑的桌面分辨率和画面比例。短边上限可选原始、1440P、1080P、720P、540P。自定义码率下限从 10% 降至 5%。 |
| **最小化远控窗口** | 单人、单窗口、单屏且未录制时，最小化 2 秒后限至 3 FPS，30 秒后限至 1 FPS。支持动态码率的编码器也会降低码率。恢复窗口后解除限制。 |
| **查看卡顿原因** | 在可拖动的浮窗里查看帧率、网络延迟、解码延迟和目标码率的变化曲线。 |
| **连接与反转控制** | 便携版支持局域网发现。只有一个有效地址时，点一次就能请求对方授权。反转成功后才切换，拒绝或失败时保留原连接。 |
| **传文件** | 在远控画面里就能双向拖放文件、查看进度，沿用文件权限。拖入软件时，目标应用须支持 Windows 的 `WM_DROPFILES` 消息。 |
| **桌面操作** | 统一首页、授权弹窗和浮动工具栏的样式，增加桌面小窗和双人指示功能。 |

> **120 FPS 是目标上限。** 实际帧率受显卡、驱动、网络和画面内容影响，手动拖窗仍可能掉帧。[实测记录](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.3)比较了同一测试版在不同场景下的表现，未测量相对原版的帧率提升。

## 使用测试版 3

完整解压 Windows 便携包，运行 `rustdesk.exe`，保留同目录的 DLL 和 `data`。建议两端都使用本版，部分功能需要双方支持。程序沿用 RustDesk 的配置与服务名称，已安装服务时请核对实际运行的版本。

**本测试版默认开启性能诊断。** 在已授权的单屏会话中，兼容的两端可交换屏幕序号、编解码格式、直连状态、帧率及上限、解码耗时和队列长度。性能报告保存在本机，每个目录最多保留 20 份，每份保留最近 600 条明细。统计不含画面内容、键入文字、密码或设备 ID。

## 源码与许可证

本页介绍 [v0.1.0-test.3](https://github.com/cckeleke/RustReach/tree/v0.1.0-test.3)，默认分支的代码与该版本有差异。构建请使用[对应源码包](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.3/RustReach-source-v0.1.0-test.3.zip)，内含修改后的 `hbb_common`、桥接文件和[构建说明](https://github.com/cckeleke/RustReach/tree/v0.1.0-test.3/rustreach-build)。GitHub 自动生成的源码压缩包不含子模块内容。分发时请遵守 [AGPL-3.0](LICENCE) 并保留上游版权声明。

## English

RustReach is an unofficial, Windows-first fork of [RustDesk](https://github.com/rustdesk/rustdesk). [Pre-release 3](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.3) adds independent stream scaling, a 5% minimum custom bitrate, background throttling and threaded capture and encoding on supported Windows GPUs. It also adds performance graphs, in-session file drops and a mini window. The 120 FPS setting is a target. Dragging windows can still cause frame drops.

Extract the full Windows ZIP and run `rustdesk.exe`. Use matching builds on both ends. RustReach shares configuration and service names with RustDesk. This test build records local performance summaries by default and can exchange video statistics with the authorized peer in single-display sessions. These statistics exclude screen content, typed text, passwords and device IDs.

Use the [matching source archive](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.3/RustReach-source-v0.1.0-test.3.zip) for this build, including the patched submodule and bridge files. See [AGPL-3.0](LICENCE) and upstream copyright notices. This is an experimental personal project. Review security and compatibility independently before unattended production use.
