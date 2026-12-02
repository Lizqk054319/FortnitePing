#requires -version 5.1
<#
    ZoraUP 4.0
    Wykrywa i poprawia rzeczy, które zwiększają ping i opóźnienie (input lag) w Fortnite.
    Silnik aplikacji – uruchamiany przez ZoraUP.exe (launcher/Program.cs).
    UWAGA dla programistów: PowerShell nie rozróżnia wielkości liter w nazwach zmiennych.
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$ErrorActionPreference = 'SilentlyContinue'
$AppName = 'ZoraUP'
$AppVer = '4.0'

try {

# ================================================================== Własne kontrolki (C#)
$csSource = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace FNUI
{
    public static class Gfx
    {
        public static GraphicsPath Round(RectangleF r, float rad)
        {
            GraphicsPath p = new GraphicsPath();
            if (rad <= 0.5f) { p.AddRectangle(r); return p; }
            float d = rad * 2f;
            if (d > r.Width) d = r.Width;
            if (d > r.Height) d = r.Height;
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        public static Color Mix(Color a, Color b, float t)
        {
            if (t < 0f) t = 0f;
            if (t > 1f) t = 1f;
            return Color.FromArgb(255,
                (int)(a.R + (b.R - a.R) * t),
                (int)(a.G + (b.G - a.G) * t),
                (int)(a.B + (b.B - a.B) * t));
        }
    }

    public static class Native
    {
        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool SystemParametersInfo(uint action, uint param, int[] vparam, uint winini);

        public static void DarkTitle(IntPtr hwnd, int bgr)
        {
            try
            {
                int on = 1;
                if (DwmSetWindowAttribute(hwnd, 20, ref on, 4) != 0) DwmSetWindowAttribute(hwnd, 19, ref on, 4);
                int c = bgr;
                DwmSetWindowAttribute(hwnd, 35, ref c, 4);
            }
            catch { }
        }

        public static bool SetMouse(int t1, int t2, int speed)
        {
            try
            {
                int[] v = new int[] { t1, t2, speed };
                return SystemParametersInfo(0x0004, 0, v, 0x01 | 0x02);
            }
            catch { return false; }
        }
    }

    public class RoundPanel : Panel
    {
        private Color fill = Color.FromArgb(24, 27, 34);
        private Color border = Color.Empty;
        private int radius = 14;

        public Color FillColor { get { return fill; } set { fill = value; Invalidate(); } }
        public Color BorderColor { get { return border; } set { border = value; Invalidate(); } }
        public int Radius { get { return radius; } set { radius = value; Invalidate(); } }

        public RoundPanel()
        {
            SetStyle(ControlStyles.SupportsTransparentBackColor | ControlStyles.UserPaint |
                     ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw, true);
            BackColor = Color.Transparent;
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            base.OnPaintBackground(e);
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            RectangleF r = new RectangleF(0f, 0f, Width - 1f, Height - 1f);
            using (GraphicsPath p = Gfx.Round(r, radius))
            {
                using (SolidBrush b = new SolidBrush(fill)) e.Graphics.FillPath(b, p);
                if (!border.IsEmpty && border.A > 0)
                {
                    using (Pen pen = new Pen(border, 1f)) e.Graphics.DrawPath(pen, p);
                }
            }
        }
    }

    public class PillButton : Control
    {
        private bool hover;
        private bool down;
        private Color baseColor = Color.FromArgb(31, 35, 44);
        private Color textColor = Color.White;
        private Color border = Color.Empty;
        private int radius = 10;
        private bool hoverable = true;

        public Color BaseColor { get { return baseColor; } set { baseColor = value; Invalidate(); } }
        public Color TextColor { get { return textColor; } set { textColor = value; Invalidate(); } }
        public Color BorderColor { get { return border; } set { border = value; Invalidate(); } }
        public int Radius { get { return radius; } set { radius = value; Invalidate(); } }
        public bool Hoverable { get { return hoverable; } set { hoverable = value; Invalidate(); } }

        public PillButton()
        {
            SetStyle(ControlStyles.SupportsTransparentBackColor | ControlStyles.UserPaint |
                     ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw, true);
            SetStyle(ControlStyles.Selectable, false);
            BackColor = Color.Transparent;
            Cursor = Cursors.Hand;
        }

        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { down = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { down = false; if (!IsDisposed) Invalidate(); base.OnMouseUp(e); }
        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Color c = baseColor;
            Color t = textColor;
            if (Enabled && hoverable)
            {
                if (down) c = Gfx.Mix(baseColor, Color.Black, 0.18f);
                else if (hover) c = Gfx.Mix(baseColor, Color.White, 0.14f);
            }
            if (!Enabled)
            {
                c = Color.FromArgb(70, c);
                t = Color.FromArgb(120, t);
            }
            float rad = Math.Min((float)radius, Height / 2f);
            RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            using (GraphicsPath p = Gfx.Round(r, rad))
            {
                using (SolidBrush b = new SolidBrush(c)) g.FillPath(b, p);
                if (!border.IsEmpty && border.A > 0)
                {
                    using (Pen pen = new Pen(border, 1f)) g.DrawPath(pen, p);
                }
            }
            TextRenderer.DrawText(g, Text, Font, ClientRectangle, t,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter |
                TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis);
        }
    }

    public class ScoreRing : Control
    {
        private int val = -1;
        private Color ring = Color.FromArgb(0, 214, 143);
        public int Value { get { return val; } set { val = value; Invalidate(); } }
        public Color RingColor { get { return ring; } set { ring = value; Invalidate(); } }
        public Color TrackColor { get; set; }
        public Color NumberColor { get; set; }
        public Color CaptionColor { get; set; }
        public string Caption { get; set; }

        public ScoreRing()
        {
            SetStyle(ControlStyles.SupportsTransparentBackColor | ControlStyles.UserPaint |
                     ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw, true);
            BackColor = Color.Transparent;
            TrackColor = Color.FromArgb(45, 50, 62);
            NumberColor = Color.White;
            CaptionColor = Color.Gray;
            Caption = "WYNIK";
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float th = 10f;
            float s = Math.Min(Width, Height) - th - 2f;
            RectangleF r = new RectangleF((Width - s) / 2f, (Height - s) / 2f, s, s);
            using (Pen tp = new Pen(TrackColor, th)) g.DrawEllipse(tp, r);
            if (val > 0)
            {
                using (Pen vp = new Pen(ring, th))
                {
                    vp.StartCap = LineCap.Round;
                    vp.EndCap = LineCap.Round;
                    g.DrawArc(vp, r, -90f, 360f * Math.Min(val, 100) / 100f);
                }
            }
            string num = val >= 0 ? val.ToString() : "--";
            using (Font f = new Font("Segoe UI Semibold", s / 3.6f, GraphicsUnit.Pixel))
            {
                Rectangle nr = new Rectangle(0, (int)(Height / 2f - s / 3.6f * 0.85f), Width, (int)(s / 3.6f * 1.4f));
                TextRenderer.DrawText(g, num, f, nr, NumberColor, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
            }
            using (Font f2 = new Font("Segoe UI Semibold", 10f, GraphicsUnit.Pixel))
            {
                Rectangle cr = new Rectangle(0, (int)(Height / 2f + s * 0.17f), Width, 14);
                TextRenderer.DrawText(g, Caption, f2, cr, CaptionColor, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
            }
        }
    }
}
'@
if (-not ('FNUI.Native' -as [type]) -or -not ([FNUI.Native].GetMethod('SetMouse'))) {
    Add-Type -TypeDefinition $csSource -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing' -ErrorAction Stop
}

# ================================================================== Ustawienia
$Servers = [ordered]@{
    'Europa (EU)'   = 'ping-eu.ds.on.epicgames.com'
    'NA-East'       = 'ping-nae.ds.on.epicgames.com'
    'NA-Central'    = 'ping-nac.ds.on.epicgames.com'
    'NA-West'       = 'ping-naw.ds.on.epicgames.com'
    'Brazylia'      = 'ping-br.ds.on.epicgames.com'
    'Azja'          = 'ping-asia.ds.on.epicgames.com'
    'Oceania'       = 'ping-oce.ds.on.epicgames.com'
    'Bliski Wschód' = 'ping-me.ds.on.epicgames.com'
}

$HogsBad = @{
    'qbittorrent' = 'qBittorrent'; 'utorrent' = 'uTorrent'; 'bittorrent' = 'BitTorrent'
    'transmission-qt' = 'Transmission'; 'deluge' = 'Deluge'; 'tixati' = 'Tixati'; 'vuze' = 'Vuze'
    'idman' = 'Internet Download Manager'; 'fdm' = 'Free Download Manager'; 'jdownloader2' = 'JDownloader'
}
$HogsMaybe = @{
    'steam' = 'Steam'; 'Battle.net' = 'Battle.net'; 'EADesktop' = 'EA App'; 'UbisoftConnect' = 'Ubisoft Connect'
    'upc' = 'Ubisoft Connect'; 'GalaxyClient' = 'GOG Galaxy'; 'RiotClientServices' = 'Riot Client'
    'OneDrive' = 'OneDrive'; 'Dropbox' = 'Dropbox'; 'GoogleDriveFS' = 'Google Drive'; 'MEGAsync' = 'MEGA'
    'XboxPcApp' = 'Aplikacja Xbox'; 'RockstarService' = 'Rockstar Launcher'
}
$MinerRx = '(?i)^(xmrig|nicehash\w*|minerd|cgminer|bfgminer|ethminer|phoenixminer|t-rex|nbminer|lolminer|gminer|teamredminer|nanominer|srbminer\w*|excavator)$'

$FnSaved    = Join-Path $env:LOCALAPPDATA 'FortniteGame\Saved'
$FnIni      = Join-Path $FnSaved 'Config\WindowsClient\GameUserSettings.ini'
$BackupDir  = Join-Path $env:LOCALAPPDATA 'ZoraUP'
$OldBackupFile = Join-Path $env:LOCALAPPDATA 'FNPingDoctor\kopia-ustawien.json'
$BackupFile = Join-Path $BackupDir 'kopia-ustawien.json'
$GuidRx     = '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})'
$HighPerf   = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$AdminFixes = @('nic_eee', 'nic_pm', 'pcfg')
$GpuPrefKey = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$MouseKey   = 'HKCU:\Control Panel\Mouse'

function RGB($r, $g, $b) { [System.Drawing.Color]::FromArgb($r, $g, $b) }
$Clr = @{
    Bg     = RGB 13 15 20
    Card   = RGB 22 25 32
    Card2  = RGB 30 34 43
    Line   = RGB 44 50 63
    Text   = RGB 234 237 243
    Muted  = RGB 136 144 160
    Accent = RGB 0 214 143
    Blue   = RGB 77 163 255
    Warn   = RGB 255 184 0
    Bad    = RGB 255 77 94
    Dark   = RGB 10 18 15
}
$BgBGR = (20 -shl 16) -bor (15 -shl 8) -bor 13

$FontUI    = New-Object System.Drawing.Font('Segoe UI', 9)
$FontBold  = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
$FontSmall = New-Object System.Drawing.Font('Segoe UI', 8.25)
$FontBadge = New-Object System.Drawing.Font('Segoe UI Semibold', 7.5)
$FontBig   = New-Object System.Drawing.Font('Segoe UI Semibold', 21)
$FontTitle = New-Object System.Drawing.Font('Segoe UI Semibold', 16)
$FontH2    = New-Object System.Drawing.Font('Segoe UI Semibold', 13)
$FontSect  = New-Object System.Drawing.Font('Segoe UI Semibold', 8.25)
$FontMono  = New-Object System.Drawing.Font('Consolas', 9.5)
$FontBtn   = New-Object System.Drawing.Font('Segoe UI Semibold', 10)

$script:Busy = $false
$script:Filter = 'all'
$script:LastRegions = $null

# ================================================================== Ogólne pomocnicze
function Fmt-Size([double]$bytes) {
    if ($bytes -ge 1GB) { return ('{0:N1} GB' -f ($bytes / 1GB)) }
    if ($bytes -ge 1MB) { return ('{0:N0} MB' -f ($bytes / 1MB)) }
    if ($bytes -ge 1KB) { return ('{0:N0} KB' -f ($bytes / 1KB)) }
    return ('{0:N0} B' -f $bytes)
}

function Wait-UI([int]$ms) {
    $end = [Environment]::TickCount + $ms
    while ([Environment]::TickCount -lt $end) {
        [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 40
    }
}

function Test-FortniteRunning {
    [bool](Get-Process -Name 'FortniteClient-Win64-Shipping', 'FortniteClient-Win64-Shipping_EAC', 'FortniteClient-Win64-Shipping_BE', 'FortniteClient-Win64-Shipping_EAC_EOS' -ErrorAction SilentlyContinue)
}

function Test-PrivateIp([string]$ip) {
    if (-not $ip) { return $false }
    return ($ip -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|169\.254\.)')
}

function Read-IniValue([string]$Text, [string]$Key) {
    $m = [regex]::Match($Text, '(?mi)^\s*' + [regex]::Escape($Key) + '\s*=\s*(.+?)\s*$')
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}

# ================================================================== Sieć
function Get-ActiveNet {
    $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' |
        Where-Object { $_.NextHop -and $_.NextHop -ne '0.0.0.0' } |
        Sort-Object { $_.RouteMetric + $_.InterfaceMetric } | Select-Object -First 1
    if (-not $route) { return $null }
    $ad = Get-NetAdapter -InterfaceIndex $route.ifIndex
    $isWifi = $false
    if ($ad) {
        if ("$($ad.PhysicalMediaType)" -match '802\.11' -or "$($ad.NdisPhysicalMedium)" -match '802_11|^9$' -or
            "$($ad.InterfaceDescription) $($ad.Name)" -match 'Wi-?Fi|Wireless|WLAN|802\.11') { $isWifi = $true }
    }
    [pscustomobject]@{ Gateway = [string]$route.NextHop; Adapter = $ad; IsWifi = $isWifi; IfIndex = $route.ifIndex }
}

function Get-PingStats($vals) {
    $all = @($vals)
    $n = $all.Count
    if ($n -eq 0) { return $null }
    $ok = @($all | Where-Object { $_ -ge 0 })
    $loss = [math]::Round(100 * ($n - $ok.Count) / $n, 1)
    if ($ok.Count -eq 0) {
        return [pscustomobject]@{ Avg = $null; Min = $null; Max = $null; Jitter = $null; Loss = $loss; Count = $n }
    }
    $avg = [math]::Round(($ok | Measure-Object -Average).Average, 1)
    $jit = 0
    if ($ok.Count -gt 1) {
        $d = 0
        for ($i = 1; $i -lt $ok.Count; $i++) { $d += [math]::Abs($ok[$i] - $ok[$i - 1]) }
        $jit = [math]::Round($d / ($ok.Count - 1), 1)
    }
    [pscustomobject]@{
        Avg = $avg; Jitter = $jit; Loss = $loss; Count = $n
        Min = ($ok | Measure-Object -Minimum).Minimum; Max = ($ok | Measure-Object -Maximum).Maximum
    }
}

function Test-PingSeries([string]$Target, [int]$Count = 20, [int]$Timeout = 1000, [int]$Gap = 120) {
    $pinger = New-Object System.Net.NetworkInformation.Ping
    $vals = New-Object System.Collections.Generic.List[int]
    for ($i = 0; $i -lt $Count; $i++) {
        $v = -1
        try {
            $rep = $pinger.Send($Target, $Timeout)
            if ($rep.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { $v = [int]$rep.RoundtripTime }
        } catch {}
        $vals.Add($v)
        [System.Windows.Forms.Application]::DoEvents()
        if ($Gap -gt 0) { Start-Sleep -Milliseconds $Gap }
    }
    Get-PingStats $vals.ToArray()
}

function Get-RouteHops([string]$Target, [int]$MaxHops = 24) {
    $dest = $null
    try { $dest = [System.Net.Dns]::GetHostAddresses($Target) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1 } catch {}
    if (-not $dest) { return $null }
    $pinger = New-Object System.Net.NetworkInformation.Ping
    $buf = New-Object byte[] 32
    $hops = New-Object System.Collections.ArrayList
    $silent = 0
    for ($ttl = 1; $ttl -le $MaxHops; $ttl++) {
        Step-Sub "Śledzę trasę do serwera: przeskok $ttl..."
        $opt = New-Object System.Net.NetworkInformation.PingOptions($ttl, $true)
        $addr = $null; $times = @(); $reached = $false
        for ($k = 0; $k -lt 3; $k++) {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            $rep = $null
            try { $rep = $pinger.Send($dest, 900, $buf, $opt) } catch {}
            $sw.Stop()
            [System.Windows.Forms.Application]::DoEvents()
            if ($rep -and ($rep.Status -eq 'TtlExpired' -or $rep.Status -eq 'Success')) {
                $addr = $rep.Address.ToString()
                if ($rep.Status -eq 'Success') { $reached = $true; $times += [int]$rep.RoundtripTime }
                else { $times += [int]$sw.ElapsedMilliseconds }
            } elseif ($k -eq 0) { break }
        }
        $avg = $null
        if ($times.Count -gt 0) { $avg = [math]::Round(($times | Measure-Object -Average).Average, 1); $silent = 0 } else { $silent++ }
        $lossPct = 100
        if ($times.Count -gt 0) { $lossPct = [math]::Round(100 * (3 - $times.Count) / 3) }
        [void]$hops.Add([pscustomobject]@{ Hop = $ttl; Addr = $addr; Avg = $avg; Loss = $lossPct })
        if ($reached -or $silent -ge 5) { break }
    }
    return , $hops
}

function Get-RouteAnalysis($hops) {
    $res = @($hops | Where-Object { $_.Avg -ne $null })
    if ($res.Count -eq 0) { return $null }
    $n = $res.Count
    $floor = New-Object 'double[]' $n
    $run = [double]::MaxValue
    for ($i = $n - 1; $i -ge 0; $i--) { if ($res[$i].Avg -lt $run) { $run = $res[$i].Avg }; $floor[$i] = $run }
    $bestI = 0; $bestJ = $floor[0]
    for ($i = 1; $i -lt $n; $i++) {
        $j = $floor[$i] - $floor[$i - 1]
        if ($j -gt $bestJ) { $bestJ = $j; $bestI = $i }
    }
    $h = $res[$bestI]
    $where = 'dalej w internecie (operator tranzytowy lub sieć Epic)'
    if ($h.Hop -eq 1) { $where = 'Twoja sieć domowa (router / Wi-Fi)' }
    elseif ($h.Hop -le 3 -or (Test-PrivateIp $h.Addr)) { $where = 'sieć Twojego dostawcy internetu' }
    $last = $res[$n - 1]
    $lines = @('Hop  Adres                Śr. ms   Strata', '---  -------------------  -------  ------')
    foreach ($x in $hops) {
        $a = if ($x.Addr) { $x.Addr } else { '* (nie odpowiada)' }
        $ms = if ($x.Avg -ne $null) { ('{0,7}' -f $x.Avg) } else { '      -' }
        $lines += ('{0,3}  {1,-19}  {2}  {3,5}%' -f $x.Hop, $a, $ms, $x.Loss)
    }
    $lines += ''
    $lines += 'Uwaga: pojedyncze skoki na środkowych przeskokach często są normalne (routery odpowiadają na ping z niskim priorytetem).'
    $lines += 'Liczy się opóźnienie, które utrzymuje się do końca trasy – na tej podstawie wyliczono miejsce problemu.'
    $cgnat = @($res | Where-Object { $_.Addr -match '^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.' }).Count -gt 0
    [pscustomobject]@{ Hops = $hops; Count = $hops.Count; Final = $last.Avg; JumpHop = $h.Hop; JumpMs = [math]::Round($bestJ, 1); Where = $where; Table = ($lines -join "`r`n"); Cgnat = $cgnat }
}

function Compare-Regions {
    $out = New-Object System.Collections.ArrayList
    foreach ($k in $Servers.Keys) {
        Step-Sub "Porównuję regiony: $k..."
        $st = Test-PingSeries $Servers[$k] 6 900 60
        [void]$out.Add([pscustomobject]@{ Region = $k; Host = $Servers[$k]; Avg = $st.Avg; Jitter = $st.Jitter; Loss = $st.Loss })
    }
    return , $out
}

function Format-Regions($list) {
    $lines = @('Region            Śr. ms   Jitter   Strata', '----------------  -------  -------  ------')
    foreach ($x in @($list | Sort-Object { if ($_.Avg -eq $null) { 99999 } else { $_.Avg } })) {
        $a = if ($x.Avg -ne $null) { ('{0,7}' -f $x.Avg) } else { '  brak ' }
        $j = if ($x.Jitter -ne $null) { ('{0,7}' -f $x.Jitter) } else { '      -' }
        $lines += ('{0,-16}  {1}  {2}  {3,5}%' -f $x.Region, $a, $j, $x.Loss)
    }
    $lines -join "`r`n"
}

$LoadWorker = {
    param($ls, $id, $mode)
    $key = "b$id"
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        [Net.ServicePointManager]::DefaultConnectionLimit = 32
        $buf = New-Object byte[] 65536
        while (-not $ls.Stop) {
            if ($mode -eq 'down') {
                $req = [Net.HttpWebRequest]::Create('https://speed.cloudflare.com/__down?bytes=100000000')
                $req.Timeout = 8000; $req.ReadWriteTimeout = 8000; $req.UserAgent = 'ZoraUP/4.0'
                try {
                    $resp = $req.GetResponse()
                    $st = $resp.GetResponseStream()
                    while (-not $ls.Stop) {
                        $n = $st.Read($buf, 0, $buf.Length)
                        if ($n -le 0) { break }
                        $ls[$key] = $ls[$key] + $n
                    }
                } finally { try { $req.Abort() } catch {} }
            } else {
                $total = 25000000
                $req = [Net.HttpWebRequest]::Create('https://speed.cloudflare.com/__up')
                $req.Method = 'POST'; $req.Timeout = 8000; $req.ReadWriteTimeout = 8000
                $req.AllowWriteStreamBuffering = $false; $req.ContentType = 'application/octet-stream'
                $req.ContentLength = $total; $req.UserAgent = 'ZoraUP/4.0'
                try {
                    $rq = $req.GetRequestStream()
                    $sent = 0
                    while (-not $ls.Stop -and $sent -lt $total) {
                        $n = [math]::Min($buf.Length, $total - $sent)
                        $rq.Write($buf, 0, $n)
                        $sent += $n
                        $ls[$key] = $ls[$key] + $n
                    }
                    if ($sent -ge $total) { $rq.Close(); try { $req.GetResponse().Close() } catch {} }
                } finally { try { $req.Abort() } catch {} }
            }
        }
    } catch {
        if (-not $ls.Stop) { $ls.Err = $_.Exception.Message }
    }
}

function Invoke-LoadPhase([string]$Mode, [string]$PingTarget) {
    $ls = [hashtable]::Synchronized(@{ Stop = $false; Err = $null })
    $pool = [runspacefactory]::CreateRunspacePool(1, 4)
    $pool.Open()
    $jobs = @()
    for ($i = 0; $i -lt 4; $i++) {
        $ls["b$i"] = [long]0
        $wps = [powershell]::Create()
        $wps.RunspacePool = $pool
        [void]$wps.AddScript($LoadWorker).AddArgument($ls).AddArgument($i).AddArgument($Mode)
        $jobs += [pscustomobject]@{ PS = $wps; H = $wps.BeginInvoke() }
    }
    Wait-UI 1500
    $b0 = [long]0; for ($i = 0; $i -lt 4; $i++) { $b0 += $ls["b$i"] }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $pinger = New-Object System.Net.NetworkInformation.Ping
    $vals = New-Object System.Collections.Generic.List[int]
    while ($sw.ElapsedMilliseconds -lt 7000) {
        $v = -1
        try {
            $rep = $pinger.Send($PingTarget, 1000)
            if ($rep.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { $v = [int]$rep.RoundtripTime }
        } catch {}
        $vals.Add($v)
        Wait-UI 150
    }
    $b1 = [long]0; for ($i = 0; $i -lt 4; $i++) { $b1 += $ls["b$i"] }
    $secs = $sw.Elapsed.TotalSeconds
    $ls.Stop = $true
    $t0 = [Environment]::TickCount
    while (([Environment]::TickCount - $t0) -lt 6000) {
        if (@($jobs | Where-Object { -not $_.H.IsCompleted }).Count -eq 0) { break }
        Wait-UI 100
    }
    $allDone = $true
    foreach ($j in $jobs) {
        if ($j.H.IsCompleted) { try { [void]$j.PS.EndInvoke($j.H) } catch {}; $j.PS.Dispose() }
        else { $allDone = $false; try { [void]$j.PS.BeginStop($null, $null) } catch {} }
    }
    if ($allDone) { try { $pool.Close(); $pool.Dispose() } catch {} }
    $mbps = 0
    if ($secs -gt 0) { $mbps = [math]::Round(($b1 - $b0) * 8 / $secs / 1000000, 1) }
    [pscustomobject]@{ Stats = (Get-PingStats $vals.ToArray()); Mbps = $mbps; Err = $ls.Err }
}

function Test-Bufferbloat([string]$PingTarget) {
    Step-Sub 'Test pod obciążeniem: ping bez obciążenia...'
    $idle = Test-PingSeries $PingTarget 12 1000 100
    Step-Sub 'Test pod obciążeniem: pobieranie (ok. 9 s)...'
    $dn = Invoke-LoadPhase 'down' $PingTarget
    Step-Sub 'Test pod obciążeniem: wysyłanie (ok. 9 s)...'
    $upP = Invoke-LoadPhase 'up' $PingTarget
    $base = 0
    if ($idle -and $idle.Avg -ne $null) { $base = $idle.Avg }
    $dD = $null; $dU = $null
    if ($dn.Stats -and $dn.Stats.Avg -ne $null) { $dD = [math]::Round($dn.Stats.Avg - $base, 1) }
    if ($upP.Stats -and $upP.Stats.Avg -ne $null) { $dU = [math]::Round($upP.Stats.Avg - $base, 1) }
    $worst = [math]::Max([double]$(if ($dD -ne $null) { $dD } else { 0 }), [double]$(if ($dU -ne $null) { $dU } else { 0 }))
    $grade = 'A+'
    if ($worst -ge 5) { $grade = 'A' }
    if ($worst -ge 15) { $grade = 'B' }
    if ($worst -ge 30) { $grade = 'C' }
    if ($worst -ge 60) { $grade = 'D' }
    if ($worst -ge 200) { $grade = 'F' }
    $lossW = 0
    if ($dn.Stats) { $lossW = [math]::Max($lossW, $dn.Stats.Loss) }
    if ($upP.Stats) { $lossW = [math]::Max($lossW, $upP.Stats.Loss) }
    $err = $dn.Err
    if (-not $err) { $err = $upP.Err }
    $lines = @(
        "Ping bez obciążenia:         $(if ($idle.Avg -ne $null) { "$($idle.Avg) ms" } else { 'brak' })",
        "Ping podczas pobierania:     $(if ($dn.Stats.Avg -ne $null) { "$($dn.Stats.Avg) ms (+$dD ms), strata $($dn.Stats.Loss)%" } else { 'brak' })",
        "Ping podczas wysyłania:      $(if ($upP.Stats.Avg -ne $null) { "$($upP.Stats.Avg) ms (+$dU ms), strata $($upP.Stats.Loss)%" } else { 'brak' })",
        '',
        "Zmierzona prędkość pobierania:  ~$($dn.Mbps) Mb/s",
        "Zmierzona prędkość wysyłania:   ~$($upP.Mbps) Mb/s",
        "Ocena bufferbloat:              $grade",
        '',
        'Bufferbloat = wzrost pingu, gdy łącze jest zajęte (ktoś ogląda YouTube, pobiera grę itp.).',
        'Najlepsze rozwiązanie: włączyć w routerze SQM / Smart Queue / QoS / tryb gry',
        'i ustawić limit na ok. 85-90% prędkości łącza.'
    )
    if ($err) { $lines += ''; $lines += "Błąd części testu: $err" }
    [pscustomobject]@{ Grade = $grade; Worst = $worst; Loss = $lossW; Down = $dn.Mbps; Up = $upP.Mbps; Detail = ($lines -join "`r`n"); Err = $err; Idle = $idle }
}

# ================================================================== Pliki
function Get-FolderStats([string]$Path, [datetime]$OlderThan = [datetime]::MaxValue, [int]$MaxMs = 4000) {
    $res = [pscustomobject]@{ Bytes = [long]0; Files = 0; Truncated = $false }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $res }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $stack = New-Object System.Collections.Stack
    $stack.Push($Path)
    $nDir = 0
    while ($stack.Count -gt 0) {
        if ($sw.ElapsedMilliseconds -gt $MaxMs) { $res.Truncated = $true; break }
        $dir = [string]$stack.Pop()
        try {
            foreach ($f in [IO.Directory]::EnumerateFiles($dir)) {
                try {
                    $fi = New-Object IO.FileInfo($f)
                    if ($fi.LastWriteTime -lt $OlderThan) { $res.Bytes += $fi.Length; $res.Files++ }
                } catch {}
            }
        } catch {}
        try {
            foreach ($sd in [IO.Directory]::EnumerateDirectories($dir)) {
                try { if (-not ((New-Object IO.DirectoryInfo($sd)).Attributes -band [IO.FileAttributes]::ReparsePoint)) { $stack.Push($sd) } } catch {}
            }
        } catch {}
        $nDir++
        if ($nDir % 25 -eq 0) { [System.Windows.Forms.Application]::DoEvents() }
    }
    $res
}

function Remove-OldFiles([string]$Path, [datetime]$OlderThan, [string]$NameLike = '*') {
    $freed = [long]0
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $freed }
    $stack = New-Object System.Collections.Stack
    $stack.Push($Path)
    $nDir = 0
    while ($stack.Count -gt 0) {
        $dir = [string]$stack.Pop()
        try {
            foreach ($f in @([IO.Directory]::GetFiles($dir))) {
                try {
                    $fi = New-Object IO.FileInfo($f)
                    if ($fi.LastWriteTime -lt $OlderThan -and $fi.Name -like $NameLike) {
                        $len = $fi.Length
                        $fi.Attributes = [IO.FileAttributes]::Normal
                        $fi.Delete()
                        $freed += $len
                    }
                } catch {}
            }
        } catch {}
        try {
            foreach ($sd in @([IO.Directory]::GetDirectories($dir))) {
                try { if (-not ((New-Object IO.DirectoryInfo($sd)).Attributes -band [IO.FileAttributes]::ReparsePoint)) { $stack.Push($sd) } } catch {}
            }
        } catch {}
        $nDir++
        if ($nDir % 25 -eq 0) { [System.Windows.Forms.Application]::DoEvents() }
    }
    $freed
}

function Get-CleanTargets {
    $old = (Get-Date).AddDays(-1)
    @(
        [pscustomobject]@{ Name = 'Pliki tymczasowe Windows (starsze niż 1 dzień)'; Path = $env:TEMP; Older = $old; Like = '*' }
        [pscustomobject]@{ Name = 'Raporty awarii Fortnite'; Path = (Join-Path $FnSaved 'Crashes'); Older = (Get-Date); Like = '*' }
        [pscustomobject]@{ Name = 'Stare logi Fortnite'; Path = (Join-Path $FnSaved 'Logs'); Older = (Get-Date); Like = '*backup*' }
        [pscustomobject]@{ Name = 'Zrzuty awarii Windows (użytkownika)'; Path = (Join-Path $env:LOCALAPPDATA 'CrashDumps'); Older = (Get-Date); Like = '*' }
    )
}

function Get-FortniteInstall {
    $dir = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests'
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.item' -ErrorAction SilentlyContinue)) {
        try {
            $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json
            if ($j.AppName -eq 'Fortnite' -or $j.DisplayName -eq 'Fortnite' -or $j.MainGameAppName -eq 'Fortnite') {
                $exe = Join-Path $j.InstallLocation 'FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
                return [pscustomobject]@{ Path = [string]$j.InstallLocation; Exe = $exe; Version = [string]$j.AppVersionString; Size = [long]$j.InstallSize }
            }
        } catch {}
    }
    return $null
}

function Get-DiskKind([string]$Letter) {
    $kind = $null
    try {
        $part = Get-Partition -DriveLetter $Letter -ErrorAction Stop
        $pd = Get-PhysicalDisk | Where-Object { "$($_.DeviceId)" -eq "$($part.DiskNumber)" } | Select-Object -First 1
        if ($pd) {
            $kind = "$($pd.MediaType)"
            if ("$($pd.BusType)" -eq 'NVMe') { $kind = 'NVMe SSD' }
        }
    } catch {}
    return $kind
}

function Read-FnLog {
    $log = Join-Path $FnSaved 'Logs\FortniteGame.log'
    if (-not (Test-Path -LiteralPath $log)) { return $null }
    $o = [pscustomobject]@{
        Date = (Get-Item -LiteralPath $log).LastWriteTime; Size = (Get-Item -LiteralPath $log).Length
        Lines = 0; Hitches = 0; NetErr = 0; NetWarn = 0; Region = $null; Samples = (New-Object System.Collections.ArrayList); Partial = $false
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $fs = $null; $sr = $null
    try {
        $fs = New-Object IO.FileStream($log, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        $sr = New-Object IO.StreamReader($fs)
        $rxNet = New-Object System.Text.RegularExpressions.Regex('TIMED OUT|NetworkFailure|ConnectionLost|Connection lost|ConnectionTimeout|PendingConnectionFailure|NetDriver.*(Error|failure)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        $rxRegion = New-Object System.Text.RegularExpressions.Regex('(?:region|Region)[=": ]+(EU|NAE|NAC|NAW|BR|ASIA|OCE|ME)\b')
        while ($true) {
            $line = $sr.ReadLine()
            if ($line -eq $null) { break }
            $o.Lines++
            if ($line.IndexOf('itch', [StringComparison]::OrdinalIgnoreCase) -ge 0 -and $line -match 'hitch') { $o.Hitches++ }
            elseif ($rxNet.IsMatch($line)) {
                $o.NetErr++
                if ($o.Samples.Count -lt 6) { [void]$o.Samples.Add($line.Substring(0, [math]::Min(170, $line.Length))) }
            }
            elseif ($line.Contains('LogNet: Warning')) { $o.NetWarn++ }
            if (-not $o.Region) { $mm = $rxRegion.Match($line); if ($mm.Success) { $o.Region = $mm.Groups[1].Value } }
            if ($o.Lines % 4000 -eq 0) {
                [System.Windows.Forms.Application]::DoEvents()
                if ($sw.ElapsedMilliseconds -gt 7000) { $o.Partial = $true; break }
            }
        }
    } catch {}
    finally { if ($sr) { $sr.Close() } elseif ($fs) { $fs.Close() } }
    return $o
}

# ================================================================== Kopia ustawień i rejestr
function Load-Backup {
    if (-not (Test-Path -LiteralPath $BackupFile) -and (Test-Path -LiteralPath $OldBackupFile)) {
        if (-not (Test-Path -LiteralPath $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null }
        Copy-Item -LiteralPath $OldBackupFile -Destination $BackupFile -Force
    }
    $b = @{
        PowerGuid = $null; IniBackup = $null
        Reg = (New-Object System.Collections.ArrayList)
        Nic = (New-Object System.Collections.ArrayList)
        NicPm = (New-Object System.Collections.ArrayList)
        Pcfg = (New-Object System.Collections.ArrayList)
    }
    if (Test-Path -LiteralPath $BackupFile) {
        try {
            $j = [IO.File]::ReadAllText($BackupFile) | ConvertFrom-Json
            if ($j.PowerGuid) { $b.PowerGuid = [string]$j.PowerGuid }
            if ($j.IniBackup) { $b.IniBackup = [string]$j.IniBackup }
            foreach ($x in @($j.Reg))   { if ($x) { [void]$b.Reg.Add($x) } }
            foreach ($x in @($j.Nic))   { if ($x) { [void]$b.Nic.Add($x) } }
            foreach ($x in @($j.NicPm)) { if ($x) { [void]$b.NicPm.Add($x) } }
            foreach ($x in @($j.Pcfg))  { if ($x) { [void]$b.Pcfg.Add($x) } }
        } catch {}
    }
    $b
}

function Save-Backup($b) {
    if (-not (Test-Path -LiteralPath $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null }
    $json = $b | ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText($BackupFile, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Backup-Reg($b, [string]$Path, [string]$Name) {
    foreach ($x in $b.Reg) { if ($x.Path -eq $Path -and $x.Name -eq $Name) { return } }
    $cur = $null; $ex = $false; $kind = 'DWord'
    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($key.GetValueNames() -contains $Name) {
            $ex = $true
            $cur = $key.GetValue($Name)
            $kind = [string]$key.GetValueKind($Name)
        }
    } catch {}
    [void]$b.Reg.Add([pscustomobject]@{ Path = $Path; Name = $Name; Existed = $ex; Value = $cur; Kind = $kind })
}

function Set-RegValue([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord') {
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force -ErrorAction Stop | Out-Null }
    if ($Type -eq 'DWord') { $Value = [int]$Value }
    New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force -ErrorAction Stop | Out-Null
}

function Get-RegValue([string]$Path, [string]$Name) {
    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($key.GetValueNames() -contains $Name) { return $key.GetValue($Name) }
    } catch {}
    return $null
}

function Get-PowerSetting([string]$Sub, [string]$Set) {
    $q = (powercfg /query SCHEME_CURRENT $Sub $Set 2>$null) -join "`n"
    $hx = @([regex]::Matches($q, '0x([0-9a-fA-F]{8})\s*$', 'Multiline') | ForEach-Object { $_.Groups[1].Value })
    if ($hx.Count -lt 2) { return $null }
    [pscustomobject]@{ Ac = [Convert]::ToInt32($hx[$hx.Count - 2], 16); Dc = [Convert]::ToInt32($hx[$hx.Count - 1], 16) }
}

function Q([string]$s) { "'" + ($s -replace "'", "''") + "'" }

function Edit-FnIni($b, [scriptblock]$Transform) {
    if (Test-FortniteRunning) { throw 'Fortnite jest włączony. Zamknij grę i kliknij Popraw jeszcze raz (gra nadpisuje ustawienia przy wyjściu).' }
    if (-not (Test-Path -LiteralPath $FnIni)) { throw 'Nie znaleziono pliku ustawień Fortnite.' }
    if (-not $b.IniBackup -or -not (Test-Path -LiteralPath $b.IniBackup)) {
        if (-not (Test-Path -LiteralPath $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null }
        $dst = Join-Path $BackupDir ('GameUserSettings-kopia-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.ini')
        Copy-Item -LiteralPath $FnIni -Destination $dst -Force -ErrorAction Stop
        $b.IniBackup = $dst
    }
    $bytes = [IO.File]::ReadAllBytes($FnIni)
    $enc = New-Object System.Text.UTF8Encoding($false)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) { $enc = [System.Text.Encoding]::Unicode }
    elseif ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $enc = New-Object System.Text.UTF8Encoding($true) }
    $text = [IO.File]::ReadAllText($FnIni)
    $new = [string](& $Transform $text)
    if ($new -ceq $text) { return }
    $fi = Get-Item -LiteralPath $FnIni
    $ro = $fi.IsReadOnly
    if ($ro) { $fi.IsReadOnly = $false }
    [IO.File]::WriteAllText($FnIni, $new, $enc)
    if ($ro) { (Get-Item -LiteralPath $FnIni).IsReadOnly = $true }
}

function Invoke-Elevated([string[]]$Cmds) {
    $id = [guid]::NewGuid().ToString('N')
    $ps1 = Join-Path $env:TEMP "zoraup-$id.ps1"
    $done = Join-Path $env:TEMP "zoraup-$id.txt"
    $qd = Q $done
    $lines = @('$ErrorActionPreference = ''Stop''', 'try {') + @($Cmds | ForEach-Object { '    ' + $_ }) + @(
        "    'OK' | Set-Content -LiteralPath $qd -Encoding UTF8",
        '} catch {',
        "    ('ERR: ' + `$_.Exception.Message) | Set-Content -LiteralPath $qd -Encoding UTF8",
        '}')
    [IO.File]::WriteAllText($ps1, ($lines -join "`r`n"), (New-Object System.Text.UTF8Encoding($true)))
    try {
        $proc = Start-Process -FilePath 'powershell.exe' -Verb RunAs -WindowStyle Hidden -PassThru -ErrorAction Stop `
            -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$ps1`"")
    } catch {
        Remove-Item -LiteralPath $ps1 -ErrorAction SilentlyContinue
        return 'Nie udzielono zgody administratora.'
    }
    $t0 = [Environment]::TickCount
    while (([Environment]::TickCount - $t0) -lt 90000) {
        if (Test-Path -LiteralPath $done) { break }
        $ex = $false
        try { $ex = $proc.HasExited } catch {}
        if ($ex) { break }
        Wait-UI 100
    }
    Start-Sleep -Milliseconds 300
    $res = $null
    if (Test-Path -LiteralPath $done) {
        $res = ([IO.File]::ReadAllText($done)).Trim()
        Remove-Item -LiteralPath $done -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $ps1 -ErrorAction SilentlyContinue
    if ($res -eq 'OK') { return $null }
    if ($res) { return ($res -replace '^ERR:\s*', '') }
    return 'Brak odpowiedzi od procesu administratora.'
}

# ================================================================== Poprawki
$FixApply = @{
    'power' = {
        param($r, $b)
        if (-not $b.PowerGuid) {
            $pc = (powercfg /getactivescheme) -join ' '
            if ($pc -match $GuidRx) { $b.PowerGuid = $matches[1] }
        }
        powercfg /setactive $HighPerf 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {
            $ok = $false
            $dup = (powercfg -duplicatescheme $HighPerf 2>&1) -join ' '
            if ($dup -match $GuidRx) {
                powercfg /setactive $matches[1] 2>&1 | Out-Null
                if ($LASTEXITCODE -eq 0) { $ok = $true }
            }
            if (-not $ok) { throw 'Ten komputer nie ma planu "Wysoka wydajność". Ustaw ręcznie: Ustawienia > System > Zasilanie > Tryb zasilania: Najlepsza wydajność.' }
        }
    }
    'gamemode' = {
        param($r, $b)
        $k = 'HKCU:\Software\Microsoft\GameBar'
        Backup-Reg $b $k 'AutoGameModeEnabled'
        Backup-Reg $b $k 'AllowAutoGameMode'
        Set-RegValue $k 'AutoGameModeEnabled' 1
        Set-RegValue $k 'AllowAutoGameMode' 1
    }
    'dvr' = {
        param($r, $b)
        $k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
        Backup-Reg $b $k 'HistoricalCaptureEnabled'
        Set-RegValue $k 'HistoricalCaptureEnabled' 0
    }
    'gpu_pref' = {
        param($r, $b)
        $exe = [string]$r.Data
        Backup-Reg $b $GpuPrefKey $exe
        Set-RegValue $GpuPrefKey $exe 'GpuPreference=2;' 'String'
    }
    'winopt' = {
        param($r, $b)
        Backup-Reg $b $GpuPrefKey 'DirectXUserGlobalSettings'
        $cur = [string](Get-RegValue $GpuPrefKey 'DirectXUserGlobalSettings')
        if ($cur -match 'SwapEffectUpgradeEnable=\d') { $new = $cur -replace 'SwapEffectUpgradeEnable=\d', 'SwapEffectUpgradeEnable=1' }
        else { $new = $cur; if ($new -and -not $new.EndsWith(';')) { $new += ';' }; $new += 'SwapEffectUpgradeEnable=1;' }
        Set-RegValue $GpuPrefKey 'DirectXUserGlobalSettings' $new 'String'
    }
    'mouse' = {
        param($r, $b)
        Backup-Reg $b $MouseKey 'MouseSpeed'
        Backup-Reg $b $MouseKey 'MouseThreshold1'
        Backup-Reg $b $MouseKey 'MouseThreshold2'
        if (-not [FNUI.Native]::SetMouse(0, 0, 0)) {
            Set-RegValue $MouseKey 'MouseSpeed' '0' 'String'
            Set-RegValue $MouseKey 'MouseThreshold1' '0' 'String'
            Set-RegValue $MouseKey 'MouseThreshold2' '0' 'String'
        }
    }
    'hogs' = {
        param($r, $b)
        $names = @($r.Data)
        $procs = @(Get-Process -Name $names -ErrorAction SilentlyContinue)
        foreach ($p in $procs) { try { [void]$p.CloseMainWindow() } catch {} }
        Wait-UI 1200
        foreach ($p in $procs) { try { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction Stop } } catch {} }
        Wait-UI 400
        $left = @(Get-Process -Name $names -ErrorAction SilentlyContinue)
        if ($left.Count -gt 0) {
            throw ('Nie udało się zamknąć: ' + (($left | ForEach-Object { $_.ProcessName } | Sort-Object -Unique) -join ', ') + '. Zamknij ręcznie (ikonka przy zegarze > Zakończ).')
        }
    }
    'clean' = {
        param($r, $b)
        $sum = [long]0
        foreach ($t in Get-CleanTargets) {
            Set-Status "Czyszczę: $($t.Name)..."
            $sum += Remove-OldFiles $t.Path $t.Older $t.Like
        }
        $script:LastFreed = $sum
    }
    'fn_vsync' = {
        param($r, $b)
        Edit-FnIni $b { param($t) $t -replace '(?mi)^(\s*bUseVSync\s*=\s*)True', '${1}False' }
    }
    'fn_fullscreen' = {
        param($r, $b)
        Edit-FnIni $b { param($t) $t -replace '(?mi)^(\s*(?:LastConfirmedFullscreenMode|PreferredFullscreenMode|FullscreenMode)\s*=\s*)\d', '${1}0' }
    }
    'fn_fps' = {
        param($r, $b)
        $script:FpsTarget = [int]$r.Data
        Edit-FnIni $b { param($t) $t -replace '(?mi)^(\s*FrameRateLimit\s*=\s*)[\d\.]+', ('${1}' + "$($script:FpsTarget).000000") }
    }
    'fn_comp' = {
        param($r, $b)
        Edit-FnIni $b {
            param($t)
            $t = $t -replace '(?mi)^(\s*sg\.(?:ShadowQuality|GlobalIlluminationQuality|ReflectionQuality)\s*=\s*)\d+', '${1}0'
            $t = $t -replace '(?mi)^(\s*bRayTracing\s*=\s*)True', '${1}False'
            $t
        }
    }
}

# ================================================================== Okna dialogowe
function Show-Dialog([string]$Text, [bool]$YesNo = $false, [string]$YesText = 'OK', [string]$NoText = 'Anuluj', [bool]$Mono = $false) {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = $AppName
    $dlg.FormBorderStyle = 'FixedDialog'; $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.StartPosition = 'CenterParent'; $dlg.ShowInTaskbar = $false
    $dlg.BackColor = $Clr.Card; $dlg.ForeColor = $Clr.Text; $dlg.Font = $FontUI; $dlg.KeyPreview = $true
    $dlg.Add_HandleCreated({ param($s, $e) [FNUI.Native]::DarkTitle($s.Handle, $BgBGR) })
    $tw = 460
    if ($Mono) { $tw = 660 }
    $dw = $tw + 48
    if ($Mono) {
        $tb = New-Object System.Windows.Forms.TextBox
        $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.BorderStyle = 'None'; $tb.WordWrap = $false
        $tb.ScrollBars = 'Both'; $tb.Font = $FontMono; $tb.BackColor = $Clr.Card2; $tb.ForeColor = $Clr.Text
        $tb.Text = ($Text -replace "(?<!`r)`n", "`r`n")
        $lineCount = ($tb.Text -split "`r`n").Count
        $th = [math]::Min(460, [math]::Max(120, $lineCount * 17 + 24))
        $tb.Location = New-Object System.Drawing.Point(24, 22); $tb.Size = New-Object System.Drawing.Size($tw, $th)
        $dlg.Controls.Add($tb)
        $lh = $th
    } else {
        $lbl = New-Object System.Windows.Forms.Label
        $lbl.AutoSize = $false; $lbl.Location = New-Object System.Drawing.Point(24, 22)
        $lbl.ForeColor = $Clr.Text; $lbl.Font = $FontUI; $lbl.Text = $Text; $lbl.UseMnemonic = $false
        $lh = [System.Windows.Forms.TextRenderer]::MeasureText($Text, $FontUI, (New-Object System.Drawing.Size($tw, 10000)), [System.Windows.Forms.TextFormatFlags]'WordBreak').Height
        $lbl.Size = New-Object System.Drawing.Size($tw, ($lh + 4))
        $dlg.Controls.Add($lbl)
    }
    $by = 22 + $lh + 24
    $okB = New-Pill $YesText ($dw - 24 - 150) $by 150 38 $Clr.Accent $Clr.Dark
    $okB.Add_Click({ param($s, $e) $s.FindForm().DialogResult = [System.Windows.Forms.DialogResult]::OK })
    $dlg.Controls.Add($okB)
    if ($YesNo) {
        $noB = New-Pill $NoText ($dw - 24 - 150 - 10 - 120) $by 120 38 $Clr.Line $Clr.Text
        $noB.Add_Click({ param($s, $e) $s.FindForm().DialogResult = [System.Windows.Forms.DialogResult]::Cancel })
        $dlg.Controls.Add($noB)
    }
    $dlg.Add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Escape') { $s.DialogResult = [System.Windows.Forms.DialogResult]::Cancel } })
    $dlg.ClientSize = New-Object System.Drawing.Size($dw, ($by + 38 + 22))
    $res = $dlg.ShowDialog($form)
    $dlg.Dispose()
    return ($res -eq [System.Windows.Forms.DialogResult]::OK)
}
function Show-Msg([string]$t) { [void](Show-Dialog $t $false 'OK') }
function Show-Mono([string]$t) { [void](Show-Dialog $t $false 'Zamknij' 'Anuluj' $true) }
function Ask-YesNo([string]$t, [string]$yes = 'Tak') { Show-Dialog $t $true $yes 'Anuluj' }

# ================================================================== Wykonywanie poprawek
function Invoke-Fixes($items) {
    $items = @($items | Where-Object { $_ -and $_.Fix -and -not $_.Fixed })
    if ($items.Count -eq 0) { Show-Msg 'Nie ma nic do poprawienia.'; return }

    $txt = "Aplikacja zrobi teraz:`n`n" + (($items | ForEach-Object { '•   ' + $_.FixTitle }) -join "`n")
    if (@($items | Where-Object { $AdminFixes -contains $_.Fix }).Count -gt 0) {
        $txt += "`n`n" + 'Część zmian wymaga uprawnień administratora – Windows poprosi o zgodę. Internet może zniknąć na kilka sekund (restart karty sieciowej).'
    }
    if (@($items | Where-Object { $_.Fix -like 'fn_*' }).Count -gt 0) {
        $txt += "`n`n" + 'Zmiany w Fortnite działają tylko przy wyłączonej grze.'
    }
    if (@($items | Where-Object { $_.Fix -eq 'hogs' }).Count -gt 0) {
        $txt += "`n`n" + 'Zamknięcie programów przerwie ich pobieranie / synchronizację.'
    }
    if (@($items | Where-Object { $_.Fix -eq 'clean' }).Count -gt 0) {
        $txt += "`n`n" + 'Usuwanie plików tymczasowych i raportów awarii jest trwałe (nie da się go cofnąć), ale nie dotyczy Twoich dokumentów ani ustawień.'
    }
    $txt += "`n`n" + 'Poprzednie ustawienia zostaną zapisane – możesz je przywrócić przyciskiem „Cofnij zmiany”.'
    if (-not (Ask-YesNo $txt 'Popraw')) { return }

    Set-Busy $true
    Set-Status 'Poprawiam...'
    $script:LastFreed = $null
    $bk = Load-Backup
    $admin = New-Object System.Collections.ArrayList
    foreach ($r in $items) {
        if ($AdminFixes -contains $r.Fix) { [void]$admin.Add($r); continue }
        try {
            & $FixApply[$r.Fix] $r $bk | Out-Null
            $r.Fixed = $true; $r.FixMsg = $null
        } catch { $r.FixMsg = $_.Exception.Message }
        [System.Windows.Forms.Application]::DoEvents()
    }
    Save-Backup $bk

    if ($admin.Count -gt 0) {
        $cmds = New-Object System.Collections.ArrayList
        $restart = @{}
        foreach ($r in $admin) {
            $an = [string]$r.Data.Adapter
            if ($r.Fix -eq 'nic_eee') {
                foreach ($pr in @($r.Data.Props)) {
                    $exists = $false
                    foreach ($x in $bk.Nic) { if ($x.Adapter -eq $an -and $x.Keyword -eq $pr.Keyword) { $exists = $true } }
                    if (-not $exists) { [void]$bk.Nic.Add([pscustomobject]@{ Adapter = $an; Keyword = $pr.Keyword; Value = $pr.Value }) }
                    [void]$cmds.Add("Set-NetAdapterAdvancedProperty -Name $(Q $an) -RegistryKeyword $(Q $pr.Keyword) -RegistryValue '0' -NoRestart")
                }
                $restart[$an] = $true
            }
            elseif ($r.Fix -eq 'pcfg') {
                $pd = $r.Data
                $exists = $false
                foreach ($x in $bk.Pcfg) { if ($x.Sub -eq $pd.Sub -and $x.Set -eq $pd.Set) { $exists = $true } }
                if (-not $exists) { [void]$bk.Pcfg.Add([pscustomobject]@{ Sub = $pd.Sub; Set = $pd.Set; Ac = $pd.Ac }) }
                [void]$cmds.Add("powercfg /setacvalueindex SCHEME_CURRENT $($pd.Sub) $($pd.Set) $($pd.Value); if (`$LASTEXITCODE) { throw 'powercfg: błąd zmiany ustawienia' }")
                [void]$cmds.Add('powercfg /setactive SCHEME_CURRENT')
            }
            elseif ($r.Fix -eq 'nic_pm') {
                $exists = $false
                foreach ($x in $bk.NicPm) { if ($x.Adapter -eq $an) { $exists = $true } }
                if (-not $exists) { [void]$bk.NicPm.Add([pscustomobject]@{ Adapter = $an; Value = 'Enabled' }) }
                [void]$cmds.Add("`$pm = Get-NetAdapterPowerManagement -Name $(Q $an); `$pm.AllowComputerToTurnOffDevice = 'Disabled'; `$pm | Set-NetAdapterPowerManagement")
            }
        }
        foreach ($an in $restart.Keys) { [void]$cmds.Add("Restart-NetAdapter -Name $(Q $an) -Confirm:`$false") }
        Save-Backup $bk
        Set-Status 'Czekam na zgodę administratora...'
        $err = Invoke-Elevated ([string[]]$cmds.ToArray())
        foreach ($r in $admin) { if ($err) { $r.FixMsg = $err } else { $r.Fixed = $true; $r.FixMsg = $null } }
    }

    Set-Busy $false
    Render-Results
    Update-Score
    $okN = @($items | Where-Object { $_.Fixed }).Count
    $bad = @($items | Where-Object { -not $_.Fixed })
    $m = "Poprawiono $okN z $($items.Count)."
    if ($script:LastFreed -ne $null) { $m += "`n`nZwolniono miejsce: $(Fmt-Size $script:LastFreed) (pliki używane przez programy zostały pominięte)." }
    if ($bad.Count -gt 0) {
        $m += "`n`nNie udało się:`n" + (($bad | ForEach-Object { '•   ' + $_.FixTitle + "`n     " + $_.FixMsg }) -join "`n")
    }
    if (@($items | Where-Object { $_.Fixed -and $_.Fix -like 'fn_*' }).Count -gt 0) {
        $m += "`n`n" + 'Jeśli Fortnite po uruchomieniu przywróci stare ustawienia grafiki (synchronizacja z chmurą Epic), zmień je raz w grze.'
    }
    if (@($items | Where-Object { $_.Fixed -and ($_.Fix -eq 'gpu_pref' -or $_.Fix -eq 'winopt') }).Count -gt 0) {
        $m += "`n`n" + 'Zmiany karty graficznej zadziałają po ponownym uruchomieniu Fortnite.'
    }
    Show-Msg $m
}

function Invoke-Restore {
    if (-not (Test-Path -LiteralPath $BackupFile)) { Show-Msg 'Nie ma zapisanych zmian do cofnięcia.'; return }
    $bk = Load-Backup
    $t = "Przywrócić ustawienia sprzed poprawek?`n`n"
    if ($bk.PowerGuid) { $t += "•   plan zasilania`n" }
    if ($bk.Reg.Count) { $t += "•   ustawienia Windows (tryb gry, nagrywanie, karta graficzna, mysz)`n" }
    if ($bk.IniBackup) { $t += "•   ustawienia grafiki Fortnite (z kopii – zmiany zrobione później w grze też zostaną cofnięte)`n" }
    if ($bk.Nic.Count -or $bk.NicPm.Count) { $t += "•   ustawienia karty sieciowej (wymaga zgody administratora)`n" }
    if ($bk.Pcfg.Count) { $t += "•   ustawienia zasilania procesora / Wi-Fi (wymaga zgody administratora)`n" }
    $t += "`nUsuniętych plików tymczasowych nie da się przywrócić (i nie trzeba)."
    if (-not (Ask-YesNo $t 'Przywróć')) { return }

    Set-Busy $true
    $errs = @()
    if ($bk.PowerGuid) {
        powercfg /setactive $bk.PowerGuid 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { $errs += 'plan zasilania' }
    }
    $mouseTouched = $false
    foreach ($x in $bk.Reg) {
        try {
            if ($x.Path -eq $MouseKey) { $mouseTouched = $true }
            if ($x.Existed -and $x.Value -ne $null) {
                $kind = [string]$x.Kind
                if (-not $kind) { $kind = 'DWord' }
                Set-RegValue $x.Path $x.Name $x.Value $kind
            } else { Remove-ItemProperty -LiteralPath $x.Path -Name $x.Name -ErrorAction SilentlyContinue }
        } catch { $errs += "rejestr ($($x.Name))" }
    }
    if ($mouseTouched) {
        $t1 = [int](Get-RegValue $MouseKey 'MouseThreshold1'); $t2 = [int](Get-RegValue $MouseKey 'MouseThreshold2'); $sp = [int](Get-RegValue $MouseKey 'MouseSpeed')
        [void][FNUI.Native]::SetMouse($t1, $t2, $sp)
    }
    if ($bk.IniBackup -and (Test-Path -LiteralPath $bk.IniBackup)) {
        if (Test-FortniteRunning) { $errs += 'ustawienia Fortnite – zamknij grę i spróbuj ponownie' }
        else {
            try {
                $fi = Get-Item -LiteralPath $FnIni
                $ro = $false
                if ($fi) { $ro = $fi.IsReadOnly; if ($ro) { $fi.IsReadOnly = $false } }
                Copy-Item -LiteralPath $bk.IniBackup -Destination $FnIni -Force -ErrorAction Stop
                if ($ro) { (Get-Item -LiteralPath $FnIni).IsReadOnly = $true }
            } catch { $errs += 'ustawienia Fortnite' }
        }
    }
    $cmds = @()
    $restart = @{}
    foreach ($x in $bk.Nic) {
        $cmds += "Set-NetAdapterAdvancedProperty -Name $(Q $x.Adapter) -RegistryKeyword $(Q $x.Keyword) -RegistryValue $(Q ([string]$x.Value)) -NoRestart"
        $restart[[string]$x.Adapter] = $true
    }
 foreach ($x in $bk.Pcfg) {
        $cmds += "powercfg /setacvalueindex SCHEME_CURRENT $($x.Sub) $($x.Set) $([int]$x.Ac)"
        $cmds += 'powercfg /setactive SCHEME_CURRENT'
    }
    foreach ($x in $bk.NicPm) {
        $cmds += "`$pm = Get-NetAdapterPowerManagement -Name $(Q $x.Adapter); `$pm.AllowComputerToTurnOffDevice = 'Enabled'; `$pm | Set-NetAdapterPowerManagement"
    }
    foreach ($an in $restart.Keys) { $cmds += "Restart-NetAdapter -Name $(Q $an) -Confirm:`$false" }
    if ($cmds.Count -gt 0) {
        $e2 = Invoke-Elevated ([string[]]$cmds)
        if ($e2) { $errs += "karta sieciowa ($e2)" }
    }
    Set-Busy $false

    if ($errs.Count -eq 0) {
        Remove-Item -LiteralPath $BackupFile -ErrorAction SilentlyContinue
        Show-Msg 'Przywrócono poprzednie ustawienia. Zrób skan jeszcze raz, żeby zobaczyć aktualny stan.'
    } else {
        Show-Msg ("Przywrócono częściowo. Nie udało się:`n`n•   " + ($errs -join "`n•   ") + "`n`nKopia została zachowana – możesz spróbować ponownie.")
    }
}

# ================================================================== Wyniki
$script:Results = New-Object System.Collections.ArrayList
$script:Sorted = @()

function Add-R([string]$Level, [string]$Cat, [string]$Name, [string]$Tip, [hashtable]$X = @{}) {
    $o = [pscustomobject]@{
        Idx = $script:Results.Count; Level = $Level; Cat = $Cat; Name = $Name; Tip = $Tip
        Fix = $X.Fix; FixTitle = $X.FixTitle; Data = $X.Data; Open = $X.Open; Detail = $X.Detail
        Fixed = $false; FixMsg = $null; Row = $null
    }
    [void]$script:Results.Add($o)
}

# ================================================================== Skaner
function Invoke-Scan([bool]$Full = $false) {
    $script:Results.Clear()
    $target = Get-SelectedHost
    $net = Get-ActiveNet
    $gwSt = $null
    $steps = 15
    if ($env:ZORAUP_SELFTEST) { $script:DoLoadTest = $false }
    $script:HybridGpu = $false; $script:LogRegion = $null; $script:Hz = 0
    if ($Full) { $steps = 18 }
    Start-Progress $steps

    # ---------------------------------------------------------- 1. Połączenie
    Step 'Sprawdzam połączenie...'
    try {
        if (-not $net) {
            Add-R 'PROBLEM' 'Sieć' 'Nie wykryto aktywnego połączenia z internetem' 'Sprawdź kabel lub Wi-Fi.'
        } else {
            $ad = $net.Adapter
            $adName = "$($ad.Name) ($($ad.InterfaceDescription))"
            if ($net.IsWifi) {
                Add-R 'UWAGA' 'Sieć' "Grasz przez Wi-Fi: $adName" 'Kabel Ethernet to największa pojedyncza poprawa stabilności pingu (mniej skoków i strat pakietów). Wi-Fi co jakiś czas skanuje okoliczne sieci, co daje regularne skoki pingu.'
                $w = (netsh wlan show interfaces) -join "`n"
                $sig = $null; $ch = $null; $radio = $null; $rx = $null
                if ($w -match '(?mi)^\s*(Signal|Sygna\S*)\s*:\s*(\d{1,3})\s*%') { $sig = [int]$matches[2] }
                if ($w -match '(?mi)^\s*(Channel|Kana\S*)\s*:\s*(\d+)') { $ch = [int]$matches[2] }
                if ($w -match '(?mi)^\s*(Radio type|Typ radia)\s*:\s*(.+?)\s*$') { $radio = $matches[2] }
                if ($w -match '(?mi)^\s*[^:\r\n]*\((Mbps|Mb/s)\)\s*:\s*([\d\.,]+)') { $rx = [double]($matches[2] -replace ',', '.') }
                if ($sig -ne $null) {
                    if ($sig -lt 50) { Add-R 'PROBLEM' 'Wi-Fi' "Słaby sygnał Wi-Fi: $sig%" 'Przysuń się do routera, usuń przeszkody albo użyj kabla / systemu mesh.' }
                    elseif ($sig -lt 75) { Add-R 'UWAGA' 'Wi-Fi' "Średni sygnał Wi-Fi: $sig%" 'Przy sygnale poniżej ~75% częściej zdarzają się skoki pingu.' }
                    else { Add-R 'OK' 'Wi-Fi' "Dobry sygnał Wi-Fi: $sig%" '' }
                } else {
                    Add-R 'INFO' 'Wi-Fi' 'Nie udało się odczytać siły sygnału' 'Windows 11 może wymagać włączonych usług lokalizacji, żeby pokazać dane Wi-Fi.' @{ Open = 'ms-settings:privacy-location' }
                }
                if ($ch -ne $null) {
                    $extra = ''
                    if ($radio) { $extra = ", $radio" }
                    if ($ch -le 14) { Add-R 'UWAGA' 'Wi-Fi' "Pasmo 2,4 GHz (kanał $ch$extra)" 'Pasmo 2,4 GHz jest zatłoczone. Połącz się z siecią 5 GHz (często ma dopisek _5G).' @{ Open = 'ms-availablenetworks:' } }
                    else { Add-R 'OK' 'Wi-Fi' "Pasmo 5/6 GHz (kanał $ch$extra)" '' }
                }
                if ($radio) {
                    if ($radio -match '802\.11(ax|be)') { Add-R 'OK' 'Wi-Fi' "Standard Wi-Fi: $radio (Wi-Fi 6/7)" '' }
                    elseif ($radio -match '802\.11ac') { Add-R 'OK' 'Wi-Fi' "Standard Wi-Fi: $radio (Wi-Fi 5)" '' }
                    elseif ($radio -match '802\.11n') { Add-R 'UWAGA' 'Wi-Fi' "Standard Wi-Fi: $radio (Wi-Fi 4 – stary)" 'Wi-Fi 4 jest wolniejsze i mniej odporne na zakłócenia. Karta lub router z Wi-Fi 6 wyraźnie stabilizuje ping.' }
                    elseif ($radio -match '802\.11[abg]\b') { Add-R 'PROBLEM' 'Wi-Fi' "Standard Wi-Fi: $radio (bardzo stary)" 'Bardzo stary standard Wi-Fi – wymień kartę sieciową lub router.' }
                }
                if ($ch -ne $null) {
                    try {
                        $nb = (netsh wlan show networks mode=bssid) -join "`n"
                        $chs = @([regex]::Matches($nb, '(?mi)^\s*(Channel|Kana\S*)\s*:\s*(\d+)') | ForEach-Object { [int]$_.Groups[2].Value })
                        if ($chs.Count -gt 0) {
                            if ($ch -le 14) { $near = @($chs | Where-Object { $_ -le 14 -and [math]::Abs($_ - $ch) -le 4 }).Count - 1 }
                            else { $near = @($chs | Where-Object { $_ -eq $ch }).Count - 1 }
                            if ($near -lt 0) { $near = 0 }
                            $grp = ($chs | Group-Object | Sort-Object { [int]$_.Name } | ForEach-Object { 'kanał {0,3}: {1} sieci' -f $_.Name, $_.Count }) -join "`r`n"
                            $wtxt = "Inne sieci Wi-Fi na Twoim kanale lub kanałach sąsiednich: $near"
                            $wdet = @{ Detail = ("Widoczne sieci według kanałów:`r`n" + $grp) }
                            if ($near -ge 6) { Add-R 'PROBLEM' 'Wi-Fi' $wtxt 'Kanał jest bardzo zatłoczony – to częsta przyczyna skoków pingu. W ustawieniach routera zmień kanał na mniej zajęty (dla 5 GHz najlepiej 36-48 lub 149-161) albo przejdź na 5 GHz.' $wdet }
                            elseif ($near -ge 3) { Add-R 'UWAGA' 'Wi-Fi' $wtxt 'Kilka sieci dzieli Twój kanał. Zmiana kanału w routerze może zmniejszyć skoki pingu.' $wdet }
                            else { Add-R 'OK' 'Wi-Fi' $wtxt '' $wdet }
                        }
                    } catch {}
                }
                try {
                    $wp = Get-PowerSetting '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1' '12bbebe6-58d6-4636-95bb-3217ef867c1a'
                    if ($wp -and $wp.Ac -ne 0) {
                        Add-R 'UWAGA' 'Wi-Fi' 'Karta Wi-Fi ma włączone oszczędzanie energii (w planie zasilania)' 'Oszczędzanie energii karty Wi-Fi powoduje opóźnienia i skoki pingu. Ustawienie „Maksymalna wydajność” to eliminuje.' @{ Fix = 'pcfg'; FixTitle = 'Ustaw kartę Wi-Fi na maksymalną wydajność (admin)'; Data = [pscustomobject]@{ Sub = '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'; Set = '12bbebe6-58d6-4636-95bb-3217ef867c1a'; Value = 0; Ac = $wp.Ac } }
                    } elseif ($wp) { Add-R 'OK' 'Wi-Fi' 'Karta Wi-Fi: maksymalna wydajność w planie zasilania' '' }
                } catch {}
                if ($rx -ne $null -and $rx -gt 0) {
                    if ($rx -lt 100) { Add-R 'UWAGA' 'Wi-Fi' "Niska szybkość połączenia z routerem: $rx Mb/s" 'Niska szybkość radiowa zwykle oznacza słaby sygnał lub zakłócenia.' }
                    else { Add-R 'OK' 'Wi-Fi' "Szybkość połączenia z routerem: $rx Mb/s" '' }
                }
            } else {
                Add-R 'OK' 'Sieć' "Połączenie kablowe: $adName" ''
                $ls = "$($ad.LinkSpeed)"
                if ($ls -match '^\s*(10|100)\s*Mbps') {
                    Add-R 'UWAGA' 'Sieć' "Karta sieciowa działa tylko z prędkością $ls" 'Większość kart i routerów obsługuje 1 Gb/s. 100 Mb/s zwykle oznacza uszkodzony lub stary kabel (wymień na Cat5e/Cat6) albo zły port.'
                } elseif ($ls) { Add-R 'OK' 'Sieć' "Prędkość połączenia kablowego: $ls" '' }
            }
            $others = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and $_.ifIndex -ne $net.IfIndex -and $_.HardwareInterface })
            if (-not $net.IsWifi -and @($others | Where-Object { "$($_.InterfaceDescription) $($_.Name)" -match 'Wi-?Fi|Wireless|WLAN|802\.11' }).Count -gt 0) {
                Add-R 'INFO' 'Sieć' 'Masz kabel, ale Wi-Fi też jest połączone' 'Windows używa kabla, ale Wi-Fi w tle i tak skanuje sieci. Możesz rozłączyć Wi-Fi na czas grania.'
            }
        }
    } catch {}

    # ---------------------------------------------------------- 2. VPN, DNS, hosts
    Step 'Sprawdzam VPN, DNS i plik hosts...'
    try {
        $vpn = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and "$($_.InterfaceDescription) $($_.Name)" -match 'TAP-|WireGuard|NordLynx|Wintun|OpenVPN|Proton|Hamachi|ZeroTier|Radmin|Mullvad|Surfshark|ExpressVPN|AnyConnect|VPN|Tailscale' })
        if ($vpn.Count -gt 0) {
            Add-R 'UWAGA' 'Sieć' ('Aktywny VPN / tunel: ' + (($vpn | ForEach-Object { $_.Name }) -join ', ')) 'VPN zwykle dodaje kilka-kilkadziesiąt ms. Wyłącz go w jego aplikacji na czas grania (chyba że celowo poprawia trasę).'
        }
    } catch {}
    try {
        if ($net) {
            $mtu = (Get-NetIPInterface -InterfaceIndex $net.IfIndex -AddressFamily IPv4).NlMtu
            if ($mtu -and $mtu -lt 1400) { Add-R 'INFO' 'Sieć' "Niski MTU połączenia: $mtu" 'Niski MTU zwykle wynika z VPN lub PPPoE. Zwykle nie trzeba nic zmieniać, ale przy problemach z łączeniem warto to sprawdzić.' }
        }
    } catch {}
    try {
        $px = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        if ($px -and $px.ProxyEnable -eq 1 -and $px.ProxyServer) { Add-R 'INFO' 'Sieć' "Włączony serwer proxy: $($px.ProxyServer)" 'Proxy nie wpływa na ping w meczu, ale może spowalniać launcher i logowanie. Jeśli go nie znasz, wyłącz go.' @{ Open = 'ms-settings:network-proxy' } }
    } catch {}
    try {
        $boost = @(Get-Process | Where-Object { $_.ProcessName -match '(?i)gearup|exitlag|noping|wtfast|mudfish|haste|razercortex|wisegamebooster|gamefire|lagofast' } | ForEach-Object { $_.ProcessName } | Sort-Object -Unique)
        if ($boost.Count -gt 0) { Add-R 'INFO' 'Sieć' ('Działa program typu „booster” / VPN dla graczy: ' + ($boost -join ', ')) 'Takie programy przekierowują ruch gry. Czasem poprawiają trasę, czasem dokładają ms. Porównaj ping z włączonym i wyłączonym.' }
    } catch {}
    try {
        if ($net) {
            $dns = @((Get-DnsClientServerAddress -InterfaceIndex $net.IfIndex -AddressFamily IPv4).ServerAddresses)
            $sw = [Diagnostics.Stopwatch]::StartNew()
            $okDns = $true
            try { [void][System.Net.Dns]::GetHostAddresses('account-public-service-prod.ol.epicgames.com') } catch { $okDns = $false }
            $sw.Stop()
            $dnsTxt = 'Serwery DNS: ' + $(if ($dns.Count) { $dns -join ', ' } else { 'automatyczne' }) + " • odpowiedź $($sw.ElapsedMilliseconds) ms"
            if (-not $okDns) { Add-R 'PROBLEM' 'Sieć' 'DNS nie rozwiązuje adresów Epic Games' 'Bez DNS nie zalogujesz się do gry. Zrestartuj router albo ustaw DNS np. 1.1.1.1.' }
            elseif ($sw.ElapsedMilliseconds -gt 250) { Add-R 'INFO' 'Sieć' $dnsTxt 'Wolny DNS wydłuża logowanie i dobieranie gry, ale NIE wpływa na ping w trakcie meczu.' }
            else { Add-R 'OK' 'Sieć' $dnsTxt '' }
        }
    } catch {}
    try {
        $hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
        $hl = @(Get-Content -LiteralPath $hosts | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '(?i)epicgames|fortnite|unrealengine|easyanticheat|battleye' })
        if ($hl.Count -gt 0) {
            Add-R 'PROBLEM' 'Sieć' "Plik hosts zmienia adresy Epic/Fortnite ($($hl.Count) wpisów)" 'Takie wpisy (często z „optymalizatorów” lub cheatów) mogą psuć łączenie z grą. Usuń je z pliku hosts (wymaga uprawnień administratora).' @{ Detail = ($hl -join "`r`n") }
        }
    } catch {}

    # ---------------------------------------------------------- 3. Ping do routera
    if ($net) {
        Step "Ping do routera ($($net.Gateway))..."
        $gwSt = Test-PingSeries $net.Gateway 20 600
        if ($gwSt -and $gwSt.Avg -ne $null) {
            $txt = "Router: śr. $($gwSt.Avg) ms, jitter $($gwSt.Jitter) ms, strata $($gwSt.Loss)%"
            if ($gwSt.Loss -gt 0 -or $gwSt.Avg -gt 20 -or $gwSt.Jitter -gt 10) {
                Add-R 'PROBLEM' 'Ping' $txt 'Problem jest W TWOIM DOMU (Wi-Fi / router / kabel). Zrestartuj router, użyj kabla, sprawdź czy ktoś inny nie pobiera.'
            } elseif ($gwSt.Avg -gt 8 -or $gwSt.Jitter -gt 4) {
                Add-R 'UWAGA' 'Ping' $txt 'Opóźnienie do routera powinno wynosić ~1-3 ms (kabel) lub kilka ms (Wi-Fi).'
            } else { Add-R 'OK' 'Ping' $txt '' }
        } else {
            Add-R 'INFO' 'Ping' 'Router nie odpowiada na ping' 'Niektóre routery blokują ping – to nie musi być problem.'
        }
    } else { Step 'Ping do routera...' }

    # ---------------------------------------------------------- 4. Ping do serwera
    Step 'Ping do serwera Fortnite...'
    $sv = Test-PingSeries $target 30 1000
    if ($sv -and $sv.Avg -ne $null) {
        $txt = "Serwer Fortnite: śr. $($sv.Avg) ms (min $($sv.Min) / max $($sv.Max)), jitter $($sv.Jitter) ms, strata $($sv.Loss)%"
        $lvl = 'OK'; $tip = ''
        if ($sv.Avg -gt 80 -or $sv.Loss -ge 2 -or $sv.Jitter -gt 20) { $lvl = 'PROBLEM' }
        elseif ($sv.Avg -gt 45 -or $sv.Loss -gt 0 -or $sv.Jitter -gt 8) { $lvl = 'UWAGA' }
        if ($lvl -ne 'OK') {
            $homeOk = ($gwSt -and $gwSt.Avg -ne $null -and $gwSt.Loss -eq 0 -and $gwSt.Jitter -le 4)
            if ($homeOk) { $tip = 'Sieć domowa jest OK, więc problem leży dalej: dostawca internetu, trasa albo wybrany region. Zrób PEŁNY SKAN – pokaże, na którym odcinku trasy rośnie ping.' }
            else { $tip = 'Najpierw napraw sieć domową (patrz wynik pingu do routera).' }
            if ($sv.Loss -gt 0) { $tip += ' Utrata pakietów = teleportowanie się i lagi przy budowaniu.' }
        }
        Add-R $lvl 'Ping' $txt $tip
    } else {
        Add-R 'PROBLEM' 'Ping' "Brak odpowiedzi od $target" 'Sprawdź połączenie lub wybierz inny region.'
    }

    # ---------------------------------------------------------- 5. Ruch w tle
    Step 'Mierzę ruch sieciowy w tle (3 s)...'
    if ($net -and $net.Adapter) {
        try {
            $s1 = Get-NetAdapterStatistics -Name $net.Adapter.Name
            Wait-UI 3000
            $s2 = Get-NetAdapterStatistics -Name $net.Adapter.Name
            $down = [math]::Round(($s2.ReceivedBytes - $s1.ReceivedBytes) * 8 / 3 / 1MB, 2)
            $up = [math]::Round(($s2.SentBytes - $s1.SentBytes) * 8 / 3 / 1MB, 2)
            $txt = "Ruch w tle: pobieranie $down Mb/s, wysyłanie $up Mb/s"
            if ($down -gt 5 -or $up -gt 2) { Add-R 'PROBLEM' 'Ruch w tle' $txt 'Coś intensywnie korzysta z internetu (aktualizacje, pobieranie, chmura, stream). To bezpośrednio podnosi ping. Monitor zasobów > zakładka Sieć pokaże co.' @{ Open = 'resmon.exe' } }
            elseif ($down -gt 1 -or $up -gt 0.5) { Add-R 'UWAGA' 'Ruch w tle' $txt 'Niewielki ruch w tle. Jeśli nic nie pobierasz, sprawdź co to jest.' @{ Open = 'resmon.exe' } }
            else { Add-R 'OK' 'Ruch w tle' $txt '' }
        } catch {}
    }

    # ---------------------------------------------------------- 6. Programy
    Step 'Szukam programów obciążających łącze i komputer...'
    $allProcs = @(Get-Process)
    $names = @($allProcs | ForEach-Object { $_.ProcessName } | Sort-Object -Unique)
    foreach ($k in $HogsBad.Keys) {
        if ($names -contains $k) {
            Add-R 'PROBLEM' 'Programy' "Uruchomiony: $($HogsBad[$k])" 'Programy do pobierania i torrenty potrafią całkowicie zapchać łącze. Zamknij przed grą.' @{ Fix = 'hogs'; FixTitle = "Zamknij $($HogsBad[$k])"; Data = @($k) }
        }
    }
    $mk = @(); $mn = @()
    foreach ($k in $HogsMaybe.Keys) { if ($names -contains $k) { $mk += $k; $mn += $HogsMaybe[$k] } }
    $mn = @($mn | Sort-Object -Unique)
    if ($mk.Count -gt 0) {
        Add-R 'UWAGA' 'Programy' ('Mogą pobierać/synchronizować w tle: ' + ($mn -join ', ')) 'Launchery i chmury lubią pobierać aktualizacje w trakcie gry. Zamknij je na czas grania.' @{ Fix = 'hogs'; FixTitle = ('Zamknij: ' + ($mn -join ', ')); Data = $mk }
    }
    if ($names -contains 'EpicGamesLauncher') {
        Add-R 'INFO' 'Programy' 'Epic Games Launcher działa' 'Sprawdź w launcherze, czy nie pobiera aktualizacji innej gry podczas grania.'
    }
    if (($names -contains 'MoUsoCoreWorker') -or ($names -contains 'TiWorker')) {
        Add-R 'UWAGA' 'Programy' 'Windows Update prawdopodobnie pracuje w tle' 'Pozwól aktualizacjom się skończyć albo wstrzymaj je na czas grania (Windows Update > Wstrzymaj).' @{ Open = 'ms-settings:windowsupdate' }
    }
    if (($names -contains 'obs64') -or ($names -contains 'Streamlabs OBS') -or ($names -contains 'Streamlabs Desktop')) {
        Add-R 'INFO' 'Programy' 'OBS / Streamlabs jest uruchomiony' 'Streamowanie zużywa wysyłanie. Ustaw bitrate z zapasem (max ~70% prędkości wysyłania).'
    }
    $ov = @()
    if ($names -contains 'Discord') { $ov += 'Discord' }
    if ($names -contains 'GameBar') { $ov += 'Xbox Game Bar' }
    if ($names -contains 'NVIDIA Overlay') { $ov += 'NVIDIA Overlay' }
    if ($names -contains 'RTSS') { $ov += 'RivaTuner' }
    if ($names -contains 'MSIAfterburner') { $ov += 'MSI Afterburner' }
    if ($names -contains 'overwolf') { $ov += 'Overwolf' }
    if ($ov.Count -gt 0) {
        Add-R 'INFO' 'Programy' ('Nakładki: ' + ($ov -join ', ')) 'Nakładki mogą minimalnie zwiększać opóźnienie. Wyłącz w ich ustawieniach te, których nie używasz w grze.'
    }
    $browsers = @($allProcs | Where-Object { $_.ProcessName -match '^(chrome|msedge|firefox|opera|opera_gx|brave|vivaldi)$' })
    if ($browsers.Count -gt 0) {
        $bmem = ($browsers | Measure-Object WorkingSet64 -Sum).Sum
        if ($bmem -gt 1.5GB) {
            Add-R 'UWAGA' 'Programy' "Przeglądarka zajmuje $(Fmt-Size $bmem) RAM" 'Zamknij zbędne karty (szczególnie wideo/streamy) przed grą – zwalnia to pamięć i łącze.' @{ Open = 'taskmgr.exe' }
        }
    }
    $miners = @($allProcs | Where-Object { $_.ProcessName -match $MinerRx })
    if ($miners.Count -gt 0) {
        Add-R 'PROBLEM' 'Bezpieczeństwo' ('Wykryto program do kopania kryptowalut: ' + (($miners | ForEach-Object { $_.ProcessName } | Sort-Object -Unique) -join ', ')) 'Koparki obciążają kartę graficzną i procesor na 100%. Jeśli tego nie instalowałeś, to prawdopodobnie wirus – zrób pełne skanowanie antywirusem.' @{ Open = 'windowsdefender://threat' }
    }
    $tmpRun = @($allProcs | Where-Object { $_.Path -and ($_.Path -like "$env:TEMP\*") -and ($_.Path -like '*.exe') })
    if ($tmpRun.Count -gt 0) {
        Add-R 'INFO' 'Bezpieczeństwo' ('Programy uruchomione z folderu tymczasowego: ' + (($tmpRun | ForEach-Object { $_.ProcessName } | Sort-Object -Unique) -join ', ')) 'Często to zwykłe instalatory, ale tak działa też część wirusów. Jeśli nic nie instalujesz, sprawdź je antywirusem.' @{ Detail = (($tmpRun | ForEach-Object { $_.Path } | Sort-Object -Unique) -join "`r`n") }
    }

    # ---------------------------------------------------------- 7. CPU, RAM
    Step 'Sprawdzam procesor i pamięć...'
    try {
        $cpu = [math]::Round((Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average, 0)
        $cores = [Environment]::ProcessorCount
        $top = @(Get-CimInstance Win32_PerfFormattedData_PerfProc_Process |
            Where-Object { $_.Name -ne '_Total' -and $_.Name -ne 'Idle' } |
            Sort-Object PercentProcessorTime -Descending | Select-Object -First 8)
        $topTxt = ($top | Where-Object { ($_.PercentProcessorTime / $cores) -ge 5 } | Select-Object -First 3 | ForEach-Object { "$($_.Name -replace '#\d+$','') $([math]::Round($_.PercentProcessorTime / $cores))%" }) -join ', '
        $cpuDet = ($top | ForEach-Object { '{0,-36} {1,5}%   {2,9}' -f ($_.Name -replace '#\d+$', ''), [math]::Round($_.PercentProcessorTime / $cores), (Fmt-Size $_.WorkingSetPrivate) }) -join "`r`n"
        $txt = "Obciążenie CPU: $cpu%"
        if ($topTxt) { $txt += " (najwięcej: $topTxt)" }
        $dx = @{ Open = 'taskmgr.exe'; Detail = ("Proces                               CPU     Pamięć`r`n" + $cpuDet) }
        if ($cpu -ge 85) { Add-R 'PROBLEM' 'Wydajność' $txt 'Procesor jest zajęty – spadki FPS i większe opóźnienie. Zamknij zbędne programy.' $dx }
        elseif ($cpu -ge 50) { Add-R 'UWAGA' 'Wydajność' $txt 'Dość duże obciążenie, zanim gra w ogóle ruszyła.' $dx }
        else { Add-R 'OK' 'Wydajność' $txt '' @{ Detail = $dx.Detail } }
    } catch {}
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        $tot = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        $used = [math]::Round(100 * (1 - $os.FreePhysicalMemory / $os.TotalVisibleMemorySize), 0)
        $txt = "Pamięć RAM: zajęte $used% z $tot GB"
        if ($used -ge 90) { Add-R 'PROBLEM' 'Wydajność' $txt 'Brak wolnej pamięci = przycięcia. Zamknij przeglądarkę i inne ciężkie programy.' @{ Open = 'taskmgr.exe' } }
        elseif ($used -ge 75) { Add-R 'UWAGA' 'Wydajność' $txt 'Mało wolnej pamięci przed uruchomieniem gry.' @{ Open = 'taskmgr.exe' } }
        else { Add-R 'OK' 'Wydajność' $txt '' }
        if ($tot -lt 7.5) { Add-R 'UWAGA' 'Wydajność' "Tylko $tot GB RAM" 'Fortnite najlepiej działa z 16 GB RAM.' }
        $mods = @(Get-CimInstance Win32_PhysicalMemory)
        if ($mods.Count -eq 1 -and $tot -ge 7) {
            Add-R 'INFO' 'Wydajność' "Jedna kość RAM ($(Fmt-Size $mods[0].Capacity))" 'Jedna kość = pamięć w trybie single channel, co w grach potrafi obniżyć FPS nawet o 10-20%. Dwie kości (dual channel) są lepsze.'
        }
        $up = (Get-Date) - $os.LastBootUpTime
        if ($up.TotalDays -ge 7) { Add-R 'UWAGA' 'System' "Komputer działa bez restartu od $([math]::Floor($up.TotalDays)) dni" 'Długi czas pracy bez restartu sprzyja wyciekom pamięci i spowolnieniom. Uruchom ponownie komputer przed graniem.' }
        else { Add-R 'OK' 'System' "Ostatni restart: $([math]::Floor($up.TotalDays)) dni temu" '' }
    } catch {}

    # ---------------------------------------------------------- 8. System
    Step 'Sprawdzam system Windows...'
    try {
        $pfu = @(Get-CimInstance Win32_PageFileUsage)
        $csys = Get-CimInstance Win32_ComputerSystem
        if ($pfu.Count -eq 0 -and -not $csys.AutomaticManagedPagefile) { Add-R 'UWAGA' 'System' 'Plik stronicowania (pamięć wirtualna) jest wyłączony' 'Bez pliku stronicowania Fortnite może się wysypywać przy braku RAM. Ustaw „Automatycznie zarządzaj”.' @{ Open = 'SystemPropertiesPerformance.exe' } }
    } catch {}
    try {
        $cm = Get-PowerSetting '54533251-82be-4824-96c1-47b60b740d00' 'bc5038f7-23e0-4960-96da-33abaf5935ec'
        if ($cm -and $cm.Ac -lt 100) {
            Add-R 'PROBLEM' 'Zasilanie' "Procesor ograniczony do $($cm.Ac)% mocy (maks. stan procesora)" 'Plan zasilania nie pozwala procesorowi pracować na pełnej mocy – to obniża FPS i zwiększa opóźnienie.' @{ Fix = 'pcfg'; FixTitle = 'Pozwól procesorowi pracować na 100% (admin)'; Data = [pscustomobject]@{ Sub = '54533251-82be-4824-96c1-47b60b740d00'; Set = 'bc5038f7-23e0-4960-96da-33abaf5935ec'; Value = 100; Ac = $cm.Ac } }
        }
    } catch {}
    try {
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $build = [int]$cv.CurrentBuild
        $osName = "$($cv.ProductName)"
        if ($build -ge 22000) { $osName = $osName -replace 'Windows 10', 'Windows 11' }
        Add-R 'INFO' 'System' "$osName $($cv.DisplayVersion) (kompilacja $build)" ''
        $script:WinBuild = $build
    } catch { $script:WinBuild = 0 }
    $pending = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
    if ($pending) { Add-R 'UWAGA' 'System' 'Windows czeka na ponowne uruchomienie (aktualizacje)' 'Niedokończone aktualizacje potrafią pracować w tle. Uruchom ponownie komputer.' }
    try {
        $st = @(Get-CimInstance Win32_StartupCommand)
        $stTxt = ($st | ForEach-Object { $_.Name } | Sort-Object -Unique) -join "`r`n"
        if ($st.Count -ge 10) { Add-R 'UWAGA' 'System' "Dużo programów w autostarcie: $($st.Count)" 'Wyłącz zbędne programy uruchamiane razem z Windows.' @{ Open = 'ms-settings:startupapps'; Detail = $stTxt } }
        else { Add-R 'OK' 'System' "Programy w autostarcie: $($st.Count)" '' @{ Detail = $stTxt } }
    } catch {}
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        if ($mp.AntivirusEnabled -and -not $mp.RealTimeProtectionEnabled) {
            Add-R 'UWAGA' 'Bezpieczeństwo' 'Ochrona antywirusowa w czasie rzeczywistym jest wyłączona' 'Bez ochrony łatwo złapać koparkę lub inny wirus, który zjada wydajność.' @{ Open = 'windowsdefender://threat' }
        }
        if ($mp.QuickScanAge -ne $null -and $mp.QuickScanAge -gt 14 -and $mp.QuickScanAge -lt 10000) {
            Add-R 'INFO' 'Bezpieczeństwo' "Ostatnie szybkie skanowanie antywirusem: $($mp.QuickScanAge) dni temu" 'Zrób szybkie skanowanie – wirusy (np. koparki) potrafią mocno spowolnić komputer.' @{ Open = 'windowsdefender://threat' }
        }
    } catch {}
    try {
        $dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction Stop
        if (@($dg.SecurityServicesRunning) -contains 2) {
            Add-R 'INFO' 'System' 'Włączona izolacja rdzenia (integralność pamięci / HVCI)' 'To zabezpieczenie może obniżyć FPS o kilka procent. Aplikacja go NIE wyłącza (to funkcja bezpieczeństwa) – decyzja należy do Ciebie.' @{ Open = 'windowsdefender://coreisolation' }
        }
    } catch {}

    # ---------------------------------------------------------- 9. Zasilanie
    Step 'Sprawdzam zasilanie...'
    try {
        $pc = (powercfg /getactivescheme) -join ' '
        $guid = ''
        if ($pc -match $GuidRx) { $guid = $matches[1].ToLower() }
        $pname = ''
        if ($pc -match '\((.+)\)') { $pname = $matches[1] }
        $fx = @{ Fix = 'power'; FixTitle = 'Ustaw plan zasilania „Wysoka wydajność”' }
        if ($guid -eq 'a1841308-3541-4fab-bc81-f71556f20b4a') { Add-R 'PROBLEM' 'Zasilanie' 'Plan zasilania: Oszczędzanie energii' 'Procesor jest dławiony.' $fx }
        elseif ($guid -eq '381b4222-f694-41f0-9685-ff5bb260df2e') { Add-R 'UWAGA' 'Zasilanie' 'Plan zasilania: Zrównoważony' 'Dla grania lepszy jest plan Wysoka wydajność (szybsze taktowanie CPU, mniej mikroprzycięć).' $fx }
        elseif ($guid -eq $HighPerf) { Add-R 'OK' 'Zasilanie' 'Plan zasilania: Wysoka wydajność' '' }
        elseif ($guid -eq 'e9a42b02-d5df-448d-aa00-03f14749eb61') { Add-R 'OK' 'Zasilanie' 'Plan zasilania: Najwyższa wydajność' '' }
        else { Add-R 'INFO' 'Zasilanie' "Plan zasilania: $pname" 'Niestandardowy plan (np. producenta laptopa). Upewnij się, że to tryb wydajności.' @{ Open = 'ms-settings:powersleep' } }
        $bat = @(Get-CimInstance Win32_Battery)
        if ($bat.Count -gt 0) {
            if ($bat[0].BatteryStatus -eq 1) { Add-R 'PROBLEM' 'Zasilanie' 'Laptop działa na baterii' 'Na baterii laptop mocno obcina wydajność CPU i GPU. Podłącz ładowarkę.' }
            else { Add-R 'OK' 'Zasilanie' 'Laptop podłączony do zasilania' '' }
        }
    } catch {}

    # ---------------------------------------------------------- 10. Ustawienia Windows dla gier
    Step 'Sprawdzam ustawienia Windows dla gier...'
    try {
        $gm = Get-RegValue 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled'
        if ($gm -ne $null -and [int]$gm -eq 0) { Add-R 'UWAGA' 'Windows' 'Tryb gry jest wyłączony' 'Tryb gry ogranicza aktualizacje i procesy w tle podczas grania.' @{ Fix = 'gamemode'; FixTitle = 'Włącz tryb gry Windows' } }
        else { Add-R 'OK' 'Windows' 'Tryb gry włączony' '' }
    } catch {}
    try {
        $hc = Get-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'HistoricalCaptureEnabled'
        if ($hc -ne $null -and [int]$hc -eq 1) {
            Add-R 'UWAGA' 'Windows' 'Nagrywanie w tle (Xbox Game Bar) jest włączone' 'Ciągłe nagrywanie ostatnich minut obciąża kartę graficzną i dysk.' @{ Fix = 'dvr'; FixTitle = 'Wyłącz nagrywanie w tle (Xbox Game Bar)' }
        }
    } catch {}
    try {
        $hags = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode'
        if ($hags -ne $null) {
            $hs = 'wyłączone'
            if ([int]$hags -eq 2) { $hs = 'włączone' }
            Add-R 'INFO' 'Windows' "Planowanie GPU z akceleracją sprzętową: $hs" 'Przy kartach NVIDIA RTX z Frame Generation musi być włączone; w innych przypadkach warto przetestować obie opcje.' @{ Open = 'ms-settings:display-advancedgraphics' }
        }
    } catch {}
    try {
        if ($script:WinBuild -ge 22000) {
            $dxs = [string](Get-RegValue $GpuPrefKey 'DirectXUserGlobalSettings')
            if ($dxs -notmatch 'SwapEffectUpgradeEnable=1') {
                Add-R 'UWAGA' 'Windows' 'Wyłączone „Optymalizacje gier w oknie”' 'Ta opcja Windows 11 zmniejsza opóźnienie w trybie okna i pełnego ekranu w oknie.' @{ Fix = 'winopt'; FixTitle = 'Włącz optymalizacje gier w oknie (Windows 11)' }
            } else { Add-R 'OK' 'Windows' 'Optymalizacje gier w oknie włączone' '' }
        }
    } catch {}
    try {
        $ms = [string](Get-RegValue $MouseKey 'MouseSpeed')
        if ($ms -and $ms -ne '0') {
            Add-R 'INFO' 'Windows' 'Włączona „Podwyższona precyzja wskaźnika” (akceleracja myszy)' 'Fortnite używa surowego wejścia myszy, więc w grze to nie przeszkadza, ale w menu i innych grach celowanie jest mniej powtarzalne. Większość graczy ją wyłącza.' @{ Fix = 'mouse'; FixTitle = 'Wyłącz akcelerację myszy w Windows' }
        }
    } catch {}

    # ---------------------------------------------------------- 11. Karta sieciowa
    Step 'Sprawdzam kartę sieciową...'
    if ($net -and $net.Adapter) {
        try {
            $an = $net.Adapter.Name
            $adv = @(Get-NetAdapterAdvancedProperty -Name $an |
                Where-Object { $_.RegistryKeyword -match '^\*?EEE$|EEELinkAdvertisement|AdvancedEEE|GreenEthernet|PowerSavingMode|^\*?SelectiveSuspend$|EnableGreenEthernet|SavePowerNowEnabled|ULPMode' -and "$($_.RegistryValue)" -ne '0' })
            if ($adv.Count -gt 0) {
                $props = @($adv | ForEach-Object { [pscustomobject]@{ Keyword = $_.RegistryKeyword; Value = "$($_.RegistryValue)" } })
                Add-R 'UWAGA' 'Karta sieciowa' ('Oszczędzanie energii karty: ' + (($adv | ForEach-Object { $_.DisplayName }) -join ', ')) 'Funkcje typu Energy Efficient Ethernet / Green Ethernet mogą powodować mikroopóźnienia.' @{ Fix = 'nic_eee'; FixTitle = 'Wyłącz oszczędzanie energii karty sieciowej (admin)'; Data = [pscustomobject]@{ Adapter = $an; Props = $props } }
            }
            $pm = Get-NetAdapterPowerManagement -Name $an
            if ($pm -and "$($pm.AllowComputerToTurnOffDevice)" -eq 'Enabled') {
                Add-R 'UWAGA' 'Karta sieciowa' 'Windows może usypiać kartę sieciową, by oszczędzać energię' 'Może to powodować chwilowe zrywy połączenia.' @{ Fix = 'nic_pm'; FixTitle = 'Nie pozwalaj Windows usypiać karty sieciowej (admin)'; Data = [pscustomobject]@{ Adapter = $an } }
            }
            $drvDate = $net.Adapter.DriverDate
            if ($drvDate) {
                $age = ((Get-Date) - [datetime]$drvDate).TotalDays
                if ($age -gt 1095) { Add-R 'INFO' 'Karta sieciowa' "Sterownik karty sieciowej ma ponad 3 lata ($([datetime]$drvDate | Get-Date -Format 'yyyy-MM-dd'))" 'Nowszy sterownik od producenta płyty głównej / karty (Intel, Realtek, Killer) bywa stabilniejszy.' }
            }
        } catch {}
    }

    # ---------------------------------------------------------- 12. GPU i monitor
    Step 'Sprawdzam kartę graficzną i monitor...'
    $hz = 0
    try {
        $vc = @(Get-CimInstance Win32_VideoController)
        $hz = [int](($vc | Measure-Object CurrentRefreshRate -Maximum).Maximum)
        if ($hz -lt 24) { $hz = 0 }
        $dgpu = $vc | Where-Object { $_.Name -match 'NVIDIA|Radeon RX|Radeon Pro|Intel Arc' } | Select-Object -First 1
        $main = $dgpu
        if (-not $main) { $main = $vc | Select-Object -First 1 }
        if ($hz -gt 0 -and $hz -le 60) { Add-R 'UWAGA' 'Obraz' "Odświeżanie monitora: $hz Hz" 'Jeśli monitor obsługuje 144/165/240 Hz, włącz to w Ustawieniach ekranu > Ekran zaawansowany. Sprawdź też, czy kabel to DisplayPort/HDMI 2.0+, a nie stary HDMI.' @{ Open = 'ms-settings:display' } }
        elseif ($hz -gt 60) { Add-R 'OK' 'Obraz' "Odświeżanie monitora: $hz Hz" '' }
        if ($main) {
            $tip = ''
            if ($main.Name -match 'NVIDIA') { $tip = 'W Fortnite włącz NVIDIA Reflex: „Włączone + Boost” (Ustawienia > Grafika).' }
            elseif ($main.Name -match 'AMD|Radeon') { $tip = 'Włącz AMD Anti-Lag w AMD Software.' }
            Add-R 'INFO' 'Obraz' "Karta graficzna: $($main.Name)" $tip
            if ($main.Name -match '^Microsoft (Basic Display|Basic Render)') {
                Add-R 'PROBLEM' 'Obraz' 'Brak sterownika karty graficznej (działa podstawowy sterownik Microsoft)' 'Bez właściwego sterownika gra działa bardzo słabo albo wcale. Zainstaluj sterownik od producenta karty (NVIDIA / AMD / Intel).' @{ Open = 'https://www.nvidia.com/pl-pl/drivers/' }
            }
            elseif ($main.DriverDate -and ([datetime]$main.DriverDate).Year -lt 2012) {
                Add-R 'INFO' 'Obraz' "Sterownik karty graficznej: $($main.DriverVersion)" 'Ten sterownik nie podaje prawdziwej daty wydania (typowe dla wirtualnych kart lub sterowników systemowych).'
            }
            elseif ($main.DriverDate) {
                $age = [math]::Floor(((Get-Date) - [datetime]$main.DriverDate).TotalDays)
                $url = 'https://www.nvidia.com/pl-pl/drivers/'
                if ($main.Name -match 'AMD|Radeon') { $url = 'https://www.amd.com/pl/support/download/drivers.html' }
                elseif ($main.Name -match 'Intel') { $url = 'https://www.intel.com/content/www/us/en/download-center/home.html' }
                if ($age -gt 180) { Add-R 'UWAGA' 'Obraz' "Sterownik karty graficznej ma $age dni ($($main.DriverVersion))" 'Nowe sterowniki często poprawiają wydajność w Fortnite. Pobierz najnowszy od producenta.' @{ Open = $url } }
                else { Add-R 'OK' 'Obraz' "Sterownik karty graficznej: $age dni ($($main.DriverVersion))" '' }
            }
        }
        $nvsmi = Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'
        if (Test-Path -LiteralPath $nvsmi) {
            $q = & $nvsmi --query-gpu=temperature.gpu,utilization.gpu,pstate,power.draw --format=csv,noheader,nounits 2>$null | Select-Object -First 1
            if ($q) {
                $parts = @($q -split ',\s*')
                $temp = [int]$parts[0]; $util = [int]$parts[1]
                $txt = "GPU NVIDIA: $temp°C, obciążenie $util%, stan $($parts[2])"
                if ($temp -ge 85) { Add-R 'PROBLEM' 'Obraz' $txt 'Karta jest bardzo gorąca, zanim gra ruszyła. Wyczyść komputer z kurzu i sprawdź wentylatory.' }
                elseif ($util -ge 40 -and -not (Test-FortniteRunning)) { Add-R 'UWAGA' 'Obraz' $txt 'Karta graficzna jest mocno obciążona bez gry – coś w tle jej używa (przeglądarka, nagrywanie, a nawet koparka).' @{ Open = 'taskmgr.exe' } }
                else { Add-R 'OK' 'Obraz' $txt '' }
            }
        }
        $hasIgpu = @($vc | Where-Object { $_.Name -match 'Intel\(R\) (UHD|Iris|HD)|AMD Radeon\(TM\) Graphics|Radeon\(TM\) \d+M|Radeon Graphics' }).Count -gt 0
        $script:HybridGpu = ($hasIgpu -and $dgpu)
    } catch {}
    $script:Hz = $hz

    # ---------------------------------------------------------- 13. Instalacja Fortnite i dyski
    Step 'Sprawdzam instalację Fortnite i dyski...'
    $script:VramGB = 0
    try {
        $vmax = [long]0
        foreach ($gk in @(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue)) {
            try {
                $qw = $gk.GetValue('HardwareInformation.qwMemorySize')
                if ($qw -eq $null) { $qw = $gk.GetValue('HardwareInformation.MemorySize') }
                if ($qw -is [byte[]]) { $qw = [BitConverter]::ToInt64(($qw + (New-Object byte[] 8))[0..7], 0) }
                if ($qw -ne $null -and [long]$qw -gt $vmax) { $vmax = [long]$qw }
            } catch {}
        }
        if ($vmax -gt 0) {
            $script:VramGB = [math]::Round($vmax / 1GB, 1)
            if ($script:VramGB -lt 3.5) { Add-R 'UWAGA' 'Obraz' "Pamięć karty graficznej: $($script:VramGB) GB" 'Mało pamięci graficznej. W Fortnite wybierz tryb renderowania „Wydajność” (Performance) i niższe tekstury – inaczej będą przycięcia.' }
            else { Add-R 'OK' 'Obraz' "Pamięć karty graficznej: $($script:VramGB) GB" '' }
        }
    } catch {}
    $fnp = @(Get-Process -Name 'FortniteClient-Win64-Shipping' -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($fnp.Count -gt 0) {
        $fp = $fnp[0]
        $pri = "$($fp.PriorityClass)"
        $ftxt = "Fortnite działa teraz: RAM $(Fmt-Size $fp.WorkingSet64), priorytet $pri"
        if ($pri -match 'Idle|BelowNormal') { Add-R 'UWAGA' 'Fortnite' $ftxt 'Fortnite ma obniżony priorytet – inne programy mogą mu zabierać procesor.' }
        else { Add-R 'INFO' 'Fortnite' $ftxt 'Skan w trakcie gry: wyniki ruchu sieciowego i obciążenia uwzględniają samą grę.' }
    }
    $fn = Get-FortniteInstall
    $drives = @('C')
    if ($fn -and $fn.Path) {
        $fl = $fn.Path.Substring(0, 1).ToUpper()
        if ($drives -notcontains $fl) { $drives += $fl }
        $sz = ''
        if ($fn.Size -gt 0) { $sz = ", $(Fmt-Size $fn.Size)" }
        Add-R 'INFO' 'Fortnite' "Fortnite zainstalowany w: $($fn.Path)" "Wersja $($fn.Version)$sz."
        try {
            $acf = @()
            foreach ($acRoot in @('HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers', 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers')) {
                $av = [string](Get-RegValue $acRoot $fn.Exe)
                if ($av) { $acf += $av.Trim() }
            }
            if ($acf.Count -gt 0) {
                $acs = $acf -join ' '
                if ($acs -match 'WIN[0-9]|VISTA|XP|256COLOR|640X480|RUNASADMIN') { Add-R 'UWAGA' 'Fortnite' "Fortnite ma ustawiony tryb zgodności: $acs" 'Tryby zgodności (np. Windows 7, uruchom jako administrator) mogą powodować problemy i spadki wydajności. Usuń je we Właściwościach pliku gry > Zgodność.' }
                else { Add-R 'INFO' 'Fortnite' "Flagi zgodności Fortnite: $acs" 'Np. wyłączone optymalizacje pełnoekranowe – to zwykle świadoma zmiana i nie przeszkadza.' }
            }
        } catch {}
        if (-not (Test-Path -LiteralPath $fn.Exe)) {
            Add-R 'UWAGA' 'Fortnite' 'Nie znaleziono pliku gry w folderze instalacji' 'Zweryfikuj pliki gry: Epic Games Launcher > Biblioteka > Fortnite > ... > Zarządzaj > Weryfikuj.'
        } elseif ($script:HybridGpu) {
            $pref = [string](Get-RegValue $GpuPrefKey $fn.Exe)
            if ($pref -notmatch 'GpuPreference=2') {
                Add-R 'PROBLEM' 'Fortnite' 'Fortnite może działać na zintegrowanej (słabszej) karcie graficznej' 'Masz dwie karty graficzne (typowe w laptopach). Ustawienie Fortnite na kartę „Wysoka wydajność” może dać ogromny skok FPS.' @{ Fix = 'gpu_pref'; FixTitle = 'Ustaw Fortnite na mocniejszą kartę graficzną'; Data = $fn.Exe }
            } else { Add-R 'OK' 'Fortnite' 'Fortnite ustawiony na mocniejszą kartę graficzną' '' }
        }
    } else {
        Add-R 'INFO' 'Fortnite' 'Nie znaleziono instalacji Fortnite w Epic Games Launcher' 'Jeśli grasz przez GeForce NOW / Xbox Cloud, ping zależy od serwerów streamingu, a nie od tego komputera.'
    }
    foreach ($dl in $drives) {
        try {
            $di = New-Object System.IO.DriveInfo($dl)
            if (-not $di.IsReady) { continue }
            $pct = [math]::Round(100 * $di.AvailableFreeSpace / $di.TotalSize)
            $kind = Get-DiskKind $dl
            $kt = ''
            if ($kind -and $kind -ne 'Unspecified') { $kt = " • $kind" }
            $txt = "Dysk $($dl): wolne $(Fmt-Size $di.AvailableFreeSpace) z $(Fmt-Size $di.TotalSize) ($pct%)$kt"
            if ($di.AvailableFreeSpace -lt 10GB -or $pct -lt 8) { Add-R 'PROBLEM' 'Dysk' $txt 'Prawie pełny dysk spowalnia system i aktualizacje gry. Zwolnij miejsce.' @{ Open = 'ms-settings:storagesense' } }
            elseif ($di.AvailableFreeSpace -lt 30GB -or $pct -lt 15) { Add-R 'UWAGA' 'Dysk' $txt 'Mało miejsca – aktualizacje Fortnite potrzebują zapasu.' @{ Open = 'ms-settings:storagesense' } }
            else { Add-R 'OK' 'Dysk' $txt '' }
            if ($fn -and $fn.Path -and $fn.Path.Substring(0, 1).ToUpper() -eq $dl -and $kind -eq 'HDD') {
                Add-R 'PROBLEM' 'Dysk' "Fortnite jest na dysku HDD ($($dl):)" 'Na HDD Fortnite długo się ładuje i doczytuje tekstury w trakcie gry (przycięcia, niewidzialne budowle). Przenieś grę na SSD.'
            }
        } catch {}
    }

    # ---------------------------------------------------------- 14. Pliki Fortnite (ustawienia, logi, awarie) + pliki tymczasowe
    Step 'Skanuję pliki Fortnite (ustawienia, logi, awarie)...'
    if (Test-Path -LiteralPath $FnIni) {
        $t = [IO.File]::ReadAllText($FnIni)
        if ($t -match '(?mi)^\s*bUseVSync\s*=\s*True') {
            Add-R 'PROBLEM' 'Fortnite' 'Synchronizacja pionowa (VSync) jest WŁĄCZONA' 'VSync mocno zwiększa input lag.' @{ Fix = 'fn_vsync'; FixTitle = 'Wyłącz VSync w Fortnite' }
        } elseif ($t -match '(?mi)^\s*bUseVSync\s*=\s*False') { Add-R 'OK' 'Fortnite' 'VSync wyłączony' '' }

        $fr = Read-IniValue $t 'FrameRateLimit'
        if ($fr) {
            $fps = [int][math]::Round([double]::Parse(($fr -replace '[^\d\.]', ''), [Globalization.CultureInfo]::InvariantCulture))
            if ($fps -eq 0) { Add-R 'INFO' 'Fortnite' 'Limit FPS: bez limitu' 'Bez limitu jest OK. Stały limit (np. równy Hz monitora) daje równiejsze opóźnienie.' }
            elseif ($hz -gt 0 -and $fps -lt $hz) { Add-R 'UWAGA' 'Fortnite' "Limit FPS ($fps) jest niższy niż odświeżanie monitora ($hz Hz)" 'Za niski limit FPS zwiększa opóźnienie.' @{ Fix = 'fn_fps'; FixTitle = "Ustaw limit FPS w Fortnite na $hz"; Data = $hz } }
            else { Add-R 'OK' 'Fortnite' "Limit FPS: $fps" '' }
        }

        $fsm = -1
        $v1 = Read-IniValue $t 'LastConfirmedFullscreenMode'
        if ($v1 -eq $null) { $v1 = Read-IniValue $t 'FullscreenMode' }
        if ($v1 -ne $null) { $fsm = [int]$v1 }
        $fx = @{ Fix = 'fn_fullscreen'; FixTitle = 'Ustaw w Fortnite tryb „Pełny ekran”' }
        if ($fsm -eq 0) { Add-R 'OK' 'Fortnite' 'Tryb okna: Pełny ekran' '' }
        elseif ($fsm -eq 1) { Add-R 'UWAGA' 'Fortnite' 'Tryb okna: Pełny ekran w oknie' 'Prawdziwy „Pełny ekran” zwykle daje najniższe opóźnienie.' $fx }
        elseif ($fsm -eq 2) { Add-R 'UWAGA' 'Fortnite' 'Tryb okna: W oknie' 'Tryb okienkowy zwiększa opóźnienie.' $fx }

        $rhi = Read-IniValue $t 'PreferredRHI'
        if ($rhi -and $rhi -match 'dx12' -and $script:VramGB -gt 0 -and $script:VramGB -lt 4) { Add-R 'UWAGA' 'Fortnite' "Tryb renderowania DirectX 12 przy $($script:VramGB) GB pamięci karty" 'Na słabszej karcie tryb „Wydajność” (Performance) da dużo więcej FPS i mniej przycięć. Zmień w grze: Grafika > Tryb renderowania.' }
        elseif ($rhi) { Add-R 'INFO' 'Fortnite' "Tryb renderowania: $rhi" 'Na słabszym sprzęcie tryb „Wydajność” (Performance) daje dużo więcej FPS = mniejsze opóźnienie. Zmienisz go w grze: Grafika > Tryb renderowania.' }

        $heavy = @()
        foreach ($kv in @(@('sg.ShadowQuality', 'Cienie'), @('sg.GlobalIlluminationQuality', 'Oświetlenie globalne (Lumen)'), @('sg.ReflectionQuality', 'Odbicia'))) {
            $val = Read-IniValue $t $kv[0]
            if ($val -ne $null -and [int]$val -ge 2) { $heavy += "$($kv[1]): $val" }
        }
        $rt = Read-IniValue $t 'bRayTracing'
        if ($rt -eq 'True') { $heavy += 'Ray tracing: włączony' }
        if ($heavy.Count -gt 0) {
            Add-R 'UWAGA' 'Fortnite' ('Ciężkie ustawienia grafiki: ' + ($heavy -join ', ')) 'Cienie, Lumen, odbicia i ray tracing zjadają najwięcej FPS. Gracze rywalizacyjni ustawiają je na Niskie/Wył. (skala w pliku: 0 = niskie, 3 = epickie).' @{ Fix = 'fn_comp'; FixTitle = 'Ustaw cienie, oświetlenie i odbicia w Fortnite na niskie (ray tracing wył.)' }
        }
        $res3d = Read-IniValue $t 'sg.ResolutionQuality'
        if ($res3d) {
            $r3 = [double]::Parse(($res3d -replace '[^\d\.]', ''), [Globalization.CultureInfo]::InvariantCulture)
            if ($r3 -lt 70) { Add-R 'INFO' 'Fortnite' "Rozdzielczość 3D: $([math]::Round($r3))%" 'Niska rozdzielczość 3D zwiększa FPS kosztem ostrości – to świadomy wybór.' }
        }
    } else {
        Add-R 'INFO' 'Fortnite' 'Nie znaleziono pliku ustawień Fortnite' 'Uruchom grę raz na tym koncie Windows, żeby skaner mógł sprawdzić ustawienia grafiki.'
    }

    Step-Sub 'Czytam log ostatniej sesji Fortnite...'
    $lg = Read-FnLog
    if ($lg) {
        $ago = [math]::Floor(((Get-Date) - $lg.Date).TotalDays)
        $when = if ($ago -eq 0) { 'dzisiaj' } elseif ($ago -eq 1) { 'wczoraj' } else { "$ago dni temu" }
        $part = ''
        if ($lg.Partial) { $part = ' (przeczytano część pliku)' }
        $logDet = "Plik: $FnSaved\Logs\FortniteGame.log ($(Fmt-Size $lg.Size))$part`r`nOstatnia sesja: $when`r`nLinie: $($lg.Lines)`r`nPrzycięcia (hitch): $($lg.Hitches)`r`nBłędy połączenia: $($lg.NetErr)`r`nOstrzeżenia sieci: $($lg.NetWarn)"
        if ($lg.Region) { $logDet += "`r`nRegion w logu: $($lg.Region)"; $script:LogRegion = $lg.Region }
        if ($lg.Samples.Count) { $logDet += "`r`n`r`nPrzykładowe błędy:`r`n" + ($lg.Samples -join "`r`n") }
        $txt = "Log ostatniej sesji ($when): $($lg.NetErr) błędów połączenia, $($lg.Hitches) przycięć"
        if ($lg.NetErr -ge 3) { Add-R 'PROBLEM' 'Fortnite' $txt 'Gra zapisała zerwania lub błędy połączenia z serwerem – to wskazuje na niestabilne łącze (straty pakietów / Wi-Fi).' @{ Detail = $logDet } }
        elseif ($lg.NetErr -gt 0 -or $lg.Hitches -gt 50) { Add-R 'UWAGA' 'Fortnite' $txt 'Pojedyncze błędy połączenia lub sporo przycięć. Przycięcia częściej wynikają z wydajności (dysk, RAM, sterowniki) niż z sieci.' @{ Detail = $logDet } }
        else { Add-R 'OK' 'Fortnite' $txt '' @{ Detail = $logDet } }
    }
    $crashDir = Join-Path $FnSaved 'Crashes'
    if (Test-Path -LiteralPath $crashDir) {
        $cr = @(Get-ChildItem -LiteralPath $crashDir -Directory | Where-Object { $_.LastWriteTime -gt (Get-Date).AddDays(-14) })
        if ($cr.Count -ge 2) { Add-R 'UWAGA' 'Fortnite' "Fortnite miał $($cr.Count) awarii w ostatnich 14 dniach" 'Zweryfikuj pliki gry w Epic Games Launcher i zaktualizuj sterownik karty graficznej.' }
    }

    Step-Sub 'Liczę pliki tymczasowe i raporty awarii...'
    $sum = [long]0; $cnt = 0; $dl2 = @()
    foreach ($tg in Get-CleanTargets) {
        $fsx = Get-FolderStats $tg.Path $tg.Older 3500
        if ($tg.Like -ne '*') {
            $fsx = [pscustomobject]@{ Bytes = [long]0; Files = 0; Truncated = $false }
            foreach ($f in @(Get-ChildItem -LiteralPath $tg.Path -File -Filter $tg.Like -ErrorAction SilentlyContinue)) { $fsx.Bytes += $f.Length; $fsx.Files++ }
        }
        $sum += $fsx.Bytes; $cnt += $fsx.Files
        $dl2 += ('{0,-46} {1,10}  ({2} plików){3}' -f $tg.Name, (Fmt-Size $fsx.Bytes), $fsx.Files, $(if ($fsx.Truncated) { ' – policzono część' } else { '' }))
    }
    $shader = @()
    foreach ($sp in @(@('NVIDIA DXCache', (Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache')), @('DirectX Shader Cache', (Join-Path $env:LOCALAPPDATA 'D3DSCache')), @('AMD DxCache', (Join-Path $env:LOCALAPPDATA 'AMD\DxCache')))) {
        if (Test-Path -LiteralPath $sp[1]) { $sst = Get-FolderStats $sp[1] ([datetime]::MaxValue) 1500; $shader += ('{0,-46} {1,10}' -f $sp[0], (Fmt-Size $sst.Bytes)) }
    }
    $detF = ($dl2 -join "`r`n")
    if ($shader.Count) { $detF += "`r`n`r`nPamięć shaderów (NIE jest czyszczona – jej usunięcie powoduje przycięcia):`r`n" + ($shader -join "`r`n") }
    $fxc = @{ Fix = 'clean'; FixTitle = "Usuń pliki tymczasowe i raporty awarii (~$(Fmt-Size $sum))"; Detail = $detF }
    if ($sum -ge 2GB) { Add-R 'UWAGA' 'Pliki' "Pliki tymczasowe i raporty awarii: $(Fmt-Size $sum) ($cnt plików)" 'Zbędne pliki zajmują miejsce na dysku. Nie wpływają bezpośrednio na ping, ale zapchany dysk spowalnia system.' $fxc }
    elseif ($sum -ge 100MB) { Add-R 'INFO' 'Pliki' "Pliki tymczasowe i raporty awarii: $(Fmt-Size $sum) ($cnt plików)" 'Można bezpiecznie usunąć.' $fxc }
    else { Add-R 'OK' 'Pliki' "Pliki tymczasowe: $(Fmt-Size $sum)" '' @{ Detail = $detF } }

    # ---------------------------------------------------------- 15-18. Pełny skan
    if ($Full) {
        Step 'Śledzę trasę do serwera (gdzie rośnie ping)...'
        $hops = Get-RouteHops $target
        $ra = $null
        if ($hops) { $ra = Get-RouteAnalysis $hops }
        if ($ra) {
            $txt = "Trasa do serwera: $($ra.Count) przeskoków, końcowo $($ra.Final) ms"
            $tip = "Najwięcej opóźnienia (+$($ra.JumpMs) ms) dochodzi w miejscu: $($ra.Where) (przeskok $($ra.JumpHop))."
            $lvl = 'OK'
            if ($ra.Final -gt 45) {
                $lvl = 'UWAGA'
                if ($ra.JumpHop -eq 1) { $tip += ' To Twoja sieć domowa – sprawdź router, Wi-Fi i kabel.' }
                elseif ($ra.Where -like '*dostawcy*') { $tip += ' Problem po stronie dostawcy internetu. Zrestartuj router; jeśli to stałe, zgłoś to dostawcy (wyślij mu raport).' }
                else { $tip += ' Opóźnienie powstaje daleko od Ciebie (trasa do serwera). Pomóc może inny region, inny dostawca albo VPN dla graczy.' }
            }
            if ($ra.Final -gt 90) { $lvl = 'PROBLEM' }
            Add-R $lvl 'Trasa' $txt $tip @{ Detail = $ra.Table }
            if ($ra.Cgnat) { Add-R 'INFO' 'Trasa' 'Twój dostawca używa CGNAT (współdzielony publiczny adres IP)' 'Zwykle nie wpływa na ping, ale może dawać „ścisły NAT” przy grze ze znajomymi. Dostawca może przydzielić publiczny IP na życzenie.' }
        } else {
            Add-R 'INFO' 'Trasa' 'Nie udało się prześledzić trasy do serwera' 'Zapora lub router może blokować te pakiety.'
        }

        Step 'Porównuję ping do wszystkich regionów...'
        $regs = Compare-Regions
        $script:LastRegions = $regs
        $best = $regs | Where-Object { $_.Avg -ne $null -and $_.Loss -lt 50 } | Sort-Object Avg | Select-Object -First 1
        if ($best) {
            $cur = $regs | Where-Object { $_.Host -eq $target } | Select-Object -First 1
            $txt = "Najlepszy region: $($best.Region) ($($best.Avg) ms)"
            $tip = 'Wybierz ten region w grze: Ustawienia > Gra > Region dobierania gier (lub zostaw Automatyczny, jeśli wybiera dobrze).'
            if ($script:LogRegion) { $tip += " W logu ostatniej sesji widać region: $($script:LogRegion)." }
            if ($cur -and $cur.Avg -ne $null -and ($cur.Avg - $best.Avg) -gt 10 -and $cur.Region -ne $best.Region) {
                Add-R 'UWAGA' 'Trasa' "$txt – o $([math]::Round($cur.Avg - $best.Avg)) ms lepszy niż $($cur.Region)" $tip @{ Detail = (Format-Regions $regs) }
            } else { Add-R 'OK' 'Trasa' $txt $tip @{ Detail = (Format-Regions $regs) } }
        }

        Step 'Test pod obciążeniem (bufferbloat)...'
        if ($script:DoLoadTest) {
            $bb = Test-Bufferbloat $target
            $txt = "Ping pod obciążeniem: ocena $($bb.Grade) (+$($bb.Worst) ms) • ~$($bb.Down) / $($bb.Up) Mb/s"
            $tip = 'Gdy łącze jest zajęte (ktoś ogląda film, pobiera grę), ping rośnie. Włącz w routerze SQM / Smart Queue / QoS / tryb gry. Szczegóły pokazują pełny wynik.'
            $lvl = 'OK'
            if ($bb.Worst -ge 30 -or $bb.Loss -ge 2) { $lvl = 'UWAGA' }
            if ($bb.Worst -ge 100 -or $bb.Loss -ge 5) { $lvl = 'PROBLEM' }
            if ($lvl -eq 'OK') { $tip = 'Świetnie – ping prawie nie rośnie, gdy łącze jest zajęte.' }
            Add-R $lvl 'Trasa' $txt $tip @{ Detail = $bb.Detail }
        } else {
            Add-R 'INFO' 'Trasa' 'Test pod obciążeniem pominięty' 'Możesz go uruchomić osobno przyciskiem „Test pod obciążeniem”.'
        }
        Step 'Kończę...'
    }
    Step-Sub ''
}

# ================================================================== UI – pomocnicze
function New-Lbl([string]$text, [int]$x, [int]$y, [int]$w, [int]$h, $font, $color) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object System.Drawing.Point($x, $y); $l.Size = New-Object System.Drawing.Size($w, $h)
    $l.Font = $font; $l.ForeColor = $color; $l.BackColor = [System.Drawing.Color]::Transparent
    $l.UseMnemonic = $false
    $l
}
function New-Round([int]$x, [int]$y, [int]$w, [int]$h, $fill, [int]$radius = 16) {
    $p = New-Object FNUI.RoundPanel
    $p.Location = New-Object System.Drawing.Point($x, $y); $p.Size = New-Object System.Drawing.Size($w, $h)
    $p.FillColor = $fill; $p.Radius = $radius
    $p
}
function New-Pill([string]$text, [int]$x, [int]$y, [int]$w, [int]$h, $base, $fore, $font = $null) {
    $pb = New-Object FNUI.PillButton
    $pb.Text = $text; $pb.Location = New-Object System.Drawing.Point($x, $y); $pb.Size = New-Object System.Drawing.Size($w, $h)
    $pb.BaseColor = $base; $pb.TextColor = $fore
    if ($font) { $pb.Font = $font } else { $pb.Font = $FontBold }
    $pb
}
function New-Tile($parent, [string]$caption, [int]$x, [int]$y, [int]$w, [int]$h = 86) {
    $tl = New-Round $x $y $w $h $Clr.Card2 12
    $tl.Controls.Add((New-Lbl $caption 14 11 ($w - 24) 16 $FontSect $Clr.Muted))
    $v = New-Lbl '—' 11 32 ($w - 20) 44 $FontBig $Clr.Text
    $tl.Controls.Add($v)
    $parent.Controls.Add($tl)
    $v
}
function Set-DoubleBuffer($ctl) {
    $ctl.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($ctl, $true, $null)
}
function Color-For([string]$kind, $val) {
    if ($val -eq $null) { return $Clr.Muted }
    switch ($kind) {
        'ping'   { if ($val -le 40) { $Clr.Accent } elseif ($val -le 80) { $Clr.Warn } else { $Clr.Bad } }
        'jitter' { if ($val -le 5) { $Clr.Accent } elseif ($val -le 15) { $Clr.Warn } else { $Clr.Bad } }
        'loss'   { if ($val -eq 0) { $Clr.Accent } elseif ($val -lt 2) { $Clr.Warn } else { $Clr.Bad } }
        'gw'     { if ($val -le 5) { $Clr.Accent } elseif ($val -le 15) { $Clr.Warn } else { $Clr.Bad } }
    }
}
function Level-Color([string]$lvl) {
    switch ($lvl) {
        'PROBLEM' { $Clr.Bad }
        'UWAGA'   { $Clr.Warn }
        'INFO'    { $Clr.Blue }
        default   { $Clr.Accent }
    }
}

# ================================================================== Okno główne
$form = New-Object System.Windows.Forms.Form
$form.Text = "$AppName $AppVer"
$form.ClientSize = New-Object System.Drawing.Size(1200, 790)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = $Clr.Bg
$form.ForeColor = $Clr.Text
$form.Font = $FontUI
$form.Add_HandleCreated({ param($s, $e) [FNUI.Native]::DarkTitle($s.Handle, $BgBGR) })
Set-DoubleBuffer $form

# ---------- Nagłówek
$logo = New-Round 24 18 44 44 $Clr.Accent 12
$logoTxt = New-Lbl 'Z' 0 0 44 44 (New-Object System.Drawing.Font('Segoe UI Black', 17)) $Clr.Dark
$logoTxt.TextAlign = 'MiddleCenter'
$logo.Controls.Add($logoTxt)
$form.Controls.Add($logo)
$form.Controls.Add((New-Lbl "$AppName" 78 14 92 32 $FontTitle $Clr.Text))
$verTag = New-Pill "v$AppVer" 172 23 46 20 $Clr.Card $Clr.Accent $FontBadge
$verTag.Hoverable = $false; $verTag.Cursor = [System.Windows.Forms.Cursors]::Default
$form.Controls.Add($verTag)
$form.Controls.Add((New-Lbl 'Ping, opóźnienie i optymalizacja pod Fortnite' 80 45 420 18 $FontSmall $Clr.Muted))

$fnChip = New-Pill 'Fortnite: wyłączony' 596 26 180 30 $Clr.Card $Clr.Muted $FontUI
$fnChip.Hoverable = $false; $fnChip.Cursor = [System.Windows.Forms.Cursors]::Default
$form.Controls.Add($fnChip)
$chip = New-Pill 'Wykrywam połączenie...' 786 26 390 30 $Clr.Card $Clr.Muted $FontUI
$chip.Hoverable = $false; $chip.Cursor = [System.Windows.Forms.Cursors]::Default
$form.Controls.Add($chip)

# ---------- Lewa karta
$left = New-Round 24 84 440 682 $Clr.Card 18
$form.Controls.Add($left)

$liveDot = New-Pill '' 20 22 10 10 $Clr.Accent $Clr.Accent
$liveDot.Hoverable = $false; $liveDot.Cursor = [System.Windows.Forms.Cursors]::Default; $liveDot.Radius = 5
$left.Controls.Add($liveDot)
$left.Controls.Add((New-Lbl 'MONITOR NA ŻYWO' 36 18 200 18 $FontSect $Clr.Muted))

$cmb = New-Object System.Windows.Forms.ComboBox
$cmb.Location = New-Object System.Drawing.Point(20, 48); $cmb.Size = New-Object System.Drawing.Size(290, 28)
$cmb.DropDownStyle = 'DropDown'; $cmb.FlatStyle = 'Flat'
$cmb.BackColor = $Clr.Card2; $cmb.ForeColor = $Clr.Text; $cmb.Font = (New-Object System.Drawing.Font('Segoe UI', 10))
foreach ($k in $Servers.Keys) { [void]$cmb.Items.Add($k) }
$cmb.SelectedIndex = 0
$left.Controls.Add($cmb)

$btnLive = New-Pill 'Pauza' 320 46 100 32 $Clr.Card2 $Clr.Text
$left.Controls.Add($btnLive)

$valPing   = New-Tile $left 'PING DO SERWERA' 20 92 194
$valJitter = New-Tile $left 'JITTER (WAHANIA)' 226 92 194
$valLoss   = New-Tile $left 'UTRATA PAKIETÓW' 20 188 194
$valGw     = New-Tile $left 'PING DO ROUTERA' 226 188 194

$chartCard = New-Round 20 284 400 222 $Clr.Card2 12
$left.Controls.Add($chartCard)
$chartCard.Controls.Add((New-Lbl 'OSTATNIE 90 SEKUND' 14 11 136 16 $FontSect $Clr.Muted))
$lblMinMax = New-Lbl '' 150 11 236 16 $FontSmall $Clr.Muted
$lblMinMax.TextAlign = 'TopRight'
$chartCard.Controls.Add($lblMinMax)
$chart = New-Object System.Windows.Forms.Panel
$chart.Location = New-Object System.Drawing.Point(8, 34); $chart.Size = New-Object System.Drawing.Size(384, 160)
$chart.BackColor = $Clr.Card2
Set-DoubleBuffer $chart
$chartCard.Controls.Add($chart)
$lg1 = New-Lbl '━ serwer' 14 198 80 18 $FontSmall $Clr.Accent
$lg2 = New-Lbl '━ router' 96 198 80 18 $FontSmall $Clr.Blue
$lg3 = New-Lbl '┃ utracony pakiet' 178 198 140 18 $FontSmall $Clr.Bad
$chartCard.Controls.AddRange(@($lg1, $lg2, $lg3))

$left.Controls.Add((New-Lbl 'NARZĘDZIA' 20 518 200 18 $FontSect $Clr.Muted))
$btnRegions = New-Pill 'Porównaj regiony' 20 542 194 36 $Clr.Card2 $Clr.Text
$btnLoad    = New-Pill 'Test pod obciążeniem' 226 542 194 36 $Clr.Card2 $Clr.Text
$btnDns     = New-Pill 'Wyczyść pamięć DNS' 20 584 194 36 $Clr.Card2 $Clr.Text
$btnRestore = New-Pill 'Cofnij zmiany' 226 584 194 36 $Clr.Card2 $Clr.Text
$btnGame    = New-Pill 'Ustawienia grania' 20 626 194 36 $Clr.Card2 $Clr.Text
$btnExport  = New-Pill 'Zapisz raport' 226 626 194 36 $Clr.Card2 $Clr.Text
$left.Controls.AddRange(@($btnRegions, $btnLoad, $btnDns, $btnRestore, $btnGame, $btnExport))

# ---------- Prawa karta
$right = New-Round 480 84 696 682 $Clr.Card 18
$form.Controls.Add($right)

$ring = New-Object FNUI.ScoreRing
$ring.Location = New-Object System.Drawing.Point(20, 16); $ring.Size = New-Object System.Drawing.Size(120, 120)
$ring.TrackColor = $Clr.Line; $ring.NumberColor = $Clr.Text; $ring.CaptionColor = $Clr.Muted; $ring.Caption = 'WYNIK'
$right.Controls.Add($ring)

$right.Controls.Add((New-Lbl 'Skaner opóźnień' 158 16 400 28 $FontH2 $Clr.Text))
$lblSummary = New-Lbl 'Szybki skan sprawdza komputer, sieć i pliki Fortnite (~40 s). Pełny dodatkowo śledzi trasę do serwera, porównuje regiony i testuje łącze pod obciążeniem (~2 min).' 159 46 520 44 $FontUI $Clr.Muted
$right.Controls.Add($lblSummary)
$btnScan = New-Pill 'SKANUJ' 158 94 150 42 $Clr.Accent $Clr.Dark $FontBtn
$btnFull = New-Pill 'PEŁNY SKAN' 316 94 150 42 $Clr.Blue $Clr.Dark $FontBtn
$btnFixAll = New-Pill 'POPRAW WSZYSTKO' 474 94 202 42 $Clr.Warn $Clr.Dark $FontBtn
$btnFixAll.Enabled = $false
$right.Controls.AddRange(@($btnScan, $btnFull, $btnFixAll))

$progTrack = New-Object System.Windows.Forms.Panel
$progTrack.Location = New-Object System.Drawing.Point(20, 146); $progTrack.Size = New-Object System.Drawing.Size(656, 4)
$progTrack.BackColor = $Clr.Card
$progBar = New-Object System.Windows.Forms.Panel
$progBar.Location = New-Object System.Drawing.Point(0, 0); $progBar.Size = New-Object System.Drawing.Size(0, 4)
$progBar.BackColor = $Clr.Accent
$progTrack.Controls.Add($progBar)
$right.Controls.Add($progTrack)

$script:Chips = @{}
$chipX = 20
foreach ($cd in @(@('all', 'Wszystkie'), @('bad', 'Problemy'), @('fix', 'Do poprawy'), @('ok', 'W porządku'))) {
    $cp = New-Pill $cd[1] $chipX 158 150 30 $Clr.Card2 $Clr.Muted $FontUI
    $cp.Tag = $cd[0]
    $right.Controls.Add($cp)
    $script:Chips[$cd[0]] = $cp
    $chipX += 160
}

$listHost = New-Object System.Windows.Forms.Panel
$listHost.Location = New-Object System.Drawing.Point(20, 198); $listHost.Size = New-Object System.Drawing.Size(656, 344)
$listHost.BackColor = $Clr.Card
$right.Controls.Add($listHost)
$flow = New-Object System.Windows.Forms.FlowLayoutPanel
$flow.Location = New-Object System.Drawing.Point(0, 0)
$flow.Size = New-Object System.Drawing.Size((656 + [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth + 2), 344)
$flow.FlowDirection = 'TopDown'; $flow.WrapContents = $false; $flow.AutoScroll = $true
$flow.BackColor = $Clr.Card; $flow.Padding = New-Object System.Windows.Forms.Padding(0)
Set-DoubleBuffer $flow
$listHost.Controls.Add($flow)
$listHost.Add_MouseEnter({ [void]$flow.Focus() })
$flow.Add_MouseEnter({ [void]$flow.Focus() })

$det = New-Round 20 552 656 112 $Clr.Card2 12
$right.Controls.Add($det)
$lblDetTitle = New-Lbl 'Co zrobić?' 16 12 510 20 $FontBold $Clr.Text
$lblDetTitle.AutoEllipsis = $true
$lblDetBody = New-Lbl 'Po skanowaniu kliknij dowolny wynik, żeby zobaczyć szczegóły i wskazówki.' 16 36 624 68 $FontUI $Clr.Muted
$btnDetail = New-Pill 'Szczegóły' 536 8 106 28 $Clr.Line $Clr.Text $FontUI
$btnDetail.Visible = $false
$det.Controls.AddRange(@($lblDetTitle, $lblDetBody, $btnDetail))

# ---------- Status / postęp
$script:ProgI = 0; $script:ProgN = 1
function Set-Status([string]$t) {
    if ($t) { $lblSummary.Text = $t; $lblSummary.ForeColor = $Clr.Accent }
    [System.Windows.Forms.Application]::DoEvents()
}
function Start-Progress([int]$n) { $script:ProgI = 0; $script:ProgN = [math]::Max(1, $n); $progBar.Width = 0; $progTrack.BackColor = $Clr.Line }
function Step([string]$t) {
    $script:ProgI++
    $progBar.Width = [int](656 * [math]::Min(1, $script:ProgI / $script:ProgN))
    Set-Status ("[{0}/{1}] {2}" -f $script:ProgI, $script:ProgN, $t)
}
function Step-Sub([string]$t) { if ($t) { Set-Status ("[{0}/{1}] {2}" -f $script:ProgI, $script:ProgN, $t) } }
function End-Progress { $progBar.Width = 0; $progTrack.BackColor = $Clr.Card }

function Set-Busy([bool]$on) {
    $script:Busy = $on
    foreach ($bt in @($btnScan, $btnFull, $btnRegions, $btnLoad, $btnRestore)) { $bt.Enabled = -not $on }
    if ($on) { $btnFixAll.Enabled = $false }
}

function Get-SelectedHost {
    $t = $cmb.Text.Trim()
    if ($Servers.Contains($t)) { return $Servers[$t] }
    if ($t) { return $t }
    return $Servers['Europa (EU)']
}

# ---------- Lista wyników
$script:SelResult = $null
$script:PendingFix = $null

$RowClick = { param($s, $e) Select-Result $s.Tag }
$ActClick = {
    param($s, $e)
    if ($script:Busy) { return }
    $r = $s.Tag
    if ($r.Fix) { $script:PendingFix = $r; $deferTimer.Start() }
    elseif ($r.Open) { try { Start-Process $r.Open } catch {} }
}
$ChipClick = {
    param($s, $e)
    if ($script:Busy) { return }
    $script:Filter = [string]$s.Tag
    Update-Chips
    Render-Results
}
foreach ($cp in $script:Chips.Values) { $cp.Add_Click($ChipClick) }

function Test-InFilter($r) {
    switch ($script:Filter) {
        'bad' { return (-not $r.Fixed -and ($r.Level -eq 'PROBLEM' -or $r.Level -eq 'UWAGA')) }
        'fix' { return ($r.Fix -and -not $r.Fixed) }
        'ok'  { return ($r.Fixed -or $r.Level -eq 'OK') }
        default { return $true }
    }
}

function Update-Chips {
    $cAll = $script:Results.Count
    $cBad = @($script:Results | Where-Object { -not $_.Fixed -and ($_.Level -eq 'PROBLEM' -or $_.Level -eq 'UWAGA') }).Count
    $cFix = @($script:Results | Where-Object { $_.Fix -and -not $_.Fixed }).Count
    $cOk  = @($script:Results | Where-Object { $_.Fixed -or $_.Level -eq 'OK' }).Count
    $labels = @{ all = "Wszystkie ($cAll)"; bad = "Problemy ($cBad)"; fix = "Do poprawy ($cFix)"; ok = "W porządku ($cOk)" }
    foreach ($key in $script:Chips.Keys) {
        $cp = $script:Chips[$key]
        $cp.Text = $labels[$key]
        if ($key -eq $script:Filter) { $cp.BaseColor = $Clr.Line; $cp.TextColor = $Clr.Text }
        else { $cp.BaseColor = $Clr.Card2; $cp.TextColor = $Clr.Muted }
    }
}

function New-ResultRow($r) {
    $lvl = $r.Level
    if ($r.Fixed) { $lvl = 'NAPRAWIONO' }
    $col = Level-Color $lvl
    $hasBtn = (-not $r.Fixed) -and ($r.Fix -or $r.Open)
    $tw = 656 - 124 - 16
    if ($hasBtn) { $tw = 656 - 124 - 124 }

    $row = New-Round 0 0 656 58 $Clr.Card2 12
    $row.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    $row.Cursor = [System.Windows.Forms.Cursors]::Hand
    if ($r.FixMsg -and -not $r.Fixed) { $row.BorderColor = $Clr.Bad }

    $badge = New-Pill $lvl 14 17 96 24 ([FNUI.Gfx]::Mix($col, $Clr.Card2, 0.80)) $col $FontBadge
    $badge.Hoverable = $false; $badge.Cursor = [System.Windows.Forms.Cursors]::Hand

    $title = New-Lbl $r.Name 124 9 $tw 20 $FontBold $Clr.Text
    $title.AutoEllipsis = $true
    $subTxt = $r.Cat
    if ($r.Fixed) { $subTxt += '  •  Poprawione przez aplikację' }
    elseif ($r.FixMsg) { $subTxt += '  •  Nie udało się – kliknij, żeby zobaczyć dlaczego' }
    elseif ($r.Tip) { $subTxt += '  •  ' + $r.Tip }
    if ($r.Detail) { $subTxt = '[+] ' + $subTxt }
    $sub = New-Lbl $subTxt 124 31 $tw 18 $FontSmall $Clr.Muted
    $sub.AutoEllipsis = $true

    foreach ($ctl in @($row, $badge, $title, $sub)) { $ctl.Tag = $r; $ctl.Add_Click($RowClick) }
    $row.Controls.AddRange(@($badge, $title, $sub))

    if ($hasBtn) {
        if ($r.Fix) { $btn = New-Pill 'Popraw' (656 - 112) 13 98 32 $Clr.Accent $Clr.Dark }
        else { $btn = New-Pill 'Otwórz' (656 - 112) 13 98 32 $Clr.Line $Clr.Text }
        $btn.Tag = $r
        $btn.Add_Click($ActClick)
        $row.Controls.Add($btn)
    }
    $r.Row = $row
    return $row
}

function Render-Results {
    $flow.SuspendLayout()
    foreach ($ctl in @($flow.Controls)) { $ctl.Dispose() }
    $script:SelResult = $null
    $shown = @($script:Sorted | Where-Object { Test-InFilter $_ })
    foreach ($r in $shown) {
        $row = New-ResultRow $r
        $flow.Controls.Add($row)
    }
    if ($shown.Count -eq 0 -and $script:Results.Count -gt 0) {
        $empty = New-Lbl 'Brak wyników w tym filtrze.' 0 12 656 30 $FontUI $Clr.Muted
        $empty.TextAlign = 'MiddleCenter'
        $flow.Controls.Add($empty)
    }
    $flow.ResumeLayout()
    if ($shown.Count -gt 0) { Select-Result $shown[0] }
    else { $lblDetTitle.Text = 'Co zrobić?'; $lblDetBody.Text = ''; $btnDetail.Visible = $false }
}

function Select-Result($r) {
    if (-not $r) { return }
    if ($script:SelResult -and $script:SelResult.Row -and -not $script:SelResult.Row.IsDisposed) {
        $script:SelResult.Row.FillColor = $Clr.Card2
    }
    $script:SelResult = $r
    if ($r.Row -and -not $r.Row.IsDisposed) { $r.Row.FillColor = $Clr.Line }
    $lblDetTitle.Text = $r.Name
    $body = ''
    if ($r.Fixed) {
        if ($r.Fix -like 'fn_*') { $body = 'Poprawione. Uruchom Fortnite i sprawdź, czy ustawienie się utrzymało.' }
        elseif ($r.Fix -eq 'clean' -or $r.Fix -eq 'hogs') { $body = 'Gotowe.' }
        else { $body = 'Poprawione. Możesz to cofnąć przyciskiem „Cofnij zmiany”.' }
    }
    elseif ($r.FixMsg) { $body = 'Nie udało się: ' + $r.FixMsg }
    elseif ($r.Tip) { $body = $r.Tip }
    else { $body = 'Wszystko w porządku – nic nie trzeba robić.' }
    if (-not $r.Fixed -and $r.Fix) { $body += '  Kliknij „Popraw”, a aplikacja zrobi to za Ciebie.' }
    elseif (-not $r.Fixed -and $r.Open) { $body += '  „Otwórz” przeniesie Cię do odpowiedniego miejsca.' }
    $lblDetBody.Text = $body
    $btnDetail.Visible = [bool]$r.Detail
}

function Update-Score {
    $score = 100; $nb = 0; $nw = 0; $nf = 0
    foreach ($r in $script:Results) {
        if ($r.Fixed) { continue }
        if ($r.Level -eq 'PROBLEM') { $score -= 12; $nb++ }
        elseif ($r.Level -eq 'UWAGA') { $score -= 4; $nw++ }
        if ($r.Fix) { $nf++ }
    }
    if ($score -lt 0) { $score = 0 }
    $ring.Value = $score
    if ($score -ge 80) { $ring.RingColor = $Clr.Accent } elseif ($score -ge 55) { $ring.RingColor = $Clr.Warn } else { $ring.RingColor = $Clr.Bad }
    $sx = "Sprawdzono $($script:Results.Count) rzeczy   •   Problemy: $nb   •   Ostrzeżenia: $nw"
    if ($nf -gt 0) { $sx += "`nAplikacja może sama poprawić: $nf. " + 'Kliknij POPRAW WSZYSTKO albo „Popraw” przy wyniku.' }
    else { $sx += "`nNic więcej nie da się poprawić automatycznie – resztę opisują wskazówki." }
    $lblSummary.Text = $sx
    $lblSummary.ForeColor = $Clr.Muted
    $btnFixAll.Enabled = ($nf -gt 0) -and -not $script:Busy
    if ($nf -gt 0) { $btnFixAll.Text = "POPRAW WSZYSTKO ($nf)" } else { $btnFixAll.Text = 'POPRAW WSZYSTKO' }
    Update-Chips
}

function Add-ExtraResult([string]$Level, [string]$Cat, [string]$Name, [string]$Tip, [hashtable]$X) {
    foreach ($old in @($script:Results | Where-Object { $_.Name -like ($Name.Split(':')[0] + '*') -and $_.Cat -eq $Cat })) { $script:Results.Remove($old) }
    Add-R $Level $Cat $Name $Tip $X
    $order = @{ 'PROBLEM' = 0; 'UWAGA' = 1; 'INFO' = 2; 'OK' = 3 }
    $script:Sorted = @($script:Results | Sort-Object { $order[$_.Level] }, Idx)
    Render-Results
    Update-Score
}

# ================================================================== Ping w tle
$net0 = Get-ActiveNet
$gwAddr = ''
if ($net0) {
    $gwAddr = [string]$net0.Gateway
    $ctype = 'Kabel (Ethernet)'
    if ($net0.IsWifi) { $ctype = 'Wi-Fi' }
    $chip.Text = "Połączenie: $ctype   •   router $gwAddr"
} else { $chip.Text = 'Brak połączenia z internetem' }

$sync = [hashtable]::Synchronized(@{
    Run = $true; Active = $true; Target = (Get-SelectedHost); Gateway = $gwAddr
    SrvQ = (New-Object 'System.Collections.Concurrent.ConcurrentQueue[int]')
    GwQ  = (New-Object 'System.Collections.Concurrent.ConcurrentQueue[int]')
})
$rsLive = [runspacefactory]::CreateRunspace()
$rsLive.Open()
$rsLive.SessionStateProxy.SetVariable('sync', $sync)
$psLive = [powershell]::Create()
$psLive.Runspace = $rsLive
[void]$psLive.AddScript({
    $pg = New-Object System.Net.NetworkInformation.Ping
    while ($sync.Run) {
        $t0 = [Environment]::TickCount
        if ($sync.Active) {
            $v = -1
            try {
                $rp = $pg.Send([string]$sync.Target, 1000)
                if ($rp.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { $v = [int]$rp.RoundtripTime }
            } catch {}
            $sync.SrvQ.Enqueue($v)
            if ($sync.Gateway) {
                $g = -1
                try {
                    $rp = $pg.Send([string]$sync.Gateway, 500)
                    if ($rp.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { $g = [int]$rp.RoundtripTime }
                } catch {}
                $sync.GwQ.Enqueue($g)
            }
        }
        $sl = 1000 - ([Environment]::TickCount - $t0)
        if ($sl -lt 50) { $sl = 50 }
        Start-Sleep -Milliseconds $sl
    }
})
$liveHandle = $psLive.BeginInvoke()

$script:SrvHist = New-Object System.Collections.Generic.List[int]
$script:GwHist  = New-Object System.Collections.Generic.List[int]
$MaxPts = 90
$script:TickN = 0

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 250
$timer.Add_Tick({
    $script:TickN++
    if ($script:TickN % 20 -eq 1) {
        if (Test-FortniteRunning) { $fnChip.Text = 'Fortnite: uruchomiony'; $fnChip.TextColor = $Clr.Accent }
        else { $fnChip.Text = 'Fortnite: wyłączony'; $fnChip.TextColor = $Clr.Muted }
    }
    [int]$qv = 0
    $changed = $false
    while ($sync.SrvQ.TryDequeue([ref]$qv)) { $script:SrvHist.Add($qv); if ($script:SrvHist.Count -gt $MaxPts) { $script:SrvHist.RemoveAt(0) }; $changed = $true }
    while ($sync.GwQ.TryDequeue([ref]$qv))  { $script:GwHist.Add($qv);  if ($script:GwHist.Count -gt $MaxPts)  { $script:GwHist.RemoveAt(0) };  $changed = $true }
    if (-not $changed) { return }

    $lst = Get-PingStats @($script:SrvHist | Select-Object -Last 30)
    $cur = $script:SrvHist[$script:SrvHist.Count - 1]
    if ($cur -ge 0) { $valPing.Text = "$cur ms"; $valPing.ForeColor = Color-For 'ping' $cur }
    else { $valPing.Text = 'timeout'; $valPing.ForeColor = $Clr.Bad }
    if ($lst) {
        if ($lst.Jitter -ne $null) { $valJitter.Text = "$($lst.Jitter) ms"; $valJitter.ForeColor = Color-For 'jitter' $lst.Jitter }
        $valLoss.Text = "$($lst.Loss)%"; $valLoss.ForeColor = Color-For 'loss' $lst.Loss
    }
    $okAll = @($script:SrvHist | Where-Object { $_ -ge 0 } | Sort-Object)
    if ($okAll.Count -gt 0) {
        $med = $okAll[[int][math]::Floor($okAll.Count / 2)]
        $spk = @($okAll | Where-Object { $_ -gt ($med + 25) }).Count
        $lblMinMax.Text = "min $($okAll[0])  •  max $($okAll[$okAll.Count - 1])  •  skoki $spk"
    }
    if ($script:GwHist.Count -gt 0) {
        $gv = $script:GwHist[$script:GwHist.Count - 1]
        if ($gv -ge 0) { $valGw.Text = "$gv ms"; $valGw.ForeColor = Color-For 'gw' $gv } else { $valGw.Text = '—'; $valGw.ForeColor = $Clr.Muted }
    }
    $chart.Invalidate()
})

$chart.Add_Paint({
    param($s, $e)
    $gr = $e.Graphics
    $gr.SmoothingMode = 'AntiAlias'
    $cw = $s.ClientSize.Width; $ch2 = $s.ClientSize.Height
    $padL = 30; $padB = 6; $padT = 8
    $srvA = @($script:SrvHist); $gwA = @($script:GwHist)
    $okA = @(@($srvA) + @($gwA) | Where-Object { $_ -ge 0 })
    $mx = 50
    if ($okA.Count -gt 0) { $mx = [math]::Max(50, [math]::Ceiling((($okA | Measure-Object -Maximum).Maximum * 1.2) / 25) * 25) }

    $gridPen = New-Object System.Drawing.Pen($Clr.Line, 1)
    $gridPen.DashStyle = 'Dot'
    $txtBr = New-Object System.Drawing.SolidBrush($Clr.Muted)
    for ($i = 0; $i -le 4; $i++) {
        $yv = $mx * $i / 4
        $y = $ch2 - $padB - ($ch2 - $padB - $padT) * $i / 4
        $gr.DrawLine($gridPen, $padL, $y, $cw - 4, $y)
        $gr.DrawString([string][int]$yv, $FontSmall, $txtBr, 0, ($y - 7))
    }
    $gridPen.Dispose(); $txtBr.Dispose()

    if ($srvA.Count -eq 0) { return }
    $step = ($cw - $padL - 6) / ($MaxPts - 1)
    $plot = {
        param($series, $color, [bool]$markLoss, [bool]$fillArea)
        $n = $series.Count
        if ($n -lt 1) { return }
        $pen = New-Object System.Drawing.Pen($color, 2)
        $pen.LineJoin = 'Round'
        $lossPen = New-Object System.Drawing.Pen($Clr.Bad, 2)
        $areaBr = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(28, $color))
        $prev = $null
        for ($i = 0; $i -lt $n; $i++) {
            $x = [single]($cw - 6 - ($n - 1 - $i) * $step)
            $v = $series[$i]
            if ($v -lt 0) {
                if ($markLoss) { $gr.DrawLine($lossPen, $x, [single]$padT, $x, [single]($ch2 - $padB)) }
                $prev = $null; continue
            }
            $y = [single]($ch2 - $padB - ($ch2 - $padB - $padT) * ([math]::Min($v, $mx) / $mx))
            $pt = New-Object System.Drawing.PointF($x, $y)
            if ($prev -ne $null) {
                if ($fillArea) {
                    $poly = [System.Drawing.PointF[]]@($prev, $pt, (New-Object System.Drawing.PointF($x, [single]($ch2 - $padB))), (New-Object System.Drawing.PointF($prev.X, [single]($ch2 - $padB))))
                    $gr.FillPolygon($areaBr, $poly)
                }
                $gr.DrawLine($pen, $prev, $pt)
            }
            $prev = $pt
        }
        $pen.Dispose(); $lossPen.Dispose(); $areaBr.Dispose()
    }
    & $plot $gwA $Clr.Blue $false $false
    & $plot $srvA $Clr.Accent $true $true
})

$deferTimer = New-Object System.Windows.Forms.Timer
$deferTimer.Interval = 30
$deferTimer.Add_Tick({
    $deferTimer.Stop()
    $pr = $script:PendingFix
    $script:PendingFix = $null
    if ($pr) { Invoke-Fixes @($pr) }
})

# ================================================================== Zdarzenia
$applyHost = {
    $sync.Target = Get-SelectedHost
    $script:SrvHist.Clear(); $script:GwHist.Clear()
    $valPing.Text = '…'; $valJitter.Text = '…'; $valLoss.Text = '…'; $lblMinMax.Text = ''
    $chart.Invalidate()
}
$cmb.Add_SelectedIndexChanged($applyHost)
$cmb.Add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Enter') { & $applyHost; $e.SuppressKeyPress = $true } })

$btnLive.Add_Click({
    $sync.Active = -not $sync.Active
    if ($sync.Active) { $btnLive.Text = 'Pauza'; $liveDot.BaseColor = $Clr.Accent }
    else { $btnLive.Text = 'Start'; $liveDot.BaseColor = $Clr.Muted }
})

$RunScan = {
    param([bool]$full)
    if ($script:Busy) { return }
    $script:DoLoadTest = $false
    if ($full) {
        $script:DoLoadTest = Ask-YesNo ('Pełny skan zawiera test pod obciążeniem: przez ok. 20 sekund aplikacja maksymalnie obciąży Twoje łącze (pobieranie i wysyłanie przez serwer testowy Cloudflare), żeby sprawdzić, jak rośnie ping.' + "`n`n" + 'Zużyje to trochę danych (przy szybkim łączu nawet ok. 1-2 GB). Na łączu z limitem danych (np. hotspot z telefonu) lepiej to pominąć.' + "`n`n" + 'Wykonać test pod obciążeniem?') 'Tak, testuj'
    }
    Set-Busy $true
    $btnScan.Text = 'SKANOWANIE...'
    if ($full) { $btnFull.Text = 'SKANOWANIE...' }
    $ring.Value = -1
    $flow.SuspendLayout(); foreach ($ctl in @($flow.Controls)) { $ctl.Dispose() }; $flow.ResumeLayout()
    $lblDetTitle.Text = 'Skanowanie...'; $lblDetBody.Text = 'Możesz w tym czasie obserwować ping na żywo po lewej. Nie zamykaj aplikacji.'; $btnDetail.Visible = $false
    try { $null = Invoke-Scan $full } catch { Set-Status "Błąd skanowania: $($_.Exception.Message)" }
    End-Progress
    $order = @{ 'PROBLEM' = 0; 'UWAGA' = 1; 'INFO' = 2; 'OK' = 3 }
    $script:Sorted = @($script:Results | Sort-Object { $order[$_.Level] }, Idx)
    $script:Filter = 'all'
    Set-Busy $false
    Render-Results
    Update-Score
    $btnScan.Text = 'SKANUJ'; $btnFull.Text = 'PEŁNY SKAN'
    [void]$flow.Focus()
}
$btnScan.Add_Click({ & $RunScan $false })
$btnFull.Add_Click({ & $RunScan $true })

$btnFixAll.Add_Click({
    if ($script:Busy) { return }
    Invoke-Fixes @($script:Results | Where-Object { $_.Fix -and -not $_.Fixed })
})

$btnDetail.Add_Click({ if ($script:SelResult -and $script:SelResult.Detail) { Show-Mono ($script:SelResult.Name + "`r`n`r`n" + $script:SelResult.Detail) } })

$btnRestore.Add_Click({ if (-not $script:Busy) { Invoke-Restore } })

$btnRegions.Add_Click({
    if ($script:Busy) { return }
    Set-Busy $true
    Start-Progress 1; Step 'Porównuję regiony...'
    $regs = Compare-Regions
    End-Progress
    Set-Busy $false
    $script:LastRegions = $regs
    $best = $regs | Where-Object { $_.Avg -ne $null -and $_.Loss -lt 50 } | Sort-Object Avg | Select-Object -First 1
    if ($script:Results.Count -gt 0) { Update-Score } else { $lblSummary.Text = 'Gotowe.'; $lblSummary.ForeColor = $Clr.Muted }
    $msg = Format-Regions $regs
    if ($best) {
        $msg = "Najlepszy region: $($best.Region) ($($best.Avg) ms)`r`n`r`n" + $msg + "`r`n`r`nRegion zmienisz w grze: Ustawienia > Gra > Region dobierania gier."
        $idx = [array]::IndexOf(@($Servers.Keys), $best.Region)
        if ($idx -ge 0) { $cmb.SelectedIndex = $idx }
    }
    Show-Mono $msg
})

$btnLoad.Add_Click({
    if ($script:Busy) { return }
    $ok = Ask-YesNo ('Test pod obciążeniem przez ok. 20 sekund maksymalnie obciąży Twoje łącze (serwer testowy Cloudflare) i zmierzy, jak rośnie ping.' + "`n`n" + 'Zużyje trochę danych (przy szybkim łączu nawet ok. 1-2 GB). Kontynuować?') 'Testuj'
    if (-not $ok) { return }
    Set-Busy $true
    Start-Progress 1; Step 'Test pod obciążeniem...'
    $bb = Test-Bufferbloat (Get-SelectedHost)
    End-Progress
    Set-Busy $false
    $lvl = 'OK'
    if ($bb.Worst -ge 30 -or $bb.Loss -ge 2) { $lvl = 'UWAGA' }
    if ($bb.Worst -ge 100 -or $bb.Loss -ge 5) { $lvl = 'PROBLEM' }
    $tip = 'Gdy łącze jest zajęte, ping rośnie. Włącz w routerze SQM / Smart Queue / QoS / tryb gry.'
    if ($lvl -eq 'OK') { $tip = 'Świetnie – ping prawie nie rośnie, gdy łącze jest zajęte.' }
    Add-ExtraResult $lvl 'Trasa' "Ping pod obciążeniem: ocena $($bb.Grade) (+$($bb.Worst) ms) • ~$($bb.Down) / $($bb.Up) Mb/s" $tip @{ Detail = $bb.Detail }
    Show-Mono $bb.Detail
})

$btnDns.Add_Click({
    Start-Process ipconfig.exe '/flushdns' -WindowStyle Hidden -Wait
    Show-Msg 'Pamięć DNS została wyczyszczona.'
})

$btnGame.Add_Click({ Start-Process 'ms-settings:gaming-gamemode' })

$btnExport.Add_Click({
    if ($script:Results.Count -eq 0) { Show-Msg 'Najpierw uruchom skanowanie.'; return }
    $path = Join-Path ([Environment]::GetFolderPath('Desktop')) ('ZoraUP-raport-' + (Get-Date -Format 'yyyy-MM-dd_HH-mm') + '.txt')
    $lines = @("$AppName $AppVer – raport z $(Get-Date -Format 'yyyy-MM-dd HH:mm')", "Serwer: $(Get-SelectedHost)", "Wynik: $($ring.Value)/100", '')
    foreach ($r in $script:Sorted) {
        $lv = $r.Level
        if ($r.Fixed) { $lv = 'NAPRAWIONO' }
        $lines += "[$lv] $($r.Cat): $($r.Name)"
        if ($r.Tip -and -not $r.Fixed) { $lines += "    -> $($r.Tip)" }
        if ($r.Detail) { $lines += (($r.Detail -split "`r?`n") | ForEach-Object { '       ' + $_ }) }
    }
    $lines | Out-File -FilePath $path -Encoding UTF8
    Start-Process notepad.exe $path
})

$form.Add_FormClosing({
    $timer.Stop()
    $sync.Run = $false
    try { $psLive.Stop(); $psLive.Dispose(); $rsLive.Close() } catch {}
})

# pusta lista na start
$hint = New-Lbl 'Kliknij SKANUJ albo PEŁNY SKAN – wyniki pojawią się tutaj.' 0 12 656 30 $FontUI $Clr.Muted
$hint.TextAlign = 'MiddleCenter'
$flow.Controls.Add($hint)
Update-Chips

.{
    if ($env:ZORAUP_SELFTEST -eq '1') {
        # Tryb autotestu (używany przez GitHub Actions) – bez pokazywania okna
        $Error.Clear()
        "== Szybki skan =="
        $null = Invoke-Scan $false
        "== Pełny skan (bez testu obciążenia) =="
        $script:DoLoadTest = $false
        $null = Invoke-Scan $true
        $order = @{ 'PROBLEM' = 0; 'UWAGA' = 1; 'INFO' = 2; 'OK' = 3 }
        $script:Sorted = @($script:Results | Sort-Object { $order[$_.Level] }, Idx)
        Render-Results; Update-Score
        foreach ($r in $script:Sorted) { "[{0}] {1}: {2}{3}" -f $r.Level, $r.Cat, $r.Name, $(if ($r.Fix) { "  (poprawka: $($r.Fix))" } else { '' }) }
        "Wynik: $($ring.Value)/100, wyników: $($script:Results.Count)"
        # Testy poprawek na fałszywym pliku ustawień Fortnite
        $bk = Load-Backup
        foreach ($fid in @('fn_vsync', 'fn_fullscreen', 'fn_comp', 'gamemode', 'dvr', 'winopt', 'mouse')) {
            $tr = [pscustomobject]@{ Fix = $fid; Data = 144; Fixed = $false }
            try { & $FixApply[$fid] $tr $bk | Out-Null; "FIX OK: $fid" } catch { "FIX BŁĄD: $fid -> $($_.Exception.Message)"; $script:SelfFail = $true }
        }
        $tr = [pscustomobject]@{ Fix = 'fn_fps'; Data = 144; Fixed = $false }
        try { & $FixApply['fn_fps'] $tr $bk | Out-Null; "FIX OK: fn_fps" } catch { "FIX BŁĄD: fn_fps -> $($_.Exception.Message)"; $script:SelfFail = $true }
        Save-Backup $bk
        if (Test-Path -LiteralPath $FnIni) { "--- ini po poprawkach ---"; Get-Content -LiteralPath $FnIni }
        $bk2 = Load-Backup
        "Kopia: rejestr $($bk2.Reg.Count), ini: $([bool]$bk2.IniBackup)"
        "--- Błędy PowerShell (pierwsze 60) ---"
        $Error | Select-Object -First 60 | ForEach-Object { "linia $($_.InvocationInfo.ScriptLineNumber): $($_.Exception.Message)" }
        $sync.Run = $false
        if ($script:SelfFail) { exit 1 }
        exit 0
    }
}

$timer.Start()
[void]$form.ShowDialog()

} catch {
    if ($env:ZORAUP_SELFTEST -eq '1') { "BŁĄD KRYTYCZNY: $($_.Exception.Message) (linia $($_.InvocationInfo.ScriptLineNumber))"; exit 2 }
    $msg = "Nie udało się uruchomić aplikacji.`n`n$($_.Exception.Message)`n`nLinia: $($_.InvocationInfo.ScriptLineNumber)`n`nZrób zrzut ekranu i zgłoś błąd na GitHubie (Lizqk054319/FortnitePing)."
    [void][System.Windows.Forms.MessageBox]::Show($msg, $AppName, 'OK', 'Error')
}
