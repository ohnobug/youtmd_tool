# Third-party components

妮挺萌哒's own source is licensed under MIT; see [LICENSE](LICENSE). Components invoked or installed separately retain their own licenses. The product source is hosted at [ohnobug/youtmd_tool](https://github.com/ohnobug/youtmd_tool).

| Component | Use | License / source |
| --- | --- | --- |
| Lazarus LCL / Free Pascal | Native Windows application | Their respective licenses and linking exceptions; [Lazarus](https://www.lazarus-ide.org/), [Free Pascal](https://www.freepascal.org/) |
| Free Pascal FCL `FPQRCodeGen` | Native generation of sharing QR codes; no browser or external service | FCL copyright and static-linking exception (`COPYING.FPC` in Free Pascal 3.2.2). Pascal translation and additions (c) 2017 Michael Van Canneyt; ported with permission from Project Nayuki's MIT QR Code generator. Source: the installed Free Pascal `packages/fcl-image/src/fpqrcodegen.pp`; [original project](https://www.nayuki.io/page/qr-code-generator-library). |
| quirc | Offline QR recognition and decoding in every package, including NoOCR | ISC; source pinned to [`f2e4271ae43a15d9263704e07bc86cba5697d74d`](https://github.com/dlbeer/quirc/tree/f2e4271ae43a15d9263704e07bc86cba5697d74d). Copyright Daniel Beer. Full notice retained in `native/quirc/upstream/LICENSE` and distributed as `runtime/qr/quirc-LICENSE.txt`; built with static CRT, without Python or OpenCV. |
| UPX 5.3.1 | Optional release compression; CFG-enabled binaries are preserved | GPL with the UPX executable-compression exception; full `UPX-LICENSE.txt` and `UPX-COPYING.txt` accompany compressed packages; [UPX](https://github.com/upx/upx). |
| SRS v8.0-d3 / 8.0.74, native Windows x64 | RTMP ingress and browser WebRTC distribution | MIT; `runtime/live/SRS-LICENSE.txt`; linked dependencies retain their own terms listed in [SRS notices](https://www.ossrs.net/lts/en-us/license); [exact upstream source](https://github.com/ossrs/srs/tree/v8.0-d3). Official ZIP and executable SHA256 values are pinned in `tools/live-runtime.json`. |
| PaddleOCR / RapidOCR | Algorithms used by the native OCR preprocessing/postprocessing and PP-OCRv4 models | Apache-2.0; [RapidOCR](https://github.com/RapidAI/RapidOCR), notice and license retained in `runtime/ocr` |
| PaddleOCR PP-OCRv4 models | Chinese and English screenshot text recognition | Apache-2.0; [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR) |
| ONNX Runtime 1.20.1 | Native CPU model execution | MIT; [ONNX Runtime](https://github.com/microsoft/onnxruntime); full third-party notices and license in `runtime/ocr` |
| OpenCV 4.10.0 core / imgproc | Native image transforms and detection postprocessing; statically linked | Apache-2.0; `runtime/ocr/OpenCV-LICENSE.txt`; no Python bindings, codecs or FFmpeg plugin |
| Microsoft Visual C++ redistributable | App-local ONNX Runtime dependencies | Microsoft Visual Studio REDIST terms; `runtime/ocr/Microsoft-VC-REDIST.txt` |

The source repository does not contain ONNX models, FFmpeg binaries, Snipaste or Bandicam binaries. `tools/setup-runtime.ps1` installs native components into `runtime`. Public application packages contain no Python interpreter, Python worker, pip, NumPy or Pillow. Quantized model components retain original model notices, source hashes and a reproducible INT8-weight/FP32-activation recipe. For original-model development builds, a pinned RapidOCR wheel is used only as a ZIP container; Python is never executed by the installer. Video capture/encoding and metadata use Windows APIs. The viewer HTTP service, WHEP proxy and control WebSocket are project-native Free Pascal code; lighttpd is no longer distributed. Development documentation/image scripts may use a developer's own Python; they are not application runtime dependencies or included in the portable package.

Snipaste and Bandicam were local reference programs supplied for structural and workflow analysis. Their binaries, assets and decompiled pseudocode are not distributed with this project. New native modules use independently written project code.

Cursor PNG/CUR artwork and the design references were supplied in the user-provided Lazarus kit. Their inclusion does not relicense them under MIT. The kit flags person-image cursor licensing as pending review before public distribution; those assets are not covered by the project's MIT license.
