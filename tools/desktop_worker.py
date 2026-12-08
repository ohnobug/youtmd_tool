"""On-demand, local PP-OCR text extraction. Network streaming lives in DesktopLive.dll."""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path


def write_json(path, value):
    target = Path(path)
    temporary = target.with_suffix(target.suffix + '.tmp')
    temporary.write_text(json.dumps(value, ensure_ascii=False), encoding='utf-8')
    os.replace(temporary, target)


def recognize(args):
    from rapidocr_onnxruntime import RapidOCR
    from PIL import Image
    result, elapsed = RapidOCR()(str(Path(args.image)), return_word_box=True)
    lines = [] if not result else [str(item[1]) for item in result]
    blocks = []
    for item in result or []:
        text = str(item[1])
        characters = []
        cursor = 0
        if len(item) >= 5:
            for box, content in zip(item[3], item[4]):
                content = str(content)
                start = text.find(content, cursor)
                if start < 0:
                    continue
                characters.append({'text': content, 'box': box,
                                   'start': len(text[:start].encode('utf-16-le')) // 2})
                cursor = start + len(content)
        blocks.append({'text': text, 'box': item[0], 'score': float(item[2]),
                       'characters': characters})
    with Image.open(args.image) as image:
        size = list(image.size)
    write_json(args.result, {'ok': True, 'engine': 'PP-OCRv4 / ONNX Runtime',
                            'text': '\n'.join(lines), 'lines': lines,
                            'imageSize': size, 'blocks': blocks})


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('mode', choices=['ocr'])
    parser.add_argument('--image', required=True)
    parser.add_argument('--result', required=True)
    args = parser.parse_args()
    try:
        recognize(args)
    except Exception as exc:
        write_json(args.result, {'ok': False, 'error': str(exc)})
        raise SystemExit(1)


if __name__ == '__main__':
    main()
