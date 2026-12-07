# IQOS Replica — 一键推送并触发云编译
#
# 用法：把本脚本放在 iqos_replica_ios 文件夹内部，右键「使用 PowerShell 运行」。
# 它会把工程推送到 iqos-ble-ios-build 的 replica-ios 分支，触发 GitHub Actions
# 编译出新 IPA（Release 标签 replica-latest），完全不碰原来的 main / ipa-latest。
#
# 需要：已安装 Git for Windows，且能访问 github.com。

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "=== IQOS Replica 云编译 ===" -ForegroundColor Cyan
Write-Host ""

$kitDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $kitDir

$repo = Read-Host "GitHub 仓库地址（回车默认 https://github.com/joexuyi/iqos-ble-ios-build.git）"
if ([string]::IsNullOrWhiteSpace($repo)) {
    $repo = "https://github.com/joexuyi/iqos-ble-ios-build.git"
}
$repo = $repo.Trim()
if ($repo -notmatch '^https://github\.com/[^/]+/[^/]+(\.git)?$') {
    Write-Host "仓库地址格式不对，应形如 https://github.com/用户名/仓库名" -ForegroundColor Red
    exit 1
}
if (-not $repo.EndsWith(".git")) { $repo = "$repo.git" }

$branch = "replica-ios"

# 校验本地内核先跑通，再浪费 macOS runner
Write-Host "[1/4] 校验界面完整性…" -ForegroundColor Gray
if (Get-Command node -ErrorAction SilentlyContinue) {
    node --check IQOSReplica\www\app.js
    node tools\verify.js
    if ($LASTEXITCODE -ne 0) {
        Write-Host "校验未通过，已中止。" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "未装 Node，跳过本地校验（CI 里还会跑一次）" -ForegroundColor Yellow
}

Write-Host "[2/4] 提交…" -ForegroundColor Gray
if (-not (Test-Path ".git")) { git init -b $branch | Out-Null }
git add -A
git -c user.name="Joe" -c user.email="joexuyi@users.noreply.github.com" commit -m "IQOS Replica: interface rebuilt from shipped 5.77.10 resources" 2>$null

Write-Host "[3/4] 推送分支 $branch…" -ForegroundColor Gray
$existing = git remote 2>$null
if ($existing -contains "origin") { git remote set-url origin $repo } else { git remote add origin $repo }
git push -u origin $branch --force

Write-Host "[4/4] 已触发。构建约 3-6 分钟。" -ForegroundColor Green
Write-Host ""
Write-Host "看进度: https://github.com/joexuyi/iqos-ble-ios-build/actions" -ForegroundColor Cyan
Write-Host "下 IPA: https://github.com/joexuyi/iqos-ble-ios-build/releases/tag/replica-latest" -ForegroundColor Cyan
Write-Host ""
Write-Host "签名：Sideloadly / 爱思助手 + 自己的 Apple ID，7 天有效。" -ForegroundColor Gray
