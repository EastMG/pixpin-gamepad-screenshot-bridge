#Requires -Version 5.1
<#
    打印游戏手柄的 HID 原始报文（按变化去重）。
    用法： powershell -ExecutionPolicy Bypass -File .\hid-sniffer.ps1 [-Seconds 60]
    日志写到 %TEMP%\hid-sniff.log
#>
param([int]$Seconds = 60)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class HidSniffer : Form
{
    private const int WM_INPUT = 0x00FF;
    private const uint RID_INPUT = 0x10000003;
    private static string _path = "";
    private static string _last = "";

    [StructLayout(LayoutKind.Sequential)]
    private struct RAWINPUTDEVICE { public ushort UsagePage; public ushort Usage; public uint Flags; public IntPtr Target; }
    [DllImport("user32.dll", SetLastError = true)] private static extern bool RegisterRawInputDevices(RAWINPUTDEVICE[] d, uint n, uint size);
    [DllImport("user32.dll")] private static extern uint GetRawInputData(IntPtr h, uint cmd, IntPtr data, ref uint size, uint hdrSize);

    public HidSniffer(string path)
    {
        _path = path;
        var dev = new RAWINPUTDEVICE();
        dev.UsagePage = 0x01; dev.Usage = 0x05; dev.Flags = 0x00000100; dev.Target = this.Handle;
        bool ok = RegisterRawInputDevices(new RAWINPUTDEVICE[] { dev }, 1, (uint)Marshal.SizeOf(typeof(RAWINPUTDEVICE)));
        File.AppendAllText(_path, DateTime.Now.ToString("HH:mm:ss") + " register=" + ok + Environment.NewLine);
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WM_INPUT)
        {
            uint size = 0; uint hdr = (uint)(IntPtr.Size == 8 ? 24 : 16);
            GetRawInputData(m.LParam, RID_INPUT, IntPtr.Zero, ref size, hdr);
            if (size > 0)
            {
                IntPtr buf = Marshal.AllocHGlobal((int)size);
                try
                {
                    if (GetRawInputData(m.LParam, RID_INPUT, buf, ref size, hdr) == size)
                    {
                        if ((uint)Marshal.ReadInt32(buf, 0) == 2)
                        {
                            int off = (int)hdr;
                            uint dwSizeHid = (uint)Marshal.ReadInt32(buf, off);
                            uint dwCount = (uint)Marshal.ReadInt32(buf, off + 4);
                            int total = (int)(dwSizeHid * dwCount);
                            if (total > 0 && total <= 512)
                            {
                                byte[] data = new byte[total];
                                Marshal.Copy(new IntPtr(buf.ToInt64() + off + 8), data, 0, total);
                                string hex = BitConverter.ToString(data);
                                if (hex != _last)
                                {
                                    _last = hex;
                                    File.AppendAllText(_path, DateTime.Now.ToString("HH:mm:ss.fff") + " len=" + total + " " + hex + Environment.NewLine);
                                }
                            }
                        }
                    }
                }
                finally { Marshal.FreeHGlobal(buf); }
            }
        }
        base.WndProc(ref m);
    }
}
'@

$log = Join-Path $env:TEMP 'hid-sniff.log'
if (Test-Path $log) { Remove-Item $log -Force }
Write-Host "监听 $Seconds 秒，日志: $log"
Write-Host '请按顺序慢按：A → Share → B（间隔 1-2 秒）'
$f = New-Object HidSniffer($log)
$t = New-Object System.Windows.Forms.Timer
$t.Interval = $Seconds * 1000
$t.Add_Tick({ $t.Stop(); [System.Windows.Forms.Application]::Exit() })
$t.Start()
[System.Windows.Forms.Application]::Run($f)
Write-Host '--- 日志内容 ---'
if (Test-Path $log) { Get-Content $log } else { Write-Host '没有抓到报文' }
