# Youtmd 1.1.5 发布核验 · 2026-12-09

官网已发布 1.1.5。主程序、原生直播 DLL、观看网页和原生 OCR 组件作为完整便携包分发。APP 使用横向图片标识，托盘使用圆角非字母图形；广告语“桌面小事，顺手搞定”只在官网展示。

## 身份与资产

- 实际构建源码：`45d4c7d9d42a8d174f8210b9321849a07fb51e8a`。
- 清单与版本标签目标：`fe88ee9ee574019b3d3f7f6fd6c3452686255716`，标签 `v1.1.5`。
- 官网内容：`f70478ad4d698c5e3da88dc9f9b9c3cc24a6917c`。
- 独立构建目录：`C:\Users\22815\.codex\worktrees\release-youtmd114\OffWorkCountdown`，分支 `release/1.1.5`；已快进整合到 dev。
- 图形与原创字样由 image-gen 生成，来源与派生规则见 `assets/brand/README.md`。LOGO 不使用安装字体排版；PNG 嵌入 EXE，托盘 ICO 从生成的图形编码九种实际尺寸。

| 资产 | 字节 | SHA256 |
| --- | ---: | --- |
| `youtmd-tool-1.1.5-windows-x64.zip` | 12111082 | `967d3114fdf6167c161401d1b65f581fbb07623e83527557eafbe8b4dd821ea0` |
| `youtmd-tool-1.1.5-windows-x64-ocr.zip` | 25321512 | `5d80120c7aca2ce107d8413d9c1eec43f4598bfd059278ebd8d9d0f943afbb53` |
| `ocr-int8-models-1.1.5.zip` | 3755499 | `43b51136236960f7a2da59f3cc93bab3d61916b48bb62daed418641ed5296857` |

## 验证

本版图片资源、配置保留与 96/144/192 DPI 实绘 382 项；托盘图标尺寸与 alpha 合成 148 项；语言目录 109 项；共享原生目录、权限与 QR 交互 183 项通过。两款压缩包通过离线组件契约、包内 SHA、UPX 完整性及安装组件校验。网页 116 项静态和 261 项真实浏览器检查通过。

1.1.4 基线已验证 Canvas 单元 11 项、控制与文件协议、真实 WebSocket Ping/Pong 保活和真实媒体链路；IM 超过原 100 MB 上限的普通文件与聊天附件已通过完整字节校验和实时进度测试。1.1.5 保留这些代码。本轮修正了多语言 UI 测试的选择范围：只对实际“关于”联系链接断言右对齐，不再误检可点击的直播权限标签；基线七语界面检查 5526 项通过。

官网三包已从可信 HTTPS 完整流重算 SHA，均与清单一致。用户电脑另验 manifest 与首页完整匹配、双域 TLS 和重定向、三资产 HEAD 精确长度、Range 206、独立校验表、旧 1.1.4 下载及缺失文件 404，共 16 项通过。证据在官网仓库 `artifacts/live-verification-1.1.5.json` 及服务器 `operations/release-1.1.5.*`。

GitHub [v1.1.5](https://github.com/ohnobug/youtmd_tool/releases/tag/v1.1.5) 已于北京时间 2026-12-09 17:47:03 公开，是 latest，非草稿、非预发布。[Windows 发布工作流 48274254450](https://github.com/ohnobug/youtmd_tool/actions/runs/48274254450) 成功。公开 Release API 的三个 ZIP size / SHA256 digest 与上述表逐项一致，另有 `SHA256SUMS.txt`，共四附件。

另一台电脑先前的画面冻结尚未完全复现，本版不声明已根治所有冻结问题。

## 检查点和恢复

发布前应用检查点 `checkpoint-2026-12-09-before-1.1.5-logo-fix` 指向已发布 1.1.4 的 `cf5afde78aefbd74109af86f9f8c6e5c4fbdb900`；网站同名检查点指向 `9f21f7608893f478ac73b868e2ac53a3a94d04c4`，均已推送。

仅回退 image-gen 标识资源与对应绘制逻辑的代码命令：

```sh
git revert --no-edit 45d4c7d9d42a8d174f8210b9321849a07fb51e8a
```

此命令不切换线上版本；线上恢复优先复用已验证的 1.1.4 包及官网快照，先核对没有后续任务发布需要保留。所有历史下载、TLS、配置、截图、录像、共享文件、文章、图片、数据库及采集记录保留，不执行数据回滚。

官网恢复前一版的精确命令：

```sh
cd /opt/youtmd
cp operations/20261209-before-1.1.5/site.env .env
cp operations/20261209-before-1.1.5/compose.yaml compose.yaml
cp operations/20261209-before-1.1.5/Caddyfile Caddyfile
docker compose up -d --wait
```

前一版站点 `/opt/youtmd/releases/20261209-1.1.4-9f21f76/dist`；固定镜像 `caddy@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0`。
