# 妮挺萌哒 1.0.2 发布验证

2026-12-07，作者 ohnobug。源码在 `dev`，最终发布提交 `fdcceddb819a3a84111140adb78a46f11e997a68`、标签 `youtmd-v1.0.2-stable`，均已推送。不创建 GitHub Release，下载由官网提供。较早的 1.0.2 标签为发布准备快照，以 stable 和本报告校验值为准。

## 本版行为

- 简体中文、繁体中文、英语、俄语、西班牙语、日语和阿拉伯语原生界面；在帮助与关于选择，保存至统一 JSON，重启生效。外语品牌显示 YOUTMD。
- 修复托盘恢复空白和最小化弹回，保留页面及草稿；页面绘制暂停只作用于内容区。
- 关于页作者、GitHub、官网和反馈统一右对齐；阿拉伯语不再重复翻转动态布局，路径和网址保持原阅读顺序。
- 清除时钟位置编辑器面板默认绘制的内部名称 `ClockLayoutToolbar`，消除控件间隙露出的字母；百分比独立绘制并保持 DPI 间距。
- 修复 53% 等透明度下桌面时钟的黑色矩形：像素背景维持零 Alpha，透明度作用于预乘像素，不再通过全局窗口位图压平背景。位置、透明度和鼠标穿透设置保留。

工具栏内部标题检查先实际复现失败，清空后通过。透明度检查先确认文字栅格没有背景，再复现 HWND 错误重定向样式，修正后通过。窗口样式依据 [Microsoft 扩展窗口样式](https://learn.microsoft.com/en-us/windows/win32/winmsg/extended-window-styles) 和 [DirectComposition 窗口合成说明](https://learn.microsoft.com/en-us/archive/msdn-magazine/2014/june/windows-with-c-high-performance-window-layering-using-the-windows-composition-engine)。用户分别确认多余字母和黑底均消失。

## 验证

既有默认完整原生回归已通过；后续相关定向检查包括：窗口恢复 71、原生设置 155、七语言十页面三档 DPI、语言/配置/快捷键缓存 93、全局快捷键下拉 813、时钟工具栏 483、透明合成 13、桌面拖拽 112、时钟设计与像素 147、布局 81、配置菜单 79 项。

最终正式模式 EXE 编译通过。两包共 6179 项归档检查通过，涵盖组件/许可、精确 EXE 和 DLL、路径、中文 SHA 清单、无个人配置与媒体、无 FFmpeg；两包分别解压验证，含 OCR 包执行真实离线中文/数字推理。没有新增 Python 或浏览器运行依赖，OCR 沿用可选运行时。

自动检查使用隔离配置和离屏宿主，不向用户 Explorer 嵌入测试时钟、不替换系统光标、不截图真实桌面。用户原路径升级逐次核对 EXE，替换期间配置哈希保持一致。

## 最终产物

| 下载文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| [轻量版](https://youtmd.com/downloads/youtmd-tool-1.0.2-windows-x64.zip) | 12605384 | `4f2b679805b803a26d063b3cb67002729ba9a1c70236f72bb86c2dc74535b683` |
| [含 OCR 版](https://youtmd.com/downloads/youtmd-tool-1.0.2-windows-x64-ocr.zip) | 124652002 | `2706d2fbd1806ce4c773f8939d3d65d3f7bb6b60b750f5ad9842a1742f9bcdd6` |

主程序版本 1.0.2，SHA-256 `acf3539b743297d989a21a4dfa07d75cfe0ddfd68a41a30725ada0e987c14c52`。本地用户原路径也是同一最终 EXE。

## 上线

官网内容提交 `56847a877f0759470249d613cdf476237cb746fe`，记录提交 `dc19a04`，网站目录 `/opt/youtmd/releases/20261207-1.0.2-56847a8/dist`，独立 Caddy 容器 healthy、重启次数 0，镜像摘要保持 `sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0`。

网站 101 项静态检查与 261 项浏览器检查通过；外部验证两域 TLS、跳转、13 个资源、manifest、两新包 HEAD/Range 206 与四旧包 HEAD。服务器通过真实 HTTPS 完整读取两新包，字节数与 SHA 匹配；不将其描述为外部整包测速。旧版四包和六行聚合校验保留，其他三个服务容器未变。

## Git 基线与回退

发布准备前基线 `220331bcab88ef50f0011e73865f0a2e8c7f86db`，标签 `checkpoint-2026-12-07-before-1.0.2-release` 已推送；透明合成修改前另推送 `checkpoint-2026-12-07-before-clock-transparency`，指向 `e5b9023add61e8bd55e5bff29dc81fba55f3032e`。

只撤销发布准备和最后两项时钟修复，保留此前语言与窗口恢复改动：

```powershell
git revert --no-commit fdcceddb819a3a84111140adb78a46f11e997a68 e5b9023add61e8bd55e5bff29dc81fba55f3032e 534f46eb7271dd2d8d06e127dbfaf0761e46e158
git commit -m "revert: restore the pre-1.0.2 release checkpoint"
```

如需恢复至已发布的 1.0.1 源码，已核对以下固定范围八个提交均属于本任务且无合并提交：

```powershell
git revert --no-commit bbf14acf065b65294c527895a9636fc1dc3283bd..fdcceddb819a3a84111140adb78a46f11e997a68
git commit -m "revert: restore the 1.0.1 software source"
```

代码回退不修改个人 JSON、截图、录像、共享数据或服务器下载，也不替换正在运行的 EXE。线上优先复用已验证的 1.0.1 页面和下载，保留所有版本及 TLS 数据；精确恢复配置和命令见 [官网部署记录](https://github.com/ohnobug/youtmd_com/blob/dev/deploy/DEPLOYMENT.md)。执行前确认没有后续交叉修改需要保留。
