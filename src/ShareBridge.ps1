#Requires -Version 5.1
<#
    ShareBridge - Xbox Share 键 -> PixPin 截图
    需要：PixPin 3.6+（脚本接口）、管理员权限（PixPin 通常以管理员运行）
#>
param(
    [string]$PixPinPath = "",
    [string]$DataDir = ""
)

$ErrorActionPreference = 'Stop'

# --- 单实例护栏 ---------------------------------------------------------
# VBS 方案（wscript + VBS）启动时 wscript 立刻退出，计划任务的 IgnoreNew 不再防重复，
# 这里用命名互斥体兜底：第二个实例直接退出。
$mutex    = $null
$acquired = $false
foreach ($name in @('Global\ShareBridge-SingleInstance', 'Local\ShareBridge-SingleInstance')) {
    try { $mutex = New-Object System.Threading.Mutex($false, $name); break }
    catch { $mutex = $null }
}
if ($mutex) {
    try { $acquired = $mutex.WaitOne(0) }
    catch [System.Threading.AbandonedMutexException] { $acquired = $true }
    if (-not $acquired) { exit 0 }
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not $DataDir) { $DataDir = Join-Path $env:LOCALAPPDATA 'ShareBridge' }
if (-not (Test-Path -LiteralPath $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }

$ConfigPath = Join-Path $DataDir 'config.json'
$LogPath = Join-Path $DataDir 'share-bridge.log'
$SaveDir = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Screenshots'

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
    Write-Error "找不到 PixPin.exe，请用 -PixPinPath 指定路径"
    exit 1
}

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

public class ShareBridge : Form
{
    private const int WM_INPUT = 0x00FF;
    private const uint RID_INPUT = 0x10000003;
    private const uint RIM_TYPEHID = 2;

    public static string PixPinExe;
    public static string LogPath;
    public static string ConfigPath;
    public static string SaveDir;
    public static int ButtonByte = 12;
    public static int ButtonMask = 0x08;
    public static int DebounceMs = 600;

    [StructLayout(LayoutKind.Sequential)]
    private struct RAWINPUTDEVICE { public ushort UsagePage; public ushort Usage; public uint Flags; public IntPtr Target; }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterRawInputDevices(RAWINPUTDEVICE[] devices, uint num, uint size);
    [DllImport("user32.dll")]
    private static extern uint GetRawInputData(IntPtr h, uint cmd, IntPtr data, ref uint size, uint hdrSize);

    private bool _down = false;
    private int _last = 0;
    private bool _enabled = true;
    private string _action = "QuickSave";
    private NotifyIcon _tray;
    private ToolStripMenuItem _enableItem;

    public ShareBridge()
    {
        ShowInTaskbar = false;
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        Location = new Point(-32000, -32000);
        Size = new Size(1, 1);
        try { Opacity = 0; } catch { }
        WindowState = FormWindowState.Minimized;

        LoadConfig();
        BuildTray();

        var dev = new RAWINPUTDEVICE();
        dev.UsagePage = 0x01; dev.Usage = 0x05; dev.Flags = 0x00000100; dev.Target = this.Handle;
        bool ok = RegisterRawInputDevices(new RAWINPUTDEVICE[] { dev }, 1, (uint)Marshal.SizeOf(typeof(RAWINPUTDEVICE)));
        Log("started register=" + ok + " enabled=" + _enabled + " action=" + _action);
    }

    private static void Log(string s)
    {
        try { File.AppendAllText(LogPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + "  " + s + Environment.NewLine); } catch { }
    }

    private void LoadConfig()
    {
        try
        {
            if (!File.Exists(ConfigPath)) { SaveConfig(); return; }
            string s = File.ReadAllText(ConfigPath, Encoding.UTF8);
            _enabled = !s.Contains("\"enabled\":false");
            if (s.Contains("\"action\":\"Copy\"")) _action = "Copy";
            var m = System.Text.RegularExpressions.Regex.Match(s, "\"buttonByte\"\\s*:\\s*(\\d+)");
            if (m.Success) ButtonByte = int.Parse(m.Groups[1].Value);
            m = System.Text.RegularExpressions.Regex.Match(s, "\"buttonMask\"\\s*:\\s*(\\d+)");
            if (m.Success) ButtonMask = int.Parse(m.Groups[1].Value);
            m = System.Text.RegularExpressions.Regex.Match(s, "\"debounceMs\"\\s*:\\s*(\\d+)");
            if (m.Success) DebounceMs = int.Parse(m.Groups[1].Value);
        }
        catch { }
    }

