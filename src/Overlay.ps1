# =====================================================================
#  Soapy Boost — Contador no jogo (FPS, 1% low, CPU e GPU)
#  • FPS medido pelo Intel PresentMon (ETW do Windows): não injeta nada no jogo,
#    funciona em DirectX 9–12, Vulkan e OpenGL e é seguro com anti-cheat.
#  • Janela transparente "por cima" que deixa os cliques passarem.
#    Aparece em jogos no modo janela / tela cheia sem bordas. Em tela cheia
#    exclusiva o próprio Windows não deixa nenhuma janela ficar por cima.
#  • Atalho global: Ctrl+Alt+F
# =====================================================================

if (-not ('ABFrameCounter' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;

public class ABFrameCounter {
    class Frame { public long At; public double Ms; public double T; }
    class Chain { public int Pid; public LinkedList<Frame> Q = new LinkedList<Frame>(); }
    Process p;
    readonly object gate = new object();
    // Uma "cadeia" por processo + swapchain: o jogo e as sobreposições (Steam, Discord...) ficam separados
    readonly Dictionary<string, Chain> chains = new Dictionary<string, Chain>();
    readonly Stopwatch clock = Stopwatch.StartNew();
    int colPid = -1, colFt = -1, colSc = -1, colT = -1;
    double tScale = 1.0;   // TimeInSeconds (v1) vem em segundos; CPUStartTime (v2) em ms
    string exePath; bool retried;
    public volatile string Error = null;
    public volatile int Lines = 0;
    public long WindowMs = 10000;
    public string SessionName = "SoapyBoostOverlay";

    // Acumula TODOS os quadros de um processo (partida inteira) para FPS médio e 1% low finais
    public volatile int AccumPid = 0;
    public volatile bool AccumOn = false;
    readonly Dictionary<string, List<float>> accum = new Dictionary<string, List<float>>();
    public void AccumStart(int pid) { lock (gate) { accum.Clear(); } AccumPid = pid; AccumOn = true; }
    public void AccumReset() { AccumOn = false; AccumPid = 0; lock (gate) { accum.Clear(); } }
    // [FPS médio, 1% low, quadros] da cadeia com mais quadros do processo; NaN sem dados
    public double[] AccumResult() {
        List<float> best = null;
        lock (gate) { foreach (var l in accum.Values) if (best == null || l.Count > best.Count) best = l; best = best == null ? null : new List<float>(best); }
        if (best == null || best.Count < 300) return new double[] { double.NaN, double.NaN, best == null ? 0 : best.Count };
        double sum = 0; foreach (float v in best) sum += v;
        best.Sort();
        int k = Math.Max(1, best.Count / 100); double w = 0;
        for (int i = best.Count - k; i < best.Count; i++) w += best[i];
        return new double[] { 1000.0 * best.Count / sum, 1000.0 / (w / k), best.Count };
    }

    public bool Start(string exe) { exePath = exe; return Launch(true); }

    // Métricas clássicas (MsBetweenPresents, as mesmas do CapFrameX/Afterburner). Se esta versão
    // do PresentMon não aceitar a opção, reinicia sem ela.
    bool Launch(bool v1) {
        try {
            var si = new ProcessStartInfo(exePath,
                "--output_stdout --no_console_stats --stop_existing_session --session_name " + SessionName + (v1 ? " --v1_metrics" : ""));
            si.UseShellExecute = false; si.RedirectStandardOutput = true; si.RedirectStandardError = true; si.CreateNoWindow = true;
            p = new Process(); p.StartInfo = si;
            p.OutputDataReceived += (s, e) => { if (e.Data != null) Feed(e.Data); };
            p.ErrorDataReceived += (s, e) => { if (!string.IsNullOrEmpty(e.Data)) Error = e.Data; };
            p.Start(); p.BeginOutputReadLine(); p.BeginErrorReadLine();
            if (v1) {
                var me = this;
                System.Threading.ThreadPool.QueueUserWorkItem(_ => {
                    System.Threading.Thread.Sleep(2500);
                    try { if (!me.retried && me.p.HasExited && me.Lines == 0) { me.retried = true; me.Error = null; me.Launch(false); } } catch { }
                });
            }
            return true;
        } catch (Exception ex) { Error = ex.Message; return false; }
    }

    public bool Running { get { try { return p != null && !p.HasExited; } catch { return false; } } }

    public void Stop() { try { if (p != null && !p.HasExited) p.Kill(); } catch { } }

    public void Feed(string line) {
        Lines++;
        string[] f = line.Split(',');
        if (colFt < 0) {
            for (int i = 0; i < f.Length; i++) {
                string h = f[i].Trim();
                if (h == "ProcessID") colPid = i;
                if (h == "SwapChainAddress") colSc = i;
                if (h == "TimeInSeconds") { colT = i; tScale = 1000.0; }
                if (h == "CPUStartTime" && colT < 0) { colT = i; tScale = 1.0; }
                if (h == "MsBetweenPresents" || h == "msBetweenPresents" || (h == "FrameTime" && colFt < 0)) colFt = i;
            }
            return;
        }
        if (colPid < 0 || f.Length <= Math.Max(colPid, colFt)) return;
        int pid; double ms;
        if (!int.TryParse(f[colPid], out pid)) return;
        if (!double.TryParse(f[colFt], NumberStyles.Float, CultureInfo.InvariantCulture, out ms)) return;
        if (ms <= 0 || ms > 5000) return;
        double t = double.NaN;
        if (colT >= 0 && f.Length > colT) { double tv; if (double.TryParse(f[colT], NumberStyles.Float, CultureInfo.InvariantCulture, out tv)) t = tv * tScale; }
        string key = pid + "|" + (colSc >= 0 && f.Length > colSc ? f[colSc] : "");
        long now = clock.ElapsedMilliseconds;
        lock (gate) {
            Chain c;
            if (!chains.TryGetValue(key, out c)) { c = new Chain { Pid = pid }; chains[key] = c; }
            c.Q.AddLast(new Frame { At = now, Ms = ms, T = t });
            if (AccumOn && pid == AccumPid) {
                List<float> al;
                if (!accum.TryGetValue(key, out al)) { al = new List<float>(); accum[key] = al; }
                if (al.Count < 4000000) al.Add((float)ms);
            }
            while (c.Q.Count > 0 && now - c.Q.First.Value.At > WindowMs + 1000) c.Q.RemoveFirst();
        }
    }

    static int Recent(Chain c, long now, long ms) { int n = 0; foreach (var fr in c.Q) if (now - fr.At <= ms) n++; return n; }

    // A cadeia do jogo = a que mais apresentou quadros nos últimos 2 s
    Chain MainChain(int pid, long now) {
        Chain best = null; int bestN = 0;
        foreach (var c in chains.Values) {
            if (c.Pid != pid) continue;
            int n = Recent(c, now, 2000);
            if (n > bestN) { bestN = n; best = c; }
        }
        return best;
    }

    // [fps, 1% low, frametime médio (ms)] da cadeia principal do processo; NaN quando não há quadros recentes
    public double[] Stats(int pid) {
        double nan = double.NaN;
        long now = clock.ElapsedMilliseconds;
        var recent = new List<double>(); var window = new List<double>();
        double fpsCount = nan;
        lock (gate) {
            Chain c = MainChain(pid, now);
            if (c == null) return new double[] { nan, nan, nan };
            foreach (var fr in c.Q) {
                if (now - fr.At <= WindowMs) window.Add(fr.Ms);
                if (now - fr.At <= 1500) recent.Add(fr.Ms);
            }
            // FPS como a Steam e os jogos contam: quadros apresentados no último segundo (relógio do PresentMon)
            var last = c.Q.Last;
            if (last != null && !double.IsNaN(last.Value.T)) {
                double tEnd = last.Value.T, tFirst = tEnd; int n = 0;
                for (var nd = last; nd != null && tEnd - nd.Value.T <= 1000.0 && !double.IsNaN(nd.Value.T); nd = nd.Previous) { tFirst = nd.Value.T; n++; }
                if (n >= 3 && tEnd - tFirst > 200) fpsCount = (n - 1) * 1000.0 / (tEnd - tFirst);
            }
        }
        if (recent.Count < 2) return new double[] { nan, nan, nan };
        double sum = 0; foreach (double v in recent) sum += v;
        double avg = sum / recent.Count;
        if (!double.IsNaN(fpsCount)) avg = 1000.0 / fpsCount;
        double low = nan;
        if (window.Count >= 100) {
            window.Sort();
            int k = Math.Max(1, window.Count / 100);
            double w = 0; for (int i = window.Count - k; i < window.Count; i++) w += window[i];
            low = 1000.0 / (w / k);
        }
        return new double[] { 1000.0 / avg, low, avg };
    }

    // Processo com mais quadros nos últimos 2 s (o jogo, quando a janela em foco não renderiza)
    public int Busiest() {
        long now = clock.ElapsedMilliseconds; int best = 0, bestN = 0;
        lock (gate) {
            foreach (var c in chains.Values) {
                int n = Recent(c, now, 2000);
                if (n > bestN) { bestN = n; best = c.Pid; }
            }
        }
        return bestN >= 20 ? best : 0;
    }

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int idx);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int idx, int val);

    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int cbSize; public RECT Mon, Work; public int Flags; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder sb, int n);

    // Janela em foco ocupa o monitor inteiro (tela cheia ou sem bordas) e não é a área de trabalho
    public static bool ForegroundFullscreen() {
        IntPtr h = GetForegroundWindow();
        if (h == IntPtr.Zero) return false;
        var sb = new System.Text.StringBuilder(64); GetClassName(h, sb, 64);
        string cls = sb.ToString();
        if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd") return false;
        RECT r; if (!GetWindowRect(h, out r)) return false;
        var mi = new MONITORINFO(); mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
        if (!GetMonitorInfo(MonitorFromWindow(h, 2), ref mi)) return false;
        return r.L <= mi.Mon.L && r.T <= mi.Mon.T && r.R >= mi.Mon.R && r.B >= mi.Mon.B;
    }

    public static int ForegroundPid() {
        int pid = 0; IntPtr h = GetForegroundWindow();
        if (h != IntPtr.Zero) GetWindowThreadProcessId(h, out pid);
        return pid;
    }

    // Janela que não rouba o foco e deixa o clique passar para o jogo
    public static void MakeClickThrough(IntPtr h) {
        const int GWL_EXSTYLE = -20;
        int ex = GetWindowLong(h, GWL_EXSTYLE);
        SetWindowLong(h, GWL_EXSTYLE, ex | 0x20 | 0x80 | 0x80000 | 0x8000000);
    }
}

