# Local models in Paper-Aid 1.3

Run `zsh Tools/models.sh` from the repository root, followed by `zsh build.sh`. The setup script pins the model revisions and checks file digests before installation. The source tree contains no model weights or packaged Python environment.

| Component | Purpose | Upstream |
| --- | --- | --- |
| multilingual-e5-small | 384-dimensional embeddings, quantized ONNX | [intfloat model card](https://huggingface.co/intfloat/multilingual-e5-small) · [Xenova conversion](https://huggingface.co/Xenova/multilingual-e5-small/tree/761b726dd34fb83930e26aab4e9ac3899aa1fa78) · MIT |
| Qwen3-4B-Q4_K_M | Search queries and shortlisting | [Qwen GGUF](https://huggingface.co/Qwen/Qwen3-4B-GGUF/tree/bc640142c66e1fdd12af0bd68f40445458f3869b) · Apache-2.0 |
| llama.cpp | Local GGUF inference | [b13171](https://github.com/ggml-org/llama.cpp/releases/tag/b13171) · MIT |

The E5 helper uses NumPy 1.26.4, ONNX Runtime 1.19.2, tokenizers 0.20.3 and packaging 24.2. The setup script installs binary wheels under assets/E5/packages. It does not modify the system Python installation. The build tests the vector dimensions before signing the application.

For a pre-existing local resource directory, set `PAPERAID_RESOURCES` to the path containing E5 and Local when running build.sh. Only use resources you trust. Downloading and redistributing third-party components may involve additional license and notice requirements. Consult the upstream releases and preserve their notices.

If an interrupted download fails verification, remove only the indicated cached file in build/downloads and retry. Never commit the assets, caches, environments, user data or API keys.
