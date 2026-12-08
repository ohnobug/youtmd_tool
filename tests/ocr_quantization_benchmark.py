"""Development-only native FP32/INT8 image-text/geometry comparison."""
import ctypes as C
import difflib
import json
import os
from pathlib import Path
import statistics
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "lib/ocr-quantization"
sys.path.insert(0, str(BASE / "python"))
from PIL import Image, ImageDraw, ImageFont, ImageFilter


def fixtures():
    result = []
    lines = ["原位选择与复制 OCR", "Hello OCR 12345", "跨行拖选，Ctrl+C 复制文字。"]
    texts = [lines, ["妮挺萌哒 YOUTMD", "截图、录屏、桌面直播", "上午 09:30 - 下午 19:00"],
             ["金额 123456.78 元", "订单编号 AB-20261208-001", "https://youtmd.com/downloads/"],
             ["文件名称 / 保存时间", "允许网页控制  开启聊天", "Ctrl+Alt+F3  192.168.204.81:8080"]]
    for size in (16, 24, 32):
        for number, content in enumerate(texts):
            for dark in (False, True):
                font = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", size)
                image = Image.new("RGB", (1000, size * 6 + 50), "#17212d" if dark else "#ffffff")
                d = ImageDraw.Draw(image)
                for i, text in enumerate(content):
                    d.text((24, 15 + i * size * 2), text, font=font, fill="#e8edf5" if dark else "#162332")
                result.append((f"text-{number}-{size}-{'dark' if dark else 'light'}", image, "\n".join(content)))
    source = result[16][1]
    result.extend([("rotated-180", source.rotate(180, expand=True), result[16][2]),
                   ("rotated-90", source.rotate(90, expand=True), result[16][2]),
                   ("blurred", source.filter(ImageFilter.GaussianBlur(0.5)), result[16][2]),
                   ("blank", Image.new("RGB", (900, 240), "white"), "")])
    return result


def distance(a, b):
    a, b = "".join(a.split()), "".join(b.split())
    prev = list(range(len(b) + 1))
    for i, x in enumerate(a):
        row = [i + 1]
        for j, y in enumerate(b):
            row.append(min(prev[j+1] + 1, row[j] + 1, prev[j] + (x != y)))
        prev = row
    return prev[-1]


def recognize(dll, image, models):
    pixels = image.convert("RGBA").tobytes("raw", "BGRA")
    data = C.create_string_buffer(pixels)
    cancel, result = C.c_long(0), C.c_void_p()
    start = time.perf_counter()
    status = dll.YoutmdOCRRecognize(data, image.width, image.height, image.width*4, str(models), C.byref(cancel), C.byref(result))
    try:
        payload = json.loads(C.string_at(result).decode("utf-8"))
        assert status == 0 and payload["ok"], payload
        payload["milliseconds"] = round((time.perf_counter()-start)*1000, 2)
        return payload
    finally:
        dll.YoutmdOCRFree(result)


if __name__ == "__main__":
    dllpath = ROOT / "runtime/ocr/YoutmdOCR.dll"
    dll = C.CDLL(str(dllpath), winmode=0x100 | 0x1000)
    dll.YoutmdOCRRecognize.argtypes = [C.c_void_p, C.c_int, C.c_int, C.c_int, C.c_wchar_p, C.POINTER(C.c_long), C.POINTER(C.c_void_p)]
    dll.YoutmdOCRRecognize.restype = C.c_int
    dll.YoutmdOCRFree.argtypes = [C.c_void_p]
    cases = fixtures()
    rows = {"fp32": [], "int8": []}
    for mode in rows:
        for name, image, expected in cases:
            payload = recognize(dll, image, BASE / mode / "models")
            row = {"name": name, "expected": expected, "errors": distance(expected, payload["text"]), **payload}
            rows[mode].append(row)
            print(mode, name, row["errors"], row["milliseconds"], repr(payload["text"]), flush=True)
        dll.YoutmdOCRShutdown()
    matches = sum("".join(a["text"].split()) == "".join(b["text"].split()) for a, b in zip(rows["fp32"], rows["int8"]))
    summary = {"cases": len(cases), "matchingCases": matches,
               "baselineErrors": sum(r["errors"] for r in rows["fp32"]),
               "int8Errors": sum(r["errors"] for r in rows["int8"]),
               "baselineMedianMS": statistics.median(r["milliseconds"] for r in rows["fp32"]),
               "int8MedianMS": statistics.median(r["milliseconds"] for r in rows["int8"])}
    (BASE / "benchmark.json").write_text(json.dumps({"summary": summary, "results": rows}, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(summary), flush=True)
    if summary["int8Errors"] > summary["baselineErrors"] + 2:
        raise SystemExit("INT8 accuracy gate failed")
