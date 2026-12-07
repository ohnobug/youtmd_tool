# 固定画布选区拖动与画笔透明修复

日期：2026-12-07；分支：`dev`；环境：Windows x64、Lazarus LCL Win32、Free Pascal 3.2.2。

## 截图选区位移

此前虽然缓存整屏截图并隐藏了拖动中的工具栏，仍在每个输入事件中移动截图 HWND、改变遮罩的挖孔区域并同步绘制。图片与遮罩由不同窗口分别呈现，单独的位图耗时改善不能保证它们在可见桌面上同步。

此次把拖动过程迁移到固定的整屏遮罩窗口中。开始拖动时仅切换一次为完整区域，在持久位图中统一绘制冻结背景、选区内容、边框、手柄和尺寸；图片窗口留在原位，工具栏保持隐藏。鼠标事件只更新最新选区并请求绘制，不同步提交每个中间位置。松开后一次裁图、移动图片窗口，恢复工具栏和原来的遮罩模式。

默认 100% 缩放下，共同区域的像素保持原位，只重绘选区差集和边框区域；缩放预览使用完整变化区域，避免分数缩放的采样接缝。背景来自进入截图时保存的那一帧，拖动期间没有实时截屏。

### 测量与边界

`tests/capture_drag_performance_tests.lpr` 使用 3840 × 2160 合成图和 1920 × 1080 选区。测试只把自有遮罩 HWND 显示在坐标 22000、22000，保留真实的原生更新区域，但不会出现在任何实际显示器上，也不移动系统鼠标。先填充一次初始画布，再连续执行 60 个鼠标更新，以原生 dirty region 裁剪实际绘制，`GdiFlush` 后计时。

| 运行 | 中位数 | P95 | 拖动期间图片 HWND 位移 | 遮罩窗口区域变化 |
| --- | ---: | ---: | ---: | ---: |
| 1 | 0.479 ms | 1.174 ms | 0 | 0 |
| 2 | 0.492 ms | 1.203 ms | 0 | 0 |
| 3 | 0.457 ms | 0.938 ms | 0 | 0 |

测试逐帧检查最新红色边框实际出现在目标像素上，并用 `EqualRgn` 确认遮罩区域完整且保持不变。源日志：`lib/capture-drag-performance/fixed-canvas.log`。

这个测试覆盖固定画布的输入、缓存更新和像素呈现，不包含真实可见桌面的 DWM 显示时序，也不把毫秒数换算成实际显示帧率。最初的整张 4K 无裁剪压力测试不是此表的统计口径；最终测试使用原生 dirty region，并断言该区域非空，避免隐藏窗口的空裁剪导致虚假低耗时。

## 录屏画笔光标黑块

用户确认屏幕与录像中均出现黑块。旧版原生光标在白色合成背景上通过 `CopyIcon`、`DrawIconEx(DI_NORMAL)` 绘制后，透明角落实际变黑，测试在 96 DPI 即复现失败。

`AnnotationCursor` 改为直接创建具有明确预乘 alpha 的 32 位 DIB 和原生 AND 遮罩，使用 4 × 4 覆盖采样绘制笔形轮廓，保留笔尖热点与 DPI 缓存。移除原先依赖 LCL 单色位图的透明处理，同时修正已交给 LCL 管理的光标在清理时重复销毁的问题。录屏捕获逻辑继续使用相同的原生光标，无须另造录像专用鼠标图像。

原生创建依据：[Microsoft CreateIconIndirect](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-createiconindirect)、[Microsoft Using Cursors](https://learn.microsoft.com/en-us/windows/win32/menurc/using-cursors)。

`tests/annotation_cursor_tests.lpr` 覆盖 96、120、144、192、288 DPI，白、黑、彩色背景，热点、笔身像素以及录屏同样的光标复制与绘制流程，共 46 项检查通过。测试不会替换活动的系统指针。

## 验证与交付

以下 11 个回归程序共 884 项检查通过：

| 程序 | 检查数 |
| --- | ---: |
| capture_drag_preview_tests | 46 |
| capture_roi_tests | 142 |
| capture_edit_overlay_tests | 372 |
| capture_mask_redraw_tests | 5 |
| capture_pin_flow_tests | 95 |
| capture_history_tests | 52 |
| imageeditor_tests | 25 |
| selector_tests | 27 |
| annotation_cursor_tests | 46 |
| screenshot_qr_ui_tests | 34 |
| ocr_window_tests | 40 |

预览检查包括八个调整手柄、画笔与灰度内容、200% 缩放、合并多个输入后的最终画面、旧红框和旧高亮清除、负坐标显示器，以及鼠标松开后的正确裁图。二维码 UI 额外验证初次未通过的原因是自定义测试输出目录漏放原生 DLL；补齐正式组件后全部通过，未修改识别逻辑。

Release 编译命令：`build.ps1 -OutputName 妮挺萌哒 -SkipLiveDll`。最新 `bin/妮挺萌哒.exe` 为 3,990,528 字节，SHA-256：`693CC528497216753547ECFBC1E9281E9C51BE0D9E1D6B11CC917494DB8BBD78`。

已把该 EXE 更新到用户实际使用的便携目录并启动新版。替换前后核对了便携 JSON 的哈希，保持不变；原组件和数据未改动。旧 EXE 备份在本机忽略目录 `lib/installed-app-backup/20261207-102905/`。此操作没有更新官网下载包或创建公开发布。

## Git 基线与回退

检查点标签 `checkpoint-2026-12-07-before-fixed-canvas-and-pen` 已推送，指向 `18e09d8f657f69a832ca6319d38f8718792c0880`。

- 光标修复提交：`698ae85790ceafa29fc9ad929c58fc755569ecb6`
- 固定画布提交：`bdaf0f54d7954f3653c917dad9ffaf647d8de21e`

只回退固定画布：

```powershell
git revert --no-edit bdaf0f54d7954f3653c917dad9ffaf647d8de21e
```

只回退画笔光标：

```powershell
git revert --no-edit 698ae85790ceafa29fc9ad929c58fc755569ecb6
```

代码回退不涉及用户 JSON、截图、录像或服务数据。
