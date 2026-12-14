# 前端双栈准备：Vue 3 与 React（多项目并行）

> 版本号均实测自 npm registry（2026-12-14）。配套：[fullstack-prerequisites.md](./fullstack-prerequisites.md)、[fullstack-learning-roadmap.md](./fullstack-learning-roadmap.md)

---

## 0. 结论先说

你要**两栈都真做、跨多个项目**。那么最大的风险不是「哪个框架更好」，而是**同一套能力在两栈里被重复发明两遍**，最终两边都不熟。

所以核心策略只有一句：

> **能力分层，框架只占最薄的一层。** 认知成本集中投在轴心层（请求、状态、路由、表单、测试、构建、发布），这两层在两个栈里几乎可以一一映射，学一次用两次。框架层（模板语法 / Hooks、SFC / JSX）则跟着项目交替切换。

---

## 1. 实测版本现状（2026-12-14）

| 包 | 当前版本 | 关键信息 |
|---|---|---|
| `vue` | **3.5.47** | Vue 3 已是唯一主线 |
| `react` | **19.3.1** | React 19 稳定 |
| `vite` | **8.4.2** | 要求 Node `^20.19.0 \|\| >=22.12.0`；8.x 已换用 rolldown |
| `next` | **16.5.1** | 要求 Node `>=20.9.0`；peer 支持 React `^18.2.0 \|\| ^19.0.0` |
| `nuxt` | **4.7.1** | 要求 Node `^22.22.3 \|\| ^24.15.0 \|\| >=26.0.0` |
| `@vue/cli` | 5.0.9 | **不要用**，见 §2 的两个坑 |

> **注意你现在装的是 Node v23.11.1**（上一份清单已指出是奇数版）。核查结果：Vite 8 要求 `^20.19.0 || >=22.12.0`，v23 **满足**；但 v23 不是 LTS，且 **Nuxt 4.7 要求 `^22.22.3 || ^24.15.0 || >=26.0.0`，v23 不在其中**。所以如果想用 Nuxt，Node 必须换。

---

## 2. 两个必须知道的坑

### 坑 1：`@vue/cli` 是 Vue 2 时代产物，不要再用

实测 `@vue/cli@5.0.9` 的信息：
- `engines` 写着 `^12.0.0 || >= 14.0.0`，早已不维护；
- **依赖里直接写着 `vue: ^2.6.14`**；
- 基于 webpack，与 Vite 生态脱节。

**用 `create-vue` 或 Vite 官方模板起步，不要 `vue create`。** 网上大量教程还在教老命令，照着做会踩版本坑。

### 坑 2：Node 23 不满足 Nuxt 4 的引擎要求

上一份清单建议你换 LTS，现在有了硬证据。**建议直接上 Node 24 LTS**：同时满足 Vite 8、Next 16、Nuxt 4 三者。

---

## 3. 双栈能力映射表

同一件事，两栈分别用什么。**这一列对齐了，切换成本就低。**

| 能力 | Vue 3 | React |
|---|---|---|
| 组件写法 | SFC（`.vue`）`<template>` + `<script setup>` | 函数组件 + JSX |
| 组件内状态 | `ref` / `reactive` | `useState` |
| 派生状态 | `computed` | `useMemo`（或直接在渲染中算） |
| 副作用 | `watch` / `watchEffect` | `useEffect` |
| 跨组件传递 | `provide` / `inject` | Context API |
| 全局状态（小） | Pinia | Zustand |
| 全局状态（大/复杂） | Pinia + 插件 | Redux Toolkit |
| 路由 | Vue Router | React Router |
| 表单校验 | VeeValidate / 自研 | React Hook Form + Zod |
| 请求层 | Axios / ofetch | Axios / TanStack Query |
| 服务端状态缓存 | TanStack Query（Vue 版） | TanStack Query |
| UI 组件库 | Naive UI / Element Plus / Ant Design Vue | Ant Design / shadcn/ui / MUI |
| 单元测试 | Vitest | Vitest |
| 组件测试 | Vitest + @vue/test-utils | Vitest + Testing Library |
| E2E | Playwright | Playwright |
| 脚手架 | `create-vue` / Vite 模板 | Vite 模板 / Next.js |
| SSR / 官网 | Nuxt 4 | Next 16 |
| CSS 方案 | UnoCSS / Tailwind | UnoCSS / Tailwind |

