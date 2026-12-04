# V16 本地版本检查点与回退

## 妮挺萌哒 1.0.0 公开下载（2026-12-04）

软件代码、默认监听优先级、展开下拉滚动、删除确认和配置持久化修复由 `checkpoint-2026-12-04-youtmd-tool-1.0.0` 标记。仅撤销这一轮软件代码：

```powershell
git revert --no-edit checkpoint-2026-12-04-youtmd-tool-1.0.0
```

此命令保留用户配置、时钟、截图、录像及共享文件，不回滚独立官网仓库或服务器。软件版本按用户要求定为 1.0.0，官网下载包含轻量和完整 OCR 两款；不创建 GitHub Release。Docker 的镜像摘要、站点提交、下载校验和回退步骤记录在独立官网仓库 `deploy/` 文档中。

当前已发现并修复测试退出清理顺序造成的跨配置目录保存问题；构建测试另使用独立外层配置目录。修复不会把测试夹具作为用户布局恢复，真实配置的现场副本保留在本地 `lib/user-state-audit/`，不随软件包公开分发。

## dev 监听地址优先级（2026-12-04）

基线为 `7fe0498b84cf109cc3490abb44c267e83742f077`，本轮完成点由 `checkpoint-2026-12-04-dev-share-address-priority` 标记。仅撤销地址排序和新配置默认选择：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-share-address-priority
```

已保存的手动监听地址继续保留；回退代码不删除配置、共享文件或媒体文件，不影响独立官网源码仓库。本轮仍仅更新 dev 和本地测试包，公开发布版本不变。

## dev IM 紧凑排版与内嵌二维码（2026-12-04）

改版前基线 `073f5392e831ff2076919e7c10a8f41e447426be` 和标签 `checkpoint-2026-12-04-before-inline-share-layout` 已推送到 `ohnobug/youtmd_tool`。本轮完成点由 `checkpoint-2026-12-04-dev-inline-share-layout` 标记，提交号可通过 `git rev-parse checkpoint-2026-12-04-dev-inline-share-layout^{commit}` 查询。

仅撤销本轮 IM 页排版和内嵌二维码，保留无后缀共享地址及 OCR 修复：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-inline-share-layout
```

不回滚用户配置、共享文件、截图、录像或官网仓库。软件沿用现有便携数据和单 JSON 配置；不创建 Release、不部署官网，先前公开发布版本保持不变。

## dev 直接共享地址与识别结果窗口（2026-12-04）

改造前基线 `156bffc2a6d984e49a202f6021e7932d095f3985` 和标签 `checkpoint-2026-12-04-before-direct-share-root` 已先推送到 `ohnobug/youtmd_tool`。本轮完成点由 `checkpoint-2026-12-04-dev-direct-share-ocr` 标记，提交号可通过 `git rev-parse checkpoint-2026-12-04-dev-direct-share-ocr^{commit}` 查询。

仅撤销本轮无路径共享地址、监听地址布局和 OCR 结果窗口层级调整：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-direct-share-ocr
```

保留配置、共享文件、聊天附件、截图和录像。旧版路径模式的历史字段不再影响新版访问地址，配置仍使用同一 JSON；回退代码不会回滚用户数据或官网仓库。仅更新 dev 和本地 2.4.1-dev 测试包，不创建 Release、不部署域名，已有公开发布版本保持不变。

## dev 妮挺萌哒更名与官网入口（2026-12-04）

更名前基线为 `db87402b4875dd65946f02e0f06cd680d0bc7710`，已先推送标签 `checkpoint-2026-12-04-before-nitimengda-brand`。软件开发仓库迁移到 `git@github.com:ohnobug/youtmd_tool.git`，原远端保留为 `legacy`；官网源码独立存放在 `git@github.com:ohnobug/youtmd_com.git`。软件更名后的完成点由 `checkpoint-2026-12-04-dev-nitimengda` 标记，提交号可用 `git rev-parse checkpoint-2026-12-04-dev-nitimengda^{commit}` 查询。

仅撤销本轮软件品牌、官网链接与常用热键选项调整：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-nitimengda
```

此命令不回退独立官网仓库，不移动或清空用户配置、截图、录像及共享目录。软件内部配置目录、单实例标识和自启动注册项名称保留兼容，避免更名后丢失设置或重复启动。本地包仍为 2.4.1-dev；不创建 GitHub Release，不部署官网或修改域名，已发布版本保持不变。

## dev 固定路径、聊天附件与文件操作（2026-12-04）

