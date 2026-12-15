# ============================================================
#  PaperDrill - per-user installation helper
#
#  Why: on this machine, the security policy trusts programs that live in
#  standard install locations (%LOCALAPPDATA%, Program Files, System32) but
#  blocks programs located in user-created folders (such as the Desktop) from
#  writing to %TEMP% / %APPDATA%. PaperDrill is a onefile build and must
#  extract itself to %TEMP%, so running it from the Desktop fails with
#  "Could not create temporary directory!".
#
#  This script copies the built exe to %LOCALAPPDATA%\Programs\PaperDrill
#  and creates a desktop shortcut there. The existing progress in
#  %APPDATA%\PaperDrill is used unchanged.
#
#  Usage:
#    powershell -ExecutionPolicy Bypass -File tools\install_user.ps1
#    powershell -ExecutionPolicy Bypass -File tools\install_user.ps1 -Source dist\PaperDrill.exe
# ============================================================
param(
    [string]$Source = 'dist\PaperDrill.exe',
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\PaperDrill'),
    [switch]$NoShortcut
)

$ErrorActionPreference = 'Stop'

$src = (Resolve-Path -LiteralPath $Source).Path
if (-not (Test-Path -LiteralPath $src)) { throw "exe not found: $Source" }

New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
$targetExe = Join-Path $InstallDir 'PaperDrill.exe'
Copy-Item -LiteralPath $src -Destination $targetExe -Force
Write-Host "installed: $targetExe"

$guide = Join-Path (Split-Path -Parent $src) '使用说明.md'
if (Test-Path -LiteralPath $guide) {
    Copy-Item -LiteralPath $guide -Destination (Join-Path $InstallDir '使用说明.md') -Force
    Write-Host "installed: $(Join-Path $InstallDir '使用说明.md')"
}

if (-not $NoShortcut) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    $lnkPath = Join-Path $desktop '刷题匠 PaperDrill.lnk'
    $ws = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut($lnkPath)
    $lnk.TargetPath = $targetExe
    # 关键：如果快捷方式已存在（例如旧版指向启动器），CreateShortcut 会保留旧参数，
    # 必须显式清空，否则会变成 “PaperDrill.exe /c ...启动刷题匠.cmd” 而启动失败。
    $lnk.Arguments = ''
    $lnk.WorkingDirectory = $InstallDir
    $lnk.IconLocation = "$targetExe,0"
    $lnk.WindowStyle = 1
    $lnk.Description = '刷题匠 PaperDrill'
    $lnk.Save()
    Write-Host "shortcut  : $lnkPath"
}

Write-Host ""
Write-Host "Data (progress / settings) stays in %APPDATA%\PaperDrill - nothing is migrated."
Write-Host "Run the app from the desktop shortcut, or: $targetExe"
