# Dify Agent 架构深度解剖

> 来源：`langgenius/dify` 仓库，实际读取 `dify-agent/docs/dify-agent/index.md`、`dify-agent/AGENTS.md`、`openspec/architecture/README.md`。
> 本文只讲**可迁移的架构思想**，不讲功能用法。
> 阅读顺序建议：先看 §二 的模块机制，再看 §四 的规则书 —— 后者的价值更高。

---

## 一、Dify 的仓库版图（实测）

```
dify/
├─ api/                    后端 API（Python，FastAPI + Celery）
├─ web/                    前端（Next.js）
├─ dify-agent/             ★ 独立 Agent 后端（Pydantic AI）
├─ dify-agent-runtime/     Agent 运行时（与 dify-agent 分列）
├─ cli/                    命令行（dify-agent 命令）
├─ connectors/             连接器
├─ skills/                 技能（含 difyctl）
├─ openspec/               ★ 规格与架构规则书
├─ packages/               共享包
├─ sdks/                   SDK
├─ e2e/                    端到端测试
└─ docker/                 部署资产
```

**第一个值得学的点**：Agent 不是塞在后端里的一个模块，而是**独立子项目**（`dify-agent/`），有自己的 `Makefile`、`pyproject.toml`、`uv.lock`、测试目录、文档站点（mkdocs）。

> **启示**：Agent 服务应当独立演进，不要和业务后端混在一个工程里。

---

## 二、核心机制：模块声明模型

这是 `dify-agent` 最值得抄的设计。

### 2.1 一个模块 = Config + State + 一个能力

> 原文：*"Each module declares Pydantic `Config`, `State`, and exactly one native `Capability` or `Toolset`."*

| 概念 | 含义 | 谁拥有 |
|---|---|---|
| **Config** | 该模块的配置，**一次运行内只读**，来自当前请求 | 请求方 |
| **State** | 该模块的状态，可读写，但**校验模型是副本** | 模块自己 |
| **Capability / Toolset** | 模块的能力实现，**恰好一个** | 模块自己 |

**「exactly one」是硬约束** —— 一个模块只能提供一种能力。这直接堵死了「万能工具模块」。

### 2.2 注册表按名字映射

> 原文：*"The server registry maps a name to a module. Names identify configuration, state and instances... **HTTP input cannot supply an import path.**"*

- 名字 → 模块，是**白名单**
- **HTTP 输入不能提供 import 路径**（这是防 RCE 的关键）
- 别名（alias）可复用同一模块但**状态独立**

实际注册的生产名字（原文列举）：

```
agent_soul_prompt, workflow_node_job_prompt, workflow_user_prompt,
agent_app_user_prompt, execution_context, runtime, shell, config,
history, llm, tools, core_tools, knowledge, output, read_media
```

### 2.3 State 的写回是显式的

> 原文：*"validated models are copies, so mutations require explicit `entry["state"] = state.model_dump(mode="json")` writeback."*

**状态修改不会自动生效**，必须显式写回。这是一条很聪明的设计：

- 防止「改了个局部变量以为改了状态」的隐蔽 bug
- 让每次状态变更都是**一次显式的、可审查的动作**

> **启示**：如果你的 Agent 用 `dict` 存会话状态，很容易出现「改了但没存」；强制显式写回能消灭这类 bug。

### 2.4 有状态工具的并发限制

> 原文：*"Stateful tools that read and modify across awaits execute sequentially."*

**跨 `await` 读写状态的工具必须串行执行**。这是正确的一致性选择——并行执行会导致状态竞争。

> **启示**：你的工具如果有「读-改-写」语义，必须串行。只读工具才可以并行。

---

## 三、资源所有权模型（最容易被忽视，最容易出事）

Dify 把依赖分成两个**严格分离**的集合：

| 集合 | 内容 | 释放责任 |
|---|---|---|
| **`deps.services`** | 生命周期客户端、服务器设置 | **借用**，不负责关闭 |
| **`deps.resources`** | 操作租约、shell 会话、临时凭证 | **拥有**，必须释放 |