改造前基线为 `0557d3108792be71a92558bb287f2b1926603f5e`，已先推送标签 `checkpoint-2026-12-04-before-editable-share-address`。本轮完成点由 `checkpoint-2026-12-04-dev-im-file-actions` 标记，提交号通过 `git rev-parse checkpoint-2026-12-04-dev-im-file-actions^{commit}` 查询；本地包版本 2.4.1-dev，不创建 GitHub Release，线上版本不变。

仅撤销这一轮代码和界面：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-im-file-actions
```

保留 `config.json`、便携 `data`、截图、录像、共享目录及聊天上传文件。代码回退不会撤销用户已经确认执行的文件回收操作，也不会清空回收站。上一轮完整包位于本地 `dist/v2.4.0-dev/`，验证结果在 `lib/root-integration/`。

## dev 办工具王整合（2026-12-04）

本轮从 `1060b26ac9409f25771d263ea04f3a919b2744a9` 开始。快捷键下拉与原生 IM 基础提交为 `49c302d`，继续截图/二维码改造前已推送标签 `checkpoint-2026-12-04-before-capture-qr-integration`。最终整合提交由 `checkpoint-2026-12-04-dev-im-capture-qr` 标记，其提交号可用 `git rev-parse checkpoint-2026-12-04-dev-im-capture-qr^{commit}` 查询。这里只更新 dev 和本地 2.4.0-dev 测试包，不创建 Release；线上发布版本不变。

仅撤销后续整合，保留快捷键下拉与 IM 基础：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-im-capture-qr
```

撤销本轮全部两笔任务提交、回到本轮开工前功能：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-im-capture-qr 49c302d
```

保留 `config.json`、便携 `data`、截图、录像、共享文件和迁移备份。开机启动是用户主动启用后写入当前 Windows 用户的 Run 项；代码回退不会替用户更改该系统设置，需要关闭时先在新版取消勾选并保存。程序文件回退使用前一份已验证完整包，并继续保留数据。当前生产 EXE/DLL 与 ZIP 的 SHA256 和专项验证汇总记录于本地 `lib/root-integration/`。

## dev 首开列宽与响应修复（2026-12-04）

基线提交为 `6bcfe1706a4c463566627fb1f2295fe9f8f62221`，改动前已推送标签 `checkpoint-2026-12-04-before-startup-layout-fix`。完成点用 `checkpoint-2026-12-04-dev-startup-layout-fix` 标记，不创建 Release，也不变更线上发布版本。

仅撤销本轮首开修复：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-startup-layout-fix
```

回退代码和程序文件时保留 `config.json`、便携 `data`、截图、录像及共享文件。相关首开失败证据、性能样本和验证结果在本地 `lib/first-open-layout/` 与 `lib/first-library-width/`。

## dev 截图、设置与时钟交互修复（2026-12-04）

本轮基线为 `70b60422ec808d973b140a3f7788869abfb9373d`，开工前已推送标签 `checkpoint-2026-12-04-before-capture-edit-mask`。时钟配置弹框扩展前再保存 `79e408b`，推送标签 `checkpoint-2026-12-04-before-clock-context-editor`。整合回归通过后、预绘制页面前，另推送 `checkpoint-2026-12-04-before-page-prewarm`。最终完成点由 `checkpoint-2026-12-04-dev-ux-fixes` 标记；只更新 `dev` 和本地测试包，不创建 GitHub Release，线上发布版本保持不变。

只撤销本轮交互修复，保留前一轮 SRS 后端：

```powershell
git revert --no-edit checkpoint-2026-12-04-dev-ux-fixes checkpoint-2026-12-04-before-page-prewarm 79e408b
```

该命令按逆序撤销三笔任务提交，不删除 `config.json`、便携 `data`、截图、录像、共享文件或迁移备份。旧主 EXE 与新包的 SHA256、测试汇总记录在本地 `lib/ux-integration/verification.txt`。替换程序前退出测试版本；运行文件回退优先使用上一份完整、已验证测试包，继续保留现有用户数据。

## dev SRS 直播后端替换

改造前基线为 `d0e72e5`，标签 `checkpoint-2026-12-03-before-srs` 已推送后才开始修改。完成点由 `checkpoint-2026-12-03-dev-srs` 标记。此次只更新 `dev` 与本地便携测试包，不创建 GitHub Release，原线上发布版本不变。

仅撤销 SRS、原生 RTMP、WHEP 接收及配套安装打包变更：

```powershell
git revert --no-edit checkpoint-2026-12-03-dev-srs
```

