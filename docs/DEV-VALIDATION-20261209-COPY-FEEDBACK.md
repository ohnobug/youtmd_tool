# 复制反馈与录屏输入焦点修复

改动前已提交并推送检查点 `checkpoint-2026-12-09-before-input-window-copy-fix` → `142bd384f7e8a162cac34afce2b8a5d63b14b903`。此时线上仍为 1.1.2；1.1.3 私有候选包可重新构建，不覆盖任何已发布下载。

## 复制交互

软件提供的明确复制命令统一在实际写入完成后显示“已复制”，失败显示原因。覆盖直播观看地址、IM 共享地址、共享二维码、截图二维码识别结果、截图复制与双击、原位 OCR 文字、旧 OCR 结果窗口、像素取色及录屏框内图像复制。

提示使用一个复用的 Win32 小窗：不激活、不抢焦点、不占任务栏，成功约 2 秒消失，失败约 4 秒消失；支持七种界面语言及显示器 DPI。它只展示结果，不监听全局剪贴板，不把网页反控的粘贴输入冒充复制成功。

截图复制失败会保留编辑窗口和选区，不提交截图历史；用户可重试。直接从框选复制也先写入、再归档，避免把失败的复制当成已完成。文本采用既有的原生 Unicode 剪贴板写入接口，保留有界重试和错误检查。

网页二维码复制已具有成功／失败反馈，本次只补充异步与兼容回退的回归检查，未改网页生产逻辑。

## 检查证据

所有剪贴板测试使用假写入器，不读取或改动用户剪贴板。截图源为合成像素，测试窗口隐藏或保持在屏外。

| 检查 | 通过数 | 本地日志 |
| --- | ---: | --- |
| 原生提示、顺序、七语、自动消失与不抢焦点 | 54 | `lib/copy-feedback/result.log` |
| 网页异步复制、拒绝与 fallback | 18 | `lib/copy-feedback/web-copy.log` |
| 截图／贴图复制与失败保留 | 106 | `lib/copy-integration/capture_pin_flow_tests-run.log` |
| 原位 OCR 选字与复制失败重试 | 94 | `lib/copy-integration/inline_ocr_tests-run.log` |
| 直播、OCR、选框复制真实命令分派 | 16 | `lib/copy-integration/desktop_copy_feedback_tests-run.log` |
| 直播设置复制与接口选择 | 40 | `lib/copy-integration/live_copy_tests-run.log` |
| 最终截图历史与保存交互 | 59 | `lib/copy-integration/capture_history_tests-run.log` |
| 语言选择、回退与配置 | 109 | `lib/copy-integration/language_tests-run.log` |

提示窗口的 96／144／192 DPI 渲染由自身 HWND 的 `WM_PRINT` 输出检查，未截图用户桌面。成功／失败图像已目视检查。

## 录屏期间输入与窗口收起

录屏轮询曾无条件调用 `FHeader.Show`，其 LCL 路径会重新激活工具条。现在仅在窗口确实不可见时无激活恢复；首次展示也走无激活路径。没有强制修改访问密钥控件的 Enabled／ReadOnly 属性。

私有非输入桌面上的真实焦点检查：旧代码首次录屏刷新即失焦，新代码三档 DPI 共 95 项通过。独立设置窗口最小化、恢复、关闭及录屏边框保留 43 项通过；既有 V5 81 项、移动 20 项通过。证据见 `reports/2026-12-09-live-key-focus.md` 与 `lib/recording-workspace-fix/`。

两份旧焦点检查 `live_frame_visibility_tests`、`recording_toolbar_capture_tests` 的全局前台断言在旧基线也失败，分别保留 baseline 与当前日志，不计为通过，不据此扩大业务改动。

录屏焦点修复提交为 `67855a0a2719b4827e66e18123443e258dd2d301`，仅撤销此项可执行 `git revert --no-edit 67855a0a2719b4827e66e18123443e258dd2d301`。配置、媒体和共享数据不在回滚范围内。
