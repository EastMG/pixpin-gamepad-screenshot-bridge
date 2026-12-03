#Requires -Version 5.1
<#
    ShareBridge 安装脚本（需要管理员）
    用法：
      powershell -ExecutionPolicy Bypass -File .\install\install.ps1
      powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -PixPinPath "D:\Apps\PixPin\PixPin.exe"
#>
param(
    [string]$PixPinPath = "",
    [string]$InstallDir = ""
)

$ErrorActionPreference = 'Stop'

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin)) {
    Write-Host '需要管理员权限，正在重新启动...' -ForegroundColor Yellow
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($PixPinPath) { $argList += @('-PixPinPath', "`"$PixPinPath`"") }
    if ($InstallDir) { $argList += @('-InstallDir', "`"$InstallDir`"") }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
    exit
}

if (-not $InstallDir) { $InstallDir = Join-Path $env:LOCALAPPDATA 'ShareBridge' }

# --- 找 PixPin ---
if (-not $PixPinPath) {
    $candidates = @(
        (Join-Path $env:USERPROFILE 'Documents\PixPin\PixPin.exe'),
        (Join-Path $env:LOCALAPPDATA 'PixPin\PixPin.exe'),
        'C:\Program Files\PixPin\PixPin.exe',
        'C:\Program Files (x86)\PixPin\PixPin.exe'
    )
    foreach ($c in $candidates) { if (Test-Path -LiteralPath $c) { $PixPinPath = $c; break } }
}
if (-not $PixPinPath -or -not (Test-Path -LiteralPath $PixPinPath)) {
    throw "找不到 PixPin.exe，请用 -PixPinPath 指定（例如 -PixPinPath 'D:\Apps\PixPin\PixPin.exe'）"
}
Write-Host "PixPin: $PixPinPath"

# --- 复制脚本 ---
if (-not (Test-Path -LiteralPath $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }
$src = Join-Path (Split-Path -Parent $PSScriptRoot) 'src\ShareBridge.ps1'
if (-not (Test-Path -LiteralPath $src)) { throw "找不到源文件：$src" }
Copy-Item -LiteralPath $src -Destination (Join-Path $InstallDir 'ShareBridge.ps1') -Force
Write-Host "已复制到: $InstallDir"

# --- 关闭 Game Bar 截图/录制（否则 Share 会被 Game Bar 吃掉） ---
try {
    Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name AppCaptureEnabled -Value 0 -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty 'HKCU:\System\GameConfigStore' -Name GameDVR_Enabled -Value 0 -Type DWord -ErrorAction SilentlyContinue
    Get-Process -Name GameBar, GameBarFTServer, XboxGameBarWidgets -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Write-Host '已关闭 Xbox Game Bar 截图/录制'
}
catch { Write-Warning "关闭 Game Bar 失败（可手动在 设置-游戏-捕获 里关）：$_" }

# --- 注册计划任务 ---
$taskName = 'ShareBridge'
$scriptPath = Join-Path $InstallDir 'ShareBridge.ps1'
$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $scriptPath + '" -PixPinPath "' + $PixPinPath + '"')
$trigger = New-ScheduledTaskTrigger -AtLogOn -User ("{0}\{1}" -f $env:USERDOMAIN, $env:USERNAME)
$principal = New-ScheduledTaskPrincipal -UserId ("{0}\{1}" -f $env:USERDOMAIN, $env:USERNAME) -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew

Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName $taskName
Write-Host "已注册并启动计划任务: $taskName" -ForegroundColor Green
Write-Host '托盘图标出现即安装完成（可能被 Windows 收进 ^ 溢出区）'
