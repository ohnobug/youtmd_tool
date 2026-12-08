# 原生 OCR 迁移记录（开发版，2026-12-08）

OCR 改为 Lazarus 通过 C ABI 调用原生 `YoutmdOCR.dll`，后台线程直接传递
冻结截图的 BGRA 像素。程序不启动 Python，不写入临时截图或识别结果文件。
PP-OCRv4 检测、识别与方向分类的三个原始模型未改动，SHA256 固定在
`tools/ocr-runtime.json`。识别输出包含逐字四边形与 UTF-16 偏移，继续支持
原图拖选、跨行选择和复制；识别不修改原图像素。

## 组件与体积

| 实测项目 | 大小 |
| --- | ---: |
| 原安装目录的 Python OCR 运行时 | 280,910,547 字节（约 268 MiB） |
| 原生 OCR 全组件，含模型、CRT 和许可证 | 约 30.2 MiB |
| 含 OCR、SRS、lighttpd 的完整便携 ZIP | 约 33.3 MiB |
| 上述完整便携包解压 | 约 60.9 MiB |

OCR 组件体积减少约 89%。便携包未包含 `.py`、`.pyc`、`.pyd`、Python
解释器、pip、NumPy 或 Pillow。开发环境保留旧运行时供比较与回退，不随产品发布。
最终 ZIP 字节数与哈希以 `lib/native-ocr-update-record.json` 的对应产物记录为准。

推理使用 ONNX Runtime 1.20.1；OpenCV 4.10.0 只静态链接 core/imgproc，
不带图像解码器、视频后端或 Python 绑定。桥接 DLL 采用静态 CRT，依赖检查
仅显示 KERNEL32.dll；ONNX Runtime 的 VC++ 依赖随包提供。

## 构建与安装

```powershell
.\tools\build-native-ocr.ps1
.\build.ps1 -LazarusDir D:\lazarus -Test
.\package-release.ps1 -Version 1.0.2-native-ocr-dev -FullRuntime
```

构建原生模块需要 MSVC 2022、CMake 和网络。源码压缩包、模型、推理库均校验
固定 SHA256。轻量包附带小型原生桥接 ZIP；“安装 / 修复组件”通过 PowerShell
和 .NET 解压官方推理库、模型，完全不执行 Python/pip。RapidOCR wheel 仅作为
原始 ONNX 权重的版本化 ZIP 容器，其他文件不安装。

## 验证

- 原生推理 97 项：中英文、数字、逐字坐标、原图像素不变、方向分类、空白图、
  重复识别和取消。
- 截图到原图选字 24 项：真实推理、缓存切换、关闭来源、迟到结果及独立文本窗口。
- 截图编辑相关回归 966 项：选区、贴图、标注、快捷键、历史和 OCR 层绘制。
- 安装/修复 11 项：Windows PowerShell、模型哈希、损坏修复、完整许可证及
  拒绝篡改的原生包。
- 纯原生便携目录中再次运行全部 97 项推理检查，无 Python 目录；正常退出通过。

模型实例在 DLL 中复用。退出时先结束识别线程，再显式释放推理会话，最后卸载
DLL；避免在 Windows loader lock 内销毁 ONNX 工作线程。识别中的截图关闭后，
仍以窗口实例和图片版本校验结果，不访问已经释放的图像。

测试只用生成的图片与离屏窗口，不捕获实际桌面、不替换系统光标。

## 回退

迁移前基线：`0be38228d269cf7c4772893aec9e80cec5d22593`，远端标签
`checkpoint-2026-12-08-before-native-ocr`。完成后的提交号、精确 `git revert`
命令、本机更新备份与文件哈希记在 `lib/native-ocr-update-record.json`。
回退仅涉及这次 OCR 代码与组件；保留用户配置、媒体文件和列表数据。

这份记录对应本地开发包；本次没有更新官网或线上下载。
