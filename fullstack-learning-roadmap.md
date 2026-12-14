# 全栈全流程实践路线（学习 / 参考仓库版）

> 目标：用「读标杆仓库 + 亲手做小闭环」的方式，把后端、测试、运维、小程序、多端、App、H5、官网、Agent 开发串成一条能验收的路径。
> 所有仓库信息核验于 **2026-12-14**（GitHub API 实查：stars / 最近推送 / 许可证）。stars 会变，最近推送时间比 stars 更能反映项目是否还活着。

---

## 0. 先说结论

**不要一条线学完所有端。** 全栈最容易失败的方式是「每个技术都摸一遍」。真正能迁移的能力只有四样：

1. **数据与契约** —— 一套 API 定义，多个端消费。
2. **测试** —— 边界在哪、测什么、怎么让 CI 卡住问题。
3. **环境** —— 从本地 `docker compose up` 到线上，一条命令复现。
4. **多形态交付** —— 同一套业务，输出小程序 / H5 / App / 官网。

所以路线是 **1 个主项目贯穿到底**，其他维度以「在它上面加一层」的形式出现，而不是另起炉灶。

---

## 1. 参考仓库清单（已核验）

### 1.1 企业级全栈主栈（首选精读对象）

| 仓库 | Stars | 许可 | 最近推送 | 为什么值得读 |
|---|---|---|---|---|
| [YunaiV/ruoyi-vue-pro](https://github.com/YunaiV/ruoyi-vue-pro) | 40.9k | MIT | 2026-12-13 | **本清单核心推荐**。Spring Boot + MyBatis Plus + Vue 后台 + 微信小程序。RBAC、SaaS 多租户、工作流、支付、商城、CRM/ERP/MES、IM、AI 大模型、IoT 全在一个仓库里。文档站 doc.iocoder.cn 极完整 |
| [jeecgboot/JeecgBoot](https://github.com/jeecgboot/JeecgBoot) | 48.8k | Apache-2.0 | 2026-12-02 | AI 低代码基座。权限、多租户、工作流、报表、大屏、AI 知识库开箱即用；自带 AI Skills 生成前后端代码 + 菜单 + BPM。**读它的「原子能力如何被复用」最省时间** |
| [YunaiV/yudao-cloud](https://github.com/YunaiV/yudao-cloud) | 19.9k | MIT | 2026-12-13 | 上面那个的 Spring Cloud 微服务版。Nacos/Dubbo/Seata/RocketMQ/SkyWalking。**运维与分布式章节直接读这个** |
| [dromara/RuoYi-Vue-Plus](https://github.com/dromara/RuoYi-Vue-Plus) | 2.9k | MIT | 2026-12-14 | 多租户重写版，集成 Sa-Token / WarmFlow / OSS。代码比 yudao 轻，**适合第一次通读**，不会被业务量淹没 |
| [Yin-Hongwei/music-website](https://github.com/Yin-Hongwei/music-website) | 6.8k | 无标准许可 | 2026-12-10 | Vue + SpringBoot + MyBatis 的**单体小项目**。体量可控，适合「先跑通再读架构」。注意：许可证未声明（NOASSERTION），**只做学习参考，别直接商用改** |

> 读法建议：**RuoYi-Vue-Plus 通读 → music-website 对照小体量 → ruoyi-vue-pro 看业务纵深 → yudao-cloud 看分布式**。不要一上来啃 40k star 的那个。

### 1.2 前端 / 后台模板（官网与 H5 的骨架来源）

| 仓库 | Stars | 最近推送 | 用途 |
|---|---|---|---|
| [soybeanjs/soybean-admin](https://github.com/soybeanjs/soybean-admin) | 15.4k | 2026-12-02 | Vue3 + Vite + TS + Pinia + NaiveUI + UnoCSS。**工程化范本**：目录约定、权限路由、主题、i18n 都值得抄结构 |
| [antdv-pro/antdv-pro](https://github.com/antdv-pro/antdv-pro) | 866 | 2026-02-26 | Ant Design Vue 中后台。体量小好读，适合看「antdv 生态怎么串起来」。注意最近推送较旧 |

### 1.3 智能体 / Agent 开发

| 仓库 | Stars | 最近推送 | 用途 |
|---|---|---|---|
| [langgenius/dify](https://github.com/langgenius/dify) | 163k | 2026-12-14 | Agentic 工作流 + RAG + MCP，可视化编排。**读它的「工作流 DSL 如何表达一个 Agent」**，以及插件/工具注册机制 |
| [nocobase/nocobase](https://github.com/nocobase/nocobase) | 25.3k | 2026-12-14 | 「Agent 写代码、平台提供基座与治理」的方向。topics 里直接带 `agent-harness`、`dsh-plugin`、`deepseek-harness`，**和你现在用的 DSH 生态同源，可对照读** |

> Agent 开发这一块，**别从框架源码开始**。正确顺序：先用 Dify 跑通一个 RAG + 工具调用 → 再读它的 DSL 与插件协议 → 最后才看 runtime。
>
> 📘 **详细方案已产出**：[docs/agent/agent-development-plan.md](docs/agent/agent-development-plan.md)（主文档）、[agent-architecture-dify.md](docs/agent/agent-architecture-dify.md)（Dify 架构解剖）、[agent-implementation.md](docs/agent/agent-implementation.md)（落地实施）

### 1.4 3D / 可视化（后期需求，先建索引）

| 仓库 | Stars | 最近推送 | 定位 |
|---|---|---|---|
| [CesiumGS/cesium](https://github.com/CesiumGS/cesium) | 16.0k | 2026-12-14 | 3D 地球 / 地理，WebGL + 3D Tiles。数字孪生、智慧城市首选 |
| [pmndrs/react-three-fiber](https://github.com/pmndrs/react-three-fiber) | 34.4k | 2026-12-08 | React 里的 Three.js。**生态（drei/postprocessing）比库本身更值钱** |
| [didi/LogicFlow](https://github.com/didi/LogicFlow) | 11.8k | 2026-10-24 | 业务自定义流程图编辑框架（脑图/ER/UML/工作流）。做「可视化编排」比从 canvas 手写省一个月 |
| [antvis/X6](https://github.com/antvis/X6) | 6.8k | 2026-12-10 | SVG/HTML 图编辑。和 LogicFlow 二选一，看你要不要 AntV 生态 |

> 已剔除 `le5le-com/topology`：核心已迁移，主仓库只剩 31 stars、最后推送 2025-10，**不要从它入手**。

### 1.5 游戏开发（后期需求）

| 仓库 | Stars | 许可 | 定位 |
|---|---|---|---|
| [godotengine/godot](https://github.com/godotengine/godot) | 122.1k | MIT | 2D/3D 引擎，多平台导出（含 Web 导出，可嵌 H5）。**唯一推荐起步点**，许可干净、社区大 |

### 1.6 多端 / App 方向

| 方案 | 说明 | 取舍 |
|---|---|---|
| **uni-app**（对应上面的 ruoyi 小程序端） | 一套 Vue 代码 → 微信小程序 / H5 / App / 各家小程序 | 生态最全、中文文档最好；**性能天花板低**，复杂交互会疼 |
| **Dioxus**（[DioxusLabs/dioxus](https://github.com/DioxusLabs/dioxus)，40.2k stars，Apache-2.0） | Rust 写 web + desktop + mobile | 值得**知道**，不建议现在投入：学习曲线陡，团队协作成本高 |

> 结论：**主栈选 uni-app**，把「多端」理解成「同一套 API 契约的多个消费者」，而不是「一个框架解决所有端」。

---

## 2. 阶段路线（每一步都有验收标准）

每个阶段都要求：**能跑起来 + 有测试 + 能一条命令重建环境**。不满足这三点就不算完成。

### 阶段 0：环境与基线（1–2 天）

- 装：Node.js LTS、JDK 17/21、Docker Desktop、MySQL 8、Redis、微信开发者工具。
- 行动：把 `dromara/RuoYi-Vue-Plus` clone 下来，**只做一件事**：用 docker 起数据库，把后端跑起来，登录后台。
- **验收**：能在你机器上从零到登录（不用查教程），并能说明 5 个你卡住过的点。

### 阶段 1：后端 + 数据契约（1–2 周）

- 读：RuoYi-Vue-Plus 的分层（controller / service / mapper），看它**怎么组织一个业务模块**。
- 做：在你的项目里实现一个最小业务域（例如「工单」），包含 增删改查 + 分页 + 权限校验。
- **关键产出：一份 `openapi.yaml`**。这是后面所有端的地基。
- **验收**：接口能被 OpenAPI 工具导入；越权访问被拦住（有测试证明）。

### 阶段 2：测试（与阶段 1 并行，不要延后）

- 层次：单元（service 逻辑）→ 集成（真实数据库的 repository/接口）→ 契约（API 与 openapi.yaml 一致）。
- **门槛：只测「有分支/循环/解析/涉及钱与权」的代码。** 为 getter 写测试是浪费。
- **验收**：
  - CI 里测试失败会让 PR 变红；
  - 故意改坏一个校验规则，能被测试抓到（这就是「测试有没有用」的证明）。

### 阶段 3：运维 / 交付（1 周）

- 本地：`docker compose up` 起 后端 + DB + Redis + 前端，**一条命令**。
- 线上：镜像构建 → CI 构建推送 → 服务器拉取重启，带健康检查与回滚方案。
- 读：`yudao-cloud` 的部署文档与 Nacos 配置管理，理解「配置与代码分离」。
- **验收**：
  - 新机器上 30 分钟内能起来；
  - 数据库有备份脚本并**真的恢复演练过一次**；
  - 日志能从错误追到请求。

### 阶段 4：前端三件套（2–3 周）

按「官网 → H5 → 后台」的顺序，而不是反过来：

1. **官方网站**：静态站优先（Next/Nuxt 或 VitePress）。先跑通 SEO、构建产物、部署到 CDN。
2. **H5**：复用阶段 1 的 openapi，跑通登录 + 一个真实业务流程。
3. **后台**：读 `soybean-admin` / `antdv-pro` 的目录与权限路由设计，**抄结构不抄代码**。

- **验收**：三端共用**同一个** API 定义文件；改一处接口签名，三端同步报错（说明契约真的在起作用）。

### 阶段 5：小程序 / 多端（1–2 周）

- 读：`ruoyi-vue-pro` 的 `yudao-mall-uniapp`（微信小程序 + H5 + App 一套代码）。
- 做：把 H5 的业务搬到 uni-app，跑通**微信开发者工具**。
- 注意坑：小程序没有 DOM、包体积上限、分包、域名白名单、登录态与 unionid。
- **验收**：微信真机预览能跑完整流程；说出至少 3 个「H5 能跑但小程序不能跑」的原因。

### 阶段 6：Agent 开发（2 周，放最后）

- 前置：你已经有清晰的 API 与文档 —— Agent 本质是「会调用工具的程序」，接口乱则 Agent 必然乱。
- 做：用 Dify 搭一个 RAG + 工具调用的助手，工具就是阶段 1 的真实接口。
- 读：Dify 的 DSL 结构 → 插件/工具注册协议 → 它怎么处理失败与超时。
- **验收**：Agent 能完成一个多步任务；失败时**不会静默返回空结果**（这是 Agent 最常见的坑）。

### 阶段 7：3D / 游戏（按需）

- 3D：从 `react-three-fiber` 起（生态成熟），需要地理再上 Cesium。**先用官方 starter 跑通一个立方体**，别从零搭。
- 游戏：`godot` 做一个小 demo，导出 Web 版嵌进你的 H5。
- **验收**：能嵌进现有站点且不影响首屏加载（懒加载 + 资源分包）。

---

## 3. 时间与优先级

| 优先级 | 内容 | 理由 |
|---|---|---|
| P0 | 阶段 1 后端 + 阶段 2 测试 + 阶段 3 运维 | 这三样是「可交付」的定义，缺一个都不算工程 |
| P1 | 阶段 4 官网/H5/后台 + 阶段 5 小程序 | 多端是交付形态，但建立在契约之上 |
| P2 | 阶段 6 Agent | 强依赖前期的接口质量 |
| P3 | 阶段 7 3D / 游戏 | 独立技能，随时可插，不影响主线 |

---

## 4. 已知风险（提前告诉你）

- **许可证坑**：`music-website` 是 NOASSERTION，`dify` / `nocobase` 也是 Other。学习随便读，**真要商用必须逐个核对 LICENSE 原文**。ruoyi-vue-pro / yudao / RuoYi-Vue-Plus / Godot / Cesium 是标准 MIT/Apache-2.0，风险低。
- **大仓库劝退**：40k star 的项目一个模块上千文件，**直接读会放弃**。务必先跑起来、再顺一条业务线读，不要按目录读。
- **uni-app 性能天花板**：复杂列表/动画会触发性能问题。如果项目注定复杂，**尽早决定是 App 还是小程序**，不要等到写完才发现要重做。
- **stars 不等于可用**：本清单所有条目都核验了最近推送时间；`le5le-com/topology` 就是活的反例（31 stars，2025-10 停更）。

---

## 5. 我这边的检索限制（需要你知道）

- 内置 `web_search` 当前不可用（返回 401），`agent-reach` 的启动器指向失效的 Python 路径，`gh` CLI 未安装；GitHub REST 未认证搜索被限流（60 次/小时，已用尽）。
- 因此本清单的核验方式是：**逐个仓库直接查 GitHub API 的 repo 详情**（可用），但没有做关键词式的全库搜索。**可能漏掉一些我没猜到的项目名**。
- 想补全检索，二选一：配一个 GitHub token（解除限流），或修一下 agent-reach 的 Python 路径。

---

*文档生成于 2026-12-14，仓库数据为当日快照。*
