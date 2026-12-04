# 启动方式：为什么开机不弹终端窗口

## 问题

用计划任务这样启动常驻脚本：

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ShareBridge.ps1
```

**登录后还是会弹出一个 PowerShell / Windows Terminal 窗口。** 原因有四层：

1. PowerShell 是控制台程序，Windows 创建它时必然给它分配一个控制台宿主。
2. Win11 允许把控制台「委派」给 Windows Terminal（`HKCU\Console\%%Startup` 的 `DelegationConsole` / `DelegationTerminal`）。
3. `-WindowStyle Hidden` 是 PowerShell 在**自己进程内**对自己控制台窗口调 `ShowWindow(SW_HIDE)`。委派模式下窗口属于 `WindowsTerminal.exe`，不在 PowerShell 进程里 → **隐藏失效**。
4. 即使回落到经典 `conhost`，窗口也会先绘制再隐藏 → **闪一下**。

再叠加冷启动（进程创建 → 引擎就绪 → 脚本执行）动辄十几秒，窗口可见期被拉长，所以表现为「偶发」。

> 结论：不是脚本的 bug，是「用控制台宿主去跑一个不需要控制台的常驻程序」这个启动方式的问题。

安装脚本提供两种启动方式，都经过实测：**零可见窗口**。

---

## VBS 方案：`wscript.exe` + VBS 壳（默认）

任务动作：

```
wscript.exe "C:\...\ShareBridge\ShareBridge.vbs"
```

VBS 内容核心就一行：

```vbs
sh.Run cmd, 0, False      ' 0 = 隐藏窗口, False = 不等待
```

### 为什么没有窗口

隐藏发生在**创建进程那一刻**：`WScript.Shell.Run` 会把 `STARTUPINFO.wShowWindow` 置成 `SW_HIDE` 再 `CreateProcess`。控制台窗口从创建起就是隐藏态，不存在「先亮一下再藏」的中间态；也不依赖任何「谁来隐藏我」的请求，所以窗口委派给 Windows Terminal 也绕得开。

### 代价

`wscript.exe` 启动后**立即退出**，任务瞬间是 `0x0`：

- 计划任务的 `IgnoreNew` 不再防重复（任务已结束）→ 可能两个托盘图标
- 任务状态不能再用来判断程序死活

所以脚本里内置了**命名互斥体**（`Global\ShareBridge-SingleInstance`，失败回落 `Local\`）：第二个实例 `WaitOne(0)` 失败直接 `exit 0`。

VBS 出错是静默的（wscript 没有控制台），因此 VBS 里写 `launcher-error.log`。

### 适用

Win10 / Win11 通用。开源分发的默认选择。

---

## Headless 方案：`conhost.exe --headless`

任务动作：

```
conhost.exe --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "...\ShareBridge.ps1" ...
```

### 为什么没有窗口

`--headless` 让 conhost 创建**不带窗口**的控制台。显式指定 conhost 作为父进程，就不走「委派给 Windows Terminal」那条路径，也没有窗口可画。

### 代价

- 需要 **Windows 11 22H2（build 22621）及以上**，旧系统直接起不来（安装脚本会先检查并拒绝）
- `conhost` 一直存活 → 任务永远是「运行中」，`LastTaskResult = 0x41301`，看监控要接受这个值

### 优点

- 不新增文件
- 任务状态可信，`IgnoreNew` 继续天然防重复，不必依赖互斥体（脚本里的互斥体对它也无害）

---

## 怎么选

| | VBS 方案 | Headless 方案 |
|---|---|---|
| 可见窗口 | 无 | 无 |
| 新增文件 | 1 个 VBS | 无 |
| 任务状态可信 | 否（立刻 `0x0`） | 是（`0x41301` 运行中） |
| 防重复 | 脚本内互斥体 | `IgnoreNew` + 互斥体 |
| 系统要求 | Win10 / Win11 | **仅 Win11 22H2+** |
| 启动失败可见性 | 静默，看 `launcher-error.log` | 任务直接失败 |

安装：

```powershell
powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher vbs
powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher conhost
```

---

## 验证（改完不用重启）

```powershell
# 1. 看任务动作是不是新的
(Get-ScheduledTask -TaskName 'ShareBridge').Actions | Format-List Execute, Arguments

# 2. 停掉重跑
Stop-ScheduledTask  -TaskName 'ShareBridge'
Start-ScheduledTask -TaskName 'ShareBridge'
Get-ScheduledTaskInfo -TaskName 'ShareBridge' | Select-Object LastTaskResult

# 3. 脚本真的跑起来了？
Get-Content (Join-Path $env:LOCALAPPDATA 'ShareBridge\share-bridge.log') -Tail 3
```

期望：

- VBS 方案：`LastTaskResult = 0`，进程列表里有 `powershell` 持着 `ShareBridge.ps1`
- Headless 方案：`LastTaskResult = 0x41301`（运行中），`conhost` 与 `powershell` 都在
- 两种都不应该出现可见的 `powershell` / `Windows Terminal` 窗口
- 托盘出现图标；按 Share 能截图，日志出现 `share -> QuickSave`

判定「没有窗口」最好用脚本枚举可见顶层窗口，别用肉眼——冷启动阶段窗口可能只亮 0.6 秒。

---

## 回滚

一条命令改回原始动作：

```powershell
$act = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Users\<你>\AppData\Local\ShareBridge\ShareBridge.ps1"'
Set-ScheduledTask -TaskName 'ShareBridge' -Action $act
```

或者直接跑 `install\uninstall.ps1` 卸掉。

---

## 别用的办法

| 办法 | 为什么不行 |
|---|---|
| 保留 `-WindowStyle Hidden` | 控制台委派给 Windows Terminal 时实测无效 |
| `Start-Process -WindowStyle Hidden powershell ...` | 中间还是控制台宿主，换汤不换药 |
| 任务改成「不管用户是否登录都运行」 | 跑进 Session 0，托盘图标和键盘钩子拿不到用户桌面，功能直接废 |
| 把系统默认终端改回 conhost | 全系统副作用，掩盖问题而非修复 |
| 换 pwsh 7 | WinForms + 键盘钩子在 7.x 上未验证，不要顺手改 |
