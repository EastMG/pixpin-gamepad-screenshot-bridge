# 手柄 HID 报文：怎么找到 Share 键的位

Windows 上，Xbox 手柄的按钮既不走键盘，也不在 `XInput` 的按钮位里（Share 键尤其没有），所以只能读 **HID 原始输入报文**。

## 1. 抓报文

用仓库里的 [`tools/hid-sniffer.ps1`](../tools/hid-sniffer.ps1)，它会以 RawInput 订阅手柄（UsagePage `0x01` / Usage `0x05`），把每次变化的报文打成十六进制：

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\hid-sniffer.ps1 -Seconds 60
```

按提示依次慢按 **A → Share → B**（每下间隔 1–2 秒），日志会写到 `%TEMP%\hid-sniff.log`。

## 2. 读报文

Xbox Series 手柄（蓝牙，`VID_045E&PID_0B13`）的输入报文是 **16 字节**，例如：

```
00-69-82-E4-7D-B5-80-D9-83-00-80-00-00-00-00-00   ← 空闲
00-69-82-E4-7D-B5-80-D9-83-00-80-00-08-00-00-00   ← 按下 Share
00-69-82-E4-7D-B5-80-D9-83-00-80-00-00-00-00-00   ← 松开
```

- 第 5–8 字节一直在变：手柄内部的计数器/时间戳，不用管
- **第 13 字节（index 12）是按钮位**

实测对应关系：

| 按键 | index 12 的值 |
|---|---|
| Share | `0x08` |
| Xbox（大圆键） | `0x04` |
| A | `0x01` |
| B | `0x02` |

> 同一时刻多个键按下时这些位会按位或，所以判断时用 `(byte & 0x08) != 0`，不要用等于。

## 3. 换手柄型号怎么办

不同型号（Xbox One、第三方、DualSense…）报文长度和字节位置都不一样。用 sniffer 重新抓一遍，找出「只在 Share 按下时变化的字节和位」，然后写进配置：

```json
{
  "enabled": true,
  "action": "QuickSave",
  "buttonByte": 12,
  "buttonMask": 8,
  "debounceMs": 600
}
```

配置文件位置：`%LOCALAPPDATA%\ShareBridge\config.json`，改完重启监听（任务计划里重启 `ShareBridge`）。

## 4. 为什么不能在 PixPin 里直接绑

Share 键不是键盘事件，PixPin 的快捷键基于 `RegisterHotKey`，收不到 HID 按钮。同理，`Win+Shift+S` 这类系统组合也抢不过系统外壳——只能在更底层（RawInput / 键盘钩子）拦截。
