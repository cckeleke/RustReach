# RustReach

面向 Windows 的 [RustDesk](https://github.com/rustdesk/rustdesk) 非官方分支。可以单独调整远程画面的传输分辨率，在远控窗口里拖放文件，也可以在控制端开启锐化和补帧。

**[最新测试版 4 · 新引擎](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.4)**　[仅看相对测试版 3 的更新](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.4) · [English](#english)

[下载 Windows x64 便携包](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.4/RustReach-Windows-x64-v0.1.0-test.4.zip) · [画面增强插件 1.1.0](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.4/RustReach-Plugin-display-enhance-1.1.0-Windows-x64.zip) · [对应源码包](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.4/RustReach-source-v0.1.0-test.4.zip) · [SHA-256](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.4/SHA256SUMS.txt)

> **仅限单人、单屏桌面，需关闭录制。** 本版只带新引擎。需要多人观看、同时传多屏、摄像头、录制或 VP8 / AV1 发送时，请保留[测试版 3](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.3)。

## 和原版 RustDesk 相比

以项目开发起点 [RustDesk 51e3293](https://github.com/rustdesk/rustdesk/tree/51e32937abebe71d2c797188e14c411c8791a03b) 为基准，以下汇总到测试版 4。原版已有 P2P 直连、中继、硬件编解码和 120 FPS 目标选项。

| 使用场景 | RustReach 的变化 |
| --- | --- |
| 拖窗口、滚网页 | GPU 采集和编码分线程进行，只留最新一张待编码画面。根据编码耗时调整采集频率，积压时减少旧帧显示，给键鼠输入留出发送机会。 |
| 换电脑或显卡 | 新引擎优先使用 Intel、NVIDIA、AMD 的 H.264 / H.265 硬件能力。驱动参数不兼容时重试，双方支持 VP9 时可由 CPU 兼容编码。 |
| 放大画面、看文字 | 新增画面增强插件。锐化分三档，运动补帧可选 1.5× 或 2× 上限。鼠标操作时优先原画，显卡繁忙时减少补帧。 |
| 网络波动 | 短暂积压清空后减少不必要的降帧，网络稳定后逐步恢复码率。静止后更早补发画面细节。 |
| 判断卡顿原因 | 可拖动浮窗展示帧率、网络延迟、解码延迟和目标码率曲线。新增预估操作延迟，分列原画、补帧提交数和补帧等待。 |
| **高分屏远控** | 可以只调传输分辨率，保留对方电脑的桌面分辨率和画面比例。短边上限可选原始、1440P、1080P、720P、540P。自定义码率下限从 10% 降至 5%。 |
| **最小化远控窗口** | 单人、单窗口、单屏且未录制时，最小化 2 秒后限至 3 FPS，30 秒后限至 1 FPS。支持动态码率的编码器也会降低码率。恢复窗口后解除限制。 |
| **连接与反转控制** | 便携版支持局域网发现。只有一个有效地址时，点一次就能请求对方授权。反转成功后才切换，拒绝或失败时保留原连接。 |
| **传文件** | 在远控画面里就能双向拖放文件、查看进度，沿用文件权限。拖入软件时，目标应用须支持 Windows 的 `WM_DROPFILES` 消息。 |
| **桌面操作** | 统一首页、授权弹窗和浮动工具栏的样式，增加桌面小窗和双人指示功能。 |
| 管理插件 | 插件中心可从本地导入 ZIP 或通过 GitHub 获取插件。画面增强可直接在远控工具栏调整。 |

## 第一次使用

完整解压到单独的文件夹，运行 `rustdesk.exe`，不要单独复制 EXE。建议两端都更新。与原版共用配置和服务名称，安装过旧版时请核对实际接收连接的后台版本。

画面增强已随包附带，**无需重复安装**。在 Windows 主控端打开远控顶部 **「…」→「会话选项」**，可分别开启超分锐化和运动补帧。两项默认关闭，需要 D3D11 输出。单独下载的插件 ZIP 可直接导入插件中心。

**怎样看帧率和延迟？** 120 FPS 是目标上限。补帧只改善本地显示，不增加网络收到的真实帧数，可能带来等待和重影。预估操作延迟不含对方应用响应和显示器刷新时间。尚未完成本版与原版的同条件性能对比。

本测试版默认启用性能诊断。已授权的单屏会话可与兼容对端交换屏幕序号、编码、直连状态、帧率、队列及处理耗时等统计。本机每个报告目录最多保留 20 份，每份最近 600 条明细。性能统计不含屏幕内容、键入文字、密码或设备 ID。

## 源码与许可证

主页介绍的是 [测试版 4 标签](https://github.com/cckeleke/RustReach/tree/v0.1.0-test.4)，默认分支代码与发行版有差异。请使用[对应源码包](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.4/RustReach-source-v0.1.0-test.4.zip)，其中包含修改后的 `hbb_common`、生成的桥接文件、着色器源码及[构建说明](https://github.com/cckeleke/RustReach/tree/v0.1.0-test.4/rustreach-build)。GitHub 自动生成的源码压缩包不含子模块内容。沿用 [AGPL-3.0](https://github.com/cckeleke/RustReach/blob/v0.1.0-test.4/LICENCE) 并保留上游版权声明。

## English

RustReach is an unofficial Windows fork of RustDesk. [Test 4](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.4) adds a single desktop streaming engine, hardware H.264/H.265 with CPU VP9 fallback, optional D3D11 sharpening and interpolation, and an input latency estimate. It also includes independent stream scaling, in-session file drops and performance graphs.

Use one viewer and one screen with recording disabled. Extract the entire Windows ZIP and run `rustdesk.exe`. The display plugin is included and off by default. Interpolated frames do not increase the received frame rate. This test build records local performance summaries and can exchange timing statistics with the authorized peer. For the patched submodule and bridge files use the [matching source archive](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.4/RustReach-source-v0.1.0-test.4.zip). See [AGPL-3.0](LICENCE).