运行程序回退需同时替换主 EXE、`DesktopLive.dll`、`web`、`tools` 与匹配的直播运行组件，优先使用已验证的上一份完整测试包。不要删除 `data`、AppData 配置、截图、录像或接收文件。旧运行文件的校验值和本次正式 DLL 的校验值保存在本地 `lib/srs-migration/verification.txt`；SRS 测试 DLL 使用合成画面，不进入便携包。

## dev 直播控制与窗口收起修复

修复前基线为 `efa6e90a6b133023f3a6d1b923c9ba42371311f9`，已在 `dev` 和 `checkpoint-2026-12-03-dev-fullscreen-clock-layout` 推送。完成点标记为 `checkpoint-2026-12-03-dev-live-controls`，取消独立直播弹窗、统一标题栏矢量图标并修复收起到托盘；复制地址和停止操作保留在直播框与直播设置页。

仅撤销这次修复：

```powershell
git revert --no-edit checkpoint-2026-12-03-dev-live-controls
```

未更新线上 Release。回退前退出测试程序，保留用户配置与媒体文件；详细构建版本和校验记录于本地 `lib/live-popup-fix/verification.txt`。

## dev 全屏时钟布局与尺寸调节

本轮开发在 `dev` 分支进行。大改前基线提交为 `8470f7a1ebcdf26413c0b4a6a48097db6e8e9c72`，标签 `checkpoint-2026-12-03-before-fullscreen-clock-editor` 已推送后才开始改造。完成点使用 `checkpoint-2026-12-03-dev-fullscreen-clock-layout` 标记；未创建 GitHub Release，也未替换线上发布版本。

只撤销本轮全屏布局、四角尺寸调节及随附交互修正：

```powershell
git revert --no-edit checkpoint-2026-12-03-dev-fullscreen-clock-layout
```

共享网页改版另有独立提交 `4a1cb71cdcb176c85e3e081697afba981e0ee185`。仅回退共享网页时使用：

```powershell
git revert --no-edit 4a1cb71cdcb176c85e3e081697afba981e0ee185
```

回退代码前退出测试程序，保留 `config.json`、便携 `data`、截图、录像和接收文件。时钟缩放只在保存布局时更新；代码回退不删除已保存的数据。当前使用的旧测试 EXE 和本轮新版的 SHA256 记录于本地 `lib/feedback-integration/verification.txt`；原发布版本保持不变。

## 单文件配置改造

基线为 `a2eb1438`，已推送标签 `checkpoint-2026-12-03-before-single-json-config`。本地完成点由 `checkpoint-2026-12-03-after-single-json-local` 标记：

```powershell
git revert --no-edit checkpoint-2026-12-03-after-single-json-local
```

该命令只回退本次代码和说明，不删除 `config.json`、图片、录像或共享接收文件。旧版不读取统一格式；迁移前原件保留在配置目录的 `legacy-config-*` 备份中。需要恢复旧配置时由用户明确决定，不自动覆盖新版本保存的数据。

## 本次设计还原修正

大改前基线为 `cfcc506`，标签 `checkpoint-2026-12-03-before-v16-design-parity` 已推送。完成后的独立本地提交由 `checkpoint-2026-12-03-after-v16-parity-local` 标记，不创建 Release。

只撤销本次界面、素材及交互修正：

```powershell
git revert --no-edit checkpoint-2026-12-03-after-v16-parity-local
```

回退前退出程序。用户截图、录像、共享接收文件及配置不在回退范围内。光标素材的热点已重新校正；退回旧素材后，如点击触点不匹配，可在旧版光标页重新选择主题并保存。

## 前一次原生功能迁移

开发前基线：`cc8df2a`。标签 `checkpoint-2026-12-03-before-v16-native` 已推送，创建后才开始本轮大改。

本轮源码、素材、测试与说明为独立功能提交；完成后用本地标签 `checkpoint-2026-12-03-after-v16-native-local` 精确标记。该检查点不代表发布，未创建 GitHub Release。

只撤销本轮 V16 代码和附带素材：

```powershell
git revert --no-edit checkpoint-2026-12-03-after-v16-native-local
```

此命令不会回退其他任务的提交，不删除用户截图、录像、共享接收文件、便携 `data` 或 AppData 配置。更换运行程序前先从托盘退出，再使用已验证的旧版或从基线重新构建；保留用户数据目录。

本轮没有线上发布变更，原有发布版本未被替换。便携测试包、校验值和测试日志位于本项目忽略目录 `dist/v2.2.0-v16-local/`、`lib/`。
