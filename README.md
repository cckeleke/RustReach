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

**分区传输与图块缓存**。比如往下滚动一行文档，大部分文字只是换了位置。两端都支持分区更新时，控制端可以按移动指令复用上一帧的内容，被控端只补发新露出的部分。切回之前的窗口时，如果某个图块和会话缓存里的内容完全一致，发送缓存编号就能还原它。画面大面积变化或两端参考帧对不上时，自动恢复整帧传输。

接收端使用 D3D11 纹理路径显示画面。拖动窗口或滚动页面时优先把新画面送到控制端，停下来后再补发文字细节。性能浮窗中的预估操作延迟会综合网络、采集、编码、排队和解码时间，但不包含远端应用响应和本地显示器刷新。

## 默认连接配置和自建服务器

首次启动自带一份公开 P2P 配置，只用于尝试直连，不包含私人中继凭证。电脑已有服务器设置时优先使用原设置。

公开配置连接到 RustReach 提供的连接协调服务，用于设备注册、地址发现和 NAT 穿透协商。连接成功后优先建立端到端 P2P，画面不会默认经过服务器。网络条件不支持直连时，只有带有中继权限的配置才会启用中继。需要完全自建时，可以在设置里换成自己的 ID 服务器、中继服务器和公钥。

需要自建服务器时，到「设置 → 网络 → ID/中继服务器 → 导入配置码」导入自己的配置。保存前可以核对 ID 服务器、中继服务器、公钥和权限，也可以手动填写。公开 P2P 配置与私人中继配置分开，分享公开配置不会带出私人凭证。

## 插件怎么接入

**想用画面增强？** 在控制端打开「设置 → 插件」。如果已经有「画面增强」卡片，直接开启即可。需要单独导入时，按下面三步操作。

1. 下载[画面增强 1.1.1](https://github.com/cckeleke/RustReach/releases/download/v0.1.0-test.5/RustReach-Plugin-display-enhance-1.1.1-Windows-x64.zip)，把 ZIP 拖进插件中心。也可以点「从 GitHub 下载」，粘贴[测试版 5 的发布页地址](https://github.com/cckeleke/RustReach/releases/tag/v0.1.0-test.5)，选择文件名里带 `display-enhance` 的 ZIP。
2. 在预览里核对来源、版本和插件 ID。看到「已核对画面增强包」后，点「确认导入」。
3. 在「画面增强」卡片开启插件。远控时打开顶部工具栏的「…」，可以分别调整锐化和补帧。

**想自己写插件？** 当前版本支持预览、保存第三方插件包和手动检查更新。导入时只读取清单，声明的权限不会自动生效。客户端目前只运行通过专用校验的画面增强包，第三方 JS 和 DLL 暂无运行接口。

<details>
<summary>开发者示例 · 写一个能导入的 ZIP 插件包</summary>

新建一个空目录，在里面创建两个文件。把下面的内容以 UTF-8 保存为 `plugin.json`。

```json
{
  "id": "demo.hello",
  "name": "你好，RustReach",
  "version": "1.0.0",
  "author": "Demo",
  "entry": "index.js",
  "permissions": []
}
```

在同一个目录创建 `index.js`，写入一行 `// RustReach import example`。这个文件用于验证入口路径。在该目录打开 PowerShell，运行下面的命令，让两个文件直接位于 ZIP 根目录。

```powershell
Compress-Archive -Path plugin.json,index.js -DestinationPath demo.hello-1.0.0.zip
```

把 ZIP 拖进插件中心。预览应显示「你好，RustReach」、版本 `1.0.0`、入口 `index.js` 和「声明权限 无」。确认后可以在「本地插件包」里找到它。

- `id` 用小写字母开头，后面可用小写字母、数字、点、下划线和短横线，总长最多 63 个字符。`display-enhance` 是专用 ID。
- `entry` 必须指向包内实际存在的非空 `.js` 或 `.dll` 文件。ZIP 最大 32 MiB，清单最大 64 KiB。
- 发布更新时保留 `id`，把 `version` 改为更高的三段数字，例如 `1.0.1`，重新打包并上传至 GitHub Release 附件。用户可以从「本地插件包」手动检查更新。相同 ID 和版本的包会被跳过。

</details>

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