**关键观察**：从「路由」往下，两栈就是同一个库的两份绑定（TanStack Query、Playwright、Vitest、UnoCSS 都是跨框架的）。**这才是你该重点投资的层。**

---

## 4. 分层策略：哪些学一次，哪些学两次

### 4.1 轴心层（学一次，两栈复用）

**优先级最高。** 这些知识写熟了，换框架只改调用方式：

1. **TypeScript** —— 两栈都吃，投入产出比最高。
2. **HTTP 与 API 契约** —— OpenAPI 驱动的类型生成、错误码约定、鉴权令牌刷新。
3. **构建工具链** —— Vite 配置、环境变量、代理、分包、产物分析。
4. **测试** —— Vitest 单测 + Playwright E2E，两栈通用。
5. **工程规范** —— ESLint、格式化、husky 钩子、CI。
6. **性能诊断** —— 用 Chrome DevTools 分析，与框架无关。

### 4.2 框架层（每个只学自己的脾气）

只用记住每个框架**特有的那几条**，不要试图把 A 的思维套到 B 上：

- **Vue 特有**：响应式依赖追踪（ref/reactive 的区别）、`<script setup>` 编译宏、`v-model` 双向绑定、生命周期钩子命名。
- **React 特有**：不可变更新、闭包陷阱与依赖数组、Stale closure、`useEffect` 的执行时机与清理、严格模式双调用。

> 这两块是**最容易互相污染**的地方。Vue 里想改 state 直接赋值，React 里必须返回新对象——来回切换时写错一次就是半个下午。

### 4.3 明确不建议

| 想法 | 为什么不做 |
|---|---|
| 把 Vue 的响应式思维套到 React | React 靠重新渲染，不可变更新是硬约束 |
| 在 React 里手写「响应式代理」 | 已有 Zustand / Jotai，不要自己造 |
| 两栈共用一个自研组件库 | 除非团队规模够，否则维护成本翻倍 |
| 同仓微前端混跑两栈 | 多项目场景不需要；引入运行时隔离只会增加故障面 |
| 追逐每个新框架（Svelte/Solid 等） | 两栈已足够，先把这两套吃透 |

---

## 5. 项目分配建议

你有多项目需求，**按「项目形态」而非「喜好」分配**，这样两栈都能自然覆盖：

| 项目 | 建议栈 | 理由 |
|---|---|---|
| 官方网站 / 营销页 | **Nuxt 4** 或 **Next 16** | 都需要 SEO 与 SSR；国内团队 Nuxt 上手快 |
| 后台管理 | **Vue 3 + Naive UI / Element Plus** | 国内中后台生态最成熟，`soybean-admin` 可参照 |
| H5 活动页 | **Vue 3 + Vite** | 轻量、构建快 |
| 小程序（uni-app） | **Vue 3** | uni-app 只支持 Vue 语法，**这条是硬绑定** |
| 数据可视化 / 3D 前端 | **React + react-three-fiber** | r3f 生态在 React 侧最成熟（前一份清单已列） |
| 需要复杂表格/表单的企业应用 | 两栈皆可，跟团队现有 | 真正差异在业务复杂度，不在框架 |

> **一条硬约束提醒**：只要涉及 uni-app 做小程序，那一部分**必须是 Vue**。这不是偏好问题，是 uni-app 的技术前提。

---

## 6. 需要准备的工具与配置（实测发现你缺的）

### 6.1 Node 版本管理（强烈建议）

