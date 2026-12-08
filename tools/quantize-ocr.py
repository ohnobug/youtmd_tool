"""Development-only INT8 weight quantization; never shipped or run by the app.

Requires onnx==1.17.0, numpy==1.26.4. Produces standard per-channel QDQ
weights with FP32 activations, preserving the native CPU pipeline and metadata.
"""
import argparse
import hashlib
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "lib/ocr-quantization/python"
if TOOLS.exists():
    sys.path.insert(0, str(TOOLS))
import numpy as np
import onnx
from onnx import helper, numpy_helper, TensorProto


def quantize(source: Path, target: Path):
    original = onnx.load(str(source))
    model = onnx.version_converter.convert_version(original, 13)
    # Paddle's exported parameters are Constant nodes rather than initializers.
    # Promote them without touching image-dependent computation.
    tensors = {v.name: numpy_helper.to_array(v) for v in model.graph.initializer}
    nodes = []
    for node in model.graph.node:
        attrs = {a.name: helper.get_attribute_value(a) for a in node.attribute}
        value = None
        if node.op_type == "Constant" and "value" in attrs:
            value = numpy_helper.to_array(attrs["value"])
        elif node.op_type == "Transpose" and node.input[0] in tensors:
            value = tensors[node.input[0]].transpose(attrs.get("perm"))
        elif node.op_type == "Identity" and node.input[0] in tensors:
            value = tensors[node.input[0]]
        elif node.op_type == "Reshape" and all(i in tensors for i in node.input):
            shape = tensors[node.input[1]].astype(int).tolist()
            shape = [tensors[node.input[0]].shape[k] if d == 0 else d for k, d in enumerate(shape)]
            value = tensors[node.input[0]].reshape(shape)
        if value is not None:
            tensors[node.output[0]] = np.ascontiguousarray(value)
        else:
            nodes.append(node)
    # Only quantize learned Conv/MatMul weights. Biases, normalization,
    # activations, crop geometry and character vocabulary stay unchanged.
    quantized = {}
    result = []
    for node in nodes:
        if node.op_type in ("Conv", "ConvTranspose", "MatMul", "Gemm") and len(node.input) >= 2:
            name = node.input[1]
            weight = tensors.get(name)
            if weight is not None and weight.dtype == np.float32 and weight.size >= 128 and weight.ndim >= 2:
                axis = 0 if node.op_type == "Conv" else 1
                if node.op_type == "MatMul":
                    axis = weight.ndim - 1
                if node.op_type == "Gemm":
                    axis = 0 if any(a.name == "transB" and a.i for a in node.attribute) else 1
                key = (name, axis)
                if key not in quantized:
                    prefix = name + "__youtmd_s8_" + str(axis)
                    reduce = tuple(i for i in range(weight.ndim) if i != axis)
                    scale = np.maximum(np.max(np.abs(weight), axis=reduce) / 127.0, np.finfo(np.float32).tiny).astype(np.float32)
                    shape = [1] * weight.ndim
                    shape[axis] = weight.shape[axis]
                    integers = np.rint(weight / scale.reshape(shape)).clip(-127, 127).astype(np.int8)
                    tensors[prefix] = integers
                    tensors[prefix + "_scale"] = scale
                    tensors[prefix + "_zero"] = np.zeros_like(scale, dtype=np.int8)
                    decoded = prefix + "_float"
                    result.append(helper.make_node("DequantizeLinear", [prefix, prefix + "_scale", prefix + "_zero"], [decoded], axis=axis, name=prefix + "_decode"))
                    quantized[key] = decoded
                node.input[1] = quantized[key]
        result.append(node)
    used = {value for n in result for value in n.input} | {v.name for v in model.graph.output}
    del model.graph.node[:]
    model.graph.node.extend(result)
    del model.graph.initializer[:]
    model.graph.initializer.extend(numpy_helper.from_array(value, name) for name, value in tensors.items() if name in used)
    # Shape inference recomputes intermediate types for the new QDQ weights.
    del model.graph.value_info[:]
    model = onnx.shape_inference.infer_shapes(model)
    properties = {v.key: v.value for v in original.metadata_props}
    properties.update({"youtmd.quantization": "per-channel-symmetric-int8-weights-fp32-activations", "youtmd.source_sha256": hashlib.sha256(source.read_bytes()).hexdigest()})
    helper.set_model_props(model, properties)
    onnx.checker.check_model(model)
    target.parent.mkdir(parents=True, exist_ok=True)
    onnx.save(model, str(target))
    row = {"name": source.name, "sourceBytes": source.stat().st_size, "bytes": target.stat().st_size, "sha256": hashlib.sha256(target.read_bytes()).hexdigest(), "quantizedWeights": len(quantized), "mode": properties["youtmd.quantization"]}
    print(json.dumps(row), flush=True)
    return row


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=ROOT / "lib/ocr-quantization/fp32/models")
    parser.add_argument("--output", type=Path, default=ROOT / "lib/ocr-quantization/int8/models")
    args = parser.parse_args()
    rows = [quantize(p, args.output / p.name) for p in sorted(args.source.glob("*.onnx"))]
    (args.output.parent / "quantization.json").write_text(json.dumps({"mode": "INT8 weights / FP32 activations", "models": rows}, indent=2), encoding="utf-8")
