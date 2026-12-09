# =====================================================================
#  Soapy Boost — "Antes da partida", ícone na bandeja e atalho global
# =====================================================================

if (-not ('ABHotkey' -as [type])) {
    Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

// Janela invisível que recebe o atalho global (WM_HOTKEY). O app consulta "Pressed" por um timer.
public class ABHotkey : NativeWindow, IDisposable {
    [DllImport("user32.dll")] private static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    [DllImport("user32.dll")] private static extern bool UnregisterHotKey(IntPtr h, int id);
    private const int WM_HOTKEY = 0x0312;
    public volatile bool Pressed;
    public bool Ok;
    public ABHotkey(uint mods, uint vk) {
        CreateHandle(new CreateParams());
        Ok = RegisterHotKey(Handle, 0x5B01, mods | 0x4000 /* MOD_NOREPEAT */, vk);
    }
    protected override void WndProc(ref Message m) {
        if (m.Msg == WM_HOTKEY) Pressed = true;
        base.WndProc(ref m);
    }
    public void Dispose() { try { UnregisterHotKey(Handle, 0x5B01); } catch { } DestroyHandle(); }
}
'@
}

# Programas comuns em segundo plano. Def = já vem marcado.
$Global:ABFocusApps = @(
    @{ P = 'chrome'; N = 'Google Chrome'; Def = $true }
    @{ P = 'msedge'; N = 'Microsoft Edge'; Def = $true }
    @{ P = 'firefox'; N = 'Firefox'; Def = $true }
    @{ P = 'opera'; N = 'Opera / Opera GX'; Def = $true }
    @{ P = 'brave'; N = 'Brave'; Def = $true }
    @{ P = 'OneDrive'; N = 'OneDrive'; Def = $true }
    @{ P = 'Dropbox'; N = 'Dropbox'; Def = $true }
    @{ P = 'GoogleDriveFS'; N = 'Google Drive'; Def = $true }
    @{ P = 'ms-teams'; N = 'Microsoft Teams'; Def = $true }
    @{ P = 'Teams'; N = 'Microsoft Teams (clássico)'; Def = $true }
    @{ P = 'slack'; N = 'Slack'; Def = $true }
    @{ P = 'Creative Cloud'; N = 'Adobe Creative Cloud'; Def = $true }
    @{ P = 'CCXProcess'; N = 'Adobe (processo de fundo)'; Def = $true }
    @{ P = 'WhatsApp'; N = 'WhatsApp'; Def = $false }
    @{ P = 'Telegram'; N = 'Telegram'; Def = $false }
    @{ P = 'Spotify'; N = 'Spotify'; Def = $false }
    @{ P = 'Discord'; N = 'Discord'; Def = $false }
    @{ P = 'EpicGamesLauncher'; N = 'Epic Games Launcher'; Def = $false }
    @{ P = 'EADesktop'; N = 'EA app'; Def = $false }
    @{ P = 'Battle.net'; N = 'Battle.net'; Def = $false }
    @{ P = 'Overwolf'; N = 'Overwolf'; Def = $false }
    @{ P = 'iCUE'; N = 'Corsair iCUE'; Def = $false }
)

function Get-ABFocusSelection {
    $s = Get-ABState 'FOCUS_SEL'
    if ($s) { return @(([string]$s) -split ',' | Where-Object { $_ }) }
    return @($Global:ABFocusApps | Where-Object { $_.Def } | ForEach-Object { $_.P })
}
function Set-ABFocusSelection([string[]]$Names) { Set-ABState 'FOCUS_SEL' (($Names | Where-Object { $_ }) -join ',') }

function Get-ABFocusRunning {
    $out = @()
    foreach ($a in $Global:ABFocusApps) {
        $ps = @(Get-Process -Name $a.P -ErrorAction SilentlyContinue)
        if ($ps.Count) { $out += [pscustomobject]@{ P = $a.P; N = $a.N; MB = [math]::Round(($ps | Measure-Object WorkingSet64 -Sum).Sum / 1MB); Count = $ps.Count } }
    }
    return $out
}

function Test-ABFocusActive { return [bool](Get-ABState 'FOCUS_CLOSED') }

# Fecha os programas escolhidos e guarda o caminho para reabrir depois
function Start-ABFocus {
    $sel = Get-ABFocusSelection
    $closed = @(); $freed = 0
    foreach ($n in $sel) {
        $ps = @(Get-Process -Name $n -ErrorAction SilentlyContinue)
        if (-not $ps.Count) { continue }
        $freed += ($ps | Measure-Object WorkingSet64 -Sum).Sum
        $path = $null; foreach ($p in $ps) { try { if ($p.Path) { $path = $p.Path; break } } catch {} }
        foreach ($p in $ps) { try { [void]$p.CloseMainWindow() } catch {} }
        $closed += @{ P = $n; Path = $path }
    }
    Start-Sleep -Milliseconds 2500
    foreach ($c in $closed) { Get-Process -Name $c.P -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue }
    if ((Test-ABPro)) { try { [void][ABNative]::MemoryCommand(5) } catch {} }   # Pro: libera o cache em espera de baixa prioridade
    Set-ABState 'FOCUS_CLOSED' (ConvertTo-Json -InputObject @($closed) -Compress)
    Write-ABLog "Antes da partida: $($closed.Count) programa(s) fechado(s), ~$([math]::Round($freed / 1MB)) MB liberados"
    return [pscustomobject]@{ Count = $closed.Count; MB = [math]::Round($freed / 1MB); Names = @($closed | ForEach-Object { $_.P }) }
}

