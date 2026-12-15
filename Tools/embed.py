"""Offline multilingual E5 inference for Paper-Aid. JSON enters and leaves via pipes."""
import json
import sys
from pathlib import Path

root = Path(__file__).resolve().parent
sys.path.insert(0, str(root / "packages"))
import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer

tokenizer = Tokenizer.from_file(str(root / "tokenizer.json"))
tokenizer.enable_truncation(max_length=512)
tokenizer.enable_padding(pad_id=1, pad_token="<pad>")
options = ort.SessionOptions()
options.intra_op_num_threads = 3
session = ort.InferenceSession(str(root / "model.onnx"), options, providers=["CPUExecutionProvider"])
texts = json.load(sys.stdin)
vectors = []
for start in range(0, len(texts), 4):
    encodings = tokenizer.encode_batch(texts[start:start + 4])
    ids = np.array([item.ids for item in encodings], dtype=np.int64)
    mask = np.array([item.attention_mask for item in encodings], dtype=np.int64)
    hidden = session.run(None, {"input_ids": ids, "attention_mask": mask, "token_type_ids": np.zeros_like(ids)})[0]
    pooled = (hidden * mask[:, :, None]).sum(axis=1) / mask.sum(axis=1, keepdims=True)
    pooled /= np.linalg.norm(pooled, axis=1, keepdims=True).clip(min=1e-12)
    vectors.extend(pooled.tolist())
json.dump(vectors, sys.stdout, allow_nan=False)
