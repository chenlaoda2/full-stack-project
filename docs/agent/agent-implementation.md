# Agent 落地实施细节

> 主文档：[agent-development-plan.md](./agent-development-plan.md)　架构解剖：[agent-architecture-dify.md](./agent-architecture-dify.md)
> 本文是**动手写代码时照着做**的那份。所有代码为骨架示意，不是可直接运行的成品。

---

## 一、技术选型

| 决策点 | 选择 | 理由 | 替代方案 |
|---|---|---|---|
| 语言 | **Python 3.12+** | LLM 生态最全（Pydantic AI / 官方 SDK） | - |
| Web 框架 | **FastAPI** | 与 Dify 一致，异步友好 | Flask（不推荐） |
| 模型抽象 | **Pydantic AI** | Dify Agent 用的就是它，可对照学 | 原生 SDK（更透明但重复劳动） |
| 参数校验 | **Pydantic v2** | 工具参数强校验的必需品 | - |
| 包管理 | **uv** | 与 Dify 一致，快 | pip / poetry |
| 测试 | **pytest + pytest-asyncio** | 标准 | - |
| 部署 | Docker + docker compose | 与三端运维一致 | - |

> **为什么用 Pydantic AI 而不是直接调 SDK**：你同时想「学架构」，Pydantic AI 是 Dify 的选择，读它的代码和用它的 API 能形成闭环。**但核心循环仍要自己写**，不要只当胶水。

---

## 二、目录结构

```
agent-service/
├─ pyproject.toml
├─ Dockerfile
├─ Makefile
├─ .env.example
├─ src/agent_service/
│  ├─ __init__.py
│  ├─ main.py                  FastAPI 入口（L1）
│  ├─ config.py                配置（Pydantic Settings）
│  ├─ loop/                    核心循环（L2）
│  │  ├─ runner.py             ← 精华都在这里
│  │  ├─ policy.py             终止/超时/步数策略
│  │  └─ types.py              Message / ToolCall / RunResult
│  ├─ tools/                   能力层（L3）
│  │  ├─ base.py               Tool 抽象
│  │  ├─ registry.py           白名单注册表
│  │  ├─ scenic.py             景点
│  │  ├─ route.py              路线
│  │  └─ announcement.py       公告
│  ├─ resources/               资源层（L4）
│  │  ├─ lease.py              借用 vs 拥有
│  │  └─ http_client.py        后端 API 客户端（借用）
│  ├─ llm/                     模型网关
│  │  ├─ client.py
│  │  └─ retry.py
│  ├─ memory/                  状态层（L5）
│  │  └─ session.py
│  └─ obs/                     可观测
│     └─ trace.py
└─ tests/
   ├─ unit/                    纯逻辑
   ├─ integration/             真接口（CI 才跑）
   └─ failure/                 ★ 失败路径专项
```

---

## 三、核心代码骨架

### 3.1 Tool 抽象（一工具一模块）

```python
# src/agent_service/tools/base.py
from abc import ABC, abstractmethod
from pydantic import BaseModel, Field
from typing import ClassVar, Generic, TypeVar

ArgsT = TypeVar("ArgsT", bound=BaseModel)

class Tool(ABC, Generic[ArgsT]):
    """一个工具 = 名字 + 描述 + 参数模型 + 执行逻辑。
    约束：单一职责，参数强校验，输出有上限。
    """
    name: ClassVar[str]
    description: ClassVar[str]
    args_model: ClassVar[type[BaseModel]]
    requires_confirm: ClassVar[bool] = False   # 写操作必须置 True

    @abstractmethod
    async def run(self, args: ArgsT, deps: "Deps") -> dict:
        ...

    def schema(self) -> dict:
        """给 LLM 的工具描述（OpenAI function calling 格式）"""
        return {
            "name": self.name,
            "description": self.description,
            "parameters": self.args_model.model_json_schema(),
        }
```

### 3.2 具体工具示例