> 原文：*"The capability that acquires a resource releases it in `wrap_run` using `finally`, including failures and cancellation."*

三条硬规则：
1. **谁获取，谁释放**
2. **在 `wrap_run` 的 `finally` 里释放**
3. **失败和取消都算**（不是只有成功路径才释放）

### 3.1 计数器为什么不进快照

> 原文：*"Limited Dify operations reserve from one event-loop-local counter store... **session snapshots never restore or share counters.**"*
>
> *"Active execution and counters have no crash-recovery or cross-process handoff contract."*

**这是全篇最值得抄的设计决策。**

普通做法是把「已用额度」存进 Redis/数据库，崩溃后恢复。Dify 明确**不这么做**：

- 计数器是**事件循环本地**的
- 快照**不恢复、不共享**计数器
- 崩溃 = 不恢复 = **宁可失败，也不给错误结果**

> **为什么正确**：如果崩溃后恢复计数器，可能出现「额度被重复计算」或「绕过限制」的安全问题。**「不复原」比「复原错了」安全。**

### 3.2 沙箱与路径隔离

> 原文：*"When path isolation is enabled, Landlock setup errors **abort the job** before its user script executes."*

Landlock（Linux 沙箱）配置失败时，**直接中止任务**，绝不在无隔离的情况下继续执行。

> **启示**：安全机制「配置失败」时，默认行为必须是**拒绝**（fail-closed），不是降级继续（fail-open）。

---

## 四、规则书体系（比架构本身更有价值）

`openspec/architecture/` 是**整仓库的常设规则书**。它的设计值得任何团队照搬。

### 4.1 规则从哪来

> 原文两条来源：
> 1. **git 历史里的修复与优化** —— 每个 bug 修复隐含一条「本可以避免它的规则」
> 2. **仓库已经文档化或强制执行的约定** —— AGENTS.md、importlinter、guard 脚本、lint 配置

**关键**：规则不是「最佳实践摘抄」，而是**从真实事故中提炼的**，每条都附 commit 证据。

### 4.2 规则格式（四段式）

```
### <ID> — <一句话祈使句规则>

**Rule.** MUST / MUST NOT 声明，精确到可以拿 diff 去审
**Why.** 不这样做会出什么事（从用户/运维/账单角度）
**Evidence.** commit（短哈希 + 主题 + 错在哪 + 修了什么）/ 约定来源
**Test case.** 已有的测试 / CI 守卫 / lint 规则，或 "Gap:" + 应该补的检查
```

### 4.3 七类规则索引（实测）

| 前缀 | 文件 | 规则数 | 管什么 |
|---|---|---|---|
| `DIFY-ARCH` | backend-layering-and-typing | 10 | 导入方向、错误在哪变 HTTP、模块内聚、枚举与类型逃逸、`None` vs falsy、边界校验、UTC、模型与会话 |
| `DIFY-DATA` | data-access-and-concurrency | 14 | 属主作用域、事务归属、事务内不做慢操作、提交后生效、原子检查写入、分页、语句数、可移植性、共享进程状态 |
| `DIFY-SEC` | security-and-authorization | 11 | 每操作权限、授权校验过的输入、不缓存决策、凭证生命周期、Host 头、限流、SSRF 安全、枚举、安全消息与日志 |
| `DIFY-EXT` | external-services-and-contracts | 7 | 类型化注册客户端、跨服务工作归属、稳定错误码、模型派生 schema、生成物钉版、超时与连接复用 |
| `DIFY-WEB` | web-data-and-state | 13 | 派生状态、轮询、缓存策略、错误归属、服务端搜索、URL 状态、先存后关 |
| `DIFY-UI` | web-components-and-i18n | 12 | 确认流程、对话框生命周期、焦点、草稿对话框、组件结构、i18n、导出与循环引用 |
| `DIFY-TEST` | testing-and-ci | 11 | 规格到测试的链接、本地门禁、真实对象与忠实假件、行为级测试、确定性 |