// Atalho global com ID próprio (o de Ctrl+Alt+G continua na classe ABHotkey)
public class ABHotkeyId : System.Windows.Forms.NativeWindow, IDisposable {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    int id;
    public volatile bool Pressed;
    public bool Ok;
    public ABHotkeyId(int hotkeyId, uint mods, uint vk) {
        id = hotkeyId;
        CreateHandle(new System.Windows.Forms.CreateParams());
        Ok = RegisterHotKey(Handle, id, mods | 0x4000, vk);
    }
    protected override void WndProc(ref System.Windows.Forms.Message m) {
        if (m.Msg == 0x0312 && m.WParam.ToInt32() == id) Pressed = true;
        base.WndProc(ref m);
    }
    public void Dispose() { try { UnregisterHotKey(Handle, id); } catch { } DestroyHandle(); }
}
'@ -ReferencedAssemblies System.Windows.Forms
}

# ---------------------------------------------------------------------
#  Preferências
# ---------------------------------------------------------------------
$Global:ABOverlayCorners = [ordered]@{ TL = 'Canto superior esquerdo'; TR = 'Canto superior direito'; BL = 'Canto inferior esquerdo'; BR = 'Canto inferior direito' }
$Global:ABOverlayItems = [ordered]@{ Fps = 'FPS'; Low = '1% low'; Ft = 'Tempo de quadro (ms)'; Cpu = 'CPU (uso e temperatura)'; Gpu = 'GPU (uso e temperatura)'; Ram = 'RAM' }