```python
# src/agent_service/tools/scenic.py
from pydantic import BaseModel, Field, field_validator
from .base import Tool

class ListScenicArgs(BaseModel):
    area_id: int | None = Field(default=None, description="区域ID，不传为全部")
    lat: float | None = Field(default=None, description="纬度，用于距离排序")
    lng: float | None = Field(default=None, description="经度，用于距离排序")
    page_size: int = Field(default=10, ge=1, le=50, description="条数，最大50")

    @field_validator("lat")
    @classmethod
    def check_lat(cls, v):
        if v is not None and not (-90 <= v <= 90):
            raise ValueError("纬度必须在 -90 到 90 之间")
        return v

class ListScenicSpots(Tool[ListScenicArgs]):
    name = "list_scenic_spots"
    description = (
        "按区域或位置分页查询景点。"
        "返回每个景点的 spotId、名称、经纬度、距离（如传了坐标）。"
        "最多返回 50 条，如果需要更多请翻页。"
    )
    args_model = ListScenicArgs

    async def run(self, args: ListScenicArgs, deps) -> dict:
        # 关键：通过 projects 的 http 客户端借用后端连接，不自己建连接
        resp = await deps.http.get(
            "/app-api/system/scenic-spot/list",
            params=args.model_dump(exclude_none=True),
            headers={"tenant-id": str(deps.tenant_id)},
        )
        return {"spots": resp["data"][:50], "total": resp["total"]}
```

### 3.3 注册表（白名单）

```python
# src/agent_service/tools/registry.py
from .base import Tool

class ToolRegistry:
    """白名单注册表。HTTP 输入只能提供「名字」，不能提供路径。"""

    def __init__(self):
        self._tools: dict[str, Tool] = {}

    def register(self, tool: Tool) -> None:
        if tool.name in self._tools:
            raise ValueError(f"工具重名: {tool.name}")
        self._tools[tool.name] = tool

    def get(self, name: str) -> Tool | None:
        # 只认已注册的名字；未知工具返回 None，由循环写入错误观察
        return self._tools.get(name)

    def schemas(self, enabled: list[str]) -> list[dict]:
        # 只暴露当前场景启用的工具，避免 20 个工具选错率飙升
        return [self._tools[n].schema() for n in enabled if n in self._tools]
```

### 3.4 核心循环（重点看错误处理）

```python
# src/agent_service/loop/runner.py
import asyncio
from .types import RunResult, ToolCall

async def run(agent, user_input: str, deps) -> RunResult:
    history = await deps.session.load(agent.session_id)
    history.append({"role": "user", "content": user_input})

    tools = deps.registry.schemas(agent.enabled_tools)

    for step in range(agent.max_steps):
        # 1) 单步超时 —— 必须有
        try:
            resp = await asyncio.wait_for(
                deps.llm.chat(history, tools=tools),
                timeout=agent.step_timeout,
            )
        except asyncio.TimeoutError:
            return RunResult.failed(
                code="STEP_TIMEOUT",
                message=f"第 {step + 1} 步超时（{agent.step_timeout}s）",
                history=history,
            )

        # 2) 没有工具调用 = 完成
        if not resp.tool_calls:
            history.append({"role": "assistant", "content": resp.text})
            await deps.session.save(agent.session_id, history)
            return RunResult.ok(text=resp.text, history=history)

        # 3) 逐个执行工具；未知工具不崩、不静默
        for call in resp.tool_calls:
            result = await _execute_tool(call, deps, agent)
            history.append(result)

    # 4) 步数耗尽 —— 明确失败，绝不返回空
    return RunResult.failed(
        code="MAX_STEPS",
        message=f"超过最大步数 {agent.max_steps}，任务未完成",
        history=history,
    )


async def _execute_tool(call: ToolCall, deps, agent) -> dict:
    tool = deps.registry.get(call.name)

    if tool is None:
        # 未知工具：写回观察，让模型自己纠正，而不是抛给用户
        return _tool_msg(call.id, {"error": f"未知工具 {call.name}", "code": "UNKNOWN_TOOL"})

    if tool.requires_confirm and not call.confirmed:
        # 写操作必须二次确认
        return _tool_msg(call.id, {"error": "该操作需要用户确认", "code": "NEEDS_CONFIRM"})

    try:
        args = tool.args_model.model_validate(call.args)   # 参数强校验
    except Exception as e:
        return _tool_msg(call.id, {"error": f"参数不合法: {e}", "code": "BAD_ARGS"})

    try:
        # 单个工具也有超时，防止某个工具卡死整个循环
        out = await asyncio.wait_for(tool.run(args, deps), timeout=agent.tool_timeout)
        return _tool_msg(call.id, out)
    except asyncio.TimeoutError:
        return _tool_msg(call.id, {"error": "工具执行超时", "code": "TOOL_TIMEOUT"})
    except Exception as e:
        # 工具失败也写回历史，让模型决定是否换方案
        return _tool_msg(call.id, {"error": str(e), "code": "TOOL_ERROR"})
```

