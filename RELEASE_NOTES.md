# 妮挺萌哒 1.1.1 · 2026-12-08

- 修复部分调用路径中直播工具栏宽度变为零，按直播快捷键后看不到框的问题。
- 直播描框持续置顶，不随设置窗口最小化或失去焦点而收起；隐藏顶部工具栏时保留描框。
- 修复绘制模式在外部窗口获得焦点时不能立即显示画板和绘图工具的问题。
- 绘图时按 Esc 仅退出绘图，保留已有内容与直播描框，不停止直播。
- 空桌面图像或零尺寸选区不再继续截图；窗口句柄重建后恢复已保存的全局热键注册。
- 空白设置字段不再自动填入内部控件名；保留已有访问密钥、时钟、路径与其他个人配置。

# 妮挺萌哒 1.1.0 · 2026-12-08

- 保存语言后整套原生界面立即切换，包括已缓存页面、菜单和标题，无需重启；运行中的服务与个人配置保留。

- 直播与 IM 共享增加访问密钥编辑、随机生成和 JSON 持久化；IM 二维码同步已应用地址。直播网络接口可选，运行中即时换链接；密钥修改供下次开播生效。
- 直播工具栏支持自动隐藏和顶部边缘唤出，开始／停止与关闭居中、复制地址靠右；修复 Windows 剪贴板静默失败被误报成功。

- OCR 改为原生 C++ DLL 与 ONNX Runtime，不再附带 Python、pip、NumPy、Pillow 或完整 OpenCV。支持直接在原图中选字和复制，保持原图像素。
- PP-OCRv4 三个模型采用逐通道 INT8 权重量化，权重约 15.4 → 4.3 MiB；激活与主要计算仍为 FP32。28 组合成中英文测试累计字符错误 59 → 58，不代表全部真实场景均无精度变化。
- 主程序和支持的组件使用 UPX 压缩；保留启用 CFG 的微软 DLL，不强制移除控制流保护。
- 直播网页增加鼠标、键盘、滚轮与中文输入。需在本机设置开启“允许网页控制”，默认关闭，同时只允许一个观看端控制。关闭权限、停止直播、失焦或断线会释放按住的键和按钮。
- 直播网页、WHEP 代理及 WebSocket 由 Free Pascal 原生服务提供，不再需要 lighttpd，SRS 继续负责 WebRTC 分发。
- 官网与 GitHub Releases 同步提供轻量包、完整离线包、模型组件和 SHA256。升级保留 `data`、截图、录像及用户文件。

# 妮挺萌哒 1.0.2 · 2026-12-07

- 修复设置窗口最小化、托盘恢复后文字和图片空白的问题；页面重绘只暂停内容区，不再移除顶层窗口的任务栏状态。
- 最小化保留任务栏按钮，关闭设置窗口后继续在托盘运行，恢复时保留当前页面和草稿。
- 新增七种原生界面语言，默认跟随系统，在帮助与关于中选择、保存后重启生效，保存到统一 JSON。
- 外语界面的品牌文字统一为 YOUTMD，中文保持妮挺萌哒；保留现有路径、文件、自定义文字和快捷键配置。
- 阿拉伯语只改变文字阅读方向，避免对动态控件坐标重复翻转；关于页面右侧链接与作者统一右对齐。
- 修复桌面位置调整工具栏误将内部控件名当作标题绘制的问题，清除百分比旁露出的字母；百分比独立原生绘制，显示器选择、缩放值和操作按钮统一间距与 DPI。
- 修复半透明桌面时钟出现黑色矩形背景：桌面窗口使用透明合成，透明度直接作用于文字和表盘的像素，保持现有透明度、位置和鼠标穿透设置。

# 妮挺萌哒 1.0.1 · 2026-12-07

- 截图选区拖动改为固定画布统一绘制，复用进入截图时的整屏图，只更新发生变化的区域，减少窗口分别更新造成的抖动。
- 拖动或缩放选区时隐藏工具栏，松开后重新定位并显示；标注、撤销、缩放和多显示器坐标继续可用。
- 修复画笔光标的透明背景变成黑块，并同步修复录像中捕获到的黑块；保留笔尖热点和高 DPI 抗锯齿。
- 当前截图编辑结束前，重复触发截图快捷键不会再创建新截图。复制、关闭、取消或确认贴图后可继续；保存和识别期间仍保持当前编辑会话。
- 便携包内的校验文件正确保留中文文件名，打包时核对 EXE 内的版本号。
- 录像和截图列表的右键菜单增加“打开文件目录”，打开资源管理器并选中对应文件。
- 共享网页自动检查当前目录的变化，对方上传后无需手动刷新；保留搜索、视图、滚动位置和聊天草稿，关闭聊天也可同步。
- 录屏首次打开默认 640×360 的可调区域，以后恢复上次位置和尺寸；仍可主动重新框选，录屏和直播的区域配置相互独立。
- 修复设置页直播地址复制：保留当前直播会话已就绪的有效地址，复制成功或失败会在设置页明确显示；停止直播后不复用旧地址。
- 提供官网轻量版和含 OCR 完整版两款便携 ZIP。升级时保留原目录的 `data`、`screenshots`、`recordings` 及其他个人文件；也可解压到新目录后迁移这些目录。

