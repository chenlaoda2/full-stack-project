#requires -Version 5.1
<#
.SYNOPSIS
    完成一件需求后，自动跑质量闸门 -> 提交 -> 推送。

.DESCRIPTION
    按顺序尝试 lint / test / typecheck（存在才执行）。
    任一失败则中止，不提交、不推送。
    仅在没有待提交改动时返回"无需提交"，不报错。

.PARAMETER Message
    提交信息，格式 "<type>: <说明>"。必填。
    若为空，则用时间戳兜底（仅供调试，不推荐）。

.PARAMETER SkipChecks
    跳过质量闸门。仅用于纯文档改动等明确场景。

.PARAMETER DryRun
    只展示将要执行的操作，不做任何写操作。

.EXAMPLE
    .\scripts\autopush.ps1 -Message "docs: 补充前端双栈准备清单"

.EXAMPLE
    .\scripts\autopush.ps1 -Message "docs: 更新路线图" -SkipChecks
#>
[CmdletBinding()]
param(
    [string]$Message = '',
    [switch]$SkipChecks,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $repoRoot

function Write-Step([string]$text) { Write-Host "==> $text" -ForegroundColor Cyan }
function Write-Ok([string]$text)   { Write-Host "    $text" -ForegroundColor Green }
function Write-Warn2([string]$text){ Write-Host "    $text" -ForegroundColor Yellow }
function Write-Bad([string]$text)  { Write-Host "    $text" -ForegroundColor Red }

# ---------- 0. 前置校验 ----------
Write-Step '检查仓库状态'
if (-not (Test-Path -LiteralPath (Join-Path $repoRoot '.git'))) {
    Write-Bad '当前目录不是 git 仓库。'
    exit 1
}

$prevEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$remote = (& git remote get-url origin 2>&1 | Out-String).Trim()
$ErrorActionPreference = $prevEap
if (-not $remote -or $remote -match 'No such remote') {
    Write-Bad '未配置远程仓库 origin。'
    Write-Warn2 '请先在 GitHub 建空仓库，然后执行：'
    Write-Warn2 '  git remote add origin https://github.com/<你的用户名>/<仓库名>.git'
    exit 2
}
Write-Ok "origin = $remote"

$prevEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$branch = (& git branch --show-current 2>&1 | Out-String).Trim()
$ErrorActionPreference = $prevEap
if (-not $branch -or $branch -match 'fatal') { $branch = 'main'; Write-Warn2 "当前处于游离状态，按 $branch 处理" }
Write-Ok "branch = $branch"

# ---------- 1. 是否有改动 ----------
$porcelain = (& git status --porcelain 2>$null)
if (-not $porcelain) {
    Write-Ok '没有待提交改动，无需提交。'
    exit 0
}
$changedCount = ($porcelain | Measure-Object).Count
Write-Ok "待提交文件 $changedCount 个"

# ---------- 2. 敏感文件防呆 ----------
Write-Step '敏感文件检查'
$forbidden = @('.env', '.pem', '.key', '.p12')
$violations = @()
foreach ($line in $porcelain) {
    $path = $line.Substring(3).Trim().Trim('"')
    foreach ($ext in $forbidden) {
        if ($path -like "*$ext" -or [System.IO.Path]::GetFileName($path) -eq '.env') {
            $violations += $path
            break
        }
    }
    if ($path -like '*node_modules*') { $violations += $path }
}
if ($violations.Count -gt 0) {
    Write-Bad '检测到疑似敏感文件，已中止：'
    $violations | ForEach-Object { Write-Bad "  $_" }
    Write-Warn2 '请确认 .gitignore 是否生效，或手动 git reset 排除。'
    exit 3
}
Write-Ok '未发现敏感文件'

# ---------- 3. 质量闸门 ----------
if ($SkipChecks) {
    Write-Warn2 '已显式跳过质量闸门（-SkipChecks）'
} else {
    $pkgPath = Join-Path $repoRoot 'package.json'
    $hasPkg = Test-Path -LiteralPath $pkgPath
    if (-not $hasPkg) {
        Write-Warn2 '未找到 package.json，质量闸门全部跳过。'
    } else {
        $pkg = Get-Content -LiteralPath $pkgPath -Raw | ConvertFrom-Json
        $scripts = $pkg.PSObject.Properties.Name -contains 'scripts'

        $checks = @(
            @{ Name = 'lint';      Script = 'lint' },
            @{ Name = 'test';      Script = 'test' },
            @{ Name = 'typecheck'; Script = 'typecheck' }
        )

        foreach ($check in $checks) {
            $scriptName = $check.Script
            $exists = $scripts -and ($pkg.scripts.PSObject.Properties.Name -contains $scriptName)
            if (-not $exists) { Write-Warn2 "跳过 $($check.Name)：无对应脚本"; continue }

            Write-Step "运行 $($check.Name)（pnpm run $scriptName）"
            if ($DryRun) { Write-Ok '[DryRun] 跳过实际执行'; continue }

            & pnpm run $scriptName
            if ($LASTEXITCODE -ne 0) {
                Write-Bad "$($check.Name) 失败，已中止，不提交也不推送。"
                Write-Warn2 '修复问题后重试即可。'
                exit 4
            }
            Write-Ok "$($check.Name) 通过"
        }
    }
}

# ---------- 4. 提交 ----------
Write-Step '暂存并提交'
if (-not $Message -or $Message.Trim() -eq '') {
    $Message = "chore: 自动提交 $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    Write-Warn2 "未提供提交信息，使用兜底：$Message"
}

Write-Ok "commit message = $Message"
if ($DryRun) {
    Write-Ok '[DryRun] 将执行：git add -A'
    Write-Ok "[DryRun] 将执行：git commit -m `"$Message`""
    Write-Ok "[DryRun] 将执行：git push -u origin $branch"
    exit 0
}

& git add -A
if ($LASTEXITCODE -ne 0) { Write-Bad 'git add 失败'; exit 5 }

& git commit -m $Message
if ($LASTEXITCODE -ne 0) {
    Write-Bad 'git commit 失败'
    exit 5
}
Write-Ok '已提交'

# ---------- 5. 推送 ----------
Write-Step "推送到 origin/$branch"
& git push -u origin $branch
if ($LASTEXITCODE -ne 0) {
    Write-Bad 'git push 失败。常见原因：'
    Write-Warn2 '  - 凭据未配置（见 README 认证说明）'
    Write-Warn2 '  - 远程仓库非空或已有冲突提交'
    Write-Warn2 '  - 网络 / 代理问题'
    Write-Warn2 '提交已保存在本地，修复后可手动 git push。'
    exit 6
}

$head = (& git rev-parse --short HEAD 2>$null)
Write-Host ''
Write-Host "完成：$head 已推送到 $remote ($branch)" -ForegroundColor Green
exit 0
