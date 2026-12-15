# Paper-Aid

**English** · [简体中文](README.zh-CN.md)

**Which part of this paper could help with my next experiment?**

Paper-Aid is a research companion for Apple Silicon Macs. Choose a folder of papers and notes, or start with a question. Paper-Aid looks for relevant work, explains how it connects to your research and keeps the original passages beside the recommendation.

[Build on macOS](#build-on-macos) · [Language settings](#language-settings) · [Privacy](#what-leaves-your-mac) · [GPLv3](LICENSE)

![Paper-Aid with an empty library, showing the English home screen, folder controls and chat](Docs/home-en.png)

## One paper, two different questions

Imagine a paper reports that, on the same prompts, a model sounded more like its assigned character while getting fewer tasks right.

**“How can I measure character consistency separately from accuracy?”** The two scores moved in opposite directions. A single overall score could hide that trade-off. Give the same responses to two groups of reviewers. Ask one group to rate the character and the other to check answers against a reference.

**“Should I intervene at a different layer after rewriting the prompt?”** Those results say nothing about which layer to choose. To find out whether the best layer shifts, compare the original and rewritten prompts across layers while keeping intervention strength and scoring fixed.

This example comes from a synthetic [test case](Tests/Reasons.swift). For a real recommendation, open **See evidence** to check the source and judge the explanation for yourself.

## How it works

1. **Build context.** Paper-Aid keeps your originals in place. Memory connects recent questions with longer-term research interests and links them to sources. A paper in a folder counts as read. Its authors’ conclusions are kept separate from your own views.
2. **Find papers.** Local Qwen helps plan queries and shortlist candidates from public indexes. With your permission, DeepSeek can classify materials and check evidence.
3. **Rank candidates.** Multilingual E5 embeds your research context and each paper separately. Normalized dot products measure the match to recent and long-term interests. Paper-Aid combines the available scores and favors direct evidence before suggesting transferable methods.
4. **Explain the pick.** DeepSeek writes a personalized explanation for the selected paper. If it fails, the ranking and evidence stay available for a retry. Use **Download PDF** to save a copy to the folder shown in the app.

## Language settings

Click the gear at the top left or press **⌘,** and open **Settings → Language**. Choose **System default**, **简体中文** or **English**. The default is Chinese for Chinese-language systems and English otherwise. Your choice takes effect immediately and persists across launches.

New answers, paper explanations and research overviews use the selected language. Existing chats, quotes and original files stay in their original language. Switching languages does not send your library to a translation service.

## Build on macOS

Use an Apple Silicon Mac running macOS 15 or later with Xcode or Command Line Tools. A full build uses arm64 Python 3.9 and pip from the macOS developer tools. Allow several GB for the models, dependencies and build copies.

```sh
git clone https://github.com/acter12/Paper-Aid.git
cd Paper-Aid
zsh Tools/models.sh
zsh build.sh
open "$(cat build/latest.txt)"
```

- The setup script downloads dependencies from Hugging Face, GitHub Releases and PyPI. It caches large files in `build/downloads` and checks the model and inference runtime hashes. See [Models and dependencies](Docs/models.md).
- For a quick UI preview, skip `zsh Tools/models.sh`. Without E5, matching falls back to system or local term encoders. Without Qwen, local query planning and shortlisting are unavailable.
- The build script creates an ad hoc signed app under `build/`. It leaves installed copies alone. The source build uses the local Python installation for E5. Check dependencies again before moving it to another Mac.
- Add your own **DeepSeek API key** in Settings for chat and personalized explanations. There is no offline chat. Local organization and public search remain available without a key.

## What leaves your Mac

The app uses `~/Library/Application Support/Paper-Aid` by default. Source builds and installed copies share this library. Start with a folder of sample documents.

| Action | Data involved |
| --- | --- |
| Indexing and ranking | Local copies, research records, caches and embeddings stay on your Mac during local processing. |
| Public search and downloads | Search terms or paper identifiers go to services such as OpenAlex, arXiv and Crossref. Paper-Aid may cache PDFs from their sources. |
| Enabling DeepSeek | File names and excerpts you allow, research memory, relevant chats and paper evidence may go to DeepSeek. Usage is billed to your own account. |

Your API key is stored in macOS Keychain. Check permissions before using confidential or unpublished work. Deselecting a folder stops scanning and retains existing materials and memory on your Mac. Model explanations can be wrong. Check the original passages before relying on them.

## Development

Run `zsh test.sh` from a logged-in macOS desktop session. The suites use isolated libraries, synthetic PDFs and mock HTTP responses. They exercise language switching, drafts, navigation, evidence links, retries, downloads and research memory. They do not require a live key or evaluate live model quality.

The [Swift sources](Sources) host the interface in [WebKit](Sources/Web). [Tools](Tools) contains model setup and the local embedding helper. When [reporting an issue](https://github.com/acter12/Paper-Aid/issues), use synthetic examples and remove private documents, keys and local paths.

## License

The macOS 1.3.1 application code is licensed under [GNU GPL version 3 only](LICENSE) (`GPL-3.0-only`). Model weights and third-party runtimes are distributed separately under their own licenses.
