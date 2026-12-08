# Native screenshot OCR

YOUTMD's C++ bridge and Pascal adapter are project source under MIT.
Detection, orientation classification, CTC decoding and crop transforms follow
PaddleOCR and RapidOCR's Apache-2.0 algorithms. Their notices and license are
retained as `PaddleOCR-RapidOCR-LICENSE.txt` alongside the runtime.

- PaddleOCR: https://github.com/PaddlePaddle/PaddleOCR (PaddlePaddle Authors).
- RapidOCR: https://github.com/RapidAI/RapidOCR (RapidAI / SWHL).
- ONNX Runtime 1.20.1: Microsoft, MIT; `ONNXRuntime-LICENSE.txt` and
  `ONNXRuntime-ThirdPartyNotices.txt` accompany the DLL.
- OpenCV 4.10.0: OpenCV team, Apache-2.0; only core and imgproc are statically
  linked. `OpenCV-LICENSE.txt` accompanies the bridge. No codecs, video capture,
  FFmpeg, GPU runtime or Python bindings are distributed by this component.
- PP-OCRv4 detection and recognition, mobile v2 orientation weights: Apache-2.0.
  Original weights are unchanged and verified by SHA256 in tools/ocr-runtime.json.
- Microsoft Visual C++ runtime DLLs are redistributable under Microsoft's Visual
  Studio license; their applicable REDIST notice accompanies this component.

The RapidOCR wheel is used solely as a versioned archive of ONNX weights and its
license. The installer extracts no Python source and never executes Python/pip.
