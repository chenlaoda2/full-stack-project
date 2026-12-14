# Agent 开发方案（主文档）

> 依据：[fullstack-learning-roadmap.md](../fullstack-learning-roadmap.md) 中列出的 Agent 相关仓库。
> 深挖对象：**`langgenius/dify`**（163k stars）—— 本次实际读取了其仓库结构、`dify-agent/` 子项目源码文档、`openspec/architecture/` 规则书。
> 辅助对象：**`nocobase/nocobase`**（25.3k stars）—— 未深入读源码，仅参考其定位。
> 调研时间：2026-12-14。**结论基于实际读到的文档，没读的部分已标注。**

---

## 目录

- [一、先说结论](#一先说结论)
- [二、为什么选 Dify 而不选 nocobase](#二为什么选-dify-而不选-nocobase)
- [三、Agent 开发的四条路线](#三agent-开发的四条路线)
- [四、推荐路线：借 Dify 的架构思想，自建轻量运行时](#四推荐路线借-dify-的架构思想自建轻量运行时)
- [五、五层架构设计](#五五层架构设计)
- [六、落地到 scenic_pilot 三端](#六落地到-scenic_pilot-三端)
- [七、分阶段实施](#七分阶段实施)
- [八、验收标准](#八验收标准)
- [九、风险与禁忌](#九风险与禁忌)
- [十、子文档索引](#十子文档索引)
- [十一、本次调研的局限](#十一本次调研的局限)

---

## 一、先说结论

**不要从「搭一个 Agent 框架」开始。** 这是绝大多数 Agent 项目失败的方式。

读完 Dify 的架构文档后，最值得学的一点是它的**工程约束**，而不是功能：Dify 把 Agent 运行时拆成「模块声明 Config/State/Capability」+「注册表按名字映射」+「显式资源所有权」，并配了一本有永久 ID 的**架构规则书**（`DIFY-ARCH-01` 这类）。**能力边界写死在结构里，不靠自觉。**

对你的场景，结论是：

> **不引入 Dify 全家桶**（它是完整平台，163k 星意味着极高的复杂度与运维成本），
> 而是**借它的架构思想，在 scenic_pilot 三端之上自建一个轻量 Agent 服务**。
> 用你已有的真实接口当工具 —— 这正是 [roadmap 阶段 6](../fullstack-learning-roadmap.md) 说的「Agent 本质是会调用工具的程序」。

---

## 二、为什么选 Dify 而不选 nocobase

| 维度 | Dify | NocoBase |
|---|---|---|
| 仓库规模 | 163k stars，Monorepo（api/web/docker/e2e/cli/sdks/connectors/skills/openspec） | 25.3k stars |
| Agent 定位 | **有独立 `dify-agent/` 子项目**，基于 **Pydantic AI** 的原生运行时 | 「Agent 写代码、平台提供基座与治理」，偏**业务系统生成** |
| 底层编排 | 自研 Workflow DSL（可视化节点图） | 低代码数据建模 |
| 许可 | Other（需核对） | Other（需核对） |
| 对你的价值 | **架构参考价值极高**（已实测可读） | 参考价值中等（更像另一个 RuoYi 方向） |

**判断**：你要的是「Agent 开发能力」，Dify 的 `dify-agent` 是最直接、最工程化的样本。NocoBase 更像「低代码平台怎么嵌入 AI」，与你的三端场景不符。

> ⚠️ 两者许可证都是 **Other**，不是标准 MIT。**学习架构可以，不要直接 fork 商用**，商用前必须读 LICENSE 原文。

---

## 三、Agent 开发的四条路线

按「掌控力 / 成本」两条轴，有四条路，**它们不是互斥的，而是递进的**：

| 路线 | 做法 | 掌控力 | 成本 | 适合谁 |
|---|---|---|---|---|
| **A. 平台化** | 装 Dify，可视化拖工作流 | 低 | 最低（1 天出 demo） | 验证想法、非技术团队 |
| **B. 框架化** | 用 LangChain / Pydantic AI 等库自己写 | 中 | 中 | 需要定制、但不想造轮子 |
| **C. 自建轻量运行时** | 参考 Dify 结构，自己写核心循环 | 高 | 中高 | **本方案推荐** |
| **D. 自研框架** | 从零设计 Agent 框架 | 最高 | 极高 | 平台型公司，不建议 |

**为什么推荐 C 而不是 B**：路线 B 只会让你「会用库」，遇到工具调用失败、模型超时、上下文超限时，仍然不知道内部发生了什么。C 让你亲手写一遍循环，代价可控（核心循环约 300–500 行），收益是**真正理解 Agent**。

**为什么不是 D**：自研框架的隐藏成本在于「调度、重试、并发、持久化」这些非 AI 部分，Dify 用 `dify-agent` 一个子项目 + 大量规则书才堆稳，个体不值得。

---

## 四、推荐路线：借 Dify 的架构思想，自建轻量运行时

### 4.1 从 Dify 提取的五个核心思想

这五点是我从 `dify-agent/docs/dify-agent/index.md` 实际读到的，**每条都能直接用在轻量版上**：

| # | Dify 的做法 | 你要学的 | 为什么重要 |
|---|---|---|---|
| 1 | **模块声明 `Config` / `State` / `Capability`，一个模块只做一件事** | 每个工具、每个能力独立成模块，禁止「万能工具」 | 防止工具膨胀成几百行的 switch，最后没人敢改 |
| 2 | **注册表按「名字」映射模块，HTTP 输入不能传 import 路径** | 工具只能按白名单名字调用，不能动态加载任意代码 | **安全红线**：否则就是远程代码执行漏洞 |
| 3 | **`deps.services`（借用的客户端）与 `deps.resources`（拥有的资源）严格分离** | 数据库连接是「借用」（不负责关），沙箱/文件句柄是「拥有」（必须 `finally` 释放） | 资源泄漏是 Agent 长期运行的头号事故 |
| 4 | **资源由获取它的能力负责释放，在 `wrap_run` 的 `finally` 里** | 谁申请谁释放，异常和取消都必须释放 | 崩溃时不会留下僵尸进程/孤儿文件 |
| 5 | **架构规则书用永久 ID（`DIFY-ARCH-01`），每条规则有 Rule/Why/Evidence/Test case** | 建自己的 `AGENT-xxx` 规则编号，每条规则必须能被 diff 审查 | 规则会腐烂；有编号 + 证据才能持续维护 |

### 4.2 轻量运行时的最小骨架

```
agent-service/
├─ src/
│  ├─ loop/            核心循环（唯一必须自己写的部分）
│  │  ├─ runner.py     组装模型+工具+历史，跑 Agent 循环
│  │  └─ policy.py     终止条件、最大步数、超时
│  ├─ tools/           工具（每工具一模块，对应思想 1）
│  │  ├─ registry.py   白名单注册表（对应思想 2）
│  │  ├─ scenic.py     景点查询
│  │  ├─ route.py      路线规划
│  │  └─ announcement.py 公告
│  ├─ resources/       资源生命周期（对应思想 3/4）
│  │  └─ lease.py      借用 vs 拥有
│  ├─ llm/             模型网关（重试、超时、降级）
│  ├─ memory/          会话状态持久化
│  └─ api/             HTTP 入口（FastAPI）
└─ tests/
```

**核心循环伪代码（这是全部精华）**：

```python
async def run(agent, user_input, deps):
    history = load_history(agent.id)
    history.append(user_message(user_input))

    for step in range(agent.max_steps):          # 必须有上限，否则死循环
        if step_timeout_exceeded():               # 必须有超时
            return fail("step timeout")

        resp = await llm.chat(history, tools=registry.schemas(agent.enabled))

        if not resp.tool_calls:                   # 无工具调用 = 完成
            return resp.text

        for call in resp.tool_calls:
            tool = registry.get(call.name)        # 白名单查找，找不到就报错
            if tool is None:
                history.append(tool_result(call.id, error="unknown tool"))
                continue                          # 不静默丢弃，要让模型知道
            try:
                result = await tool.run(**call.args)
                history.append(tool_result(call.id, result))
            except Exception as e:
                history.append(tool_result(call.id, error=str(e)))
                # 关键：失败也写回历史，让模型决定下一步，而不是抛给用户

    return fail("max steps exceeded")             # 绝不静默返回空
```

> **`return fail(...)` 这一行是本方案最重要的设计**：roadmap 里写的「失败时不会静默返回空结果」，在这里落实为**每一条异常路径都有明确的失败返回**。

---

## 五、五层架构设计

| 层 | 职责 | 不该做什么 | 对应 Dify 概念 |
|---|---|---|---|
| **L1 入口** | FastAPI 路由、鉴权、租户上下文 | 不写业务逻辑 | `agent-stub` |
| **L2 编排** | 核心循环、终止策略、并发控制 | 不知道具体工具是什么 | `runner` |
| **L3 能力** | 工具实现，一个工具一个模块 | 不直接连数据库（走服务层） | `Capability` / `Toolset` |
| **L4 资源** | 连接池、沙箱、临时凭证 | 不持有业务状态 | `deps.services` / `deps.resources` |
| **L5 状态** | 会话历史、快照 | 不存实时计数器 | `Config` / `State` / Redis |

### 5.1 关键约束（写成规则）

- **L3 不得跨模块互相调用**，只能通过 L1 已有的业务服务
- **L4 的「拥有型资源」必须在 `finally` 释放**，借用型不得关闭
- **计数器不进会话快照**（Dify 明确写了 *session snapshots never restore or share counters*），崩溃后不恢复 —— 宁可失败也不给错误结果
- **工具参数必须校验**（Pydantic / Java Bean Validation），信任边界上的校验永不省略

### 5.2 工具设计的硬规矩

| 规矩 | 反例 | 正例 |
|---|---|---|
| 单一职责 | `do_everything(action, params)` | `list_scenic_spots(area_id, page)` |
| 描述即文档 | 描述写「查询数据」 | 描述写「按区域分页查询景点，返回名称/坐标/ID」 |
| 幂等优先 | `increment_click()` | 读操作为主，写操作需显式确认 |
| 失败可读 | 抛 `NullPointerException` | 返回 `{"error": "景点不存在", "code": "SPOT_NOT_FOUND"}` |
| 有输出上限 | 返回全部 10000 条 | 强制分页，单次最多 50 条 |

---

## 六、落地到 scenic_pilot 三端

这是本方案**与你的真实项目结合**的部分。工具来源就是你的后端已有接口。

### 6.1 工具候选（从后端 controller 实读）

后端 `yudao-module-system` 下 `controller/app/` 的实际包名：

| 业务包 | 适合做成工具 | 理由 |
|---|---|---|
| `scenicSpot` / `shoppingFacilApp` / `amusementRides` | ✅ 查询类 | 只读、幂等、参数简单 |
| `announcement` | ✅ 查询当前公告 | 游客高频问题 |
| `handDrawnPath` | ✅ 路线导航 | 有明确输入输出（起点终点） |
| `nearbyPerformances` | ✅ 附近演出 | 只读 |
| `userAction`（打卡） | ⚠️ 需确认 | **写操作**，必须二次确认 |
| `promo` / `shortcode` | ⚠️ 谨慎 | 涉及支付/跳转，风险高 |

### 6.2 典型 Agent 场景

**「景区智能导游」**——这是三端现有能力最自然的组合：

```
用户问：「附近有什么好玩的？」
  ↓
工具 1：get_user_location()              ← 前端传入
工具 2：list_nearby_attractions(lat,lng,radius)  ← scenicSpot / amusementRides
工具 3：get_announcement(tenant_id)      ← announcement（是否有临时闭园）
  ↓
LLM 组织回答（带距离、是否收费、等待时间）
```

**为什么这个场景合适**：
- 全部是**只读工具**，失败代价低
- 复用三端已有接口，**零新增后端模块**
- 有多步推理（先定位、再筛选、再综合），能体现 Agent 价值
- 租户隔离天然存在（`tenant_id`），不会有跨景区数据泄漏

### 6.3 与三端的接入位置

| 端 | 接入方式 | 注意 |
|---|---|---|
| **H5**（uni-app） | 页面内嵌对话组件，调 Agent HTTP 接口 | 小程序端要注意包体积，**不要把 SDK 塞进主包** |
| **管理端** | 独立「AI 助手」页，或嵌入现有页面侧栏 | 走现有权限体系 |
| **后端** | Agent 服务独立部署，后端只提供工具接口 | **不要让后端承载 Agent 循环**，否则耦合 |

> **架构决定**：Agent 服务是**独立服务**，通过 HTTP 调用后端。好处是三端都能接、可独立升级、可单独限流。坏处是多一个部署单元——但这个代价值得。

---

## 七、分阶段实施

| 阶段 | 目标 | 周期 | 产出 | 验收 |
|---|---|---|---|---|
| **P0 打地基** | 核心循环跑通 | 1 周 | 能对话 + 1 个工具 | 问「有哪些景点」能返回真实数据 |
| **P1 工具化** | 3–5 个只读工具 | 1 周 | 工具注册表 + 白名单 | 工具名写错时**明确指出**，不崩溃 |
| **P2 可靠性** | 失败、超时、超限全覆盖 | 1 周 | 重试/超时/步数上限 | 断开网络时返回明确错误，**不是空字符串** |
| **P3 会话** | 多轮 + 历史持久化 | 1 周 | 会话存储 | 重启服务后历史不丢、上下文不串 |
| **P4 接入** | H5 + 管理端 | 1 周 | 前端对话组件 | 真机可用，首屏不被拖慢 |
| **P5 治理** | 规则书 + 可观测 | 1 周 | `AGENT-xxx` 规则 + 日志追踪 | 能从一次失败回答追到具体哪次工具调用 |

**总计约 6 周**（不含反复调试）。**P2 不要跳过**——这是「玩具」和「能用」的分界线。

---

## 八、验收标准

不满足以下全部，不算完成：

1. **失败不静默**：任何异常路径都返回结构化错误，绝不返回空结果或空对话
2. **有上限**：最大步数、单步超时、总超时，三者都有
3. **工具白名单**：HTTP 输入无法注入工具名/import 路径
4. **资源不泄漏**：连续 1000 次调用后，句柄数不增长
5. **可追溯**：每次回答能查到用了哪些工具、每步耗时、哪步失败
6. **租户隔离**：A 景区的 Agent 绝不返回 B 景区数据（用错 `tenant_id` 能被测试抓到）
7. **成本可控**：单次对话 token 上限，超出截断而非报错

---

## 九、风险与禁忌

| 风险 | 说明 | 对策 |
|---|---|---|
| **静默失败** | Agent 是最容易「假装成功」的系统 | 见验收 1，写进规则书 |
| **工具膨胀** | 20 个工具后模型选错率飙升 | 按场景分组启用，不要全量暴露 |
| **成本失控** | 多轮 + 长上下文，单次可能几毛到几块 | token 上限、历史截断、缓存 |
| **许可证** | Dify / NocoBase 都是 Other | 只学架构，不 fork 商用 |
| **安全** | 工具能操作真实数据 | 只读优先；写操作二次确认；参数强校验 |
| **幻觉** | 模型编造不存在的景点 | 工具返回的数据必须原样进上下文，并附来源 |

**禁忌**：
- ❌ 不要让 Agent 直接连数据库
- ❌ 不要给 Agent 无限制的 SQL / Shell / HTTP 任意调用能力
- ❌ 不要在 `main` 分支直接改（沿用三端 `dev-2.0` 约定）

---

## 十、子文档索引

| 文档 | 内容 |
|---|---|
| [agent-architecture-dify.md](./agent-architecture-dify.md) | **Dify Agent 架构深度解剖**：模块机制、资源所有权、规则书体系、可借鉴清单 |
| [agent-implementation.md](./agent-implementation.md) | **落地实施细节**：目录结构、工具定义模板、失败处理、测试策略、与三端对接 |

---

## 十一、本次调研的局限

诚实说明我读了什么、没读什么：

**实际读过的**（原文）：
- `dify` 仓库顶层结构（api / web / dify-agent / dify-agent-runtime / skills / connectors / openspec / e2e / sdks）
- `dify/AGENTS.md`、`dify-agent/AGENTS.md`、`dify-agent/README.md`
- **`dify-agent/docs/dify-agent/index.md`（完整，这是架构核心）**
- `openspec/architecture/README.md`（规则书体系与 7 类规则索引）

**没读的**：
- `dify-agent/src/dify_agent` 的具体源码实现（只看目录）
- `dify-agent-runtime` 与 `dify-agent` 的区别
- `connectors/`、`skillett` 的具体协议
- NocoBase 的任何源码
- Dify 的 Workflow DSL 细节（roadmap 提到要读，本次未深入）

**因此**：本方案的「架构思想」部分依据充分；「具体实现细节」部分是**基于这些文档的推断**，落地时需自行验证 API 契约。

---

*生成于 2026-12-14。*