    private void SaveConfig()
    {
        try
        {
            string s = "{\"enabled\":" + (_enabled ? "true" : "false")
                + ",\"action\":\"" + _action + "\""
                + ",\"buttonByte\":" + ButtonByte
                + ",\"buttonMask\":" + ButtonMask
                + ",\"debounceMs\":" + DebounceMs + "}";
            File.WriteAllText(ConfigPath, s, new UTF8Encoding(false));
        }
        catch { }
    }

    private void OpenLog() { try { Process.Start("notepad.exe", LogPath); } catch { } }
    private void OpenDir() { try { Process.Start("explorer.exe", SaveDir); } catch { } }

    private void BuildTray()
    {
        _tray = new NotifyIcon();
        try { _tray.Icon = Icon.ExtractAssociatedIcon(PixPinExe); } catch { }
        if (_tray.Icon == null) _tray.Icon = SystemIcons.Application;
        _tray.Text = "ShareBridge - Share 键截图";

        var menu = new ContextMenuStrip();

        _enableItem = new ToolStripMenuItem("启用 Share 截图");
        _enableItem.CheckOnClick = true;
        _enableItem.Checked = _enabled;
        _enableItem.CheckedChanged += (s, e) => { _enabled = _enableItem.Checked; SaveConfig(); Log("enabled=" + _enabled); };
        menu.Items.Add(_enableItem);

        var actMenu = new ToolStripMenuItem("截图动作");
        var q = new ToolStripMenuItem("存文件 (QuickSave)");
        var c = new ToolStripMenuItem("剪贴板 (Copy)");
        q.CheckOnClick = true; c.CheckOnClick = true;
        q.Checked = (_action == "QuickSave");
        c.Checked = (_action == "Copy");
        q.Click += (s, e) => { _action = "QuickSave"; q.Checked = true; c.Checked = false; SaveConfig(); Log("action=QuickSave"); };
        c.Click += (s, e) => { _action = "Copy"; c.Checked = true; q.Checked = false; SaveConfig(); Log("action=Copy"); };
        actMenu.DropDownItems.Add(q);
        actMenu.DropDownItems.Add(c);
        menu.Items.Add(actMenu);

        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(new ToolStripMenuItem("打开日志", null, (s, e) => OpenLog()));
        menu.Items.Add(new ToolStripMenuItem("打开保存目录", null, (s, e) => OpenDir()));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(new ToolStripMenuItem("退出", null, (s, e) => { _tray.Visible = false; Application.Exit(); }));

        _tray.ContextMenuStrip = menu;
        _tray.DoubleClick += (s, e) => OpenLog();
        _tray.Visible = true;
    }

    private void Fire()
    {
        string action = (_action == "Copy") ? "ShotAction.Copy" : "ShotAction.QuickSave";
        string script = "pixpin.directScreenShotSpRect(PixConst.SpRectScreenUnderMouse, " + action + ")";
        Log("share -> " + _action);
        try { Process.Start(PixPinExe, "-r \"" + script + "\""); }
        catch (Exception ex) { Log("error: " + ex.Message); }
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WM_INPUT && _enabled)
        {
            uint size = 0;
            uint hdr = (uint)(IntPtr.Size == 8 ? 24 : 16);
            GetRawInputData(m.LParam, RID_INPUT, IntPtr.Zero, ref size, hdr);
            if (size > 0)
            {
                IntPtr buf = Marshal.AllocHGlobal((int)size);
                try
                {
                    if (GetRawInputData(m.LParam, RID_INPUT, buf, ref size, hdr) == size)
                    {
                        if ((uint)Marshal.ReadInt32(buf, 0) == RIM_TYPEHID)
                        {
                            int off = (int)hdr;
                            uint dwSizeHid = (uint)Marshal.ReadInt32(buf, off);
                            uint dwCount = (uint)Marshal.ReadInt32(buf, off + 4);
                            int total = (int)(dwSizeHid * dwCount);
                            if (total > ButtonByte)
                            {
                                byte[] data = new byte[total];
                                Marshal.Copy(new IntPtr(buf.ToInt64() + off + 8), data, 0, total);
                                bool pressed = (data[ButtonByte] & ButtonMask) != 0;
                                if (pressed && !_down && Environment.TickCount - _last > DebounceMs)
                                {
                                    _last = Environment.TickCount;
                                    Fire();
                                }
                                _down = pressed;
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

[ShareBridge]::PixPinExe  = $PixPinPath
[ShareBridge]::LogPath     = $LogPath
[ShareBridge]::ConfigPath  = $ConfigPath
[ShareBridge]::SaveDir     = $SaveDir

try {
    [System.Windows.Forms.Application]::Run((New-Object ShareBridge))
}
finally {
    if ($acquired -and $mutex) {
        try { $mutex.ReleaseMutex() } catch { Write-Verbose ("release mutex: " + $_.Exception.Message) }
        $mutex.Dispose()
    }
}
