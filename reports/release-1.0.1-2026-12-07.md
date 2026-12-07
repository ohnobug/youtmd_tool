# 妮挺萌哒 1.0.1 发布验证

日期：2026-12-07。作者：ohnobug。软件源码使用 `dev` 分支；发布源码为 `bbf14acf065b65294c527895a9636fc1dc3283bd`，标签 `youtmd-v1.0.1`，两者已推送到 `git@github.com:ohnobug/youtmd_tool.git`。下载由官网提供，不创建 GitHub Release。

## 修复范围

- 截图使用进入框选时冻结的整屏图，固定画布更新变化区域；移动或缩放选区时暂时隐藏工具栏，松开恢复。
- 修复画笔光标及录像中的透明背景黑块；未结束当前截图编辑前，重复触发截图快捷键不创建新截图。
- 录像和截图列表共用的右键菜单增加“打开文件目录”，复用现有资源管理器定位文件操作。
- 共享网页独立检查当前目录变化，其他浏览器上传后自动更新；保留搜索、视图、滚动和聊天草稿，关闭聊天仍能同步。
- 录屏首次打开 640×360 可调区域，之后恢复独立的 `recording-frame` 配置；主动重新选框和取消仍可用，直播框配置不受影响。
- 设置页复制直播地址使用当前控制器的有效地址；当前已就绪会话的空状态快照不再清空它，明确停止、重启或失败后清除；复制显示成功或失败反馈。
- 更新 PE 版本、离线说明和打包校验；校验清单使用无 BOM 的 UTF-8 保留中文文件名。

## 验证

正式构建：`./build.ps1 -OutputName 妮挺萌哒 -SkipLiveDll`。此前已完整编译 DLL；最终默认回归使用独立输出 `./build.ps1 -OutputName ReleaseValidation101 -SkipLiveDll -Test`，退出码为 0。覆盖十个原生页面、96/144/192 DPI、截图、标注、快捷键、文件列表、录屏、直播、时钟、光标、配置与 HTTP 服务；没有启用 `-InteractiveEffects`。

新增录屏默认区域 48 项与直播设置复制 25 项检查均通过。列表操作既有 50 项、列表宿主 4 项和刷新 98 项检查通过。网页先复现接收方不刷新，再通过两个独立浏览器上下文上传验证，12 项新增检查与既有共享网页、聊天附件、聊天开关、移动端、扫码和聊天浏览器回归通过。

两个最终 ZIP 共 6169 项归档检查通过：必需组件、第三方许可、核心文件 SHA、中文校验条目、无个人配置/媒体、无未使用的 FFmpeg 插件。分别解压到工程 `lib/` 下的独立目录，包内 EXE 输出隔离预览；含 OCR 版使用包内 Python 与模型对合成中文/数字图片执行了真实离线推理。

原生回归、网页回归使用隔离配置、隐藏测试窗口和合成图，不截取用户真实桌面，不替换系统光标，不将测试时钟嵌入 Explorer，也不调用用户剪贴板。正常用户程序的启动与升级单独执行，不属于测试。

本地完整日志：`lib/capture-drag-performance/release-1.0.1-final-build.log`、`release-1.0.1-final-validation.log`、`release-1.0.1-archive-verification.log`、`share-auto-refresh-after.log`。这些测试产物不随 ZIP 分发。

## 最终产物

| 官网文件名 | 字节数 | SHA-256 |
| --- | ---: | --- |
| `youtmd-tool-1.0.1-windows-x64.zip` | 12067478 | `19901c217b211588ccef81d8c7712b3f70881ed33e8e310f08d6451019a2ed3b` |
| `youtmd-tool-1.0.1-windows-x64-ocr.zip` | 124114096 | `74764c9bef4df3a10bb9d43c50494ff746f4559b77a19a44785c0d3b75192b64` |

两包主程序版本均为 `1.0.1`、3995136 字节、SHA-256 `d1ad84af959340616759a1cfdb0f3b5d19848ff7d2142273d6bea93de994cf77`。轻量包解压 29399617 字节；含 OCR 包解压 310310164 字节。OCR 仍采用现有可选运行时，没有在此补丁更换引擎。

本地原便携安装目录 `Downloads/youtmd-tool-1.0.0-windows-x64` 已升级到同一最终 EXE。确认原程序未运行后更新 13 个有变化的文件，升级前后 3 个 `data` 文件哈希一致；保留媒体与其他文件，旧文件备份在 `lib/installed-app-backup/20261207-112215/`。新版已启动并保持响应。目录名称不代表 EXE 的实际版本。

