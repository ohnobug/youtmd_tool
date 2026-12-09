# 1.1.7-dev.3 本地测试记录 · 2026-12-09

此版安装到用户现有便携目录并打开设置，未发布到官网或 GitHub 正式版。公开下载仍为 1.1.6。

## 截图与编辑交接

进入截图时只抓取一次虚拟桌面，后续取色、放大镜、选区均使用不可变原图。复用绘图缓冲和 17×17 取样位图；16ms 定时合并鼠标事件，每次展示最多查询一次目标 HWND，静止时不重复查询。取消全屏十字线，重绘旧/新放大镜、选区边框和选区差集，并将 Win32 的实际绘制裁剪区域同步到缓冲图。

选区松手后保留冻结窗口；编辑背景、图片和工具准备并完成绘制后才隐藏选区窗口，避免交接时露出桌面。窗口句柄匹配、负坐标、多显示器、Ctrl+C 取色及选区原始尺寸保留。

提交：65a39c0061a15c82df4b7fe849a59145f8b7f2f0。
仅撤销截图本次改动：`git revert --no-edit 65a39c0061a15c82df4b7fe849a59145f8b7f2f0`。

## 录屏声音

录屏设置新增无声 / 系统声音 / 麦克风 / 系统声音＋麦克风，默认无声，空选也按无声处理。使用 Windows 默认多媒体输出/输入设备。WASAPI 共享模式转换为 48kHz 双声道 PCM，按采集时间戳对齐并限幅混音，写入 MP4 的 AAC 音轨。100ms 混音等待窗口允许两个设备的数据先抵达；暂停时丢弃后续采集，恢复后扣除暂停时长。缺少已选设备时明确报错，不自动换成其他声音来源；无声模式不启动音频端点且不创建音轨。

提交：88a51c0a8d16a7288fff6b7312064d45d01a0b7f。
仅撤销声音功能：`git revert --no-edit 88a51c0a8d16a7288fff6b7312064d45d01a0b7f`。

## JSON 配置核对

统一入口为 ConfigStore.UnifiedConfigFileName。便携版为程序旁 `data\config.json`；普通模式为 `%LOCALAPPDATA%\OffWorkCountdown\config.json`。旧 INI/分散 JSON 仅用于迁移，不作为新的配置写入目标。保存时合并已有文档，保留其他分区；通过临时文件替换和互斥保护写入。

| 设置 | JSON 分区 / 字段 |
| --- | --- |
| 截图快捷键、目录、保存历史 | tools.Screenshot |
| 录屏快捷键、停止、暂停、目录、帧率、鼠标 | tools.Recording |
| 声音来源 | tools.Recording.AudioSource，0=无声，1=系统，2=麦克风，3=两者；越界回到无声 |
| 直播快捷键、端口、帧率、画质、人数、地址与权限 | tools.Live |
| 直播绘制图片目录与自动保存 | tools.Live.DrawingDirectory / DrawingAutoSave |
| 编辑快捷键 | actionShortcuts |
| GIF 尺寸、FPS、颜色、抖动、循环、输出文件夹 | videoGif.Output |
| 时钟配置、桌面时钟、鼠标样式、IM 共享 | app / widgets / cursor / share |
| 界面语言、自启动偏好 | application；自启动同时同步 Windows 注册项 |

界面的保存按钮将选择写入 JSON；尚未保存的编辑不承诺跨重启保留。声音选择支持保存并重新加载，默认值不会擅自开启音频。

## 验证

- selector_performance_tests：12 项；合成 4K 图上 10000 次鼠标事件合并为一次新增命中查询；局部失效、静止不重绘、旧高亮清理、连续交接。
- capture_surface_tests：521 项；实际 GDI 内存 DC 的尺寸、透明度、像素和资源释放，无用户桌面捕获。
- capture_pin_flow_tests：109 项；selector_tests：27 项；screenshot_color_picker_tests：18 项。
- recording_audio_tests：16 项；JSON 四个来源、非法值、限幅混音、暂停时钟、AAC 编解码真实合成音、无声音轨缺省。
- recording_audio_worker_tests：22 项；使用独立编译目录和合成画面/音频端点，四个模式、暂停恢复、停止和立即停止均完成 MP4。
- 本机默认系统输出设备通过 48kHz 双声道 PCM 初始化检查，未启动真实音频采集。本机无默认麦克风，真实麦克风采集未验证，设备缺失提示已验证。
- 配置相关：configstore_tests 65、config_adapter_tests 13、tools_tests 34、video_gif_config_tests 12、language_tests 109、native_settings_controls_tests 165 均通过。
- tools_ui_tests 76、live_frozen_drawing_tests 22 通过。
- 生产构建使用 `-O- -O1`；bin/Youtmd.exe 资源版本 1.1.7-dev.3，与已安装文件 SHA256 一致。

## 检查点与本机恢复

大改前日期标签 `checkpoint-2026-12-09-before-selector-performance-audio` → 13c6301da5971187839d49a7c091fb844498306f，已推送远端。此基线含移除直播页右上角按钮的改动；该项可独立回退：`git revert --no-edit 13c6301da5971187839d49a7c091fb844498306f`。

本机更新前为 1.1.7-dev.1，备份：
`C:\Users\22815\Downloads\youtmd-tool-1.0.0-windows-x64\.updates\1.1.7-dev.3-20261209-201315\backup`

已备份 Youtmd.exe、旧名称入口及 data。安装时只替换两个程序文件，配置 JSON 哈希保持一致，未改动截图、录像和共享文件。首次替换遇到旧进程文件句柄释放延迟，重试后已核对两个入口为新构建。主程序进程 30960（记录时），设置窗口已打开。

恢复本机程序时退出当前实例，复制备份中的两个 EXE 回原目录即可；默认不恢复 data，避免覆盖测试期间的新设置。不删除媒体、历史记录或数据。此版没有改变线上版本或服务器数据。
