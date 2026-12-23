# desktop.ps1 —— 大肥鱼 DSH 版的电脑操作后端（被 index.js 以子进程方式调）
# 用法：powershell -NoProfile -ExecutionPolicy Bypass -File desktop.ps1 -Action windows
# 输出：一行 JSON（UTF-8）

param(
    [Parameter(Mandatory = $true)][string]$Action,
    [int]$X = -1,
    [int]$Y = -1,
    [int]$X1 = -1,
    [int]$Y1 = -1,
    [int]$X2 = -1,
    [int]$Y2 = -1,
    [string]$Text = '',
    [string]$Keys = '',
    [string]$Keyword = '',
    [string]$Name = '',
    [string]$Url = '',
    [int]$Amount = 3,
    [string]$Button = 'left',
    [int]$Times = 1,
    [string]$Out = ''
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

function Say($obj) {
    $obj | ConvertTo-Json -Compress -Depth 6
    exit 0
}
function Fail($msg) {
    @{ ok = $false; error = [string]$msg } | ConvertTo-Json -Compress
    exit 0
}

function EnsureDpi {
    try { Add-Type -AssemblyName System.Windows.Forms | Out-Null } catch { }
    try {
        Add-Type @"
using System;
using System.Runtime.InteropServices;
public class DshDpi {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@
        [DshDpi]::SetProcessDPIAware() | Out-Null
    } catch { }
}

function AddUser32 {
    if (-not ('DshU' -as [type])) {
        Add-Type @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public class DshU {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, int e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, int extra);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
  public static System.Collections.Generic.List<string> ListWindows() {
    var outv = new System.Collections.Generic.List<string>();
    EnumWindows((h, l) => {
      if (!IsWindowVisible(h)) return true;
      var sb = new StringBuilder(512);
      GetWindowTextW(h, sb, 512);
      var t = sb.ToString();
      if (string.IsNullOrWhiteSpace(t)) return true;
      uint pid; GetWindowThreadProcessId(h, out pid);
      outv.Add(t.Replace("\n", " ").Replace("\r", " ") + "\t" + pid);
      return true;
    }, IntPtr.Zero);
    return outv;
  }
  public static IntPtr FindWindowByTitle(string kw) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((h, l) => {
      if (!IsWindowVisible(h)) return true;
      var sb = new StringBuilder(512);
      GetWindowTextW(h, sb, 512);
      if (sb.ToString().IndexOf(kw, StringComparison.OrdinalIgnoreCase) >= 0) { found = h; return false; }
      return true;
    }, IntPtr.Zero);
    return found;
  }
}
"@
    }
}

$VK = @{
    'enter' = 0x0D; '回车' = 0x0D; 'esc' = 0x1B; 'escape' = 0x1B; 'tab' = 0x09
    'space' = 0x20; '空格' = 0x20; 'backspace' = 0x08; 'delete' = 0x2E; 'home' = 0x24
    'end' = 0x23; 'pageup' = 0x21; 'pagedown' = 0x22; 'up' = 0x26; 'down' = 0x28
    'left' = 0x25; 'right' = 0x27; 'ctrl' = 0x11; 'alt' = 0x12; 'shift' = 0x10; 'win' = 0x5B
    'f1' = 0x70; 'f2' = 0x71; 'f3' = 0x72; 'f4' = 0x73; 'f5' = 0x74; 'f6' = 0x75
    'f7' = 0x76; 'f8' = 0x77; 'f9' = 0x78; 'f10' = 0x79; 'f11' = 0x7A; 'f12' = 0x7B
}
foreach ($c in 'abcdefghijklmnopqrstuvwxyz'.ToCharArray()) { $VK[[string]$c] = [int][char]([string]$c).ToUpper()[0] }
foreach ($d in '0123456789'.ToCharArray()) { $VK[[string]$d] = [int][char]([string]$d)[0] }

