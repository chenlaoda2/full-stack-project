# AGENTS.md — 三端项目协作入口（scenic_pilot）

> 三端项目的完整规范已归档在本仓库 `docs/agents/` 下，**按项目类型分区**。
> 本文件是**入口与索引**：先看这里判断项目类型和共通规则，再按需打开对应子文档。

| 项目类型 | 子文档 | 源文件 | 规模 |
|---|---|---|---|
| 🔧 **后端** | [docs/agents/backend.md](docs/agents/backend.md) | `scenic_pilot_admin/AGENTS.md` | 9223 行（业务知识库） |
| 🖥️ **管理端** | [docs/agents/admin-web.md](docs/agents/admin-web.md) | `scenic_pilot_admin_web/AGENTS.md` | 130 行（协作约定） |
| 📱 **用户端** | [docs/agents/h5.md](docs/agents/h5.md) | `scenic_pilot_h5/AGENTS.md` | 133 行（协作约定） |

> 归档时间 2026-12-14，内容为**原样复制**（SHA256 已校验）。
> 桌面项目更新后，这里的副本**不会自动同步**——需要重新复制。

---

## 一、先判断你在哪个项目

| 判断依据 | 项目 |
|---|---|
| 有 `pom.xml`、`yudao-*` 模块、Java/Spring 代码 | → **后端**，读 `backend.md` |
| 有 `vite.config.ts` + `element-plus`、`views/`、`router/` | → **管理端**，读 `admin-web.md` |
| 有 `uni-app`、`pages/`、`manifest.json`、多端构建脚本 | → **用户端**，读 `h5.md` |

三者的完整路径（本机桌面）：

```
C:\Users\HP\Desktop\scenic_pilot_admin        后端
C:\Users\HP\Desktop\scenic_pilot_admin_web    管理端
C:\Users\HP\Desktop\scenic_pilot_h5           用户端
```

---

## 二、项目速览

| | 后端 | 管理端 | 用户端 |
|---|---|---|---|
| 技术栈 | 芋道 yudao 二开 · Spring Boot 3.5.5 · Java 21 · Maven | Vue 3.5.12 · Vite 5.1.4 · TS 5.3.3 · Element Plus 2.11.1 | uni-app · Vue 3.5.22 · Vite 5.2.8 · uView Plus |
| 开发分支 | **`dev`** | **`dev-2.0`** | **`dev-2.0`** |
| 包管理 | Maven | pnpm | npm / pnpm |
| 测试 | Maven surefire | **无测试** | Vitest |

---

## 三、共通硬规则（三端通用）

1. 动手前先读相关代码，理解现有业务逻辑
2. 需求有歧义先问，不要假设
3. **只做增量最小改动**，不重构无关代码、不删现有注释
4. 改完跑自检命令（见 §四），报错自修复
5. 第三方疑难先查 GitHub issue / 官方文档
6. 完成后按「代码审查汇报模板」输出结构化报告
7. **接到任务先查当前分支**（`git branch --show-current`），不在约定分支**先提醒用户切换，确认后再动手**

### 禁止事项

- 不要修改无关文件
- 不要使用破坏性命令（`git reset --hard`、`git push --force` 等）
- 不要泄露密钥或凭证；不要提交 `.env` 里的敏感信息

---

## 四、自检命令速查

| 用途 | 后端 | 管理端 | 用户端 |
|---|---|---|---|
| lint | — | `pnpm lint:eslint` | `npm run lint` |
| 类型检查 | — | `pnpm ts:check` | `npm run tsc` |
| 测试 | `mvn test` | —（无测试） | `npm run test` |
| 样式检查 | — | `pnpm lint:style` | — |
| 格式化 | — | `pnpm lint:format` | — |
| 本地开发 | 见项目 README | `pnpm dev` / `pnpm dev-server` | `npm run dev:h5` |
| 构建 | `mvn clean package` | `pnpm build:prod` / `build:sit` | `npm run build:h5` 等 |

> 各命令的完整列表和细节在对应子文档的「自检命令速查」章节。

---

## 五、按需查阅：常见场景跳转

| 你要做的事 | 去哪看 |
|---|---|
| 多租户隔离怎么实现的 | `backend.md` → 「多租户数据隔离实现」 |
| 某个业务模块（景点/演出/游乐/公告…）的表结构和接口 | `backend.md` → 搜模块名 |
| 加了新表 / 改了表结构 | `backend.md` → 「Flyway 数据库版本管理工具」 |
| 定时任务不执行 | `backend.md` → 「infra_job 定时任务运行机制」 |
| 第三方接口认证 | `backend.md` → 「Kedn 第三方接口」 |
| 管理端新功能开发 / Bug 修复范式 | `admin-web.md` → 「二、场景与范例」 |
| 管理端自检与构建命令 | `admin-web.md` → 「三、自检命令速查」 |
| H5 多端构建 / 景区切换 | `h5.md` → 「三、自检命令速查」 |
| H5 地图/坐标问题 | `h5.md` → 「二、场景与范例」E 节 |
| 代码审查汇报格式 | 三份子文档末尾的「代码审查汇报模板」 |

---

## 六、三端联动的注意

- **坐标系必须对齐**：H5 统一 **WGS-84**；**GCJ-02 只在特定景区直通**（部分场景不转换）——改坐标逻辑前先读 `backend.md` 的坐标系章节
- **租户/景区差异**：同一接口在不同景区可能有不同策略（`ScenicTenantConstants`、`keepGcj02`）
- **多语言**：中文/英文音频、三语简介；翻译走 `translate` 模块（千问 LLM + Redis 缓存）
- **环境**：三端各有多套 env（`.env.dev/test/sit/stage/prod`），切环境别改错文件

---

## 七、维护本目录

子文档是**桌面项目的副本**，不是源头：

```powershell
# 桌面项目更新后，重新同步（在仓库根目录执行）
Copy-Item "C:\Users\HP\Desktop\scenic_pilot_admin\AGENTS.md"     "docs\agents\backend.md"   -Force
Copy-Item "C:\Users\HP\Desktop\scenic_pilot_admin_web\AGENTS.md" "docs\agents\admin-web.md" -Force
Copy-Item "C:\Users\HP\Desktop\scenic_pilot_h5\AGENTS.md"        "docs\agents\h5.md"        -Force
```

**改规则请改桌面项目的原文件**，不要只改这里的副本，否则两边会不一致。

---

*入口文件生成于 2026-12-14。三份子文档为原样复制（SHA256 已校验）。*
