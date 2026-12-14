# 自动提交与推送约定

本仓库启用了「会话内自动」模式：每次完成一件需求后，由助手执行一次 `scripts/autopush.ps1`，完成提交并推送。

## 触发时机

**完成需求 ≠ 每改一个文件。** 满足以下全部条件才触发：

1. 一件需求已经做完（不是做了一半）；
2. 质量闸门通过（见下）；
3. 没有待用户确认的破坏性操作。

## 质量闸门（按顺序，任一失败则中止）

脚本会依次尝试，**存在才执行**：

1. `lint` —— 存在 `package.json` 且有 `lint` 脚本 → `pnpm lint`
2. `test` —— 存在 `package.json` 且有 `test` 脚本 → `pnpm test`
3. `typecheck` —— 存在 `tsconfig.json` 且有 `typecheck` 脚本 → `pnpm typecheck`

任何一步失败：**不提交、不推送**，并把失败输出原样报告。这条规则是硬的——自动推送的前提是「送上去的东西是好的」。

> 当前仓库只有文档，还没有 `package.json`，闸门会全部跳过。等前端/后端工程落地后自动生效。

## 提交信息格式

```
<type>: <一句话说明>

<body 可选>
```

`type` 取自：`feat` / `fix` / `docs` / `refactor` / `test` / `chore` / `build` / `ci`

例：
- `docs: 补充前端双栈准备清单`
- `feat: 实现工单列表分页接口`

## 安全红线

- **绝不提交**：`.env`、密钥、证书、`node_modules`、构建产物（已在 `.gitignore` 覆盖）。
- **绝不执行** `git push --force`。
- **绝不**自动推送未经质量闸门的代码。
- 涉及历史重写（`rebase`、`reset --hard`、`filter-branch`）必须先征得用户同意。

## 首次推送前必须完成的事

1. 用户在 GitHub 新建**空仓库**（不要勾选 README / .gitignore / license，避免首次推送冲突）。
2. 用户把仓库地址填写到 `.git/config` 的 `remote origin`。
3. 用户完成 git 凭据配置（见 README 的认证说明）。
4. 助手执行一次 `scripts/autopush.ps1`，确认能推上去。

## 撤销 / 关闭

- 临时关闭：助手下一次不执行脚本即可，本文件不改变任何全局配置。
- 长期关闭：删除 `scripts/autopush.ps1` 与本节约定。
- 本方案不改任何 `git config --global` 设置，不影响你其他项目。
