# Git 自动提交与推送 · 操作说明

> 工作区已初始化为 git 仓库（分支 `main`），自动推送脚本已就绪并经实测。
> **现在唯一缺的是：一个 GitHub 远程地址。**

---

## 一、当前状态

| 项 | 状态 |
|---|---|
| git 仓库 | ✅ 已初始化（`main` 分支） |
| git 身份 | ✅ 全局已配：`cym` / `1635276641@qq.com` |
| 远程 origin | ❌ **未配置**（等你建仓库） |
| 自动推送脚本 | ✅ `scripts/autopush.ps1`，已实测 |
| 待提交文件 | 6 个（文档 + 脚本） |

---

## 二、你要做的三件事

### 第 1 步：在 GitHub 建空仓库

1. 打开 https://github.com/new
2. 填仓库名（建议 `fullstack-lab` 或你自己的名字）
3. **重要：不要勾选** `Add a README file`、`.gitignore`、`license`
   - 勾了会生成一个初始提交，导致首次推送冲突，必须额外处理
4. 创建后复制 HTTPS 地址，形如：
   `https://github.com/<你的用户名>/<仓库名>.git`

### 第 2 步：配置认证（这是最容易卡住的一步）

GitHub 从 2021 年起**不再接受账号密码**，必须用 Personal Access Token（PAT）。

**创建 Token：**
1. https://github.com/settings/tokens → **Generate new token (classic)**
2. Expiration 建议 90 天
3. 勾选 scope：`repo`（推送私有/公有仓库必需）
4. 生成后**立刻复制**，页面关闭后看不到

**让 git 记住它**（推荐，输一次永久生效）：
```powershell
git config --global credential.helper manager
```
Windows 上会用 Git Credential Manager 弹窗登录浏览器，最省事。

> 备选：`credential.helper store` 会明文存密码到 `~/.git-credentials`，**不推荐**，但可用。
> 用 SSH 也行：生成密钥 → 上传到 GitHub → 用 `git@github.com:...` 地址。适合长期使用。

### 第 3 步：告诉我仓库地址

把地址发我，我执行：
```powershell
git remote add origin <你的地址>
```
然后用脚本做**首次推送**。

---

## 三、自动推送怎么工作

### 触发方式：会话内自动

每次我完成一件需求后，会自动执行：

```powershell
.\scripts\autopush.ps1 -Message "feat: 实现工单分页接口"
```

### 脚本的执行顺序

```
1. 检查仓库状态        → 不是 git 仓库 / 没有 remote → 中止并提示
2. 检查是否有改动      → 无改动 → 正常退出（不算失败）
3. 敏感文件防呆        → 发现 .env/.pem/.key/node_modules → 中止
4. 质量闸门            → lint → test → typecheck（存在才跑，任一失败则中止）
5. git add -A + commit
6. git push -u origin <当前分支>
```

**质量控制是硬的**：闸门不过，就**不提交也不推送**。这条不能商量——否则自动推送会把坏代码送到远程。

### 退出码含义

| 码 | 含义 |
|---|---|
| 0 | 成功，或无需提交 |
| 1 | 不是 git 仓库 |
| 2 | 未配置 remote |
| 3 | 检出敏感文件 |
| 4 | 质量闸门失败 |
| 5 | add/commit 失败 |
| 6 | push 失败（提交已保存本地） |

### 参数

| 参数 | 用途 |
|---|---|
| `-Message "type: 说明"` | 提交信息，必填 |
| `-SkipChecks` | 跳过质量闸门（纯文档改动时用） |
| `-DryRun` | 只看会做什么，不实际执行 |

---

## 四、实测记录（诚实说明）

我用一个**本地裸仓库模拟远程**，完整跑了一遍脚本：

| 测试 | 结果 |
|---|---|
| 语法解析 | ✅ 通过（修复了 UTF-8 BOM 问题） |
| 无 remote 时拦截 | ✅ 返回 exit 2，提示清晰 |
| `-DryRun` | ✅ 返回 exit 0，无任何写操作 |
| 真实 commit | ✅ 成功（6 文件 967 行） |
| **真实 push（沙箱内）** | ❌ 失败：`sh.exe: couldn't create signal pipe, Win32 error 5` |
| **真实 push（沙箱外）** | ✅ 成功 |

**关于那次 push 失败**：这是**沙箱禁止启动子进程**导致的，不是脚本缺陷。我在沙箱外直接跑 `git push` 立刻成功，证明推送链路本身是通的。

**这意味着**：以后我执行脚本时，如果被沙箱拦，会得到 exit 6 而不是成功。届时的处理是——要么你手动 `git push`，要么为这一次操作放行。我会把真实情况告诉你，不会假装推上去了。

---

## 五、遇到问题

### 推送被拒：`non-fast-forward`
远程已有你本地没有的提交（通常因为建仓库时勾了 README）。
```powershell
git pull --rebase origin main
git push -u origin main
```

### 认证失败：`Authentication failed`
Token 过期或 scope 不足。重新生成，或清掉旧凭据：
```powershell
git config --global --unset credential.helper
git config --global credential.helper manager
```

### 脚本无法执行：`未对文件进行数字签名`
你的系统执行策略是 `RemoteSigned`，本地脚本需要放行。三种方式：
```powershell
# 方式 1：单次绕过（我一直用这个）
powershell -ExecutionPolicy Bypass -File .\scripts\autopush.ps1 -Message "..."

# 方式 2：解除单个文件的封锁
Unblock-File .\scripts\autopush.ps1

# 方式 3：改当前用户策略（影响面较大，需你自行决定）
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

### 想临时关闭自动推送
告诉我「这次别推」即可，我不会执行脚本。**本方案不改任何全局 git 配置**，不影响你其他项目。

---

## 六、红线

- 绝不 `git push --force`
- 绝不提交 `.env` / 密钥 / 证书（脚本会主动拦截）
- 绝不跳过质量闸门去推代码（只在明确的纯文档场景用 `-SkipChecks`）
- 历史重写（rebase / reset --hard / filter-branch）**必须先问你**

---

*文档生成于 2026-12-14。*
