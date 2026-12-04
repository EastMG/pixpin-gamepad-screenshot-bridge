# PixPin Share Bridge

把 **Xbox 手柄的 Share 键**绑到 [PixPin](https://pixpin.cn) 截图。

Windows 会把 Share 键交给 Xbox Game Bar（按一下弹 Game Bar 截图），而 PixPin 的快捷键注册的是 `RegisterHotKey`，根本收不到这种 HID 按钮。这个工具直接用 **RawInput 读手柄原始报文**，命中 Share 位后调用 PixPin 的脚本接口完成截图。

## 功能

- **Share 键 → PixPin 全屏截图**（鼠标所在那块屏）
- 截图动作可切换：**存文件（QuickSave）** / **剪贴板（Copy）**
- **托盘图标**：启用/停用、切换动作、打开日志、打开保存目录、退出
- 配置持久化，重启后保留
- 附带一个小东西：`Win+Shift+S → PrtSc` 的 AHK 翻译脚本（给 FnLock 常开、物理 PrtSc 键实际发 `Win+Shift+S` 的笔记本用）

## 工作原理

一句话：**RawInput 抓 HID 报文，找按钮字节，命中就调 PixPin 命令行。**

Xbox Series 手柄（蓝牙）的输入报文是 16 字节，按钮状态在第 13 字节（index 12），Share = `0x08`。详细抓取与验证方法见 [docs/protocol.md](docs/protocol.md)。

触发后执行：

```
PixPin.exe -r "pixpin.directScreenShotSpRect(PixConst.SpRectScreenUnderMouse, ShotAction.QuickSave)"
```

## 安装

前置：Windows 10/11 + [PixPin](https://pixpin.cn) 3.6 以上。

1. 下载/克隆本仓库
2. **以管理员身份**运行：

```powershell
# 默认：方案 A（wscript + VBS，Win10/11 通用）
powershell -ExecutionPolicy Bypass -File .\install\install.ps1

# 或者：方案 B（conhost --headless，仅 Win11 22H2+）
powershell -ExecutionPolicy Bypass -File .\install\install.ps1 -Launcher conhost
```

安装脚本会：

- 把脚本复制到 `%LOCALAPPDATA%\ShareBridge\`
- 注册登录自启的计划任务 `ShareBridge`（最高权限）
- 关闭 Xbox Game Bar 的截图/录制（`AppCaptureEnabled=0`、`GameDVR_Enabled=0`），否则 Share 会先被 Game Bar 吃掉
- 立即启动监听，托盘出现图标

### 启动方式（两种，选一个）

用计划任务直接跑 `powershell.exe` 会在登录时**弹出终端窗口**（Windows Terminal 控制台委派让 `-WindowStyle Hidden` 失效）。仓库提供两种零窗口的启动方式：

| 方案 | 动作 | 适用 | 代价 |
|---|---|---|---|
| **A（默认）** | `wscript.exe` + VBS 壳 | Win10 / Win11 | 任务瞬间 `0x0`，靠脚本内互斥体防重复 |
| **B** | `conhost.exe --headless` | **仅 Win11 22H2+** | 任务长期 `0x41301`（运行中），状态可信 |

细节、原理、验证与回滚见 [docs/launchers.md](docs/launchers.md)。

如果 PixPin 不在默认位置，安装时指定：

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

配置写在 `%LOCALAPPDATA%\ShareBridge\config.json`。

## 卸载

```powershell
powershell -ExecutionPolicy Bypass -File .\install\uninstall.ps1
```

## 已知限制

- **只验证过 Xbox Series 手柄**（`VID_045E&PID_0B13`，蓝牙）。其他型号请按 `docs/protocol.md` 自己抓一遍字节，然后改配置里的 `buttonByte` / `buttonMask`。
- 监听进程需要**提权**：PixPin 若以管理员运行，普通权限进程无法通过命令行驱动它。
- 依赖 PixPin 的脚本接口（3.6+）；PixPin 未运行时 Share 不会截图。
- 关闭 Game Bar 截图是安装前提，脚本会自动设置，也可在 设置 → 游戏 → 捕获 里手动关。

## License

MIT
