#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
; ------------------------------------------------------------------
; 给 FnLock 常开的联想/其他笔记本用：
; 这类机器上物理 PrtSc 键实际发出的是 Win+Shift+S（系统截图），
; PixPin 之类注册 PrintScreen 的程序收不到。
; 这个脚本把 Win+Shift+S 翻译成真正的 PrintScreen。
;
; 副作用：系统自带的 Win+Shift+S 截图会被占用。
; 不需要时退出本脚本即可。
; ------------------------------------------------------------------

*#+s::Send("{PrintScreen}")