switch ($Action) {
    'screenshot' {
        EnsureDpi
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
        if (-not $Out) {
            $dir = Join-Path $env:TEMP 'dafeiyu-shots'
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            $Out = Join-Path $dir ("shot-" + [guid]::NewGuid().ToString('N') + ".png")
        }
        $bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
        Say @{ ok = $true; path = $Out; width = $b.Width; height = $b.Height }
    }
    'click' {
        EnsureDpi; AddUser32
        $f = @{ left = @(0x0002, 0x0004); right = @(0x0008, 0x0010); middle = @(0x0020, 0x0040) }[$Button.ToLower()]
        if (-not $f) { $f = @(0x0002, 0x0004) }
        [DshU]::SetCursorPos($X, $Y) | Out-Null
        Start-Sleep -Milliseconds 80
        $n = [Math]::Max(1, [Math]::Min($Times, 3))
        for ($i = 0; $i -lt $n; $i++) {
            [DshU]::mouse_event($f[0], 0, 0, 0, 0)
            [DshU]::mouse_event($f[1], 0, 0, 0, 0)
            if ($i + 1 -lt $n) { Start-Sleep -Milliseconds 120 }
        }
        Say @{ ok = $true; x = $X; y = $Y; times = $n }
    }
    'move' {
        EnsureDpi; AddUser32
        [DshU]::SetCursorPos($X, $Y) | Out-Null
        Say @{ ok = $true; x = $X; y = $Y }
    }
    'type' {
        Add-Type -AssemblyName System.Windows.Forms | Out-Null
        $tmp = Join-Path $env:TEMP ("df-type-" + [guid]::NewGuid().ToString('N') + ".txt")
        [System.IO.File]::WriteAllText($tmp, $Text, (New-Object System.Text.UTF8Encoding($false)))
        try {
            Set-Clipboard -Value (Get-Content -Raw -Encoding UTF8 $tmp)
            Start-Sleep -Milliseconds 120
            [System.Windows.Forms.SendKeys]::SendWait('^v')
        } finally {
            Remove-Item $tmp -Force -ErrorAction SilentlyContinue
        }
        Say @{ ok = $true; typed = $Text.Substring(0, [Math]::Min(30, $Text.Length)) }
    }
    'key' {
        AddUser32
        $parts = @($Keys.ToLower().Replace(' ', '').Split('+') | Where-Object { $_ })
        if ($parts.Count -eq 0 -or $parts.Count -gt 3) { Fail '只支持单个键或最多三个键的组合' }
        $vks = @()
        foreach ($p in $parts) {
            if (-not $VK.ContainsKey($p)) { Fail "不认识的键：$p" }
            $vks += [byte]$VK[$p]
        }
        foreach ($k in $vks) { [DshU]::keybd_event($k, 0, 0, 0); Start-Sleep -Milliseconds 10 }
        [array]::Reverse($vks)
        foreach ($k in $vks) { [DshU]::keybd_event($k, 0, 2, 0); Start-Sleep -Milliseconds 10 }
        Say @{ ok = $true; keys = $Keys }
    }
    'windows' {
        AddUser32
        $list = [DshU]::ListWindows()
        Say @{ ok = $true; count = $list.Count; windows = @($list | Select-Object -First 40) }
    }
    'focus' {
        AddUser32
        $h = [DshU]::FindWindowByTitle($Keyword)
        if ($h -eq [IntPtr]::Zero) { Fail "没找到标题里带“$Keyword”的窗口" }
        [DshU]::ShowWindow($h, 9) | Out-Null
        [DshU]::keybd_event(0x12, 0, 0, 0)
        [DshU]::SetForegroundWindow($h) | Out-Null
        [DshU]::keybd_event(0x12, 0, 2, 0)
        Start-Sleep -Milliseconds 150
        Say @{ ok = $true; focused = ([DshU]::GetForegroundWindow() -eq $h) }
    }
    'launch' {
        $kw = $Name
        $dirs = @(
            (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'),
            (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs')
        )
        $hit = $null
        foreach ($d in $dirs) {
            if (-not (Test-Path $d)) { continue }
            $hit = Get-ChildItem $d -Recurse -Filter '*.lnk' -ErrorAction SilentlyContinue |
                Where-Object { $_.BaseName -like "*$kw*" } | Select-Object -First 1
            if ($hit) { break }
        }
        if (-not $hit) { Fail "开始菜单里没找到带“$kw”的程序" }
        Start-Process -FilePath $hit.FullName
        Start-Sleep -Milliseconds 1200
        Say @{ ok = $true; launched = $hit.BaseName }
    }
    'open_url' {
        Start-Process $Url
        Say @{ ok = $true; url = $Url }
    }
    'scroll' {
        EnsureDpi; AddUser32
        if ($X -ge 0 -and $Y -ge 0) { [DshU]::SetCursorPos($X, $Y) | Out-Null; Start-Sleep -Milliseconds 80 }
        [DshU]::mouse_event(0x0800, 0, 0, [uint32]([int]$Amount * 120), 0)
        Say @{ ok = $true; amount = $Amount }
    }
    'drag' {
        EnsureDpi; AddUser32
        [DshU]::SetCursorPos($X1, $Y1) | Out-Null
        Start-Sleep -Milliseconds 150
        [DshU]::mouse_event(0x0002, 0, 0, 0, 0)
        for ($i = 1; $i -le 18; $i++) {
            $nx = [int]($X1 + ($X2 - $X1) * $i / 18)
            $ny = [int]($Y1 + ($Y2 - $Y1) * $i / 18)
            [DshU]::SetCursorPos($nx, $ny) | Out-Null
            Start-Sleep -Milliseconds 12
        }
        [DshU]::mouse_event(0x0004, 0, 0, 0, 0)
        Say @{ ok = $true }
    }
    'volume' {
        AddUser32
        $a = $Keyword.ToLower()
        $map = @{ up = 0xAF; down = 0xAE; mute = 0xAD }
        if (-not $map.ContainsKey($a)) { Fail 'action 只能是 up/down/mute' }
        $n = if ($a -eq 'mute') { 1 } else { 5 }
        for ($i = 0; $i -lt $n; $i++) {
            [DshU]::keybd_event([byte]$map[$a], 0, 0, 0)
            [DshU]::keybd_event([byte]$map[$a], 0, 2, 0)
            Start-Sleep -Milliseconds 50
        }
        Say @{ ok = $true; action = $a }
    }
    'lock' {
        Start-Process 'rundll32.exe' -ArgumentList 'user32.dll,LockWorkStation'
        Say @{ ok = $true }
    }
    'findfiles' {
        $dirs = @(
            (Join-Path $env:USERPROFILE 'Desktop'),
            (Join-Path $env:USERPROFILE 'Documents'),
            (Join-Path $env:USERPROFILE 'Downloads'),
            (Join-Path $env:USERPROFILE 'Pictures')
        )
        $found = New-Object System.Collections.Generic.List[string]
        foreach ($d in $dirs) {
            if (-not (Test-Path $d)) { continue }
            $items = Get-ChildItem $d -Recurse -Depth 3 -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like "*$Keyword*" } | Select-Object -First 8
            foreach ($it in $items) {
                if ($found.Count -ge 20) { break }
                $found.Add(($it.FullName + ' | ' + [int]($it.Length / 1024) + 'KB'))
            }
            if ($found.Count -ge 20) { break }
        }
        Say @{ ok = $true; count = $found.Count; files = @($found) }
    }
    'look' {
        AddUser32
        Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
        $h = [DshU]::GetForegroundWindow()
        if ($h -eq [IntPtr]::Zero) { Fail '拿不到前台窗口' }
        $win = [System.Windows.Automation.AutomationElement]::FromHandle($h)
        $cond = [System.Windows.Automation.Condition]::TrueCondition
        $items = New-Object System.Collections.Generic.List[string]
        try {
            $all = $win.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
            $n = [Math]::Min($all.Count, 120)
            for ($j = 0; $j -lt $n; $j++) {
                if ($items.Count -ge 25) { break }
                $e = $all.Item($j)
                $nm = [string]$e.Current.Name
                $ct = ([string]$e.Current.ControlType.ProgrammaticName) -replace 'ControlType\.', ''
                if (-not $nm) { continue }
                if ($ct -notin @('Button', 'Edit', 'MenuItem', 'Hyperlink', 'CheckBox', 'RadioButton', 'TabItem', 'ListItem', 'ComboBox', 'Text', 'TreeItem', 'Slider', 'Custom', 'Window')) { continue }
                $r = $e.Current.BoundingRectangle
                if ($r.Width -le 0 -or $r.Height -le 0) { continue }
                $items.Add(("[{0}] {1} @({2},{3})" -f $ct, $nm, [int](($r.Left + $r.Right) / 2), [int](($r.Top + $r.Bottom) / 2)))
            }
        } catch { }
        $title = ''
        try { $title = [string]$win.Current.Name } catch { }
        Say @{ ok = $true; window = $title; count = $items.Count; items = @($items) }
    }
    'click_text' {
        Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
        $fg = [System.Windows.Automation.AutomationElement]::FocusedElement
        $cond = [System.Windows.Automation.Condition]::TrueCondition
        $hit = $null
        try {
            $all = $fg.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
            for ($j = 0; $j -lt $all.Count; $j++) {
                $e = $all.Item($j)
                $nm = [string]$e.Current.Name
                if ($nm -and $nm.IndexOf($Keyword, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    $r = $e.Current.BoundingRectangle
                    if ($r.Width -gt 0 -and $r.Height -gt 0) { $hit = $e; break }
                }
            }
        } catch { }
        if ($null -eq $hit) { Fail "没找到名字带“$Keyword”的控件" }
        EnsureDpi; AddUser32
        $r = $hit.Current.BoundingRectangle
        $cx = [int](($r.Left + $r.Right) / 2); $cy = [int](($r.Top + $r.Bottom) / 2)
        [DshU]::SetCursorPos($cx, $cy) | Out-Null
        Start-Sleep -Milliseconds 100
        [DshU]::mouse_event(0x0002, 0, 0, 0, 0)
        [DshU]::mouse_event(0x0004, 0, 0, 0, 0)
        Say @{ ok = $true; name = ([string]$hit.Current.Name); x = $cx; y = $cy }
    }
    default {
        Fail "不支持的动作：$Action"
    }
}
