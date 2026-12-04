# PixPin 手柄截图桥

[English](README.md) | 简体中文

**PixPin Gamepad Screenshot Bridge** — 把 **Xbox Series 手柄（Xbox Wireless Controller）的 Share 键**绑到 [PixPin](https://pixpin.cn) 截图。

Windows 会把 Share 键交给 Xbox Game Bar（按一下弹 Game Bar 截图），而 PixPin 的快捷键走 `RegisterHotKey`，根本收不到这种 HID 按钮。本工具用 **RawInput 直接读手柄原始报文**，命中 Share 位后调用 PixPin 的脚本接口完成截图。

## 硬件对象

| 项 | 说明 |
|---|---|
| 手柄 | **Xbox Series 手柄**（官方名 Xbox Wireless Controller，Series X\|S 同代，带 Share 键） |
| 连接 | 蓝牙（本机实测 `VID_045E&PID_0B13`，HID 设备 `HID\{...}VID_045E&PID_0B13...`） |
| 系统 | Windows 10 / Windows 11 |
| 截图程序 | PixPin 3.6+（需要其脚本接口） |

**未验证/不适用**：Xbox One 旧款（没有 Share 键）、DualSense、第三方手柄、有线模式。

思路是通用的，但不同手柄的报文字节位置不一样。其他型号请用 [docs/protocol.md](docs/protocol.md) 抓一遍报文，定位「只在 Share 按下时变化的字节/位」，再改配置里的 `buttonByte` / `buttonMask`。

## 功能

- **Share 键 → PixPin 全屏截图**（鼠标所在那块屏）
- 截图动作可切换：**存文件（QuickSave）** / **剪贴板（Copy）**
- **托盘图标**：启用/停用、切换动作、打开日志、打开保存目录、退出
- 配置持久化，重启后保留
- 单实例护栏：重复启动会自己退出，不会出现两个托盘图标
- 附带 `Win+Shift+S → PrtSc` 的 AHK 翻译脚本（给 FnLock 常开、物理 PrtSc 键实际发 `Win+Shift+S` 的笔记本用）

## 工作原理

一句话：**RawInput 抓 HID 报文，找按钮字节，命中就调 PixPin 命令行。**

Xbox Series 手柄（蓝牙）的输入报文是 16 字节，按钮状态在第 13 字节（index 12），Share = `0x08`。详细抓取与验证方法见 [docs/protocol.md](docs/protocol.md)。

触发后执行：

```
PixPin.exe -r "pixpin.directScreenShotSpRect(PixConst.SpRectScreenUnderMouse, ShotAction.QuickSave)"
```

## 两个安装包：目标不同

同一个功能、同一个脚本，**只有「怎么在开机时把监听进程拉起来」不同**。用计划任务直接跑 `powershell.exe` 会在登录时弹终端窗口，下面两种都是零窗口的启动方式：

| | **方案 A（默认）** | **方案 B** |
|---|---|---|
| 启动方式 | `wscript.exe` + VBS 壳 | `conhost.exe --headless` |
| **目标** | 想「装完就不管」、系统版本不确定的普通用户 | 想要任务状态可监控、不想多一个文件的高级用户 |
| 系统要求 | Windows 10 / 11 通用 | **仅 Windows 11 22H2（build 22621）+** |
| 任务状态 | 启动后立刻 `0x0`（wscript 秒退） | 长期 `0x41301`（运行中，可监控） |
| 防重复 | 脚本内命名互斥体 | `IgnoreNew` + 命名互斥体 |
| 启动失败可见性 | 静默，看 `launcher-error.log` | 任务直接失败，更显眼 |
| 新增文件 | 1 个 `ShareBridge.vbs` | 无 |

原理、验证清单与回滚命令见 **[docs/launchers.md](docs/launchers.md)**。

## 安装

前置：Windows 10/11 + [PixPin](https://pixpin.cn) 3.6 以上。

下载 Release 里的对应包，解压后双击 `INSTALL-vbs.cmd` 或 `INSTALL-conhost.cmd`（会请求 UAC）。

或者从仓库直接装：

```powershell
# 方案 A（默认，Win10/11 通用）
powershell -ExecutionPolicy Bypass -File .\install\install.ps1

# 方案 B（仅 Win11 22H2+）
powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher conhost
```

安装脚本会：

- 把脚本复制到 `%LOCALAPPDATA%\ShareBridge\`
- 注册登录自启的计划任务 `ShareBridge`（最高权限）
- 关闭 Xbox Game Bar 的截图/录制（`AppCaptureEnabled=0`、`GameDVR_Enabled=0`），否则 Share 会先被 Game Bar 吃掉
- 立即启动监听，托盘出现图标

PixPin 不在默认位置时：

```powershell
powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -PixPinPath "D:\Apps\PixPin\PixPin.exe"
```

## 使用

托盘图标右键：

| 菜单项 | 作用 |
|---|---|
| 启用 Share 截图 | 临时停用/恢复 |
| 截图动作 | 存文件（QuickSave）/ 剪贴板（Copy） |
| 打开日志 | `%LOCALAPPDATA%\ShareBridge\share-bridge.log` |
| 打开保存目录 | 截图落盘位置 |
| 退出 | 退出监听（下次登录自动回来） |

配置写在 `%LOCALAPPDATA%\ShareBridge\config.json`：

```json
{"enabled":true,"action":"QuickSave","buttonByte":12,"buttonMask":8,"debounceMs":600}
```

## 卸载

```powershell
powershell -ExecutionPolicy Bypass -File .\install\uninstall.ps1
# 连配置和日志一起删：加 -RemoveData
```

## 已知限制

- 只在 **Xbox Series 手柄（蓝牙）** 上验证过；其他型号需按 `docs/protocol.md` 自测后改配置
- 监听进程需要**提权**：PixPin 若以管理员运行，普通权限进程无法通过命令行驱动它
- 依赖 PixPin 脚本接口（3.6+），且 PixPin 需在运行
- 关闭 Game Bar 截图是安装前提（脚本自动设置，也可在 设置 → 游戏 → 捕获 里手动关）

## License

MIT