## Git 基线及回退

本次发布准备前基线：`470ade3`，标签 `checkpoint-2026-12-07-before-1.0.1-release`，已推送。随后独立提交为：

1. `7773244e9b98eb9b15567a96fa2154cbde31b100`：共享网页跨浏览器列表同步。
2. `e32fb76a30d030c9f33a54407c387590f09a194e`：录屏默认区域及直播设置复制。
3. `bbf14acf065b65294c527895a9636fc1dc3283bd`：列表菜单、版本与发布文档/打包校验。

仅撤销这三个发布准备提交，恢复至发布准备基线：

```powershell
git revert --no-commit bbf14acf065b65294c527895a9636fc1dc3283bd e32fb76a30d030c9f33a54407c387590f09a194e 7773244e9b98eb9b15567a96fa2154cbde31b100
git commit -m "revert: restore the pre-1.0.1 release checkpoint"
```

如需撤销整个 1.0.1 软件补丁，已核对 `youtmd-v1.0.0` 到 `youtmd-v1.0.1` 之间均为本任务的截图性能、光标、会话防重入、上述发布修复及其验证记录，没有合并提交。固定范围命令如下；执行前仍应检查后续任务的交叉修改：

```powershell
git revert --no-commit 24a2f4df2bea280eda343c2a34780e6b42595175..bbf14acf065b65294c527895a9636fc1dc3283bd
git commit -m "revert: restore the 1.0.0 software source"
```

这些命令只回退仓库源码，不修改个人 JSON、截图、录像、聊天、上传文件或部署数据，也不会自动替换已发布的 ZIP 或用户正在运行的 EXE。官网恢复应使用已验证的 1.0.0 页面及下载，保留两版文件。

## 线上基线

发布前官网内容提交为 `a1db13e3844cd1c32882b13df20f8a9e7941b451`，目录 `/opt/youtmd/releases/20261204T1102-a1db13e/dist`，容器 `youtmd-official-web`，Caddy 镜像摘要 `sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0`。

独立网站仓库 `D:/ltools/youtmd_com` 的发布准备基线为 `72c455b`，已推送标签 `checkpoint-2026-12-07-before-1.0.1-site-release`；远端发布前快照位于 `/opt/youtmd/operations/20261207-before-1.0.1`。官网部署与恢复的精确记录以该仓库 `deploy/DEPLOYMENT.md` 为准；只更新官网容器和独立下载目录，不操作其他服务。

## 线上发布结果

官网已切换 1.0.1，页面源码提交 `56a9b5e7759b8ed88aad63b16adfa26a562e70a3`，发布记录提交 `06ce8dc263c56ec2e152fcd2faec033104847207`，网站 `dev` 已推送。当前目录为 `/opt/youtmd/releases/20261207-1.0.1-56a9b5e/dist`，镜像摘要与发布前一致，容器 healthy、重启次数 0。

网站静态检查 101 项及浏览器检查 261 项通过。外部验证双域受信任 TLS、首页/13 个静态资源、新版双包 HEAD 和 1 KiB Range 206、旧双包 HEAD，以及 `.cn` 对实际下载路径及查询参数的 308 保留跳转。`release.json`、两个版本的独立校验清单及聚合四行清单一致。服务器另经真实 Caddy HTTPS 完整流重新核对双新包字节数及 SHA；不声称做过 Windows 外网整包测速。

根任务从本机独立复核新版双包公开 HTTPS HEAD、精确 Content-Length、Accept-Ranges、聚合 SHA 清单、首页 1.0.1 下载链接和 `.cn` 下载路径跳转，均通过。其他三个容器 `video-library`、`meshcentral`、`v2fly-core` 的 ID、镜像、状态与启动时间保持不变。

只恢复已验证的旧官网 1.0.0，保留全部下载、TLS 和其他数据：

```sh
cd /opt/youtmd
cp operations/20261207-before-1.0.1/site.env .env
cp operations/20261207-before-1.0.1/compose.yaml compose.yaml
cp operations/20261207-before-1.0.1/Caddyfile Caddyfile
docker compose up -d --wait
```

网站仓库仅撤销本任务的两个独立提交：

```sh
git revert --no-edit 06ce8dc263c56ec2e152fcd2faec033104847207 56a9b5e7759b8ed88aad63b16adfa26a562e70a3
```

源码回退与线上恢复分开执行，操作前应确认后续发布没有需要保留的交叉变更。完整线上证据和恢复记录见网站仓库的 [部署记录](https://github.com/ohnobug/youtmd_com/blob/dev/deploy/DEPLOYMENT.md)。