function Get-ABOverlayCfg {
    $c = [ordered]@{
        Corner = [string](Get-ABPref 'OverlayCorner' 'TL')
        Size   = [string](Get-ABPref 'OverlaySize' 'M')
        Auto   = [bool](Get-ABPref 'OverlayAuto' $false)
        Items  = @(([string](Get-ABPref 'OverlayItems' 'Fps,Low,Cpu,Gpu')).Split(',') | Where-Object { $_ })
    }
    if (-not $Global:ABOverlayCorners.Contains($c.Corner)) { $c.Corner = 'TL' }
    return $c
}

# ---------------------------------------------------------------------
#  Liga / desliga
# ---------------------------------------------------------------------
function Test-ABOverlayOn { return [bool]$Global:ABOverlayWin }

function Start-ABOverlay([switch]$Auto) {
    if ($Global:ABOverlayWin) { return }
    $pm = Get-ABPresentMonPath
    if (-not $pm) {
        if ($Global:ABOverlayInstalling) { return }
        $Global:ABOverlayInstalling = $true
        Show-ABToast 'Baixando o medidor de FPS (Intel PresentMon, gratuito)…' 'info'
        Start-ABJob 'Baixando o PresentMon…' { Install-ABPresentMon } $null {
            param($res, $err, $ctx)
            $Global:ABOverlayInstalling = $false
            if ($err) { Show-ABToast "Não foi possível baixar o PresentMon: $err" 'err'; return }
            Start-ABOverlay
        }
        return
    }
    $fc = New-Object ABFrameCounter
    if (-not $fc.Start($pm)) { Show-ABToast "Não foi possível iniciar o medidor de FPS: $($fc.Error)" 'err'; return }
    $Global:ABOverlayFc = $fc
    $Global:ABOverlayAuto = [bool]$Auto

    $cfg = Get-ABOverlayCfg
    $fs = switch ($cfg.Size) { 'S' { 12 } 'L' { 18 } default { 14 } }
    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" Topmost="True" ShowInTaskbar="False"
        ShowActivated="False" Focusable="False" SizeToContent="WidthAndHeight" ResizeMode="NoResize" Title="Soapy Boost Overlay">
  <Border Background="#B3000000" CornerRadius="8" Padding="10,6" Margin="10">
    <StackPanel x:Name="Rows" TextElement.FontFamily="Consolas" TextElement.FontSize="$fs" TextElement.FontWeight="Bold"/>
  </Border>
</Window>
"@
    $w = [Windows.Markup.XamlReader]::Parse($xaml)
    $rows = $w.FindName('Rows')
    $Global:ABOverlayRows = [ordered]@{}
    foreach ($k in $Global:ABOverlayItems.Keys) {
        if ($cfg.Items -notcontains $k) { continue }
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Foreground = B '#FFFFFF'; $tb.Text = ''
        [void]$rows.Children.Add($tb)
        $Global:ABOverlayRows[$k] = $tb
    }
    $w.Add_SourceInitialized({
        $h = (New-Object System.Windows.Interop.WindowInteropHelper($this)).Handle
        [ABFrameCounter]::MakeClickThrough($h)
    })
    $w.Add_ContentRendered({ Set-ABOverlayPosition })
    $Global:ABOverlayWin = $w
    $w.Show()
    Set-ABOverlayPosition
    Update-ABOverlay
    Write-ABLog 'Contador no jogo ligado.'
}

