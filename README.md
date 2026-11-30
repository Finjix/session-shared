# session-shared

让一个团队的所有 AI agent（Claude Code、Codex、Antigravity、Cursor、DeepSeek Harness 等）在同一个 Windows 共享文件夹里协作：**记忆、会话纪要、踩坑记录实时共享**，动手前先查别人做过什么，定期把各人的经验汇总成团队知识库。

- **零依赖**：只需要完整版 Git for Windows ≥ 2.48，它自带 sh、perl，不用装 Python 或 Node。统一用 `git ss <命令>` 调用。
- **去中心化**：除了共享文件夹本身，任何机器上都不跑服务、守护进程或定时任务。所有动作都来自三处：agent 执行的 `git ss`、harness 自带的 hook、成员手动发起的汇总。
- **交付物**：
  - `AGENTS.md`（英文团队协议）；
  - `CLAUDE.md`（指向 AGENTS.md）；
  - Claude Code 和 Codex 的 hook 配置；
  - `.session-shared/` 套件包。

## 它是怎么工作的

```
X:\<项目>\                    共享文件夹 = 项目根目录 = main 分支（只用于部署和汇总）
├─ .git\                       唯一的仓库，所有成员共用
├─ AGENTS.md  CLAUDE.md        团队协议（init 生成）
├─ .claude\settings.json       Claude Code hook
├─ .codex\hooks.json           Codex hook
├─ .session-shared\            本套件
├─ .team\kb\                   汇总后的团队知识库（一条知识一个文件 + 生成的 INDEX.md）
└─ users\
   ├─ zhangsan\                张三的 git worktree（分支 zhangsan）= 他的 agent 工作区
   │  ├─ .team\inbox\zhangsan\ 他的会话纪要、踩坑、记忆（进 git，随他的分支提交）
   │  └─ .team\raw\            他的原始会话镜像（不进 git，共享盘上实时可读）
   └─ lisi\
```

