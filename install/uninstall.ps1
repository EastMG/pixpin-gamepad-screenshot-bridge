#Requires -Version 5.1
<#
    卸载 ShareBridge
      powershell -ExecutionPolicy Bypass -File .\install\uninstall.ps1
      powershell -ExecutionPolicy Bypass -File .\install\uninstall.ps1 -RemoveData
#>
param(
    [string]$InstallDir = "",
    [switch]$RemoveData
)

$ErrorActionPreference = 'Stop'

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin)) {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($RemoveData) { $argList += '-RemoveData' }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
    exit
}

if (-not $InstallDir) { $InstallDir = Join-Path $env:LOCALAPPDATA 'ShareBridge' }

Stop-ScheduledTask -TaskName 'ShareBridge' -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*ShareBridge.ps1*' } |
    ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop } catch { Write-Verbose ("skip process: " + $_.Exception.Message) } }
Unregister-ScheduledTask -TaskName 'ShareBridge' -Confirm:$false -ErrorAction SilentlyContinue
Write-Host '已移除计划任务并结束监听进程' -ForegroundColor Green

if ($RemoveData) {
    if (Test-Path -LiteralPath $InstallDir) {
        Remove-Item -LiteralPath $InstallDir -Recurse -Force
        Write-Host "已删除数据目录: $InstallDir"
    }
}