function Stop-ABOverlay {
    try { if ($Global:ABOverlayFc) { $Global:ABOverlayFc.Stop() } } catch {}
    try { if ($Global:ABOverlayWin) { $Global:ABOverlayWin.Close() } } catch {}
    $Global:ABOverlayFc = $null; $Global:ABOverlayWin = $null; $Global:ABOverlayRows = $null; $Global:ABOverlayAuto = $false
}

function Switch-ABOverlay {
    if (Test-ABOverlayOn) { Stop-ABOverlay; Show-ABToast 'Contador no jogo desligado.' 'info' }
    else { Start-ABOverlay; Show-ABToast '✔  Contador no jogo ligado. Ctrl+Alt+F liga e desliga.' 'ok' }
    if ($Global:ABCurrentPage -eq 'monitor') { Show-ABPage 'monitor' }
}

function Set-ABOverlayPosition {
    $w = $Global:ABOverlayWin
    if (-not $w) { return }
    $wa = [System.Windows.SystemParameters]::WorkArea
    $sw = [System.Windows.SystemParameters]::PrimaryScreenWidth; $sh = [System.Windows.SystemParameters]::PrimaryScreenHeight
    $ww = $w.ActualWidth; $wh = $w.ActualHeight
    switch ((Get-ABOverlayCfg).Corner) {
        'TR' { $w.Left = $sw - $ww; $w.Top = 0 }
        'BL' { $w.Left = 0; $w.Top = $sh - $wh }
        'BR' { $w.Left = $sw - $ww; $w.Top = $sh - $wh }
        default { $w.Left = 0; $w.Top = 0 }
    }
}

# ---------------------------------------------------------------------
#  Atualização (1x por segundo)
# ---------------------------------------------------------------------
# Programas que nunca são jogos (o contador some quando eles estão em foco)
$Global:ABOverlayNotGames = @('explorer', 'chrome', 'msedge', 'firefox', 'brave', 'opera', 'vivaldi', 'discord', 'whatsapp', 'telegram', 'spotify',
    'steamwebhelper', 'steam', 'epicgameslauncher', 'battle.net', 'eadesktop', 'riotclientux', 'code', 'devenv', 'obs64', 'vlc', 'mpc-hc64',
    'powerpnt', 'winword', 'excel', 'outlook', 'teams', 'ms-teams', 'slack', 'zoom', 'photoshop', 'premiere pro', 'claude', 'powershell', 'windowsterminal')

function Get-ABOverlayGameNames {
    if (-not $Global:ABOverlayGameNames -or ((Get-Date) - $Global:ABOverlayGameNamesAt).TotalSeconds -gt 60) {
        $Global:ABOverlayGameNames = @(Get-ABGames | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_.Exe).ToLowerInvariant() })
        $Global:ABOverlayGameNamesAt = Get-Date
    }
    return $Global:ABOverlayGameNames
}

# PID do jogo em foco, ou 0 quando não há jogo (área de trabalho, navegador, Discord…)
function Get-ABOverlayGamePid {
    $fp = [ABFrameCounter]::ForegroundPid()
    if (-not $fp -or $fp -eq $PID) { return 0 }
    $name = ''; try { $name = (Get-Process -Id $fp -ErrorAction Stop).ProcessName.ToLowerInvariant() } catch { return 0 }
    if ((Get-ABOverlayGameNames) -contains $name) { return $fp }
    if ($Global:ABOverlayNotGames -contains $name) { return 0 }
    if ([ABFrameCounter]::ForegroundFullscreen()) { return $fp }
    return 0
}

# Ajustes do próprio app que forçam a tela cheia exclusiva: com eles, nenhuma janela externa
# (o nosso contador incluído) consegue aparecer por cima do jogo.
function Get-ABOverlayFsoConflicts {
    $glob = $false
    try { $t = Get-ABTweak 'gpu_fso'; if ($t) { $glob = [bool](Test-ABTweak $t) } } catch {}
    $games = @()
    foreach ($g in @(Get-ABGames)) { try { if (Test-ABGameOption $g 'Fso') { $games += $g } } catch {} }
    return [pscustomobject]@{ Global = $glob; Games = $games; Any = ($glob -or $games.Count -gt 0) }
}

# Avisa uma vez por jogo aberto quando o contador está ligado mas o FSO desligado vai escondê-lo
function Test-ABOverlayFsoWarn([int]$GamePid) {
    if (-not $Global:ABOverlayFsoWarned) { $Global:ABOverlayFsoWarned = @{} }
    if ($Global:ABOverlayFsoWarned.ContainsKey($GamePid)) { return }
    $Global:ABOverlayFsoWarned[$GamePid] = $true
    $exe = ''; try { $exe = (Get-Process -Id $GamePid -ErrorAction Stop).Path } catch {}
    $c = Get-ABOverlayFsoConflicts
    $hit = $c.Global -or [bool](@($c.Games | Where-Object { $exe -and $_.Exe -eq $exe }).Count)
    if (-not $hit) { return }
    $msg = 'O contador de FPS pode não aparecer neste jogo: a otimização de tela cheia (FSO) está desligada e o jogo roda em tela cheia exclusiva. Veja como resolver na página Monitor.'
    try { Show-ABToast "⚠  $msg" 'warn' } catch {}
    try { Show-ABTrayTip 'Contador escondido pelo modo de tela cheia' $msg } catch {}
}

