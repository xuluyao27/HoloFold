# HoloFold

**折叠屏 iPhone Duo 上的裸眼"全息"显示。** 把内屏折成 L 形或 V 形，HoloFold 会把两半屏幕变成一扇通向小型 3D 舞台的窗户：你移动头部，舞台上的东西纹丝不动，就像真的立在那里。

[![CI](https://github.com/xuluyao27/HoloFold/actions/workflows/ci.yml/badge.svg)](https://github.com/xuluyao27/HoloFold/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Platform: iOS 27.1+](https://img.shields.io/badge/platform-iOS%2027.1%2B-lightgrey.svg)
![Swift 5](https://img.shields.io/badge/Swift-5-orange.svg)

[English](README.md) | 简体中文

<p align="center">
  <img src="docs/images/dancer.png" width="30%" alt="舞者场景">
  <img src="docs/images/aquarium.png" width="30%" alt="水族箱场景">
  <img src="docs/images/snow.png" width="30%" alt="雪景场景">
</p>

> 上面是展开屏幕的平面截图，所以画面在折痕处看起来被拉伸了。在折起来的真机上、从被追踪的眼睛位置看过去，同样的像素会拼成一个立在两块屏幕夹角里的物体。

## 目录

- [工作原理](#工作原理)
- [功能](#功能)
- [环境要求](#环境要求)
- [快速开始](#快速开始)
- [使用方法](#使用方法)
- [项目结构](#项目结构)
- [文档](#文档)
- [测试](#测试)
- [局限](#局限)
- [隐私](#隐私)
- [参与贡献](#参与贡献)
- [许可证](#许可证)
- [致谢](#致谢)

## 工作原理

HoloFold 把 iPhone Duo 本来就能测量的三样东西组合在一起：

1. **屏幕在哪里。** 铰链角度和折痕位置告诉 app 两半屏幕在现实世界中的确切形状，单位是厘米。
2. **眼睛在哪里。** 前置摄像头配合 Vision 框架每秒 60 次找到你的瞳孔，两个瞳孔在画面里的间距可以换算出脸到屏幕的距离。
3. **离轴投影。** 每半块屏幕单独渲染一次，视锥的顶点是你的眼睛，底面就是那块屏幕在现实中的矩形（Kooima 的"广义透视投影"）。两幅画面在折痕处严丝合缝。

最终得到的是运动视差：你一动，画面就像玻璃后面（和前面）真有物体那样变化。数学推导和降低延迟的做法见 [docs/how-it-works.md](docs/how-it-works.md)（英文）。

```mermaid
flowchart LR
    H[铰链角度 + 折痕区域] --> L[HoloLayout<br/>两块面板，厘米]
    C[前置摄像头] --> V[Vision 瞳孔检测] --> F[One Euro 滤波<br/>+ 预测] --> E[眼睛位置]
    L --> R[HoloRenderer]
    E --> R
    S[SceneKit 场景] --> R
    R --> P1[第 1 遍：第一半屏幕]
    R --> P2[第 2 遍：第二半屏幕]
```

## 功能

- **头部追踪 3D**：内屏两半同时渲染，最高 120 Hz。
- **实时铰链追踪**：开合设备时，几何关系跟着折叠角度变化。
- **两种摆放方式**，可自动判断也可手动选择：
  - *平放*：一半屏幕躺在桌上当地板，另一半立起来当背墙。
  - *手持*：两半屏幕像翻开的书一样对称成 V 形，物体悬浮在中间。
- **玻璃后面的房间**：带网格线的墙面和悬浮光球向屏幕后方延伸最深 22 厘米，给眼睛提供纵深线索。
- **十个内置场景**，全部用代码生成，不含任何素材文件：舞者、水族箱、雪景、烟花、弹跳球、太阳系、DNA、星球、陀螺仪、机器人。
- **导入自己的模型**：支持任意 `.usdz` 文件。
- **程序生成的背景音乐**：内置步进音序合成器，共七首曲子，与动画使用同一个时钟，舞者始终踩在拍子上。
- **八种界面语言**，可在 app 内切换：简体中文、繁體中文、English、日本語、한국어、Français、Deutsch、Español。
- **没有摄像头也能用**：在模拟器里或未授权相机时，可以拖动改变视角，或打开"自动摆动"。

## 环境要求

| | |
|---|---|
| 设备 | iPhone Duo（折叠相关 API 需要它的内屏）。其他 iPhone 会以单屏模式运行。 |
| iOS | 27.1 或更高 |
| Xcode | 27.2 或更高 |
| 工具 | [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.46 或更高（`brew install xcodegen`） |

不依赖任何第三方库，只用到 SwiftUI、SceneKit、Metal、AVFoundation 和 Vision。

## 快速开始

### 1. 克隆并生成 Xcode 工程

```bash
git clone https://github.com/xuluyao27/HoloFold.git
```

```bash
cd HoloFold && xcodegen generate
```

`HoloFold.xcodeproj` 由 [`project.yml`](project.yml) 生成，不纳入版本管理。每次增删或重命名文件后，重新运行一次 `xcodegen generate`。

### 2. 在模拟器中运行

打开 `HoloFold.xcodeproj`，选择 **iPhone Duo** 模拟器并运行。用模拟器的姿态控制把设备折起来。模拟器没有摄像头，在画面上拖动即可改变视角。

### 3. 在真机 iPhone Duo 上运行

1. 在手机上打开 **设置 > 隐私与安全性 > 开发者模式**，然后重启。
2. 复制签名配置模板，填入你自己的 Team ID 和 Bundle ID 前缀：

   ```bash
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   ```

3. 运行 `xcodegen generate`，在 Xcode 里选中你的手机并运行。弹出相机权限请求时选择允许。

`Config/Local.xcconfig` 已被 git 忽略，你的个人标识不会进入仓库。也可以用命令行脚本 [`scripts/run-on-device.sh`](scripts/run-on-device.sh)。

遇到问题请看 [docs/troubleshooting.md](docs/troubleshooting.md)（英文）。

## 使用方法

1. 把内屏折到 90° 到 130° 之间。
2. 像一台迷你笔记本那样放在桌上（*平放*），或者像翻开的书一样拿在手里（*手持*）。
3. 脸距离屏幕 30 到 50 厘米，保持在前置摄像头视野内，然后缓慢地左右移动头部。

点一下画面可以显示或隐藏控制面板：

<p align="center"><img src="docs/images/controls.png" width="45%" alt="烟花场景上的控制面板"></p>

| 控件 | 作用 |
|---|---|
| 状态栏 | 铰链角度、当前摆放方式、追踪状态（以及测得的眼睛距离）。 |
| 场景按钮 | 在内置场景和导入的模型之间切换。 |
| 自动 / 平放 / 手持 | 选择手机的摆放方式。"地板换边"决定哪一半是地板。 |
| 网格 | 显示或隐藏虚拟房间的网格线。 |
| 自动摆动 | 让虚拟视角缓慢移动，适合演示和录屏。 |
| 喇叭图标 | 开关背景音乐。 |
| 导入 USDZ… | 载入你自己的 3D 模型。 |
| 地球图标 | 切换界面语言。 |
| 追踪校准 | 画面移动方向反了就打开左右镜像；还可以缩放估算的距离。 |

未启用眼部追踪时的手势：拖动旋转视角，双指捏合改变距离，双击复位。

> **提示。** 这种立体感来自运动视差，而不是双眼视差。闭上一只眼，或者用另一台相机放在眼睛的位置拍摄，效果最明显。

## 项目结构

```
HoloFold/
├── HoloFold/                 App 源码
│   ├── HoloFoldApp.swift       App 入口
│   ├── ContentView.swift       SwiftUI 控制面板
│   ├── HoloModel.swift         可观察的 app 状态、场景列表、语言列表
│   ├── HoloView.swift          Metal 视图、铰链与折痕区域追踪、手势
│   ├── HoloRenderer.swift      两遍渲染、眼睛位置平滑与预测
│   ├── HoloGeometry.swift      面板、布局、离轴投影、One Euro 滤波器
│   ├── HoloScene.swift         SceneKit 场景：相机、虚拟房间、灯光
│   ├── HoloPresets.swift       展示台场景（星球、太阳系、DNA……）与 USDZ 导入
│   ├── HoloDancer.swift        舞者的骨架与编舞
│   ├── HoloWorldScenes.swift   充满整个房间的场景（水族箱、雪景、烟花、弹跳球）
│   ├── HeadTracker.swift       相机采集与 Vision 眼部追踪
│   ├── MusicSynth.swift        步进音序合成器与七首曲谱
│   ├── MusicEngine.swift       AVAudioEngine 播放
│   └── *.xcstrings             String Catalog（8 种语言）
├── HoloFoldTests/            单元测试
├── Config/                   构建设置（xcconfig）
├── docs/                     文档
├── scripts/                  辅助脚本
└── project.yml               XcodeGen 工程描述
```

## 文档

详细文档为英文：

| 文档 | 内容 |
|---|---|
| [How it works](docs/how-it-works.md) | 几何关系、投影数学、头部追踪与延迟补偿。 |
| [Architecture](docs/architecture.md) | 代码如何组织，每一帧数据如何流动。 |
| [Adding a scene](docs/adding-a-scene.md) | 一步步编写新场景并为它配乐。 |
| [Localization](docs/localization.md) | 字符串如何翻译，如何新增语言。 |
| [Troubleshooting](docs/troubleshooting.md) | 构建、签名、追踪以及"3D 效果不明显"等问题。 |
| [Changelog](CHANGELOG.md) | 版本历史。 |

## 测试

```bash
xcodebuild test -project HoloFold.xcodeproj -scheme HoloFold -destination 'platform=iOS Simulator,name=iPhone Duo'
```

单元测试覆盖不需要屏幕就能验证的部分：投影几何（屏幕表面上的点投影回自身、两块面板在折痕处一致）、平滑滤波器、合成器（每首曲子都有声音、数值有效、不削波）以及打包的各语言资源。

Debug 版本支持以下启动参数，方便测试和截图：

| 参数 | 示例 |
|---|---|
| `-preset <名称>` | `-preset aquarium`（`dancer`、`aquarium`、`snow`、`fireworks`、`balls`、`solar`、`dna`、`planet`、`gyro`、`robot`） |
| `-stance <名称>` | `-stance handheld`（`auto`、`table`、`handheld`） |
| `-hideHUD YES` | 启动时隐藏控制面板。 |
| `-musicEnabled NO` | 启动时关闭音乐。 |
| `-appLanguage <代码>` | `-appLanguage ja` |

## 局限

- **它不是真正的全息，也不是双目立体显示。** 两只眼睛看到的是同一幅画面，纵深感只来自运动视差和透视。
- **同一时间只适合一个人看。** 画面只对被追踪的那双眼睛是正确的。
- **追踪需要光线和露出的脸。** 否则会退回手动控制。
- **距离是估算的**，依据是成年人平均瞳距 6.3 厘米。可用"距离系数"校准。
- **只在一种机型上测试过**（iPhone Duo，iOS 27.2）。欢迎反馈其他折叠设备上的情况。

## 隐私

相机画面只用来定位你的眼睛，全部在本机处理，不会录制、保存或发送到任何地方。App 不发起任何网络请求，也不含任何统计分析代码。

## 参与贡献

欢迎提交 bug 报告、新场景、翻译和修复。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 和[行为准则](CODE_OF_CONDUCT.md)。安全问题请见 [SECURITY.md](SECURITY.md)。

## 许可证

HoloFold 以 [MIT 许可证](LICENSE) 发布。

## 致谢

- Robert Kooima，[*Generalized Perspective Projection*](https://csc.lsu.edu/~kooima/articles/genperspective/)（2008）：每块面板使用的投影方法。
- Johnny Chung Lee 2007 年的 Wii 遥控器头部追踪演示：让"鱼缸式 VR"广为人知。
- Géry Casiez、Nicolas Roussel、Daniel Vogel，[*1€ Filter*](https://gery.casiez.net/1euro/)（CHI 2012）：眼睛位置的平滑算法。