### 3.5 资源所有权

```python
# src/agent_service/resources/lease.py
from contextlib import asynccontextmanager

class Deps:
    """借用型（services）：不负责关闭。
    拥有型（resources）：必须释放，在 finally 里。"""

    def __init__(self, http, session, tenant_id):
        self.http = http          # 借用：由 lifespan 管理
        self.session = session    # 借用
        self.tenant_id = tenant_id
        self._owned: list = []    # 拥有：本次 run 内创建

    def own(self, resource):
        self._owned.append(resource)
        return resource

    async def release_all(self):
        # 倒序释放，失败不影响其他资源
        for r in reversed(self._owned):
            try:
                await r.aclose()
            except Exception:
                log.exception("释放资源失败")
        self._owned.clear()
```

---

## 四、失败处理矩阵（照着填）

**这张表是 P2 阶段的验收依据。**

| 失败点 | 表现 | 处理 | 用户看到 |
|---|---|---|---|
| 模型超时 | 单步超过阈值 | `STEP_TIMEOUT` | 「思考超时，请重试」 |
| 模型报错 | 5xx / 限流 | 指数退避重试 2 次，仍失败则返回 | 「服务繁忙」 |
| 工具不存在 | 模型编了工具名 | 写回观察，让模型重试 | 正常回答（模型自我纠正） |
| 工具参数错 | 缺字段/类型错 | 写回 `BAD_ARGS` | 正常回答（模型重试） |
| 工具执行失败 | 后端 500 / 网络断 | 写回 `TOOL_ERROR` | 「暂时查不到，请稍后再问」 |
| 工具超时 | 后端慢查询 | 写回 `TOOL_TIMEOUT` | 同上 |
| 步数耗尽 | 反复调用不收敛 | `MAX_STEPS` | 「这个问题比较复杂，建议……」 |
| 上下文超限 | 历史太长 | **先截断历史**，不是报错 | 无感 |
| 租户缺失 | 没传 tenant-id | 请求入口就拒绝 | 「参数错误」 |
| 断言失败 | 安全机制异常 | **fail-closed 中止** | 「系统维护中」 |

> **核心原则**：**只有「用户输入错误」和「系统级故障」才让用户看到错误；工具调用失败都交给模型自我纠正。**

---

## 五、测试策略

### 5.1 三层测试

| 层 | 测什么 | 是否用真模型 | 跑在哪 |
|---|---|---|---|
| **单元** | 循环逻辑、终止条件、参数校验 | ❌ 用假 LLM | 本地每次提交 |
| **集成** | 工具对真后端的调用 | ❌ 但后端是真的 | CI |
| **失败专项** | 上表 10 种失败 | ❌ 用假 LLM 构造 | 本地 + CI |

### 5.2 必须有的测试（可照抄）

```python
# tests/failure/test_no_silent_failure.py

async def test_tool_not_found_does_not_crash():
    """未知工具：不崩、不静默，写回错误观察"""
    out = await _execute_tool(ToolCall(name="not_a_tool", args={}), deps, agent)
    assert out["content"]["code"] == "UNKNOWN_TOOL"

async def test_max_steps_returns_error_not_empty():
    """步数耗尽必须返回错误，不能返回空字符串"""
    result = await run(agent_with_infinite_tools, "hi", deps)
    assert not result.ok
    assert result.error.code == "MAX_STEPS"
    assert result.text is None          # ← 关键断言：没有假成功

async def test_llm_timeout_returns_step_timeout():
    result = await run(agent, "hi", deps_fast_timeout)
    assert result.error.code == "STEP_TIMEOUT"

async def test_tool_error_is_observable_to_model():
    """工具失败要进历史，让模型看见"""
    result = await _execute_tool(call_to_failing_tool, deps, agent)
    assert "TOOL_ERROR" in json.dumps(result)
```

> 这四条测试就是「不静默失败」的证明。**没有它们，方案里的原则都是空话。**

### 5.3 工具选择准确率（P3 加）

