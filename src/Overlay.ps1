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
    class Frame { public long At; public double Ms; }
    Process p;
    readonly object gate = new object();
    readonly Dictionary<int, LinkedList<Frame>> frames = new Dictionary<int, LinkedList<Frame>>();
    readonly Stopwatch clock = Stopwatch.StartNew();
    int colPid = -1, colFt = -1;
    public volatile string Error = null;
    public volatile int Lines = 0;

    public bool Start(string exe) {
        try {
            var si = new ProcessStartInfo(exe,
                "--output_stdout --no_console_stats --stop_existing_session --session_name SoapyBoostOverlay");
            si.UseShellExecute = false; si.RedirectStandardOutput = true; si.RedirectStandardError = true; si.CreateNoWindow = true;
            p = new Process(); p.StartInfo = si;
            p.OutputDataReceived += (s, e) => { if (e.Data != null) Feed(e.Data); };
            p.ErrorDataReceived += (s, e) => { if (!string.IsNullOrEmpty(e.Data)) Error = e.Data; };
            p.Start(); p.BeginOutputReadLine(); p.BeginErrorReadLine();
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
                if (h == "MsBetweenPresents" || h == "msBetweenPresents" || (h == "FrameTime" && colFt < 0)) colFt = i;
            }
            return;
        }
        if (colPid < 0 || f.Length <= Math.Max(colPid, colFt)) return;
        int pid; double ms;
        if (!int.TryParse(f[colPid], out pid)) return;
        if (!double.TryParse(f[colFt], NumberStyles.Float, CultureInfo.InvariantCulture, out ms)) return;
        if (ms <= 0 || ms > 5000) return;
        long now = clock.ElapsedMilliseconds;
        lock (gate) {
            LinkedList<Frame> q;
            if (!frames.TryGetValue(pid, out q)) { q = new LinkedList<Frame>(); frames[pid] = q; }
            q.AddLast(new Frame { At = now, Ms = ms });
            while (q.Count > 0 && now - q.First.Value.At > 6000) q.RemoveFirst();
        }
    }

    // [fps, 1% low, frametime médio (ms)] do processo; NaN quando não há quadros recentes
    public double[] Stats(int pid) {
        double nan = double.NaN;
        long now = clock.ElapsedMilliseconds;
        var recent = new List<double>(); var window = new List<double>();
        lock (gate) {
            LinkedList<Frame> q;
            if (!frames.TryGetValue(pid, out q)) return new double[] { nan, nan, nan };
            foreach (var fr in q) {
                if (now - fr.At <= 5000) window.Add(fr.Ms);
                if (now - fr.At <= 1500) recent.Add(fr.Ms);
            }
        }
        if (recent.Count < 2) return new double[] { nan, nan, nan };
        double sum = 0; foreach (double v in recent) sum += v;
        double avg = sum / recent.Count;
        double low = nan;
        if (window.Count >= 20) {
            window.Sort();
            int k = Math.Max(1, window.Count / 100);
            double w = 0; for (int i = window.Count - k; i < window.Count; i++) w += window[i];
            low = 1000.0 / (w / k);
        }
        return new double[] { 1000.0 / avg, low, avg };
    }

    // Processo que tem mais quadros nos últimos 2 s (o jogo, quando a janela em foco não renderiza)
    public int Busiest() {
        long now = clock.ElapsedMilliseconds; int best = 0, bestN = 0;
        lock (gate) {
            foreach (var kv in frames) {
                int n = 0; foreach (var fr in kv.Value) if (now - fr.At <= 2000) n++;
                if (n > bestN) { bestN = n; best = kv.Key; }
            }
        }
        return bestN >= 20 ? best : 0;
    }

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int idx);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int idx, int val);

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
function Get-ABFpsColor($fps) {
    if ([double]::IsNaN($fps)) { return '#B2BACB' }
    if ($fps -ge 100) { return '#3DDC97' }
    if ($fps -ge 50) { return '#FACC15' }
    return '#FF5C7A'
}

function Update-ABOverlay {
    $r = $Global:ABOverlayRows; $fc = $Global:ABOverlayFc
    if (-not $r -or -not $fc) { return }
    $pid0 = [ABFrameCounter]::ForegroundPid()
    if ($pid0 -eq $PID) { $pid0 = 0 }
    $st = $fc.Stats($pid0)
    if ([double]::IsNaN($st[0])) { $b = $fc.Busiest(); if ($b) { $st = $fc.Stats($b) } }
    $fps = $st[0]; $low = $st[1]; $ft = $st[2]
    $s = $null
    if ($r.Contains('Cpu') -or $r.Contains('Gpu') -or $r.Contains('Ram')) { try { $s = Read-ABSensors } catch {} }
    if ($r.Contains('Fps')) { $r.Fps.Text = "FPS  $(Format-ABNum $fps)"; $r.Fps.Foreground = B (Get-ABFpsColor $fps) }
    if ($r.Contains('Low')) { $r.Low.Text = "1%   $(Format-ABNum $low)"; $r.Low.Foreground = B (Get-ABFpsColor $low) }
    if ($r.Contains('Ft')) { $r.Ft.Text = "MS   $(Format-ABNum $ft '{0:N1}')" }
    if ($s) {
        if ($r.Contains('Cpu')) { $r.Cpu.Text = "CPU  $(Format-ABNum $s.CpuUsage)%" + $(if (-not [double]::IsNaN($s.CpuTemp)) { "  $(Format-ABNum $s.CpuTemp)°C" } else { '' }) }
        if ($r.Contains('Gpu')) { $r.Gpu.Text = "GPU  $(Format-ABNum $s.GpuUsage)%" + $(if (-not [double]::IsNaN($s.GpuTemp)) { "  $(Format-ABNum $s.GpuTemp)°C" } else { '' }) }
        if ($r.Contains('Ram')) { $r.Ram.Text = "RAM  $(Format-ABNum $s.RamUsedGB '{0:N1}') GB" }
    }
    if ($fc.Lines -eq 0 -and $fc.Error -and $r.Contains('Fps')) { $r.Fps.Text = 'FPS  indisponível' }
    # alguns jogos "roubam" o topo: reafirma sem roubar o foco
    try { $Global:ABOverlayWin.Topmost = $false; $Global:ABOverlayWin.Topmost = $true } catch {}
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
#  Cartão de configuração (página Monitor)
# ---------------------------------------------------------------------
function Add-ABOverlaySection {
    Add-ABSection 'Contador no jogo' 'FPS, 1% low, CPU e GPU por cima do jogo — liga e desliga com Ctrl+Alt+F'
    $cfg = Get-ABOverlayCfg
    $on = Test-ABOverlayOn
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#448B5CF6">
  <StackPanel>
    <TextBlock Style="{DynamicResource Body}" Text="O FPS é medido pelo Intel PresentMon, direto no Windows: nada é injetado no jogo, então é seguro com anti-cheat (Vanguard, EAC, BattlEye). O contador aparece em jogos no modo JANELA ou TELA CHEIA SEM BORDAS; em tela cheia exclusiva o Windows não deixa nada ficar por cima."/>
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
}
