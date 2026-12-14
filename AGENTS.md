# AGENTS.md — 三端项目协作入口（scenic_pilot）

> 这三个项目都在本机桌面（`C:\Users\HP\Desktop\`），不在本仓库。
> **本文件是只读的“入口摘要”**，不替代各项目自己的 `AGENTS.md`；动手前务必读对应项目的原文件。
> 记录时间：2026-12-14。环境信息未再次核实，以项目内文件为准。

---

## 一、三端概览

| | 后端 `scenic_pilot_admin` | 管理端 `scenic_pilot_admin_web` | 用户端 `scenic_pilot_h5` |
|---|---|---|---|
| 类型 | Spring Boot 多模块（芋道 yudao 二开） | Vue 3 + Element Plus 管理后台 | uni-app 多端（H5/小程序/App） |
| 分支 | `dev` | `dev-2.0` | `dev-2.0` |
| AGENTS.md | **9223 行**（业务知识库） | 130 行（协作约定） | 133 行（协作约定） |
| 其他文档 | README / 多个方案 md | ARCHITECTURE.md | ARCHITECTURE.md |

> **工作区现状注意**：三端都有未提交改动（后端 1 处、管理端 2 处、H5 18 处）——动手前先看 `git status`，别把别人的改动作废。

---

## 二、硬规则（三端共通，来自各项目 AGENTS.md）

1. 动手前先读相关代码，理解现有业务逻辑
2. 需求有歧义先问，不要假设
3. **只做增量最小改动**，不重构无关代码、不删现有注释
4. 改完跑自检命令（见 §四），报错自修复
5. 第三方疑难先查 GitHub issue / 官方文档
6. 完成后按「代码审查汇报模板」输出结构化报告
7. **日常开发在 `dev-2.0` 分支**（后端是 `dev`）——接到任务先查当前分支，不在约定分支**先提醒用户切换**

### 禁止事项

- 不要修改无关文件
- 不要使用破坏性命令（`git reset --hard`、`git push --force` 等）
- 不要泄露密钥或凭证；不要提交 `.env` 里的敏感信息

---

## 三、三端各自的关键约定

### 后端 scenic_pilot_admin

- **框架**：芋道（yudao）二次开发，Java **21**，Spring Boot **3.5.5**，Maven 多模块
- **模块**：`yudao-framework`（框架）、`yudao-module-system/infra/ai`（业务）、`yudao-server`（启动壳）
- **多租户**：SQL 层自动注入 `tenant_id`（`TenantLineHandler` + `TenantBaseDO`）；**新增实体继承 `TenantBaseDO` 即自动隔离**
- **数据库**：Flyway 管 schema，迁移脚本在 `yudao-server/src/main/resources/db/migration/`
- **坐标系**：H5 端统一 **WGS-84**；GCJ-02 只在特定景区直通（见其 AGENTS.md）
- **注意**：`yudao-module-ai` 已启用（Qwen 集成）；`yudao-module-member/bpm/report/mp` 在父 pom 里**被注释未启用**
- 详细业务模块（景点/演出/游乐/服务设施/公告/手绘地图…）见其 AGENTS.md，**不要凭这个摘要写代码**

### 管理端 scenic_pilot_admin_web

- **技术栈**：Vue **3.5.12** + Vite **5.1.4** + TS **5.3.3** + Element Plus **2.11.1** + Pinia + UnoCSS + vue-i18n
- **包管理**：pnpm；**Node 版本未写死**（工程里用 vite 5，需 Node 18+）
- **质量闸门**：`pnpm lint:eslint`、`pnpm ts:check`（改完必须跑）
- **地图**：有手绘地图、GCJ-02 直通（世界之窗），见 ARCHITECTURE.md §3
- **没有测试**：`src` 下未发现 spec 文件，测试覆盖为空
- **构建**：分 `dev/test/stage/sit/prod` 多环境（`pnpm build:sit` 等）

### 用户端 scenic_pilot_h5

- **技术栈**：uni-app + Vue **3.5.22** + Vite **5.2.8** + uView Plus + Pinia + Leaflet/OpenLayers
- **多端**：H5 / 微信小程序 / 支付宝 / 百度 / 快手… / App（脚本齐全）
- **测试**：有 Vitest（`npm run test`），`src/__tests__/` 下
- **质量闸门**：`npm run lint`、`npm run tsc`、`npm run test`
- **场景参数**：`VITE_SCENIC` 切景区（daliErhai / detian / spt / shh），如 `npm run dev:h5:dali`
- **H5 端坐标系**：统一 WGS-84

---

## 四、自检命令速查

| | 后端 | 管理端 | 用户端 |
|---|---|---|---|
| **lint** | — | `pnpm lint:eslint` | `npm run lint` |
| **类型检查** | — | `pnpm ts:check` | `npm run tsc` |
| **测试** | `mvn test`（有 mvnw 但未确认） | —（无测试） | `npm run test` |
| **构建** | `mvn clean package` | `pnpm build:sit` 等 | `npm run build:h5` 等 |
| **开发** | 见项目 README | `pnpm dev` / `pnpm dev-server` | `npm run dev:h5` |

> **后端未找到 mvn wrapper**，也没确认 `mvn` 已安装——首次构建前先确认环境（本机目前很可能没有 JDK/Maven）。

---

## 五、三端联动时的注意

- **坐标系必须对齐**：H5 统一 WGS-84；GCJ-02 只用于特定景区直通（部分场景不转换）——改坐标逻辑前读后端 AGENTS.md 的坐标系章节
- **租户/景区差异**：同一接口在不同景区可能有不同策略（`ScenicTenantConstants`、`keepGcj02`）
- **多语言**：有中文/英文音频、三语简介；翻译走 `translate` 模块（千问 LLM + Redis 缓存）
- **环境**：三端各有多套 env（`.env.dev/test/sit/stage/prod`），切环境别改错文件

---

## 六、与桌面项目的对应关系

- **本文件** = 三端入口摘要，只读、供快速理解
- **真正的规范**在各项目自己的 `AGENTS.md`（后端的 9223 行是业务知识库）
- 如果两边冲突，**以各项目内的 AGENTS.md 为准**；本文件只是帮你少翻几页

> 需要看某个模块细节（如「公告管理」「演出时间表导入」「手绘地图导航」），直接去后端 AGENTS.md 搜对应标题。

---

*生成于 2026-12-14。仅作摘要，非权威；以各项目原文为准。未验证任何命令能实际执行成功。*