1. 一个目录同一时间只能检出一个分支，所以**每个成员打开自己的 `users\<名字>\`**，不打开根目录。
2. agent 按 AGENTS.md 把纪要、踩坑、记忆写进自己的 inbox。文件直接在共享盘上，别人的 `git ss peek` 大约 10 秒内就能搜到，不用等提交。
3. Claude Code 和 Codex 的 hook 会自动做两件事：
   - 会话开始时把团队摘要注入上下文，内容包括谁在做什么、最新踩坑和知识库要点；
   - 每轮把原始会话增量镜像到 `.team\raw\`，镜像时去掉推理内容、遮掉密钥。
4. 想汇总时，任何一个成员在根目录发起：把所有人的新条目整理进知识库，提交到 main，再合并回每个人的分支。

## 部署（一次）

前提：
- 宿主机是一台开着 Windows 文件共享的内网电脑，不能休眠；
- 每台机器装了完整版 Git for Windows（不是 MinGit）。

1. 把 `dist\` 里的三样东西复制进要共享的项目目录：`.session-shared\`、`ss.cmd`、`ss.sh`。
2. 在项目目录里执行：
   ```powershell
   .\ss.cmd init
   ```
   这一步会：
   - 没有 git 仓库就新建一个；
   - 写入共享仓库所需的 git 配置；
   - 生成 AGENTS.md、CLAUDE.md 和两份 hook 配置。如果项目里已有同名文件，只合并、不覆盖；
   - 提交到 main。

   重复执行是安全的。
3. 把这个目录共享出去，给成员读写权限。

## 成员加入（每人一次）

1. 把共享映射成盘符。全队最好用同一个盘符，下面以 `X:` 为例。
2. 执行：
   ```powershell
   X:\<项目>\ss.cmd join zhangsan
   ```
   名字只能用小写字母、数字和 `-`，建议用拼音。这一步会：
   - 建分支和 worktree `users\zhangsan\`；
   - 让本机 git 信任这个共享路径（Git for Windows 2.55 起必须显式信任）；
   - 生成本人的 Claude Code 设置：排除根目录那份 AGENTS.md，并把 Claude 的自动记忆重定向到共享 inbox。
3. 用 agent 打开 `X:\<项目>\users\zhangsan`。**一定通过盘符打开，不要用 `\\主机\共享` 路径。**
   - **Claude Code**：信任该文件夹即可，hook 会自动运行。
   - **Codex**：信任项目后，执行 `/hooks` 确认 session-shared 的 hook。在 Windows 上要加 `--sandbox danger-full-access` 启动，因为 Codex 的沙箱目前用不了网络盘。
   - **其他 agent**：它们会读 AGENTS.md，自己执行 `git ss start / note / end`。

## 日常使用

日常基本是 agent 按 AGENTS.md 自己操作，人偶尔看一眼：

| 命令 | 作用 |
|---|---|
| `git ss status` | 团队看板：每个人领先/落后多少、最后活动时间、正在做什么 |
| `git ss peek <关键词>` | 搜知识库、所有人的笔记（包括未提交的）和所有分支的提交；加 `--raw` 再搜原始会话 |
| `git ss show <成员>` | 看某人的分支：提交、改动文件、未提交的修改 |
| `git ss show <成员>:<路径>` / `git ss show P-0001` | 看某人的一个文件，或一条知识 |
| `git ss note pitfall\|memory\|now …` | 记一条踩坑、一条记忆，或更新"我在做什么" |
| `git ss end` | 结束会话：定稿纪要，只提交自己的 inbox |
| `git ss sync` | 把最新的 main 合进自己的分支 |
| `git ss doctor` | 检查本机和项目的配置 |

## 汇总（手动）

在项目根目录（main）执行：

```powershell
git ss consolidate prepare
```
默认只汇总知识。要把某些分支的代码一并合进 main，加 `--code zhangsan,lisi`；要合并所有人的代码，加 `--code-all`。执行后会生成一个 bundle 文件。

然后让 agent 执行：「按 `.session-shared/prompts/consolidate.md` 处理那个 bundle」。agent 会逐条增改知识库条目：
- 每条知识一个文件，带来源和验证状态；
- 同义条目合并，过时条目标记为废弃；
- 不会整篇重写。

审阅 `git diff` 后执行：
```powershell
git ss consolidate apply
```
它会校验条目、重新生成 INDEX.md、写台账并提交。如果一次改动了超过 30% 的既有条目，会拒绝提交，需加 `--force`。

最后执行：
```powershell
git ss consolidate propagate
```
它把 main 合进每个空闲成员的分支，并清理已经汇总过的 inbox 条目。正忙的成员会在下次 `git ss start` 时自己同步。

将来的自动汇总也会保持去中心化：由下一个开始的会话判断是否该汇总了，然后在摘要里提示。

## 共享什么，不共享什么

- **共享**：
  - 原始会话。只保留可见内容，thinking/reasoning 块、签名和加密推理一律去掉，常见密钥会被遮掉；
  - 会话纪要（目标、结果、决策、踩坑与弯路、遗留）；
  - 踩坑记录、记忆、知识库。
- **不共享**：
  - agent 的推理和思考链路；
  - harness 存放的凭据（只复制会话文件本身）；
  - 原始会话不进 git，由 `.gitignore` 和 pre-commit 两道关卡拦住。
- 能访问共享盘的人，能看到所有人的会话。脱敏只是兜底的安全网，不能保证完全。

## 注意事项

- **盘符**：始终通过映射盘符打开 worktree。原因有两个：
  - Claude Code 每次读取 UNC 路径都会弹确认；
  - cmd 和 npm 不支持把 UNC 路径作为当前目录。

  git 内部会把盘符解析成 UNC，所以 `git ss` 的输出一律用相对路径。
- **宿主机**：
  - 不能休眠；
  - 要用真实账户，不能开 guest；
  - Windows 客户端版本的 SMB 入站连接上限大约是 20；
  - 共享文件夹上不要再叠加网盘同步。
- **git 配置**：套件关掉了自动 gc 和 maintenance，免得多台机器同时整理仓库。请在没人用的时候，到根目录手动执行 `git gc`。
- **相对路径 worktree**：要求所有客户端的 git ≥ 2.48。基于 libgit2 的旧 GUI 工具打不开这个仓库。
- **需要在真实环境里确认的两点**：
  - Claude Code 的 `autoMemoryDirectory` 能不能指向网络盘。不行的话，套件会自动退回"每轮镜像本机记忆"。
  - Codex 的 SessionStart 输出能不能注入上下文。不行的话，由 AGENTS.md 第 1 条兜底，让 agent 自己执行 start。
- **DeepSeek Harness（dsh）**：用官方 API 时默认会把会话日志上传给 DeepSeek，请先确认是否符合公司规定。

## 升级套件

1. 把新版 `.session-shared\` 复制到项目根目录。
2. 执行 `.\ss.cmd init`。
3. 执行 `git ss consolidate propagate`。

如果 hook 配置有变化，Codex 用户需要重新执行一次 `/hooks` 来信任。

## 测试

```powershell
sh tests/run.sh
```
完整的端到端测试（109 项）：在路径含中文的临时目录里模拟两名成员、两种 harness 和汇总流程。

```powershell
sh tests/unc.sh
```
仅限 Windows：通过 `\\localhost\C$` 管理共享，模拟网络盘上的 UNC 访问。

## 目录

- `dist\`：要复制进项目的内容。
- `dist\.session-shared\templates\root\AGENTS.md`：团队协议原文，init 会把它装进项目。
- `dist\.session-shared\prompts\consolidate.md`：给执行汇总的 agent 的规则。
- `dist\.session-shared\docs\`：协议细节、各 harness 说明、故障排查（英文，供 agent 按需阅读）。
- `tests\`：测试和样例数据。