function Stop-ABFocus {
    $raw = Get-ABState 'FOCUS_CLOSED'
    $n = 0
    if ($raw) {
        foreach ($c in @($raw | ConvertFrom-Json)) {
            if ($c.Path -and (Test-Path -LiteralPath $c.Path) -and -not (Get-Process -Name $c.P -ErrorAction SilentlyContinue)) {
                try { Start-Process -FilePath $c.Path -WindowStyle Minimized; $n++ } catch {}
            }
        }
    }
    Remove-ABState 'FOCUS_CLOSED'
    Write-ABLog "Antes da partida encerrado: $n programa(s) reaberto(s)"
    return $n
}

# ---------------------------------------------------------------------
#  Bandeja + atalho (Ctrl+Alt+G)
# ---------------------------------------------------------------------
function Invoke-ABFocusToggle {
    if (Test-ABFocusActive) {
        $n = Stop-ABFocus
        Show-ABToast "↩  Modo partida encerrado: $n programa(s) reaberto(s)." 'ok'
        Show-ABTrayTip 'Modo partida encerrado' "$n programa(s) reaberto(s)."
    } else {
        $r = Start-ABFocus
        Show-ABToast "🎮  Pronto para jogar: $($r.Count) programa(s) fechado(s), ~$($r.MB) MB livres. Ctrl+Alt+G reabre tudo." 'ok'
        Show-ABTrayTip 'Pronto para jogar' "$($r.Count) programa(s) fechado(s), ~$($r.MB) MB de RAM livres. Ctrl+Alt+G reabre."
    }
    if ($Global:ABCurrentPage -eq 'focus') { Show-ABPage 'focus' }
    Update-ABTrayMenu
}

function Show-ABTrayTip([string]$Title, [string]$Text) {
    try { if ($Global:ABTray) { $Global:ABTray.ShowBalloonTip(3000, $Title, $Text, 'Info') } } catch {}
}

function Update-ABTrayMenu {
    try { if ($Global:ABTrayFocusItem) { $Global:ABTrayFocusItem.Text = $(if (Test-ABFocusActive) { 'Encerrar modo partida (Ctrl+Alt+G)' } else { 'Modo partida: fechar apps (Ctrl+Alt+G)' }) } } catch {}
}

function Initialize-ABTray {
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $ni = New-Object System.Windows.Forms.NotifyIcon
        $ico = Join-Path $Global:AB_Root 'assets\SoapyBoost.ico'
        $ni.Icon = $(if (Test-Path $ico) { New-Object System.Drawing.Icon($ico) } else { [System.Drawing.SystemIcons]::Application })
        $ni.Text = 'Soapy Boost'
        $menu = New-Object System.Windows.Forms.ContextMenuStrip
        $open = $menu.Items.Add('Abrir o Soapy Boost')
        $open.Add_Click({ Show-ABMainWindow })
        $Global:ABTrayFocusItem = $menu.Items.Add('Modo partida')
        $Global:ABTrayFocusItem.Add_Click({ Invoke-ABFocusToggle })
        $clean = $menu.Items.Add('Limpeza rápida')
        $clean.Add_Click({ Show-ABMainWindow; Invoke-ABQuickClean })
        [void]$menu.Items.Add('-')
        $quit = $menu.Items.Add('Sair')
        $quit.Add_Click({ Exit-ABApp })
        $ni.ContextMenuStrip = $menu
        $ni.Add_DoubleClick({ Show-ABMainWindow })
        $ni.Add_BalloonTipClicked({ Show-ABMainWindow })
        $ni.Visible = $true
        $Global:ABTray = $ni
        Update-ABTrayMenu
    } catch { Write-ABLog "Ícone da bandeja indisponível: $($_.Exception.Message)" 'AVISO' }

    try {
        # Ctrl (2) + Alt (1) + G (0x47)
        $Global:ABHotkey = New-Object ABHotkey(3, 0x47)
        if (-not $Global:ABHotkey.Ok) { Write-ABLog 'Atalho Ctrl+Alt+G já está em uso por outro programa.' 'AVISO' }
        $Global:ABHotkeyTimer = New-Object System.Windows.Threading.DispatcherTimer
        $Global:ABHotkeyTimer.Interval = [TimeSpan]::FromMilliseconds(250)
        $Global:ABHotkeyTimer.Add_Tick({
            if ($Global:ABHotkey -and $Global:ABHotkey.Pressed) { $Global:ABHotkey.Pressed = $false; Invoke-ABFocusToggle }
        })
        $Global:ABHotkeyTimer.Start()
    } catch { Write-ABLog "Atalho global indisponível: $($_.Exception.Message)" 'AVISO' }
}

function Show-ABMainWindow {
    $w = $Global:Win
    if ($w.WindowState -eq 'Minimized') { $w.WindowState = 'Normal' }
    try { if (-not $w.IsVisible) { $w.Show() } } catch {}
    [void]$w.Activate()
    if ($Global:ABPendingUpdate) { $i = $Global:ABPendingUpdate; $Global:ABPendingUpdate = $null; $Global:ABUpdateOffered = $null; Show-ABUpdateOffer $i }
}

function Stop-ABTray {
    try { if ($Global:ABHotkeyTimer) { $Global:ABHotkeyTimer.Stop() } } catch {}
    try { if ($Global:ABHotkey) { $Global:ABHotkey.Dispose(); $Global:ABHotkey = $null } } catch {}
    try { if ($Global:ABTray) { $Global:ABTray.Visible = $false; $Global:ABTray.Dispose(); $Global:ABTray = $null } } catch {}
}
