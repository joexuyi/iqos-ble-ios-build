# IQOS 界面复刻版 — iOS 自签 IPA（真实蓝牙读数）

把 IQOS Connect 5.77.10 安卓安装包里的界面资源逆向出来，1:1 重建成 iOS App，
界面文案为简体中文。**页面上的电量、抽吸次数等数据不是写死的，而是通过
CoreBluetooth 连接真机后自动读取。**

## 数据链路

iOS WebKit 不支持 Web Bluetooth，所以蓝牙走原生层，读到的数据再桥接给网页层：

```
IQOS 设备
   │ BLE notify
   ▼
Bluetooth.swift (CoreBluetooth)  ── 解析 SCP 帧 ──┐
   │ window.__IQOS.recv(state)                    │
   ▼                                              │
WKWebView (www/app.js)  ── 渲染真实数值            │
   │ window.webkit.messageHandlers.iqos          │
   └──────────► scan / connect / refresh ─────────┘
```

### 逆向得到的协议参数

| 项 | 值 | 来源 |
| --- | --- | --- |
| 主服务 | `daebb240-b041-11e4-9e45-0002a5d5c51b` | `classes4.dex` |
| SCP 控制特征 | `e16c6e20-b041-11e4-a4c3-0002a5d5c51b` | `classes4.dex` |
| 电量特征 | `f8a54120-b041-11e4-9be7-0002a5d5c51b` | `classes4.dex` |
| 帧格式 | `[net0][net1][h0][h1][payload][crc8]` | `libiqos-core-multiplatform.so @0x1a568` |
| 头字节 | `h0 = flags\|E<<2\|cmd&3`，`h1 = cmd>>2` | 同上 |
| 载荷长度档 | `E=0/1/2/3 → 0/4/14/24` 字节 | 同上 |
| 校验 | CRC-8 poly `0x07`，init `0x00` | 同上 |

### 只读命令（启动即发一轮）

| 命令 | 用途 | 解析 |
| --- | --- | --- |
| `0x84` | 寿命 / 统计 | u32 累计 + 4 × u16（parser `0x15d20`） |
| `0x83` | 电量回包 | `p[0]` 百分比 0–100（parser `0x19f5c`） |
| `0x94` | 设备信息 | ASCII 段中提取固件号 / 序列号 |
| `0x8E` `0x87` | 亮度档位 | 单字节 0–100（parser `0x16890`） |
| `0x89` | FlexPuff 开关 | 子命令 0x03 |
| `0x93` | 自动启动 / 智能手势 | 子命令 0x01 / 0x04 |
| `0x86` | 使用数据分块流 | 原始记录，每日明细待解析 |

**不写入任何设置类命令**（锁定 `0x10`、强度 `0x8E` 写、蜂鸣等一律不发送），
避免误改设备状态。

## 页面

启动页、语言选择、年龄确认、欢迎页、首页、设备、使用情况、更多。
无账号体系，欢迎页点「开始使用」直接进主界面。

未收到设备上报时，所有数值显示 `—`，不填充任何示例数字。

## 目录

```
IQOSReplica/App.swift              WKWebView 外壳 + 原生桥（消息处理器 iqos）
IQOSReplica/Bluetooth.swift        CoreBluetooth + SCP 编解码 + 状态推送
IQOSReplica/Info.plist             蓝牙用途说明、CFBundleDisplayName=IQOS
IQOSReplica/www/index.html         全部页面结构
IQOSReplica/www/style.css          品牌令牌 + 版式（含中文兜底字体栈）
IQOSReplica/www/app.js             路由 + window.__IQOS 数据绑定
tools/verify.js                    构建前门禁
```

## 本地校验

```bash
node --check IQOSReplica/www/app.js
node tools/verify.js        # 约 48 项，应输出 ALL CHECKS PASSED
```

门禁会拦住：缺文件、缺字体、图片引用悬空、页面缺失、品牌色丢失、导航未接线、
中文回退英文、**写死的示例数字回流**、原生桥任一端断开。

## 云编译

推到 `replica-ios` 分支即触发，Release `replica-latest` 产出 `IQOS-Replica.ipa`。

## 使用前提

- 设备已开机、在手机蓝牙范围内；
- **官方 IQOS App 不要同时连着该设备**，BLE 单连接会被抢占；
- 首次启动会弹系统蓝牙授权，需允许；
- 若自动连接失败，进「设备」页手动从扫描列表里点选。
