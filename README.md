# IQOS Replica — iOS 自签 IPA

把本项目产出的**逆向解码内核**封装成 iOS App，用 GitHub Actions 云编译出无签名 IPA，
在 Windows 侧用 Sideloadly / 爱思助手 + 自己的 Apple ID 重签安装。

## 打包的是什么

来自同一任务的 Android 复刻工程（`C:/iqosbuild/replica/src/com/iqos/replica/`）：

| 源文件 | 移植为 | 内容 |
| --- | --- | --- |
| `ScpProtocol.java` | `scpDecode()` | 2 字节网络头 + 应用帧，CRC-8 poly 0x07 |
| `CmdSchema.java` | `decodeSchemaFrame()` | 94 条响应 schema（21 payload / 64 header-only / 9 unresolved） |
| `UsbCapture.java` | `decodeUsbReport()` | ILUMA i ONE 真机 14 帧，逐帧 CRC 校验 |
| `DeviceState.java` | `applyFrame()` | 实时状态摘要 |

字段名在原生库里被 R8 混淆，**未恢复**，界面只显示 `f@偏移:宽度` 与小端无符号值。

## 目录

```
IQOSReplica/App.swift          WKWebView 外壳（加载 bundle 内 www/）
IQOSReplica/Info.plist
IQOSReplica/www/index.html     三页 UI：HOME / DIAG / NOTES
IQOSReplica/www/app.js         解码内核（SCP + schema + USB HID）
IQOSReplica/www/data.js        94 条 schema，由 gen_ios_data.py 生成
IQOSReplica/www/style.css
gen_ios_data.py                cmdmap_final.csv -> data.js
tools/selftest.js              离线回归（CI 的 verify job 也跑这个）
```

## 本地校验

```bash
python gen_ios_data.py     # 需要 cmdmap_final.csv
node tools/selftest.js     # 12 项检查，应输出 ALL CHECKS PASSED
```

## 云编译

推送到 GitHub 后自动触发（`push` 到 main 或手动 `workflow_dispatch`）：

1. `verify`（ubuntu）：`node --check` + 解码回归
2. `build`（macos-15）：`xcodebuild -scheme "IQOS Replica"` → 校验 `.app/www` 内三个文件 → 打包 IPA
3. Release `ipa-latest` 附 `IQOS-Replica.ipa`

下载附件必须带 `Accept: application/octet-stream`，否则拿到的是 1.6 KB 的 JSON 元数据。

## 限制

iOS 沙盒无法访问 USB HID，设备也不会进入 BLE 广播，所以本包**不含**实时采集。
实时采集在 Windows 侧 `iqos_hid_probe.py` 完成，抓到的帧直接贴进 DIAG 解码。