# FPS: verde ≥ 100, amarelo ≥ 50. 1% low: comparado ao próprio FPS (o que importa é a estabilidade)
function Get-ABFpsColor($fps) {
    if ([double]::IsNaN($fps)) { return '#B2BACB' }
    if ($fps -ge 100) { return '#3DDC97' }
    if ($fps -ge 50) { return '#FACC15' }
    return '#FF5C7A'
}
function Get-ABLowColor($low, $fps) {
    if ([double]::IsNaN($low) -or [double]::IsNaN($fps) -or $fps -le 0) { return '#B2BACB' }
    $r = $low / $fps
    if ($r -ge 0.6) { return '#3DDC97' }
    if ($r -ge 0.4) { return '#FACC15' }
    return '#FF5C7A'
}

function Update-ABOverlay {
    $r = $Global:ABOverlayRows; $fc = $Global:ABOverlayFc; $w = $Global:ABOverlayWin
    if (-not $r -or -not $fc -or -not $w) { return }
    $gp = Get-ABOverlayGamePid
    if (-not $gp) {
        # fora de jogo: esconde (no navegador/área de trabalho o "FPS" não significa nada)
        if ($w.Visibility -ne 'Hidden') { $w.Visibility = 'Hidden' }
        return
    }
    if ($w.Visibility -ne 'Visible') { $w.Visibility = 'Visible'; Set-ABOverlayPosition; Test-ABOverlayFsoWarn $gp }
    $st = $fc.Stats($gp)
    $fps = $st[0]; $low = $st[1]; $ft = $st[2]
    $s = $null
    try { $s = Read-ABSensors } catch {}
    if ($r.Contains('Fps')) { $r.Fps.Text = "FPS  $(Format-ABNum $fps)"; $r.Fps.Foreground = B (Get-ABFpsColor $fps) }
    if ($r.Contains('Low')) { $r.Low.Text = "1%   $(Format-ABNum $low)"; $r.Low.Foreground = B (Get-ABLowColor $low $fps) }
    if ($r.Contains('Ft')) { $r.Ft.Text = "MS   $(Format-ABNum $ft '{0:N1}')" }
    if ($s) {
        if ($r.Contains('Cpu')) { $r.Cpu.Text = "CPU  $(Format-ABNum $s.CpuUsage)%" + $(if (-not [double]::IsNaN($s.CpuTemp)) { "  $(Format-ABNum $s.CpuTemp)°C" } else { '' }) }
        if ($r.Contains('Gpu')) { $r.Gpu.Text = "GPU  $(Format-ABNum $s.GpuUsage)%" + $(if (-not [double]::IsNaN($s.GpuTemp)) { "  $(Format-ABNum $s.GpuTemp)°C" } else { '' }) }
        if ($r.Contains('Ram')) { $r.Ram.Text = "RAM  $(Format-ABNum $s.RamUsedGB '{0:N1}') GB" }
    }
    if ($fc.Lines -eq 0 -and $fc.Error -and $r.Contains('Fps')) { $r.Fps.Text = 'FPS  indisponível' }
    # guarda amostras para a análise da partida
    if (-not [double]::IsNaN($fps) -and $s) {
        $name = ''; try { $name = (Get-Process -Id $gp -ErrorAction Stop).ProcessName } catch {}
        if (-not $Global:ABOverlaySamples -or $Global:ABOverlaySamples.Game -ne $name) {
            $Global:ABOverlaySamples = @{ Game = $name; List = New-Object System.Collections.Generic.List[object] }
        }
        $Global:ABOverlaySamples.List.Add(@($fps, $low, $s.CpuUsage, $s.GpuUsage, $s.RamPct))
        if ($Global:ABOverlaySamples.List.Count -gt 900) { $Global:ABOverlaySamples.List.RemoveAt(0) }
    }
    # alguns jogos "roubam" o topo: reafirma sem roubar o foco
    try { $w.Topmost = $false; $w.Topmost = $true } catch {}
}

# Liga sozinho durante a Sessão de jogo (se o usuário escolheu)
function Invoke-ABOverlayTick {
    try {
        if ((Get-ABOverlayCfg).Auto) {
            $active = [bool](Get-ABActiveSession)
            if ($active -and -not (Test-ABOverlayOn)) { Start-ABOverlay -Auto }
            elseif (-not $active -and (Test-ABOverlayOn) -and $Global:ABOverlayAuto) { Stop-ABOverlay }
        }
        if (Test-ABOverlayOn) {
            if (-not $Global:ABOverlayFc.Running) { Stop-ABOverlay; return }
            Update-ABOverlay
        }
    } catch { Write-ABLog "Contador no jogo: $($_.Exception.Message)" 'AVISO' }
}