### 4.4 两条流程义务（照搬即可）

> 1. **一个改动要引用它所依赖的规则。** PR 描述的设计部分列出规则 ID，例如 "new token endpoint: DIFY-SEC-01, DIFY-SEC-05, DIFY-DATA-05"。审查者**就按这些规则审 diff**。
> 2. **一个 bug 修复要教点什么。** 要么给它破坏的规则**补一条证据**，要么**新增一条规则**。两者都不做的，必须在描述里说明原因（"typo, no rule applies"）。

### 4.5 「Known gaps」章节

规则书里专门有一节列**已知缺口**——没有守卫覆盖的风险点，每个都从它削弱的那条规则处链接过来。

> 示例：*"No guard for owner scoping. Nothing finds a statement on a tenant-owned model that lacks the tenant predicate (DIFY-DATA-01)..."*

**这是极其诚实且有用的做法**：承认规则不完美，并记录缺口，而不是假装全都覆盖了。

---

## 五、可迁移清单（给你的实施建议）

按「投入产出比」排序，**前四条建议必做**：

| # | 借鉴什么 | 怎么用 | 成本 |
|---|---|---|---|
| 1 | **失败不静默** | 所有异常路径返回结构化错误 | 低 |
| 2 | **工具白名单 + 名字映射** | 禁止 HTTP 传工具名/路径 | 低 |
| 3 | **资源所有权分离** | 借用 vs 拥有，`finally` 释放 | 低 |
| 4 | **规则书 + 永久 ID** | 建 `AGENT-xxx` 编号 | 中 |
| 5 | 模块 Config/State/Capability 三件套 | 一模块一能力 | 中 |
| 6 | State 显式写回 | 消灭「改了没存」的 bug | 低 |
| 7 | 有状态工具串行 | 读-改-写必须串行 | 低 |
| 8 | 计数器不进快照 | 崩溃不复原，宁可失败 | 中（需想清业务语义） |
| 9 | fail-closed 安全默认 | 隔离配置失败就中止 | 低 |
| 10 | Known gaps 章节 | 诚实记录未覆盖风险 | 低 |

### 建议的自建规则编号方案

```
AGENT-LOOP   核心循环（步数上限、超时、终止条件）
AGENT-TOOL   工具定义（单一职责、描述、参数校验、输出上限）
AGENT-SEC    安全（白名单、只读优先、写操作确认、参数注入）
AGENT-RES    资源（借用/拥有、finally 释放、泄漏检测）
AGENT-STATE  状态（显式写回、快照语义、不恢复计数器）
AGENT-OBS    可观测（追踪、成本、失败归因）
AGENT-TEST   测试（失败路径、超时、工具选择准确率）
```

规则格式照抄 Dify 的四段式（Rule / Why / Evidence / Test case），**但 Evidence 用你自己的 commit**。

---

## 六、我没有读到的部分（诚实边界）

| 项 | 状态 |
|---|---|
| `dify-agent/src/dify_agent` 源码实现 | ❌ 只看目录，未读代码 |
| `dify-agent-runtime/` 与 `dify-agent/` 的职责划分 | ❌ 未确认 |
| `connectors/` 协议 | ❌ 未读 |
| `skills/difyctl` 的具体能力 | ❌ 未读 |
| Workflow DSL 结构（roadmap 提到要读） | ❌ 本次未深入 |
| `dify-agent/nojekyll` 之外的部署细节 | ❌ 未读 |
| 许可证原文细节（`Other` 具体是什么） | ❌ 未读 |

**所以**：§二~§四 的机制描述**有原文依据**；§五 的可迁移清单是**基于原文的工程判断**，落地时需结合你自身验证。

---

*生成于 2026-12-14。原文引自 `langgenius/dify` main 分支。*