准备 20 个真实问题 + 期望调用的工具，跑一遍统计准确率。
**低于 80% 说明工具描述写得不好**，不要归咎于模型。

---

## 六、与三端对接

### 6.1 接口设计

```http
POST /agent/chat
Headers:
  tenant-id: 1
  Authorization: Bearer <token>
Body:
{
  "sessionId": "uuid",          // 为空则新建
  "message": "附近有什么好玩的？",
  "context": {
    "lat": 38.1234,             // 前端定位
    "lng": 106.5678,
    "platform": "h5"            // h5 | admin | miniapp
  }
}

Response 200:
{
  "sessionId": "uuid",
  "text": "您附近有 3 个景点……",
  "stepCount": 2,
  "toolCalls": ["get_user_location", "list_nearby_attractions"],
  "usage": { "tokens": 1234, "cost": 0.002 }
}

Response 4xx/5xx（失败必须显式）:
{
  "code": "MAX_STEPS",
  "message": "超过最大步数",
  "sessionId": "uuid"
}
```

### 6.2 H5 接入注意（小程序尤其）

| 注意点 | 说明 |
|---|---|
| **不要进主包** | 对话组件走**分包**，否则拖慢首屏 |
| **流式输出** | 用 SSE，小程序需确认 `enableChunked` 支持 |
| **超时** | 前端超时要比后端「单步超时 × 最大步数」长 |
| **定位失败** | 定位拿不到时，Agent 要能降级成「按区域问」 |

### 6.3 管理端接入

- 走现有权限体系，不复用 H5 的 token
- 建议做成**独立页面**而不是嵌入现有页，降低回归风险（符合三端 AGENTS.md 的「最小改动」原则）

---

## 七、部署

```yaml
# docker-compose.agent.yml（与三端现有 compose 并列，不侵入）
services:
  agent:
    build: ./agent-service
    environment:
      - BACKEND_BASE_URL=http://host.docker.internal:8000
      - LLM_API_KEY=${LLM_API_KEY}
      - LLM_BASE_URL=${LLM_BASE_URL}
      - AGENT_MAX_STEPS=8
      - AGENT_STEP_TIMEOUT=30
      - AGENT_TOOL_TIMEOUT=10
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8080/health"]
    depends_on: []
```

**关键**：Agent 服务**独立部署**，不进后端容器，不共享数据库。

---

## 八、规则书模板（`AGENT-xxx`）

落地时建 `docs/agent/rules/`，格式照抄 Dify 四段式：

```markdown
### AGENT-LOOP-01 — 任何循环终止路径都必须返回显式结果

**Rule.** MUST 在步数耗尽、超时、异常时返回带 `code` 的失败结果；
MUST NOT 返回空字符串、空对象或 `null` 冒充成功。

**Why.** 静默失败会让用户以为「Agent 没话说」，实际上系统已故障，
运营侧也拿不到告警。这是 Agent 系统最普遍、最难排查的事故类型。

**Evidence.** <首次引入时的 commit 短哈希 + 现象>

**Test case.** `tests/failure/test_no_silent_failure.py::test_max_steps_returns_error_not_empty`
```

建议先建的编号：

| 编号 | 规则主题 |
|---|---|
| `AGENT-LOOP-01` | 终止路径必须显式返回 |
| `AGENT-TOOL-01` | 一工具一职责 |
| `AGENT-TOOL-02` | 工具输出必须有上限 |
| `AGENT-SEC-01` | 工具白名单，不得由 HTTP 输入指定 |
| `AGENT-SEC-02` | 写操作必须二次确认 |
| `AGENT-RES-01` | 拥有型资源必须 `finally` 释放 |
| `AGENT-STATE-01` | 状态修改必须显式写回 |
| `AGENT-OBS-01` | 每次 run 必须有 trace id 与工具调用记录 |

---

## 九、开工前检查清单

- [ ] Python 3.12+、uv 已装
- [ ] 确认后端已跑通（Agent 依赖真实接口）
- [ ] 建 `agent-service` 新仓库（**不要塞进现有三端仓库**）
- [ ] 建 `dev-2.0` 分支（沿用三端约定）
- [ ] 写 `.env.example`，`LLM_API_KEY` 绝不入库
- [ ] 先写 4 条失败测试，再写实现（TDD 在这个项目上特别有效）

---

*生成于 2026-12-14。代码为骨架示意，落地需自行补全与验证。*