function Initialize-ABOverlay {
    $Global:ABOverlayTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABOverlayTimer.Interval = [TimeSpan]::FromSeconds(1)
    $Global:ABOverlayTimer.Add_Tick({ Invoke-ABOverlayTick })
    $Global:ABOverlayTimer.Start()
    try {
        # Ctrl (2) + Alt (1) + F (0x46)
        $Global:ABOverlayKey = New-Object ABHotkeyId(0x5B02, 3, 0x46)
        if (-not $Global:ABOverlayKey.Ok) { Write-ABLog 'Atalho Ctrl+Alt+F já está em uso por outro programa.' 'AVISO' }
        $Global:ABOverlayKeyTimer = New-Object System.Windows.Threading.DispatcherTimer
        $Global:ABOverlayKeyTimer.Interval = [TimeSpan]::FromMilliseconds(250)
        $Global:ABOverlayKeyTimer.Add_Tick({ if ($Global:ABOverlayKey -and $Global:ABOverlayKey.Pressed) { $Global:ABOverlayKey.Pressed = $false; Switch-ABOverlay } })
        $Global:ABOverlayKeyTimer.Start()
    } catch { Write-ABLog "Atalho do contador indisponível: $($_.Exception.Message)" 'AVISO' }
}

function Exit-ABOverlay {
    try { $Global:ABOverlayTimer.Stop() } catch {}
    try { $Global:ABOverlayKeyTimer.Stop() } catch {}
    try { if ($Global:ABOverlayKey) { $Global:ABOverlayKey.Dispose(); $Global:ABOverlayKey = $null } } catch {}
    Stop-ABOverlay
}

# ---------------------------------------------------------------------
#  Análise da partida: o que está derrubando o 1% low e como resolver
# ---------------------------------------------------------------------
function Get-ABMedian($vals) {
    $a = @($vals | Where-Object { $null -ne $_ -and -not [double]::IsNaN([double]$_) } | Sort-Object)
    if (-not $a.Count) { return [double]::NaN }
    return [double]$a[[int][math]::Floor($a.Count / 2)]
}

function Get-ABOverlayAnalysis {
    $smp = $Global:ABOverlaySamples
    if (-not $smp -or $smp.List.Count -lt 30) { return $null }
    $L = $smp.List
    $fps = Get-ABMedian ($L | ForEach-Object { $_[0] }); $low = Get-ABMedian ($L | ForEach-Object { $_[1] })
    $cpu = Get-ABMedian ($L | ForEach-Object { $_[2] }); $gpu = Get-ABMedian ($L | ForEach-Object { $_[3] }); $ram = Get-ABMedian ($L | ForEach-Object { $_[4] })
    $ratio = $(if ($fps -gt 0 -and -not [double]::IsNaN($low)) { $low / $fps } else { [double]::NaN })
    $hz = 0; try { $hz = [int]$Global:ABInfo.Display.Hz } catch {}
    $cap = [int]([math]::Max(60, [math]::Floor($fps * 0.85 / 5) * 5))
    if ($hz -ge 100 -and $cap -gt ($hz - 3)) { $cap = $hz - 3 }
    $a = [ordered]@{ Game = $smp.Game; Minutes = [math]::Round($L.Count / 60, 1); Fps = $fps; Low = $low; Ratio = $ratio; Cpu = $cpu; Gpu = $gpu; Ram = $ram; Cap = $cap; Kind = 'ok'; ShowCap = $false; Items = @() }
    if (-not [double]::IsNaN($ratio) -and $ratio -ge 0.6) {
        $a.Kind = 'ok'; $a.Items += "Frametime estável: o 1% low está em $([math]::Round($ratio * 100))% do FPS médio. Nada a corrigir."
        return [pscustomobject]$a
    }
    if ($ram -ge 85) { $a.Kind = 'ram'; $a.Items += "Memória RAM em $([math]::Round($ram))% de uso: quando ela enche, o Windows joga dados para o disco e o jogo trava. Feche navegador e apps pesados antes de jogar (Antes da partida) e ligue a limpeza inteligente de RAM na Sessão de jogo." }
    if ($cpu -ge 85 -and $gpu -lt 95) {
        if ($a.Kind -eq 'ok') { $a.Kind = 'cpu' }
        $a.ShowCap = $true
        $a.Items += "Processador no limite ($([math]::Round($cpu))%) enquanto a placa de vídeo sobra ($([math]::Round($gpu))%). Quando a CPU não dá conta de todos os quadros, alguns demoram muito: é isso que derruba o 1% low. A correção mais eficaz é LIMITAR o FPS um pouco abaixo do que o PC sustenta (sugestão: $cap). Você perde um pouco de FPS médio e ganha quadros regulares, sem travadas."
        $a.Items += 'Feche o que roda em segundo plano (navegador, Discord com vídeo, launchers) e ligue a Sessão de jogo para este jogo: ela pausa serviços e dá prioridade ao jogo.'
    } elseif ($gpu -ge 95) {
        if ($a.Kind -eq 'ok') { $a.Kind = 'gpu' }
        $a.ShowCap = $true
        $a.Items += "Placa de vídeo no limite ($([math]::Round($gpu))%). Reduza sombras, reflexos e distância de visão, ou ligue DLSS/FSR no modo Qualidade. Limitar o FPS em $cap também estabiliza os quadros."
    } elseif ($a.Kind -eq 'ok') {
        $a.Kind = 'other'
        $a.Items += 'Nem a CPU nem a GPU estão no limite: travadas assim costumam vir de compilação de shaders (primeiros minutos de jogo), disco lento ou programas em segundo plano. Jogue mais alguns minutos e analise de novo; se continuar, rode a Sessão de jogo e confira a Saúde do PC.'
    }
    return [pscustomobject]$a
}

