# Youtmd 1.1.6 · 2026-12-09

本轮修复截图、录屏与直播选框的独立置顶和可见性；自由选区复用 F1 的 HWND 识别，保留目标窗口真实宽高。GIF 只选择输出目录，连续导出自动加序号并保留旧文件。贴图双击复制成功后关闭当前窗口，失败保留重试。

## 验证

- 录屏与设置窗口最小化、隐藏、关闭隔离及无激活修复：101 项。
- 直播框系统置顶与生命周期：104 项。强制调用 Windows 最小化产生的系统激活请求与被测恢复逻辑分别计数，恢复逻辑仍要求零激活；旧基线亦可复现系统请求。
- 窗口句柄识别、单击选窗口与自由拖动：49 项；默认区域与小窗口真实尺寸：50 项。
- 贴图复制成功关闭、失败保留与临时截图流程：109 项；缩放、原始像素保留及双击释放：99 项；窗口隔离：169 项。
- GIF 真正解码、连续两次导出、已存在文件/目录避让及 96/144/192 DPI 七语实绘：291 项；原生编码、取消与原子输出：58 项；配置：12 项；七语文案与错误：224 项。
- 工具与设置 UI：76 项；直播流程：65 项；绘制原生可见性：52 项；真实主窗口上下文：3 项；原生可见性与窗口所有权：45 项。
- Windows x64 正式编译通过。测试仅使用合成图像、测试 MP4 和隔离配置，不采集用户桌面，不操作实际录制进程。

## 检查点与恢复范围

应用基线 `823a3bd5c4bba66ad15898c437fb701b5a1e2734`，日期标签 `checkpoint-2026-12-09-before-capture-frame-lifecycle` 已推送。发布前官网为 1.1.5：`/opt/youtmd/releases/20261209-1.1.5-f70478a/dist`，固定镜像 `caddy@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0`。

代码与线上恢复均保留截图、录像、GIF、共享文件、用户配置、历史下载、文章、图片、数据库与采集记录。本轮不执行数据回滚，也不终止用户正在运行的旧版本。

## 已发布身份与恢复命令

实际构建源码 `440a67fe0bf5636829806d634f315d2254744a2b`；清单和标签 `v1.1.6` 目标 `42f0c225a885d180b14300b70fd9d4228914b8b0`；官网内容 `661b6ea8c72bf2f415ffd13d8ee8c01e5c0d479b`。三资产实际字节和 SHA256 见 `release/manifest.json`，轻量包 12,117,497 字节，完整包 25,327,933 字节，模型 3,755,499 字节。

官网目录 `/opt/youtmd/releases/20261209-1.1.6-661b6ea/dist`，容器 `5841048f47f79f66eb24381529710c91167f0fa39b72bbc6e711704f12a180ad` 为 healthy，镜像保持前述固定摘要。116 项静态与 261 项浏览器检查通过，三个 ZIP 从可信 HTTPS 完整流重算 SHA256 一致；外部 TLS、HEAD、Range、重定向、清单、旧版本保留和 404 共 16 项通过，其它容器与历史文件未改变。

GitHub [v1.1.6](https://github.com/ohnobug/youtmd_tool/releases/tag/v1.1.6) 于北京时间 18:25:21 公开且为 latest，Release ID `475007795`，非草稿 / 预发布；[Windows 发布工作流 48280874697](https://github.com/ohnobug/youtmd_tool/actions/runs/48280874697) 成功。四附件均已上传后回读验证，三个 ZIP 的公开 digest、size 与官网清单逐项一致。

仅撤销本轮功能和版本代码的命令：`git revert --no-edit 440a67fe0bf5636829806d634f315d2254744a2b`。此命令不切换线上下载，不撤销其它任务代码或用户数据；重新发布回退版前需更新发行身份。线上恢复优先复用已验证的 1.1.5 包和发布前快照，先确认没有需要保留的后续发布，再执行：

```sh
cd /opt/youtmd
cp operations/20261209-before-1.1.6/site.env .env
cp operations/20261209-before-1.1.6/compose.yaml compose.yaml
cp operations/20261209-before-1.1.6/Caddyfile Caddyfile
docker compose up -d --wait
```

证据在官网仓库 `artifacts/live-verification-1.1.6.json`、`server-https-stream-1.1.6.json`、`github-1.1.6.json`，以及服务器 `operations/release-1.1.6.*`。隔离构建和测试日志保存在 `C:\Users\22815\.codex\worktrees\capture-frame-lifecycle\OffWorkCountdown\lib\frame-lifecycle`。
