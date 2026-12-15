# Paper-Aid

**读到一篇新论文，它能帮我把手头的研究往前推哪一步？**

Paper-Aid 是一款中文界面的 macOS 研究助手。选一个研究文件夹，平时照常写笔记、聊进展。它会从中整理研究线索，找出值得读的论文，解释作者做了什么、为什么与你的问题有关，并把判断连回原文。

[English overview](#english-overview) · [构建](#从源码运行) · [隐私](#资料和联网) · [GPLv3](LICENSE)

![Paper-Aid 1.3 的 macOS 首页，使用空白资料库](Docs/home.png)

## 同一篇论文，两种读法

假设一篇论文报告说，同一批回答的风格评分提高了，任务正确率却下降了。

- 你在想「怎么把风格和答对任务分开测？」这篇文章的价值在于两个结果走向相反。把同一批回答交给两组人，一组只评风格，另一组按标准答案判对错，就能看清哪种表现发生了变化。
- 你在想「改写提示后，该换到哪一层干预？」这条结果没有比较模型层，无法直接选层。可以对原句和改写句逐层比较，在相同强度和评分规则下看最佳位置是否移动。

这是仓库里的**合成测试情境**。真实推荐会根据选中的论文和已授权的研究上下文生成，页面保留可核对的摘要或页段。

## 工作方式

1. **整理资料**。扫描所选目录，保留原件。研究记忆先展示整体理解，再列出近期问题、长期方向和出处。资料里的作者观点不能直接归给用户。
2. **发现论文**。本地 Qwen 规划检索词、初筛候选，公开索引提供题录。启用 DeepSeek 后还可做内容归类、语义审阅和证据核对。
3. **比较相关性**。多语言 E5 分别编码研究线索和论文内容，以归一化向量点积计算近期、长期相关性。两类信号都有时按权重合成。优先考虑有证据的直接参考，再考虑可迁移方法。
4. **讲清联系**。只为选中的论文生成个性化推荐理由。DeepSeek 失败时保留排序和证据，可重试。点击“下载 PDF”才会向界面所示目录写入文件。仅已选目录里识别出的论文按已读处理。

## 从源码运行

适用环境为 Apple Silicon、macOS 15 或更高版本、Xcode 或 Command Line Tools。完整构建使用系统开发工具提供的 arm64 Python 3.9 和 pip。模型、依赖和构建副本需要数 GB 空间。

```sh
git clone https://github.com/acter12/Paper-Aid.git
cd Paper-Aid
zsh Tools/models.sh
zsh build.sh
open "$(cat build/latest.txt)"
```

- 首次准备资源会从 Hugging Face、GitHub Releases 和 PyPI 下载依赖。大文件缓存在 build/downloads 中，脚本校验模型和推理程序的 SHA-256。详见 [模型与依赖](Docs/models.md)。
- 只想浏览界面时可跳过第一条模型准备命令。缺少 E5 时使用系统或本地词项编码，缺少 Qwen 时不执行本地模型规划和初筛。完整体验建议安装两者。
- 构建脚本在 build 下生成新的临时签名应用，不覆盖已安装版本。源码构建的 E5 使用本机 Python，移动到另一台电脑前需重新检查依赖。
- 在左上角设置中填写自己的 DeepSeek API Key 后即可问答。没有离线问答。未配置时仍可本地整理和使用公开检索。

## 资料和联网

应用默认使用 `~/Library/Application Support/Paper-Aid`，与同名发行版共用数据。首次试用建议选一个只包含样例的文件夹。

| 操作 | 数据范围 |
| --- | --- |
| 整理文件、向量计算 | 在本机保存原件副本、研究记录、缓存与向量计算所需内容 |
| 搜索和下载 | 向 OpenAlex、arXiv、Crossref 等公开服务提交检索词或论文标识，可能从论文来源缓存 PDF |
| 启用 DeepSeek | 允许分析的文件名、内容片段、研究记忆、相关对话及论文证据可能发送到该服务，用量由自己的账户承担 |

密钥通过 macOS 钥匙串保存。使用涉及敏感信息或未发表成果的材料前，请确认自己有权使用相应服务。取消选择目录会停止扫描，已有资料和记忆仍留在本机。模型解读可能出错，请核对原文。

## 开发与测试

```sh
zsh test.sh
```

测试在登录的 macOS 桌面会话中运行。它使用临时资料库、合成 PDF 和模拟 HTTP 回复，覆盖界面导航、草稿、推荐理由、原文绑定、失败重试、切换论文、下载和研究记忆。无需真实密钥。测试通过不代表已经验证在线服务或模型回答质量。

SwiftUI 和 WebKit 入口在 [Sources](Sources)，网页界面在 [Sources/Web](Sources/Web)，模型准备与本地向量编码在 [Tools](Tools)。欢迎通过 [Issues](https://github.com/acter12/Paper-Aid/issues) 反馈问题，请用合成样例复现，提交前移除私人材料、密钥和本地路径。

## English overview

Paper-Aid is a Chinese-language macOS research companion. It connects papers to the questions you are working on and keeps the supporting passages close at hand. Local multilingual E5 ranks papers against short- and long-term interests. Qwen helps plan searches and shortlist candidates. Chat and personalized explanations require your own DeepSeek API key. Public searches and optional cloud analysis send data to external services.

This repository contains the macOS 1.3 source and tests. The application code is licensed under [GNU GPL version 3 only](LICENSE) (SPDX identifier `GPL-3.0-only`). Model weights and third-party runtimes are obtained separately and retain their respective licenses.