function Add-ABOverlayAnalysisCard {
    Add-ABSection 'Análise da partida' 'Descobre o que derruba o 1% low no jogo que você está jogando e corrige'
    $a = Get-ABOverlayAnalysis
    if (-not $a) {
        Add-ABPage (New-ABElement @"
<Border Style="{DynamicResource Card}"><TextBlock Style="{DynamicResource Body}" Text="Ligue o contador e jogue pelo menos 1 minuto. Depois volte aqui: o Soapy Boost compara FPS, 1% low, CPU, GPU e RAM da partida e mostra a causa das travadas e a correção."/></Border>
"@)
        return
    }
    $col = switch ($a.Kind) { 'ok' { '#3DDC97' } 'ram' { '#FF5C7A' } default { '#FFB547' } }
    $items = ($a.Items | ForEach-Object { "<TextBlock Style='{DynamicResource Body}' Margin='0,8,0,0' Text='$(X ("• " + $_))'/>" }) -join ''
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="$col">
  <StackPanel>
    <TextBlock Style="{DynamicResource CardTitle}" Text="$(X $a.Game) — últimos $($a.Minutes) min"/>
    <TextBlock Style="{DynamicResource Muted}" Margin="0,4,0,0" Text="FPS médio $(Format-ABNum $a.Fps) · 1% low $(Format-ABNum $a.Low) · CPU $(Format-ABNum $a.Cpu)% · GPU $(Format-ABNum $a.Gpu)% · RAM $(Format-ABNum $a.Ram)%"/>
    $items
    <WrapPanel x:Name="Act" Margin="0,14,0,0"/>
  </StackPanel>
</Border>
"@
    $act = $card.FindName('Act')
    $nv = $false; try { $nv = Test-ABNvidiaPresent } catch {}
    if ($a.ShowCap) {
        if ($nv) {
            $b = Add-ABButton $act "Limitar FPS em $($a.Cap) (driver NVIDIA)" {
                if (-not (Test-ABPro)) { Show-ABUpgrade 'Limitar FPS pelo driver'; return }
                try { Set-ABNvValue 'fps' ([uint32]$this.Tag); Show-ABToast "✔  FPS limitado em $($this.Tag) em todos os jogos. Reabra o jogo e compare o 1% low no contador." 'ok' }
                catch { Show-ABToast "Não foi possível: $($_.Exception.Message)" 'err' }
            } $a.Cap -Primary
        } else {
            [void]$act.Children.Add((New-ABElement "<TextBlock Style='{DynamicResource Body}' Margin='0,0,0,8' Text='Para limitar: use o limitador do próprio jogo ou, na AMD, o Frame Rate Target Control do Adrenalin em $($a.Cap).'/>"))
        }
    }
    if ($nv) {
        try { if ([int](Get-ABNvState)['fps'] -gt 0) { [void](Add-ABButton $act 'Remover limite de FPS' { try { Set-ABNvValue 'fps' 0; Show-ABToast '↩  Limite de FPS removido.' 'ok' } catch { Show-ABToast "Erro: $($_.Exception.Message)" 'err' } }) } } catch {}
    }
    if ($a.Kind -ne 'ok') {
        [void](Add-ABButton $act 'Abrir Sessão de jogo' { Show-ABPage 'games' })
        [void](Add-ABButton $act 'Antes da partida' { Show-ABPage 'focus' })
    }
    [void](Add-ABButton $act 'Analisar de novo' { Show-ABPage 'monitor' })
    Add-ABPage $card
}

# ---------------------------------------------------------------------
#  Cartão de configuração (página Monitor)
# ---------------------------------------------------------------------
function Add-ABOverlaySection {
    Add-ABSection 'Contador no jogo' 'FPS, 1% low, CPU e GPU por cima do jogo — liga e desliga com Ctrl+Alt+F'
    $cfg = Get-ABOverlayCfg
    $on = Test-ABOverlayOn
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#448B5CF6">
  <StackPanel>
    <TextBlock Style="{DynamicResource Body}" Text="O FPS é medido pelo Intel PresentMon, direto no Windows: nada é injetado no jogo, então é seguro com anti-cheat (Vanguard, VAC, EAC, BattlEye)."/>
    <Border Background="#1AFFB547" BorderBrush="#66FFB547" BorderThickness="1" CornerRadius="10" Padding="14,10" Margin="0,12,0,0">
      <TextBlock Style="{DynamicResource Body}" TextWrapping="Wrap"><Run Text="⚠  Não aparece no jogo? " Foreground="#FFB547" FontWeight="SemiBold"/><Run Text="Em tela cheia exclusiva o Windows não deixa nenhum programa externo ficar por cima do jogo. No jogo, em Vídeo › Modo de exibição, escolha Janela sem bordas (ou Tela cheia em janela). Valorant e CS2 vêm em tela cheia exclusiva por padrão. Com a otimização de tela cheia do Windows ligada, a latência é praticamente a mesma."/></TextBlock>
    </Border>
    <WrapPanel Margin="0,14,0,0">
      <Button x:Name="Tg" Style="{DynamicResource $(if ($on) { 'GhostButton' } else { 'PrimaryButton' })}" Content="$(if ($on) { 'Desligar contador' } else { 'Ligar contador' })" Margin="0,0,10,0"/>
      <ComboBox x:Name="Corner" Style="{DynamicResource Combo}" Width="220" Margin="0,0,10,0"/>
      <ComboBox x:Name="Size" Style="{DynamicResource Combo}" Width="120"/>
    </WrapPanel>
    <TextBlock Text="Mostrar:" Style="{DynamicResource Muted}" FontWeight="SemiBold" Margin="0,14,0,4"/>
    <WrapPanel x:Name="Items"/>
    <CheckBox x:Name="Auto" Style="{DynamicResource Check}" Margin="0,10,0,0" Content="Ligar sozinho durante a Sessão de jogo (e desligar quando o jogo fechar)"/>
  </StackPanel>
</Border>
"@
    $card.FindName('Tg').Add_Click({ Switch-ABOverlay })
    $cb = $card.FindName('Corner')
    foreach ($k in $Global:ABOverlayCorners.Keys) { $i = New-ABComboItem $Global:ABOverlayCorners[$k] $k; [void]$cb.Items.Add($i); if ($k -eq $cfg.Corner) { $cb.SelectedItem = $i } }
    $cb.Add_SelectionChanged({ Set-ABPref 'OverlayCorner' ([string]$this.SelectedItem.Tag); Set-ABOverlayPosition })
    $sz = $card.FindName('Size')
    foreach ($o in @(@('S', 'Pequeno'), @('M', 'Médio'), @('L', 'Grande'))) { $i = New-ABComboItem $o[1] $o[0]; [void]$sz.Items.Add($i); if ($o[0] -eq $cfg.Size) { $sz.SelectedItem = $i } }
    $sz.Add_SelectionChanged({ Set-ABPref 'OverlaySize' ([string]$this.SelectedItem.Tag); if (Test-ABOverlayOn) { $a = $Global:ABOverlayAuto; Stop-ABOverlay; if ($a) { Start-ABOverlay -Auto } else { Start-ABOverlay } } })
    $items = $card.FindName('Items')
    foreach ($k in $Global:ABOverlayItems.Keys) {
        $c = New-Object System.Windows.Controls.CheckBox
        $c.Style = $Global:Win.FindResource('Check'); $c.Width = 230
        $c.Content = $Global:ABOverlayItems[$k]; $c.Tag = $k; $c.IsChecked = ($cfg.Items -contains $k)
        $c.Add_Click({
            $l = @((Get-ABOverlayCfg).Items | Where-Object { $_ -ne [string]$this.Tag })
            if ($this.IsChecked) { $l += [string]$this.Tag }
            Set-ABPref 'OverlayItems' ($l -join ',')
            if (Test-ABOverlayOn) { $a = $Global:ABOverlayAuto; Stop-ABOverlay; if ($a) { Start-ABOverlay -Auto } else { Start-ABOverlay } }
        })
        [void]$items.Children.Add($c)
    }
    $au = $card.FindName('Auto'); $au.IsChecked = $cfg.Auto
    $au.Add_Click({ Set-ABPref 'OverlayAuto' ([bool]$this.IsChecked) })
    Add-ABPage $card
    Add-ABOverlayFsoCard
    Add-ABOverlayAnalysisCard
}

# Mostra só quando um ajuste do próprio app está escondendo o contador, com o botão para resolver
function Add-ABOverlayFsoCard {
    $c = Get-ABOverlayFsoConflicts
    if (-not $c.Any) { return }
    $where = @()
    if ($c.Global) { $where += '• "Desativar otimizações de tela cheia (FSO) — global", na página Placa de vídeo' }
    foreach ($g in $c.Games) { $where += "• ""Sem otimização de tela cheia"" no perfil de $($g.Name)" }
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#99FF5C7A">
  <StackPanel>
    <TextBlock Text="O contador vai ficar escondido nestes jogos" Foreground="#FF5C7A" FontWeight="SemiBold" FontSize="15"/>
    <TextBlock x:Name="Msg" Style="{DynamicResource Body}" TextWrapping="Wrap" Margin="0,8,0,0"/>
    <WrapPanel Margin="0,14,0,0">
      <Button x:Name="Fix" Style="{DynamicResource PrimaryButton}" Content="Religar a otimização de tela cheia"/>
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $card.FindName('Msg').Text = "Estes ajustes desligam a otimização de tela cheia do Windows e forçam a tela cheia exclusiva, em que nenhum contador externo consegue aparecer:`n$($where -join "`n")`n`nReligar a otimização mantém a mesma latência na maioria dos jogos atuais e deixa o Alt+Tab mais rápido."
    $card.FindName('Fix').Add_Click({
        $c2 = Get-ABOverlayFsoConflicts; $err = @()
        if ($c2.Global) { $r = Invoke-ABTweak (Get-ABTweak 'gpu_fso') -Revert; if (-not $r.Ok) { $err += $r.Error } }
        foreach ($g in $c2.Games) { try { Set-ABGameOption $g 'Fso' $false } catch { $err += $_.Exception.Message } }
        $Global:ABOverlayFsoWarned = @{}
        if ($err.Count) { Show-ABToast "Não foi possível religar tudo: $($err[0])" 'err' }
        else { Show-ABToast '✔  Otimização de tela cheia religada. Feche e abra o jogo para valer.' 'ok' }
        Show-ABPage 'monitor'
    })
    Add-ABPage $card
}
