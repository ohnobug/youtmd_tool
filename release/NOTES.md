妮挺萌哒 / YOUTMD 1.1.1 · Windows 10/11 x64 · 作者 ohnobug

- 修复直播快捷键触发后工具栏宽度为零、看不到直播框的问题。
- 直播描框持续置顶，不随设置窗口最小化或切换软件而收起；自动或手动隐藏顶部工具栏时，描框继续保留。
- 绘制模式立即显示画板与绘图工具，无需先点击任务栏图标；隐藏绘图工具后保留已绘内容。
- 绘图时按 Esc 只退出绘图，直播继续运行、描框继续保留。
- 空图像、零尺寸选区暂不截图；窗口句柄重建后恢复全局热键。
- 空设置字段不再泄露内部控件名，已有配置和访问密钥继续保留。

保留 1.1.0 的原生 C++ OCR、INT8 权重、网页反控、访问密钥、即时界面语言与 Free Pascal 原生 HTTP/WebSocket 服务。

下载选择：

- `youtmd-tool-1.1.1-windows-x64.zip`：轻量便携版，OCR 与 SRS 可在设置中按需安装。
- `youtmd-tool-1.1.1-windows-x64-ocr.zip`：完整离线版，包含原生 OCR、INT8 权重与 SRS，无需 Python。
- `ocr-int8-models-1.1.1.zip`：独立模型组件，与 1.1.0 使用相同模型权重。

请完整解压后运行 `妮挺萌哒.exe`。升级时保留 `data`、截图、录像及其他用户文件。校验值见 `SHA256SUMS.txt`。

官网：https://youtmd.com · 源码：https://github.com/ohnobug/youtmd_tool · 项目自有源码 MIT，第三方组件遵循包内各自许可证。
