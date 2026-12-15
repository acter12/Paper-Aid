#!/bin/zsh
# Prepare optional model resources for a local, native Apple Silicon build.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -m)" == arm64 ]] || { echo "Run in a native arm64 terminal." >&2; exit 1; }
mkdir -p build/downloads assets
cache="$PWD/build/downloads"
fetch() {
  local dest="$cache/$1" url="$2" expected="$3"
  if [[ ! -f "$dest" ]]; then
    curl --fail --location --retry 3 --proto '=https' --proto-redir '=https' \
      "$url" --output "$dest.part"
    mv "$dest.part" "$dest"
  fi
  print -r -- "$expected  $dest" | shasum -a 256 -c -
}

e5=https://huggingface.co/Xenova/multilingual-e5-small/resolve/761b726dd34fb83930e26aab4e9ac3899aa1fa78
qwen=https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/bc640142c66e1fdd12af0bd68f40445458f3869b
llama=https://github.com/ggml-org/llama.cpp/releases/download/b13171
fetch model.onnx "$e5/onnx/model_quantized.onnx" f80102d3f2a1229f387d3c81909990d8945513e347b0eab049f7de3c6f98c193
fetch tokenizer.json "$e5/tokenizer.json" 0b44a9d7b51c3c62626640cda0e2c2f70fdacdc25bbbd68038369d14ebdf4c39
fetch model.gguf "$qwen/Qwen3-4B-Q4_K_M.gguf" 7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5
fetch Qwen-LICENSE "$qwen/LICENSE" 5de36594c10839788a8c589443a8ef9d8b8d17c65a1b5807206ae037fc36c6bd
fetch llama.tgz "$llama/llama-b13171-bin-macos-arm64.tar.gz" 2aabc6be47f7287c30c734c6af2118a765b8e1db17bde84af3a34c134561d84b

mkdir -p assets/E5 assets/Local/bin
cp "$cache"/{model.onnx,tokenizer.json} assets/E5/
cp "$cache"/{model.gguf,Qwen-LICENSE} assets/Local/
cp Tools/embed.py assets/E5/
/usr/bin/python3 -m pip install --target="$PWD/assets/E5/packages" \
  --only-binary=:all: --upgrade --no-deps --no-compile \
  numpy==1.26.4 onnxruntime==1.19.2 tokenizers==0.20.3 packaging==24.2
work=$(mktemp -d "$PWD/build/llama-XXXXXX")
tar -xzf "$cache/llama.tgz" -C "$work"
bin="$work/llama-b13171"
cp -a "$bin"/{LICENSE,llama-completion,libllama-completion-impl.dylib,libllama-common.*dylib,libllama.*dylib,libggml*.dylib} assets/Local/bin/
echo "Resources ready. Run zsh build.sh to build Paper-Aid."
