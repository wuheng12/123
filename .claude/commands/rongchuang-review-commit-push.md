---
description: 双智能体审核产物 → 按用户指定的 commit message 提交到本地 git → 推送到远程 GitHub
argument-hint: "[commit message]"
---

按项目根目录 `CLAUDE.md` 中「产物审核、提交与推送流程（命令：`rongchuang-review-commit-push`）」执行本次命令：

1. **双智能体并行审核**：先确定本次任务生成的全部产物，然后并行启动两个自定义子智能体（`subagent_type: ai-review-agent` 与 `subagent_type: my-review-agent`，定义见 `.claude/agents/`）审查：
   - **AI-Review-Agent**（"你帮我审查一遍"）：独立审查者视角全面审查产物（正确性、完整性、与需求和代码现状的一致性、可执行性/可复现性），输出问题清单和结论（通过 / 需修改）。
   - **My-Review-Agent**（"我自己审查一遍"）：用户/业务方视角验收审查（是否满足用户需求、默认决定与待确认项是否合理、有无遗漏或风险），输出问题清单和结论（通过 / 需修改）。
   - 有必须修改项则先修改并重新送审，直到两个智能体都给出通过结论后才能进入下一步。
2. **提交到本地 git 仓库**：commit message 使用用户在命令后提供的参数：`$ARGUMENTS`；若为空或未提供，必须先询问用户，不得自行编造。用路径限定方式只提交本次产物的文件，不夹带工作区其他无关改动：
   `git add -- <产物路径...> && git commit -m "<用户指定的消息>" -- <产物路径...>`
3. **推送到远程 GitHub 仓库**：推送到 `git@github.com:wuheng12/123.git` 的 `master` 分支；使用 `CLAUDE.md` 中记录的 `D:/python315/Git` + sh shim + SSH（443 端口）命令执行推送。若推送被拒（远程有本地没有的提交），先 fetch 并在不 force push 的前提下合并远程历史再推送；推送后确认远程 `master` 指向本地 `HEAD`。
