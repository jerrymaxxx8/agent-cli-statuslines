<div align="center">

# agent-cli-statuslines

**同一套状态栏设计，用在三个 AI 编程命令行工具上：Claude Code、Codex 和 Antigravity CLI。**

模型、上下文、5 小时和每周额度（带重置倒计时）、运行状态、版本号，三个工具里顺序和配色完全一致。换新 Mac 时一条命令就能恢复。

[![Claude Code](https://img.shields.io/badge/Claude%20Code-statusLine-D97757)](#claude-code)
[![Codex](https://img.shields.io/badge/Codex-status%20line%20provider-1f2328)](#codex)
[![Antigravity CLI](https://img.shields.io/badge/Antigravity%20CLI-statusLine-4285F4)](#antigravity-cli)
[![许可证：MIT](https://img.shields.io/badge/license-MIT-2da44e)](LICENSE)

[English](README.md) · **简体中文**

[效果](#效果) · [字段](#各字段的含义) · [安装](#安装) · [新电脑](#在新-mac-上恢复) · [原理](#各自的实现方式) · [自定义](#自定义)

</div>

> [!NOTE]
> 本项目与 Anthropic、OpenAI、Google 均无关联。

## 效果

<p align="center"><img src="docs/assets/preview.svg" alt="深色终端里的三条状态栏：Claude Code 显示 Opus 5.5 high、上下文 23%、5h 88%、周 53%、费用 0.49 美元和版本；Codex 显示 gpt-6-luna xhigh priority、上下文 31%、5h 80%、周 62%、Idle、Auto 和版本；Antigravity CLI 显示 Gemini 4 Neon xhigh、上下文 9%、5h 81%、周 64%、A/O 100%/92%、Ready、Auto 和版本" width="100%"></p>

图中数字是示例数据，画面由真实脚本对这些数据的输出生成（[`tools/preview.py`](tools/preview.py)）。

## 各字段的含义

| 字段 | 颜色 | 示例 | 含义 |
| :-- | :-- | :-- | :-- |
| 模型与推理档位 | 橙 | `Opus 5.5 high` | 当前模型和推理档位（Codex 还会显示服务档位） |
| 上下文 | 绿 | `上下文 23%(230k/1M)` | 上下文窗口已用比例，括号里是已用 token / 窗口大小 |
| 5 小时额度 | 蓝 | `5h 88%(3h31m)` | 5 小时窗口**剩余**额度，括号里是距离重置的时间 |
| 每周额度 | 蓝 | `周 53%(4d4h)` | 本周剩余额度和距离重置的时间 |
| 状态 | 紫 | `Ready`、`Idle` | 工具报告的 agent 当前状态（Codex 和 agy） |
| 模式 | 黄 | `Auto` | 审批模式或循环模式（Codex 和 agy） |
| 版本 | 白 | `v2.1.345` | 命令行工具的版本 |

各工具独有的部分：

- **Claude Code**：不显示状态和模式，改为显示本会话费用（`费用 $0.49`，是 Claude Code 按 API 价格折算的参考值）。
- **Codex**：审批模式显示为 `Read`、`Ask`、`Auto`（自动审查）或 `Full`。
- **Antigravity CLI**：还会显示另一个模型池的额度（用 Gemini 时显示 `A/O`，即 Anthropic/OpenAI 模型；反过来显示 `Gem`）；agy 报告费用和 AI 积分时也会显示；以及循环模式（`Auto`、`Plan`、`Accept-Edits`）。

工具没有提供的字段直接省略，不会显示空白。

## 安装

要求：macOS，有 `/usr/bin/jq`（较新的 macOS 自带）；Codex 还需要 `python3`（来自 Xcode 命令行工具）。实际使用的版本是 Claude Code 2.1.345、Codex 0.174.0、agy 1.5.25。

```sh
git clone https://github.com/jerrymaxxx8/agent-cli-statuslines.git ~/GitHub-Projects/agent-cli-statuslines
cd ~/GitHub-Projects/agent-cli-statuslines
./install.sh                 # 三个都装
./install.sh claude codex    # 或只装其中几个：claude、codex、agy
```

装完后，重启正在运行的这几个命令行工具。

| 工具 | 脚本链接到 | 写入的设置 |
| :-- | :-- | :-- |
| Claude Code | `~/.claude/statusline.sh` | `~/.claude/settings.json` 中的 `statusLine` |
| Codex | `~/.codex/statusline/statusline.py` | `~/.codex/config.toml` 中：`[features]` 下的 `tui_extensions_statusline`，`[tui]` 下的 `status_line_provider`、`status_line`、`status_line_use_colors`，以及 `[mcp_servers.codex-statusline]` 服务 |
| Antigravity CLI | `~/.config/agy/statusline.sh` | `~/.gemini/antigravity-cli/settings.json` 中的 `statusLine` |

安装脚本会做什么、不会做什么：

- 脚本以**符号链接**的形式指向克隆下来的仓库，所以 `git pull` 一次，三个状态栏都会更新。请保持仓库位置不变；如果挪了位置，重新运行一次 `./install.sh`。
- 链接位置上原有的文件会被挪成 `<文件名>.bak-<时间>`，不会删除。
- 设置只有在不一致时才会改写，改写前先备份；其他设置原样保留。Codex 的配置由 [`tools/codex_toml.py`](tools/codex_toml.py) 逐行修改；如果对应设置的写法它无法安全修改，就会停下，不做任何改动。
- 重复运行不会有任何改动。

[`claude-code/settings.example.json`](claude-code/settings.example.json)、[`codex/config.example.toml`](codex/config.example.toml) 和 [`antigravity-cli/settings.example.json`](antigravity-cli/settings.example.json) 列出了同样的设置，供手动配置参考。

## 在新 Mac 上恢复

```sh
git clone https://github.com/jerrymaxxx8/agent-cli-statuslines.git ~/GitHub-Projects/agent-cli-statuslines
~/GitHub-Projects/agent-cli-statuslines/install.sh
```

这样就完成了，三个状态栏和旧电脑上一模一样。

以后要修改状态栏，直接改仓库里的文件（或者通过链接改，它们是同一个文件），然后提交、推送。其他电脑上 `git pull` 一下即可。

## 各自的实现方式

### Claude Code

Claude Code 运行 `statusLine` 里配置的命令，通过标准输入传入当前会话的 JSON。[`statusline.sh`](claude-code/statusline.sh) 用一次 `jq` 解析，输出一行彩色文字。终端支持真彩色时用真彩色，否则退回 256 色；能在 macOS 自带的 bash 3.2 上运行。

### Codex

Codex 的状态栏不是运行一条命令。打开实验功能 `tui_extensions_statusline` 后，它会请 `status_line_provider` 指定的 MCP 服务来绘制底栏。[`statusline.py`](codex/statusline.py) 就是这个服务：一个只用 Python 标准库、通过标准输入输出通信的 JSON-RPC 小程序。Codex 每次调用 `resources/read` 时，在 `_meta["com.openai/codex-statusline-state"]` 里传入会话状态，脚本返回一行带颜色的文字片段。

由于这是实验功能，以后的 Codex 版本可能会改名或改变用法。如果某次升级后状态栏消失了，请查看 Codex 的更新说明。

### Antigravity CLI

agy 和 Claude Code 一样，运行 `statusLine` 里的命令并通过标准输入传入 JSON。[`statusline.sh`](antigravity-cli/statusline.sh) 是一个单独的 `/usr/bin/jq` 程序，不启动其他进程，也不联网。同一个值它会接受几种字段名（比如额度可以是 `remaining_fraction`、`remaining_percentage` 或 `used_percentage`），所以 agy 换个字段名报告时也能继续工作；它还会挑出属于当前所用模型系列的额度。

## 自定义

- **颜色**：定义在每个脚本的开头。
- **倒计时和 token 数的格式**：在每个脚本里的几个小函数中。
- 改完后运行 `python3 tools/preview.py`，用真实脚本重新生成 [`docs/assets/preview.svg`](docs/assets/preview.svg)。

## 卸载

```sh
./uninstall.sh               # 三个都卸载
./uninstall.sh codex         # 或只卸载其中几个
```

它会先备份设置文件，再删除指向本仓库的链接和 `install.sh` 添加的设置。`install.sh` 留下的备份文件不会删除，需要时可以手动恢复以前的状态栏。

## 文件

```
claude-code/      statusline.sh、settings.example.json
codex/            statusline.py、config.example.toml
antigravity-cli/  statusline.sh、settings.example.json
install.sh / uninstall.sh
tools/codex_toml.py   修改 ~/.codex/config.toml 中的单行设置
tools/preview.py      生成 docs/assets/preview.svg
```

## 许可证

[MIT](LICENSE)
