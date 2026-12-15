# GBoy iOS — GBA 模拟器移植版

把 GBoy（基于 My Boy / VBA-M 内核的 GBA 模拟器）移植到 iOS 的工程。

## 为什么是"重建"而不是"直接转 IPA"

GBoy 的 Android 包里，模拟器内核是闭源 ARM ELF（`libgba.so`，JNI 符号 `Java_com_fastemulator_gba_Console_*`），没有 C/C++ 源码；Android 的 DEX 跑在 ART 上、依赖 Android Framework。iOS 用 Mach-O + UIKit，既没有 JNI 也没有 ELF 加载器，所以闭源内核和 Java 界面都无法直接搬过去。

这个项目走的是工程上唯一成立的"移植"路径：**用与 GBoy 同源的开源 GBA 内核（VBA-M 系的 mGBA）+ 原生 iOS 前端（SwiftUI + Metal），重建出功能等价、可自签安装的 GBoy。** 内核算法同源，游戏兼容性一致（含《光明之魂2》AU2J）。

## 构建

GitHub Actions `macos-15` runner 自动完成：

1. clone 上游 SwiftUI/Metal 模拟器前端
2. rebrand 为 GBoy（bundle id、显示名、产物名）
3. 只保留 mGBA（GBA）内核，去掉 GB/GBC/NES/街机内核以缩小体积
4. `CODE_SIGNING_ALLOWED=NO` 编译，打包成 unsigned IPA
5. 发布到本仓库 Release（tag `ipa-latest`）

## 安装

下载 Release 里的 `GBoy-iOS-unsigned.ipa`，用 Sideloadly / AltStore / 爱思助手以你自己的 Apple ID 自签安装。免费 Apple ID 签名 7 天过期，到期重签即可。

安装后用 App 内的 `+` 或文件 App 导入你自己的 GBA ROM（如《光明之魂2》）。**本仓库与 IPA 均不含任何 ROM。**

## 许可

- 前端：MIT（上游 MiniRetro）
- 内核：mGBA (MPL-2.0)
- 仅供个人自签使用。
