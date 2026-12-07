# IQOS 界面复刻版 — iOS 自签 IPA

把 IQOS Connect 5.77.10 安卓安装包里的界面资源逆向出来，1:1 重建成 iOS App，
用 GitHub Actions 云编译出无签名 IPA，在 Windows 侧用 Sideloadly / 爱思助手 +
自己的 Apple ID 重签安装。**界面文案为简体中文。**

## 复刻了什么

资源来自 `com.pmi.store.PMIAPPM06356`（IQOS Connect 5.77.10）的 base APK：

| 逆向对象 | 落地为 | 说明 |
| --- | --- | --- |
| `assets/appfonts/*.ttf` | `www/assets/fonts/` | 官方 IQOS 字体（Regular / Light / Bold） |
| `resources.arsc` 颜色表 | `style.css` 变量 | charcoal `#34303D` · turquoise `#01D3D2` · paper `#FFFDFB` |
| 设备渲染图（代号 CORTEZ） | `www/assets/img/` | 一体机 / 烟杆 / 充电盒，白底已转透明 |
| `copytext.json` | `www/index.html` | 全站文案，统一译为简体中文 |
| 底部导航图标 | `www/assets/img/nav_*` | 首页 / 设备 / 使用 / 更多 |

页面：启动页、语言选择、年龄确认、欢迎页、首页、设备、使用情况、更多。

**无账号体系**：原版的登录/注册被移除，不内置邮箱密码，欢迎页点「开始使用」
直接进入主界面。

## 目录

```
IQOSReplica/App.swift              WKWebView 外壳（加载 bundle 内 www/）
IQOSReplica/Info.plist             CFBundleDisplayName = IQOS，语言声明 zh_CN
IQOSReplica/www/index.html         全部页面结构与文案
IQOSReplica/www/style.css          品牌设计令牌 + 版式（含中文兜底字体栈）
IQOSReplica/www/app.js             路由、底部导航、图表、弹层
IQOSReplica/www/assets/            字体 / 图片
tools/verify.js                    界面完整性门禁（CI 的 verify job 也跑这个）
```

## 本地校验

```bash
node --check IQOSReplica/www/app.js
node tools/verify.js        # 约 40 项检查，应输出 ALL CHECKS PASSED
```

`verify.js` 会拦住：缺文件、缺字体、图片引用悬空、页面缺失、品牌色丢失、
导航未接线、中文文案回退成英文。

## 云编译

推到 `replica-ios` 分支即触发：

1. `verify`（ubuntu）：`node --check` + 界面完整性门禁
2. `build`（macos-15）：`xcodebuild -scheme "IQOS Replica"` → 校验 `.app/www`
   内的 index.html / app.js / style.css / 字体 / 图片 → 打包 IPA
3. Release `replica-latest` 附 `IQOS-Replica.ipa`，不触碰旧的 `ipa-latest`

下载附件必须带 `Accept: application/octet-stream`，否则拿到的是 1.6 KB 的 JSON 元数据。

## 限制

iOS 沙盒无法访问 USB HID，设备也不会进入 BLE 广播，所以本包**不含**实时采集，
设备页的电量、抽吸口数等为离线展示的样例数据。
真机帧采集在 Windows 侧用 `iqos_hid_probe.py` 完成。