官网：[https://youtmd.com](https://youtmd.com) · [轻量版](https://youtmd.com/downloads/youtmd-tool-1.0.1-windows-x64.zip) · [含 OCR 版](https://youtmd.com/downloads/youtmd-tool-1.0.1-windows-x64-ocr.zip)。1.0.0 下载保持可用，不创建 GitHub Release。

# 妮挺萌哒 1.0.0 · 2026-12-04

软件通过官网提供公开下载，**不创建 GitHub Release**。作者 ohnobug · [https://github.com/ohnobug/youtmd_tool](https://github.com/ohnobug/youtmd_tool) · 项目自有源码 MIT。

- 官网下载：[轻量版](https://youtmd.com/downloads/youtmd-tool-1.0.0-windows-x64.zip)、[含 OCR 版](https://youtmd.com/downloads/youtmd-tool-1.0.0-windows-x64-ocr.zip)、[SHA256 校验](https://youtmd.com/downloads/SHA256SUMS.txt)。轻量版 OCR 按需安装。
- 产品更名为“妮挺萌哒”，官网 [https://youtmd.com](https://youtmd.com)，项目迁至 [https://github.com/ohnobug/youtmd_tool](https://github.com/ohnobug/youtmd_tool)；原有配置和浏览器偏好继续兼容。
- 原生 IM 页地址操作只保留“复制”，Enter 或复制均可提交；二维码说明上移并保留完整扫描白边。
- 原生 IM 页改为两张紧凑卡片，目录与端口同排，上传／聊天开关对齐；服务状态直接显示二维码，点击可放大，未提交草稿不改变二维码。
- IM 共享地址改为直接的 http://本机IP:端口/，取消随机／固定路径和额外访问后缀。完整地址始终可编辑，在地址框按 Enter 或点击“复制”后生效；未开启时显示预览，开启后可访问。
- 监听地址移至“服务状态”，访问地址在停止后继续保留，复制与扫码使用同一地址。
- 新监听配置按 192.168、172.16–31、10、其他合法 IPv4、全部网卡、回环的顺序选择地址，保留已保存的手动设置。
- 快捷键预设移除 F13–F24，保留普通键盘选项和组合键；各功能页与快捷键页同步。
- 修复提取文本窗口被截图编辑层遮挡：结果保持在前面，用户关闭或最小化后不自动弹回，后台完成不抢焦点。
- 新增“开启聊天”来源端开关，关闭时网页隐藏聊天、文件区满宽；不影响浏览下载和允许的普通上传。启用时右栏支持收起／展开及浏览器偏好记忆，新消息不强制展开，手机保留聊天入口与标签切换。
- 共享网页移除重复介绍区，上传入口、权限状态和扫码集中到唯一顶栏。页面铺满可用视口，文件／聊天独立滚动；手机可切换两区，主要触控目标至少 44 像素。
- 文件夹单击进入，支持 Enter 与右键打开；面包屑显示当前路径。普通文件和文件夹使用小图标，保留图片缩略图；去掉文件夹大小横杠及重复“打开”按钮。
- 聊天支持真实文件附件：选择或拖入、进度、明确重试、文件名／大小／下载；遵守允许上传、100 MB 和不覆盖规则。关闭上传中断未完成发送，重新开启不自动重传；文字聊天和已有下载继续。
- 网页扫码生成当前目录二维码；应用 IM 页扫码生成共享首页二维码。本机生成，无外部二维码服务，其他设备需在同一局域网。
- 截图与录像列表增加右键打开／删除／Windows 属性及行末删除。删除确认后安全移入回收站并更新索引；取消或失败保留文件，不回退永久删除。
- 同步中英文操作说明、离线 HTML、启动页及合成截图；OCR 继续使用现有可选的本地运行时。

以下保留较早开发记录，操作以当前使用说明为准。

# 办工具王 2.4.0-dev · 2026-12-04

当前仅在 `dev` 分支和本地测试包更新，**未发布 Release**。Windows 主程序更名为 **`办工具王.exe`**；仓库地址仍为 [https://github.com/ohnobug/OffWorkCountdown](https://github.com/ohnobug/OffWorkCountdown)，作者 ohnobug，项目自有源码继续采用 MIT。

- 全局六项快捷键改为下拉选择，包含停用选项；集中页与功能页同步，同功能开始／停止可共用一个键。
- 文件共享升级为 **IM文件共享**：网页文件浏览、预览、下载和局域网聊天并列，默认随机访客编号，可修改昵称并在浏览器记住；消息仅保留当前服务会话最近 200 条。
- 上传由“允许上传”控制，可运行中开关；新增随机／固定访问路径切换。固定路径不代表固定 IP，服务重新启动会清空聊天会话并更新发送校验。
- F1 可悬停单击选窗或拖框；红边八点调整范围，临时移动选框会从冻结桌面新位置重裁内容。点击选区外或“贴到屏幕”后固定，此后拖动整张图片；双击临时选区复制关闭，双击已固定贴图复制保留。
- 新增主动触发的离线二维码识别，结果可复制，网页链接需用户手动打开；文字识别仍需主动点击。
- 时钟布局调整只处理已启用实例；布局编辑和真实桌面右键菜单可将时钟移动到其他显示器。
- 原生小图标使用预乘透明度降采样和目标尺寸缓存，改善 16／17 像素及高 DPI 边缘。首开先显示当前页，其他页面在后台分批准备。
- 托盘图标改为九档尺寸的 32 位透明图标，并直接加载系统所需小尺寸，改善边缘锯齿。
- 截图周边遮罩取消默认黑底擦除，移动时同步更新；自动历史在最终复制、贴图或另存时保存最终选区，取消不留未完成记录。
- 关于页增加默认关闭的开机启动设置，保存后在当前 Windows 用户登录时后台启动，无需管理员权限；移动便携目录后打开设置并保存，以更新启动路径。
- 同步中英文说明、离线 HTML 和启动页；关于页保留作者、完整项目地址和反馈入口。

以下为较早版本记录，按键和界面操作以当前使用说明为准。

# Windows dev 首开修复 · 2026-12-04

- 修正首次直接打开录像列表时列宽挤在左侧的问题：按 Win32 最终可用宽度排版，保持截图四列、录像五列。
- 当前页先显示，其余页空闲时分批准备；复用页面、控件和图片缓存，移除生产路径中绘完即丢弃的全页预绘制，减轻首次打开阻塞。

本轮仅更新 `dev` 和本地测试包，未发布 Release。

# Windows dev 交互修复 · 2026-12-04

- 截图临时编辑保留外围遮罩和颜色画板，明确贴图后收起；动作按钮统一深色、小字号，画笔与文字使用对应指针。大图移动复用原生阴影，仅补画变化的遮罩区域。
- 时钟调整统一到上方入口，支持单击复选框同步选中、八方向缩放、原生右键配置与删除、Delete 草稿删除；纯倒计时不显示午休和工资字段。
- 共享中可立即修改上传权限，访问地址和下载保持连续。
- 录制和暂停期间可移动录屏描框，尺寸和录像文件不变；截屏列表去掉时长列。
- 修复设置创建重入、页面重复加载和刷新空白，收紧鼠标样式页右边距；界面自测隔离应用代理窗和桌面宿主。
- 托盘菜单移除位置调整和媒体列表重复入口；截屏、录屏、桌面直播显示当前保存的热键，停用时不显示按键。
- 设置页首次显示前预热原生控件、布局和首帧绘制，同 DPI 下复用；缓存鼠标预览图片，动态内容保持更新。

本轮仅更新 `dev` 和本地测试包，未发布 Release。

# Windows dev 测试更新 · 2026-12-03

本轮仅更新 `dev` 和本地测试包，未发布 Release。

- 桌面直播改用原生 Windows SRS `v8.0-d3`（8.0.74 开发版），保留 Windows H.264 编码，通过原生 RTMP 发布和浏览器 WHEP 播放，不需要 FFmpeg 进程、WSL、Docker 或 Python。
- 直播框和直播设置页提供复制观看地址、停止操作，删除额外弹出的控制窗口。
- 标题栏统一绘制最小化、关闭图标，移除最大化；最小化收起到托盘。
- 时钟增加壁纸全屏布局编辑、显示器选择和四角等比例缩放，保存后才应用到桌面。
- 默认 F1 截屏、F2 开始／停止录屏、Ctrl+F2 暂停／继续、F3 开始／停止直播；六项全局热键和编辑快捷键可分别设置。Esc 取消截图不会停止直播。

# Windows 2.2.0 历史记录

本地测试改进（尚未发布）：F2/F3 独立中空区域框；停止后录像列表；托盘双击进入截图/录像列表；修复选区遮罩污染原图亮度；双击图片复制；统一线条工具图标；简洁侧栏设置、集中快捷键和各功能页双向同步；调整位置移至时钟外观页。

- F1 框选后截图在原位保留，工具条单独摆放；拖动才移动，仅点击“提取文本”时调用本机 PP-OCRv4，结果可编辑和复制。
- 截图增加柔和边缘阴影、右键菜单、标注工具栏、撤销/重做和贴图；支持缩放、透明度、旋转/翻转/灰度和锁定位置。显示效果与源图片分离，导出不附加阴影。
- F1 框选时按住 Alt 显示像素放大镜、全屏辅助线、桌面坐标与 RGB/HEX，Shift 切换格式，C 复制颜色。
- F2 首次先框选，松开开始录屏，区域红框始终保留；再次按键暂停或继续，“停止并保存”输出 MP4。
- F3 先框选，再点击选框内部“开始推流”；lighttpd + H264 / WebRTC 提供局域网浏览器观看，由独立 DLL 统一启停。
- 默认观看人数上限 10 人，可调整，已实测两个并发接收端。端口占用时自动避让，停止后清理后台组件。
- 设置按截图、录屏、直播、倒计时分开，保留原有桌面倒计时、午休和收入规则。
- 完整 ZIP 包含离线 PP-OCR、直播组件和操作说明；首次录屏或直播点击“安装 / 修复组件”准备独立编码器。
- 当前录屏和直播提供画面，不采集声音。跨设备观看需要在同一局域网并允许所需网络连接。
- 两款参考程序的 PE 结构与局部伪代码分析记录见 docs/REFERENCE-ANALYSIS.md；Bandicam 的保护层后核心源码未还原。

Windows 2.2 adds explicit screenshot OCR, pausable region recording, and DLL-controlled lighttpd/WebRTC LAN viewing. Video only, no audio. Default viewer cap: 10, configurable; two simultaneous receiving peers were tested. Mac functionality is unchanged.

# OffWorkCountdown v2.1.1

## 简体中文

新增 Apple 芯片及 Intel 原生 macOS 下载包，完善中英文图文操作指南和实际程序截图。Windows 延续 v2.0.1 的午休 / 工作日 / 日薪收入计算、三种布局、文字自定义和可拖动浮动调整面板。

Mac 当前为基础倒计时版本：日班 / 夜班、毫秒读数、标题和进度开关、桌面位置、不透明度及菜单栏入口。Windows 的收入、午休 / 工作日规则及三布局扩展尚未移植到 Mac；详情见平台使用说明。

下载选择：Windows 64 位 EXE / windows-x64.zip；Apple M 系列 macos-arm64.zip；Intel Mac macos-x64.zip。Mac 需要 macOS 13+，尚未使用 Apple Developer ID 签名或进行 Apple 公证。ZIP 内附中英文图文指南，发布页附 SHA-256 校验文件。

Mac 原生编译及逻辑测试在两种架构上通过，未对所有桌面空间、台前调度和壁纸软件组合进行实机视觉验证。

此前线上 Windows 版本为 v2.0.1。需要恢复时先从托盘退出，再从该 Release 下载已验证 EXE 替换；保留 settings.ini，不回滚用户设置。

## English

Adds native Apple Silicon and Intel macOS packages, illustrated Chinese/English guides, and actual app screenshots. Windows retains the v2.0.1 lunch/workday/daily-pay income rules, three layouts, custom labels and draggable adjustment panel.

The Mac edition is a basic countdown: daily/overnight shifts, milliseconds, title/progress toggles, position, opacity and menu-bar controls. Windows income, lunch/workday rules and layout extensions are not yet included on Mac. See platform guides for differences.

Choose Windows x64 EXE/ZIP, Apple Silicon macos-arm64 ZIP, or Intel macos-x64 ZIP. Mac requires macOS 13+. Mac builds are not Developer ID signed or Apple notarized. Packages include illustrated bilingual guides; SHA-256 checksums are provided.

Native Mac builds and logic tests pass for both architectures. All desktop-space, Stage Manager and wallpaper combinations have not been visually tested.

Previous published Windows version: v2.0.1. For rollback, exit via the tray and replace the EXE with its verified Release binary. Retain settings.ini to preserve preferences.

## License / 协议

MIT License · Copyright (c) 2026 ohnobug. 下载包附 LICENSE，应用二进制沿用已验证构建，本次补充许可与文档。
