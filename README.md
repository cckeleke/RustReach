# RustReach

> 面向 Windows 的 RustDesk 衍生远程桌面客户端

RustReach 适合把自己的 Windows 电脑连起来使用。它保留 RustDesk 的远控协议、P2P 直连、中继、权限确认和文件传输，在此基础上把 Windows 端的画面传输、诊断信息和操作界面重新整理了一遍。

## 界面和使用流程

设备列表把电脑名称、在线状态、连接方式和常用操作放在同一张卡片里，打开软件后可以直接搜索设备并发起桌面连接。

<p align="center"><img src="docs/images/home-device-list.png" alt="RustReach 设备列表" width="96%"></p>

进入远程桌面后，顶部工具栏集中放置画质、显示、文件、声音、性能信息和退出会话。性能浮窗可以在不离开画面的情况下查看当前帧率、网络延迟和解码延迟。

<p align="center"><img src="docs/images/home-remote-desktop.png" alt="RustReach 远程桌面" width="96%"></p>

文件传输使用左右双栏布局，本地和远程路径同时可见。选择文件后可以发送到远端，也可以从远端下载到本机，传输队列会显示在页面下方。

<p align="center"><img src="docs/images/home-file-transfer.png" alt="RustReach 双向文件传输" width="96%"></p>

## 现在可以做什么

- 远程控制 Windows 桌面，支持键鼠、剪贴板和文件传输。
- 在远控画面里双向拖放文件。文件权限、重名确认和传输进度仍按原有流程处理。
- 单独调整传输分辨率、帧率和码率。画面质量面板只保留办公与游戏两种使用侧重点，同时保留自定义画质选项。
- 用性能浮窗查看帧率、网络延迟、解码延迟、目标码率和预估操作延迟。数据只在已授权会话中交换，不包含屏幕内容、输入内容、地址或设备 ID。
- 通过性能曲线查看最近的帧率、网络延迟、码率和解码延迟变化，便于判断卡顿发生在采集、编码、网络还是显示环节。
- 使用桌面小窗、分区更新和画面增强插件。分区更新会复用没有变化的画面区域，参考帧失配时自动回到整帧传输。
- 便携运行，不要求注册账号。也可以安装 Windows 服务，在登录前接收远控请求。

## 画面传输是怎么做的

Windows 发送端使用单一媒体引擎。支持时优先走 Intel QSV、Direct3D 和硬件 H.264/H.265 编码，硬件条件不满足时保留 VP9 CPU 兼容路径。采集和编码按实际耗时调节节奏，只保留最新待编码画面，避免旧帧堆积把鼠标和键盘拖慢。

接收端使用 D3D11 纹理路径显示画面。拖动窗口或滚动页面时优先把新画面送到控制端，停下来后再补发文字细节。性能浮窗中的预估操作延迟会综合网络、采集、编码、排队和解码时间，但不包含远端应用响应和本地显示器刷新。

## 默认连接配置和自建服务器

首次启动自带一份公开 P2P 配置，只用于尝试直连，不包含私人中继凭证。电脑已有服务器设置时优先使用原设置。

公开配置连接到 RustReach 提供的连接协调服务，用于设备注册、地址发现和 NAT 穿透协商。连接成功后优先建立端到端 P2P，画面不会默认经过服务器。网络条件不支持直连时，只有带有中继权限的配置才会启用中继。需要完全自建时，可以在设置里换成自己的 ID 服务器、中继服务器和公钥。

需要自建服务器时，到「设置 → 网络 → ID/中继服务器 → 导入配置码」导入自己的配置。保存前可以核对 ID 服务器、中继服务器、公钥和权限，也可以手动填写。公开 P2P 配置与私人中继配置分开，分享公开配置不会带出私人凭证。

## 插件怎么接入

设置里的「插件中心」支持拖入 ZIP，也支持选择 ZIP 文件。导入时会读取根目录的 `plugin.json`，先展示名称、作者、版本、权限和入口，再由用户确认保存。导入只保存原始 ZIP，不解压执行代码，也不会自动授予权限。

插件中心也可以从 GitHub 获取公开发行附件。填写发行页或附件地址后，先检查版本和权限，再确认下载。插件包建议使用独立 Release 附件，便于版本回退和校验。

内置插件随 RustReach 一起提供，每项都有独立开关。关闭插件只隐藏对应入口或停止对应功能，不影响已经建立的远控会话。

## 相对常见远控软件的优势

| 方向 | RustReach 的优势 |
| --- | --- |
| 调整空间 | 分辨率、帧率、码率可以分开调，办公和游戏有不同的默认取向，遇到特殊网络可以自己细调。 |
| 问题定位 | 浮窗把网络、解码、码率和预估操作延迟放在一起，出现卡顿时能先判断是哪一段变慢。 |
| 数据与服务器 | 默认配置只尝试 P2P，用户可以换成自己的服务器，公开配置和私人中继凭证分开管理。 |
| 文件操作 | 远控画面内直接双向拖放文件，不必先离开会话再打开单独的传输页。 |
| Windows 体验 | 针对 Windows 的桌面布局、工具栏、授权弹窗、性能浮窗和小窗进行了统一设计。 |
| 便携使用 | 完整解压即可运行，适合先在自己的两台电脑上验证，再决定是否安装服务。 |

这些优势主要体现在 Windows 单人单屏、硬件编码可用的场景。没有证据证明它在所有设备、网络和游戏画面下都比商业软件更快。

## 当前版本

最新 Windows x64 测试版是 [v0.1.0-test.5](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.5)。

- [下载 Windows x64 便携包](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.5/RustReach-Windows-x64-v0.1.0-test.5.zip)
- [画面增强插件 1.1.1](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.5/RustReach-Plugin-display-enhance-1.1.1-Windows-x64.zip)
- [对应源码快照](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.5/RustReach-source-v0.1.0-test.5.zip)
- [SHA-256 校验文件](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.5/SHA256SUMS.txt)

### 目前已知问题

- 这是测试版，建议单人、单屏、关闭录制后使用。
- 120 FPS 是目标上限，实际帧率会受显卡、驱动、网络和画面内容影响。
- 低码率或均衡模式拖动窗口时文字可能短暂变糊，静止后会逐步补清晰。
- 新引擎暂不负责 VP8、AV1 发送、多屏、摄像头和多人观看，需要这些能力时请使用旧测试版或原安装版。
- 目前没有完成与所有主流远控软件的同条件横向测试，性能表现不能按单一设备推及所有电脑。

## 许可证

RustReach 基于 [RustDesk](https://github.com/rustdesk/rustdesk)，沿用 AGPL-3.0 和上游版权声明。分发修改后的二进制时，请同时提供对应的源码和许可证信息。

## English

RustReach is a Windows-focused derivative of RustDesk. It keeps RustDesk remote control, P2P, relay, permission approval and file transfer, while adding independently adjustable stream resolution, frame rate and bitrate, performance diagnostics, in-session file drops, background throttling, region updates and Windows-focused UI work.

The current test build uses one Windows media engine. It prefers Intel QSV, Direct3D and hardware H.264/H.265, with a VP9 CPU compatibility path when hardware encoding is unavailable. It is intended for one viewer and one screen with recording disabled. The build is more configurable and easier to diagnose than a fixed preset, but it is not proven to be faster than every commercial remote desktop product on every machine.

RustReach is distributed under the AGPL-3.0 license with RustDesk copyright notices preserved.

