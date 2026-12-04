# Third-party components

妮挺萌哒's own source is licensed under MIT; see [LICENSE](LICENSE). Components invoked or installed separately retain their own licenses. The product source is hosted at [ohnobug/youtmd_tool](https://github.com/ohnobug/youtmd_tool).

| Component | Use | License / source |
| --- | --- | --- |
| Lazarus LCL / Free Pascal | Native Windows application | Their respective licenses and linking exceptions; [Lazarus](https://www.lazarus-ide.org/), [Free Pascal](https://www.freepascal.org/) |
| Free Pascal FCL `FPQRCodeGen` | Native generation of sharing QR codes; no browser or external service | FCL copyright and static-linking exception (`COPYING.FPC` in Free Pascal 3.2.2). Pascal translation and additions (c) 2017 Michael Van Canneyt; ported with permission from Project Nayuki's MIT QR Code generator. Source: the installed Free Pascal `packages/fcl-image/src/fpqrcodegen.pp`; [original project](https://www.nayuki.io/page/qr-code-generator-library). |
| quirc | Offline QR recognition and decoding in every package, including NoOCR | ISC; source pinned to [`f2e4271ae43a15d9263704e07bc86cba5697d74d`](https://github.com/dlbeer/quirc/tree/f2e4271ae43a15d9263704e07bc86cba5697d74d). Copyright Daniel Beer. Full notice retained in `native/quirc/upstream/LICENSE` and distributed as `runtime/qr/quirc-LICENSE.txt`; built with static CRT, without Python or OpenCV. |
| Python | On-demand local OCR worker | PSF license; portable distribution retains `LICENSE.txt`; [python.org](https://www.python.org/) |
| lighttpd native Windows build | Viewer HTTP page and WHEP reverse proxy | BSD-style license retained in `runtime/live/lighttpd-LICENSE.txt`; source commit `2ddc51389a139d2b08daf310596c951c1d53dc8d`; [source](https://github.com/lighttpd/lighttpd1.4) |
| SRS v8.0-d3 / 8.0.74, native Windows x64 | RTMP ingress and browser WebRTC distribution | MIT; `runtime/live/SRS-LICENSE.txt`; linked dependencies retain their own terms listed in [SRS notices](https://www.ossrs.net/lts/en-us/license); [exact upstream source](https://github.com/ossrs/srs/tree/v8.0-d3). Official ZIP and executable SHA256 values are pinned in `tools/live-runtime.json`. |
| RapidOCR 1.4.4 | PP-OCR ONNX inference pipeline | Apache-2.0; [RapidOCR](https://github.com/RapidAI/RapidOCR), license retained in package metadata |
| PaddleOCR PP-OCRv4 models | Chinese and English screenshot text recognition | Apache-2.0; [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR) |
| ONNX Runtime | CPU model execution | MIT; [ONNX Runtime](https://github.com/microsoft/onnxruntime) |
| Pillow, OpenCV, NumPy and other Python dependencies | Image capture, encoding and preprocessing | Respective package licenses retained under `runtime/python/Lib/site-packages/*dist-info/` |

The source repository does not contain Python runtime DLLs, ONNX models, FFmpeg binaries, Snipaste or Bandicam binaries. `tools/setup-runtime.ps1` installs components into the local `runtime` directory. Public application packages may include the portable Python/OCR runtime with its license files; Video capture/encoding and metadata use Windows APIs; FFmpeg is not a production dependency or distributed component. Do not add third-party binaries to a distribution without retaining and satisfying their corresponding license terms.

Snipaste and Bandicam were local reference programs supplied for structural and workflow analysis. Their binaries, assets and decompiled pseudocode are not distributed with this project. New native modules use independently written project code.

Cursor PNG/CUR artwork and the design references were supplied in the user-provided Lazarus kit. Their inclusion does not relicense them under MIT. The kit flags person-image cursor licensing as pending review before public distribution; those assets are not covered by the project's MIT license.