你已有 nvm（`C:\Users\HP\AppData\Local\Author Software\nvm\.nodejs\`），当前 v23.11.1。

```powershell
nvm install 24        # LTS
nvm use 24
node -v               # 确认 >= 24
```

**理由**：Nuxt 4.7 的 `engines` 明确是 `^22.22.3 || ^24.15.0 || >=26.0.0`，v23 会被拦。

### 6.2 包管理器

你已经装了 **pnpm 9.15.3**，**继续用 pnpm**。多项目、monorepo 场景下 pnpm 的磁盘与锁文件表现明显更好。每个项目根放 `.npmrc`：

```ini
shamefully-hoist=false
strict-peer-dependencies=false
```

### 6.3 编辑器与插件

- **VS Code**（你机器上未在常见路径找到，建议装）
  - 必装：Vue - Official、ESLint、Prettier、TypeScript Vue Plugin
  - React 项目：ES7+ React snippets、Auto Rename Tag
- **统一配置**：一个 `.editorconfig` + 一套 Prettier 规则，两栈共用。

### 6.4 浏览器与调试

- Chrome + React DevTools + Vue DevTools
- 两栈都装，**别只装一个**（多项目会来回切）

### 6.5 一张环境检查脚本（开工前跑）

```powershell
node -v      # 期望 >= 24（或至少 22.22.3+，满足 Nuxt）
pnpm -v      # 期望 9.x
git --version
```

---

## 7. 双栈学习与验收路线

### 阶段 A：先吃透一个（建议 Vue 3）

理由：uni-app 小程序硬绑 Vue，且国内中后台生态以 Vue 为主，你的路线里「后台 + 小程序」占了很大比重。

- **产出**：一个 Vue 3 + Vite + TS 的 CRUD 页面，接第 1 阶段产出的 `openapi.yaml`。
- **验收**：
  - 路由守卫能拦住未登录
  - 请求层统一处理 401 与错误提示
  - 至少 1 个 `computed` 派生逻辑有单测

### 阶段 B：用 React 重做同一件事

**同一份 API 契约，做同样的页面。** 这是最高效的对照学习法。

- **不看 Vue 代码，只对着 `openapi.yaml` 从零写**（避免思维平移）。
- **验收**：
  - 能说清「为什么 React 里不能直接改 state」
  - 能说清 `useEffect` 依赖数组写错会发生什么（并故意复现一次）
  - Playwright 用例两栈共用一套（选择器保持稳定）

### 阶段 C：把共性抽成规范

- 写一份《前端工程约定》：目录结构、命名、分层、错误处理、测试门槛。
- **这份文档必须对两栈都成立** —— 写不成说明你还在用框架思维而不是工程思维。

### 阶段 D：按 §5 分配到真实项目

---

## 8. 一致性要求（多项目并行必备）

两栈并存时，最容易失控的是「每个项目一套规矩」。**用工具收敛，不靠自觉**：

| 层面 | 收敛手段 |
|---|---|
| 代码风格 | 一个 Prettier 配置，两栈共用 |
| Lint | ESLint flat config，Vue / React 各一组规则，共用基础部分 |
| 提交 | commitlint + husky，两栈共用 |
| 测试 | 都用 Vitest + Playwright |
| API 类型 | **都从同一份 `openapi.yaml` 生成**，不手写接口类型 |
| 环境变量 | 统一命名前缀（Vite 是 `VITE_`，Next 是 `NEXT_PUBLIC_`，**必须知道自己项目的规则**） |
| CI | 一套流水线模板，参数化项目名 |

> 环境变量前缀**两栈不同**，这是实际踩坑高频点，写进你的项目模板。

---

## 9. 已知风险

1. **Nuxt 4 的 Node 要求（`^22.22.3 || ^24.15.0 || >=26.0.0`）与你的 Node 23 冲突** —— 必须换版本。
2. **`@vue/cli` 会误导你** —— 网上大量教程仍在用，它会拉 Vue 2 依赖。
3. **Vite 8 已用 rolldown** —— 部分老插件的 peer 依赖可能还没跟上，遇到构建报错先查插件兼容性。
4. **两栈细节互相污染** —— 交替写代码时，Vue 的直接赋值 / React 的不可变更新最容易出错，切换前回顾一下 §4.2。

---

## 10. 我这部分的检索限制

- 版本号实测自 npm registry，**但只核查了** vue / react / vite / next / nuxt / @vue/cli 六个包，其余生态（Pinia、TanStack Query、Naive UI 等）**未逐个验证版本**。
- 没有实际创建并跑通任一脚手架，§6.1 的版本调整是**根据 `engines` 字段推断**，未经实测。
- 未检索中文社区教程的时效性，§2 的「坑」来自包元数据客观事实，不是社区传闻。

---

*文档生成于 2026-12-14，版本为当日 npm registry 快照。*
