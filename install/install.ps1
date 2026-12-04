#Requires -Version 5.1
<#
    ShareBridge 安装脚本（需要管理员）

    -Launcher vbs       VBS 方案：wscript + VBS 壳。Win10 / Win11 通用，零窗口。
                        wscript 启动后立即退出，所以脚本里用命名互斥体防重复。
    -Launcher conhost   Headless 方案：conhost --headless。Win11 22H2+ 才能用，
                        零窗口，且计划任务始终"运行中"，IgnoreNew 天然防重复。

    用法：
      powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher vbs
      powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher conhost
      powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher vbs -PixPinPath "D:\Apps\PixPin\PixPin.exe"

    两个方案平级，没有默认值：必须显式指定 -Launcher vbs 或 -Launcher conhost。
#>
param(
    [string]$PixPinPath = "",
    [string]$InstallDir = "",
    [ValidateSet('vbs', 'conhost')]
    [string]$Launcher = ''
)

$ErrorActionPreference = 'Stop'

# 两个方案平级，没有默认值：不指定就直接报错，避免静默替你选一个
if (-not $Launcher) {
    throw '请指定 -Launcher vbs 或 -Launcher conhost（两种方案平级，没有默认值）'
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# --- 自提权 ---
if (-not (Test-Admin)) {
    Write-Host '需要管理员权限，正在重新启动...' -ForegroundColor Yellow
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Launcher', $Launcher)
    if ($PixPinPath) { $argList += @('-PixPinPath', "`"$PixPinPath`"") }
    if ($InstallDir) { $argList += @('-InstallDir', "`"$InstallDir`"") }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
    exit
}

# --- Headless 方案的系统要求 ---
if ($Launcher -eq 'conhost') {
    $build = [Environment]::OSVersion.Version.Build
    if ($build -lt 22621) {
        throw ("conhost --headless 需要 Windows 11 22H2 (build 22621) 及以上，当前 build $build。请改用 -Launcher vbs")
    }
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
Write-Host "PixPin:  $PixPinPath"
Write-Host "Launcher: $Launcher"

# --- 停掉旧实例 ---
$taskName = 'ShareBridge'
Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*ShareBridge.ps1*' } |
    ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop } catch { Write-Verbose ("skip: " + $_.Exception.Message) } }
Start-Sleep -Milliseconds 800

# --- 复制脚本 ---
if (-not (Test-Path -LiteralPath $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }
$src = Join-Path (Split-Path -Parent $PSScriptRoot) 'src\ShareBridge.ps1'
if (-not (Test-Path -LiteralPath $src)) { throw "找不到源文件：$src" }
$scriptPath = Join-Path $InstallDir 'ShareBridge.ps1'
Copy-Item -LiteralPath $src -Destination $scriptPath -Force
Write-Host "已复制到: $InstallDir"

# --- 关闭 Game Bar 截图/录制（否则 Share 会被 Game Bar 吃掉） ---
try {
    Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name AppCaptureEnabled -Value 0 -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty 'HKCU:\System\GameConfigStore' -Name GameDVR_Enabled -Value 0 -Type DWord -ErrorAction SilentlyContinue
    Get-Process -Name GameBar, GameBarFTServer, XboxGameBarWidgets -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Write-Host '已关闭 Xbox Game Bar 截图/录制'
}
catch { Write-Warning "关闭 Game Bar 失败（可手动在 设置-游戏-捕获 里关）：$_" }

# --- 按方案生成动作 ---
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
if ($Launcher -eq 'vbs') {
    $vbsPath = Join-Path $InstallDir 'ShareBridge.vbs'
    $errLog  = Join-Path $InstallDir 'launcher-error.log'
    $tpl = @'
Option Explicit
Dim sh, ps, script, pixpin, cmd, rc
Set sh = CreateObject("WScript.Shell")

ps     = "{{PS}}"
script = "{{SCRIPT}}"
pixpin = "{{PIXPIN}}"

cmd = """" & ps & """ -NoProfile -ExecutionPolicy Bypass -STA -File """ & script & """ -PixPinPath """ & pixpin & """"

On Error Resume Next
rc = sh.Run(cmd, 0, False)
If Err.Number <> 0 Then
    Dim fso, f
    Set fso = CreateObject("Scripting.FileSystemObject")
    Set f = fso.OpenTextFile("{{ERRLOG}}", 8, True)
    f.WriteLine Now & "  Run failed: " & Err.Number & " " & Err.Description
    f.Close
End If
On Error GoTo 0
'@
    $vbs = $tpl.Replace('{{PS}}', $psExe).Replace('{{SCRIPT}}', $scriptPath).Replace('{{PIXPIN}}', $PixPinPath).Replace('{{ERRLOG}}', $errLog)
    [IO.File]::WriteAllText($vbsPath, $vbs, [Text.Encoding]::Default)
    Write-Host "已写入 VBS: $vbsPath"

    $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('"' + $vbsPath + '"')
    $expectText = 'VBS 方案 (wscript + VBS)'
}
else {
    $arg = '--headless ' + $psExe + ' -NoProfile -ExecutionPolicy Bypass -STA -File "' + $scriptPath + '" -PixPinPath "' + $PixPinPath + '"'
    $action = New-ScheduledTaskAction -Execute (Join-Path $env:SystemRoot 'System32\conhost.exe') -Argument $arg
    $expectText = 'Headless 方案 (conhost --headless)'
}

# --- 注册计划任务 ---
$userId = "{0}\{1}" -f $env:USERDOMAIN, $env:USERNAME
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $userId
$principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew

Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName $taskName
Start-Sleep -Seconds 3

# --- 结果 ---
$info = Get-ScheduledTaskInfo -TaskName $taskName
Write-Host ''
Write-Host ("启动方式: " + $expectText) -ForegroundColor Green
Write-Host ("任务状态: " + (Get-ScheduledTask -TaskName $taskName).State + " / LastTaskResult=0x{0:X}" -f $info.LastTaskResult)
Write-Host ("配置:     " + (Join-Path $InstallDir 'config.json'))
Write-Host ("日志:     " + (Join-Path $InstallDir 'share-bridge.log'))
Write-Host ''
Write-Host '托盘图标出现即安装完成（可能被 Windows 收进 ^ 溢出区）'
