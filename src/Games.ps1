# =====================================================================
#  Soapy Boost — Jogos: detecção, perfis por jogo e Sessão de jogo
#  Arquivos (separados do backup, para poderem ser usados pelo monitor em segundo plano):
#    games.json    perfis por jogo
#    gamecfg.json  configuração da Sessão de jogo
#    session.json  sessão ativa (permite restaurar tudo mesmo após travamento)
# =====================================================================

$Global:AB_GamesFile   = Join-Path $Global:AB_Data 'games.json'
$Global:AB_GameCfgFile = Join-Path $Global:AB_Data 'gamecfg.json'
$Global:AB_SessionFile = Join-Path $Global:AB_Data 'session.json'
$Global:AB_WatcherTask = 'SoapyBoost - Monitor de Sessao'
$Global:AB_FsoToken    = 'DISABLEDXMAXIMIZEDWINDOWEDMODE'
if (-not $Global:AB_IFEO) { $Global:AB_IFEO = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options' }

# ---------------------------------------------------------------------
#  Processadores híbridos (Intel 12ª geração em diante): núcleos de desempenho (P) × eficiência (E)
#  Usa "CPU Sets" do Windows: é uma PREFERÊNCIA do agendador, vale só para o processo do jogo
#  e some sozinha quando o jogo fecha. Não mexe em afinidade fixa nem injeta nada no jogo.
# ---------------------------------------------------------------------
if (-not ('ABCpuSets' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class ABCpuSets {
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetSystemCpuSetInformation(IntPtr info, uint len, out uint ret, IntPtr proc, uint flags);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetProcessDefaultCpuSets(IntPtr proc, uint[] ids, uint count);
    [DllImport("kernel32.dll")]
    static extern bool CloseHandle(IntPtr h);

    // Devolve os IDs dos núcleos de desempenho; lista vazia = processador não é híbrido
    public static uint[] PerformanceIds() {
        uint len = 0;
        GetSystemCpuSetInformation(IntPtr.Zero, 0, out len, IntPtr.Zero, 0);
        if (len == 0) return new uint[0];
        IntPtr buf = Marshal.AllocHGlobal((int)len);
        try {
            if (!GetSystemCpuSetInformation(buf, len, out len, IntPtr.Zero, 0)) return new uint[0];
            var ids = new List<uint>(); var cls = new List<byte>();
            int off = 0;
            while (off < len) {
                int size = Marshal.ReadInt32(buf, off);
                int type = Marshal.ReadInt32(buf, off + 4);
                if (size <= 0) break;
                if (type == 0) {
                    ids.Add((uint)Marshal.ReadInt32(buf, off + 8));
                    cls.Add(Marshal.ReadByte(buf, off + 18));
                }
                off += size;
            }
            if (cls.Count == 0) return new uint[0];
            byte max = 0, min = 255;
            foreach (byte c in cls) { if (c > max) max = c; if (c < min) min = c; }
            if (max == min) return new uint[0];
            var p = new List<uint>();
            for (int i = 0; i < ids.Count; i++) if (cls[i] == max) p.Add(ids[i]);
            return p.ToArray();
        } finally { Marshal.FreeHGlobal(buf); }
    }

    public static bool IsHybrid() { return PerformanceIds().Length > 0; }

    // Prefere os núcleos P para o processo. Devolve quantos núcleos lógicos ficaram (0 = nada feito).
    public static int PreferPerformance(int pid) {
        uint[] ids = PerformanceIds();
        if (ids.Length == 0) return 0;
        IntPtr h = OpenProcess(0x2000 /* PROCESS_SET_LIMITED_INFORMATION */, false, pid);
        if (h == IntPtr.Zero) return 0;
        try { return SetProcessDefaultCpuSets(h, ids, (uint)ids.Length) ? ids.Length : 0; }
        finally { CloseHandle(h); }
    }
}
'@
}

function Read-ABJsonFile([string]$Path) {
    if (-not (Test-Path $Path)) { return $null }
    try { return (Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}
function Write-ABJsonFile([string]$Path, $Obj) {
    ConvertTo-Json -InputObject $Obj -Depth 6 | Set-Content -Path $Path -Encoding UTF8
}

# ---------------------------------------------------------------------
#  Escolha do executável principal de uma pasta de jogo
# ---------------------------------------------------------------------
$Global:AB_ExeSkip = '(?i)(unins|setup|install|redist|vc_?redist|dxsetup|directx|crash|report|helper|updater|update|patch|easyanticheat|eac_|battleye|beservice|prereq|dotnet|cefprocess|webhelper|cef|7z|python|java|server|editor|config|settings|cleanup|touchup|physx|ffmpeg|launcherpatcher|bootstrap|benchmark|activation|register|uplay_|overlay|quicksfv|dxwebsetup|oalinst|vcredist|ue4prereq|ue5prereq)'

function Get-ABBestExe {
    param([string]$Dir, [string]$Hint)
    if (-not $Dir -or -not (Test-Path -LiteralPath $Dir)) { if ($Hint -and (Test-Path -LiteralPath $Hint)) { return $Hint }; return $null }
    $exes = @(Get-ChildItem -LiteralPath $Dir -Filter '*.exe' -Recurse -Depth 5 -File -ErrorAction SilentlyContinue |
              Where-Object { $_.Name -notmatch $Global:AB_ExeSkip })
    # Unreal Engine: o processo real é o *-Win64-Shipping.exe
    $ship = @($exes | Where-Object { $_.Name -match '-Win64-Shipping\.exe$|-WinGDK-Shipping\.exe$' } | Sort-Object Length -Descending)
    if ($ship.Count) { return $ship[0].FullName }
    if ($Hint -and (Test-Path -LiteralPath $Hint) -and ((Split-Path $Hint -Leaf) -notmatch '(?i)launcher')) { return $Hint }
    $big = @($exes | Where-Object { $_.Name -notmatch '(?i)launcher' } | Sort-Object Length -Descending)
    if ($big.Count) { return $big[0].FullName }
    if ($Hint -and (Test-Path -LiteralPath $Hint)) { return $Hint }
    if ($exes.Count) { return ($exes | Sort-Object Length -Descending)[0].FullName }
    return $null
}

# ---------------------------------------------------------------------
#  Lojas
# ---------------------------------------------------------------------
function Get-ABSteamGames {
    $out = @()
    $sp = Get-ABReg 'HKCU\Software\Valve\Steam' 'SteamPath'
    if (-not $sp) { $sp = Get-ABReg 'HKLM\SOFTWARE\WOW6432Node\Valve\Steam' 'InstallPath' }
    if (-not $sp) { return $out }
    $root = ([string]$sp.Value) -replace '/', '\'
    $libs = @($root)
    $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) {
        foreach ($m in [regex]::Matches((Get-Content -Path $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') }
    }
    foreach ($lib in ($libs | Select-Object -Unique)) {
        $apps = Join-Path $lib 'steamapps'
        foreach ($acf in @(Get-ChildItem -Path $apps -Filter 'appmanifest_*.acf' -ErrorAction SilentlyContinue)) {
            $t = Get-Content -Path $acf.FullName -Raw -ErrorAction SilentlyContinue
            $name = [regex]::Match($t, '"name"\s+"([^"]+)"').Groups[1].Value
            $dir = [regex]::Match($t, '"installdir"\s+"([^"]+)"').Groups[1].Value
            if (-not $name -or -not $dir -or $name -match '(?i)redistributable|steamworks|proton|runtime|dedicated server|\bSDK\b|soundtrack') { continue }
            $full = Join-Path $apps "common\$dir"
            $exe = Get-ABBestExe $full
            if ($exe) { $out += [pscustomobject]@{ Name = $name; Exe = $exe; Dir = $full; Source = 'Steam' } }
        }
    }
    return $out
}

function Get-ABEpicGames {
    $out = @()
    $man = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests'
    foreach ($f in @(Get-ChildItem -Path $man -Filter '*.item' -ErrorAction SilentlyContinue)) {
        try {
            $j = Get-Content -Path $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            if (@($j.AppCategories) -notcontains 'games') { continue }
            $hint = $(if ($j.LaunchExecutable) { Join-Path $j.InstallLocation $j.LaunchExecutable } else { $null })
            $exe = Get-ABBestExe $j.InstallLocation $hint
            if ($exe) { $out += [pscustomobject]@{ Name = [string]$j.DisplayName; Exe = $exe; Dir = [string]$j.InstallLocation; Source = 'Epic' } }
        } catch {}
    }
    return $out
}

function Get-ABGogGames {
    $out = @()
    $base = 'HKLM\SOFTWARE\WOW6432Node\GOG.com\Games'
    $k = Open-ABRegKey $base
    if (-not $k) { return $out }
    foreach ($n in $k.GetSubKeyNames()) {
        $nm = Get-ABReg "$base\$n" 'gameName'; $pth = Get-ABReg "$base\$n" 'path'; $ex = Get-ABReg "$base\$n" 'exe'
        if ($nm -and $pth) {
            $exe = Get-ABBestExe ([string]$pth.Value) $(if ($ex) { [string]$ex.Value } else { $null })
            if ($exe) { $out += [pscustomobject]@{ Name = [string]$nm.Value; Exe = $exe; Dir = [string]$pth.Value; Source = 'GOG' } }
        }
    }
    $k.Close()
    return $out
}

function Get-ABUbisoftGames {
    $out = @()
    $base = 'HKLM\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs'
    $k = Open-ABRegKey $base
    if (-not $k) { return $out }
    foreach ($n in $k.GetSubKeyNames()) {
        $d = Get-ABReg "$base\$n" 'InstallDir'
        if ($d) {
            $dir = ([string]$d.Value) -replace '/', '\'
            $exe = Get-ABBestExe $dir
            if ($exe) { $out += [pscustomobject]@{ Name = (Split-Path $dir.TrimEnd('\') -Leaf); Exe = $exe; Dir = $dir; Source = 'Ubisoft' } }
        }
    }
    $k.Close()
    return $out
}

function Get-ABRiotGames {
    $out = @()
    $meta = Join-Path $env:ProgramData 'Riot Games\Metadata'
    foreach ($f in @(Get-ChildItem -Path $meta -Filter '*.product_settings.yaml' -Recurse -ErrorAction SilentlyContinue)) {
        $t = Get-Content -Path $f.FullName -Raw -ErrorAction SilentlyContinue
        $p = [regex]::Match($t, 'product_install_full_path:\s*"?([^"\r\n]+)"?').Groups[1].Value
        if (-not $p) { continue }
        $dir = $p -replace '/', '\'
        $name = $(if ($f.Name -match '^valorant') { 'VALORANT' } elseif ($f.Name -match '^league') { 'League of Legends' } elseif ($f.Name -match '^bacon') { 'Legends of Runeterra' } else { ($f.Name -split '\.')[0] })
        if ($name -eq 'League of Legends') { $exe = Join-Path $dir 'Game\League of Legends.exe'; if (-not (Test-Path $exe)) { $exe = Get-ABBestExe $dir } }
        else { $exe = Get-ABBestExe $dir }
        if ($exe -and $exe -notmatch '(?i)RiotClient') { $out += [pscustomobject]@{ Name = $name; Exe = $exe; Dir = $dir; Source = 'Riot' } }
    }
    return $out
}

function Get-ABXboxGames {
    $out = @()
    foreach ($v in @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        $xg = Join-Path $v.Root 'XboxGames'
        if (-not (Test-Path $xg)) { continue }
        foreach ($g in @(Get-ChildItem -Path $xg -Directory -ErrorAction SilentlyContinue)) {
            if ($g.Name -match '(?i)^GameSave') { continue }
            $content = Join-Path $g.FullName 'Content'
            $exe = Get-ABBestExe $(if (Test-Path $content) { $content } else { $g.FullName })
            if ($exe) { $out += [pscustomobject]@{ Name = $g.Name; Exe = $exe; Dir = $g.FullName; Source = 'Xbox' } }
        }
    }
    return $out
}

function Find-ABGames {
    $all = @()
    foreach ($fn in 'Get-ABSteamGames', 'Get-ABEpicGames', 'Get-ABGogGames', 'Get-ABUbisoftGames', 'Get-ABRiotGames', 'Get-ABXboxGames') {
        try { $all += @(& $fn) } catch { Write-ABLog "Detecção de jogos ($fn): $($_.Exception.Message)" 'AVISO' }
    }
    $seen = @{}; $res = @()
    foreach ($g in $all) { $k = $g.Exe.ToLowerInvariant(); if (-not $seen.ContainsKey($k)) { $seen[$k] = 1; $res += $g } }
    return @($res | Sort-Object Name)
}

# ---------------------------------------------------------------------
#  Perfis salvos
# ---------------------------------------------------------------------
function New-ABGameProfile($g) {
    return [pscustomobject]@{ Name = [string]$g.Name; Exe = [string]$g.Exe; Dir = [string]$g.Dir; Source = [string]$g.Source
                              Prio = $false; Gpu = $false; DefEx = $false; Fso = $false; Session = $false }
}

function Get-ABGames {
    $j = Read-ABJsonFile $Global:AB_GamesFile
    if ($null -eq $j) { return @() }
    return @($j)
}
function Save-ABGames($list) { Write-ABJsonFile $Global:AB_GamesFile @($list) }

# Junta jogos detectados com os perfis existentes (mantém as opções já escolhidas)
function Merge-ABGames($found) {
    $cur = @(Get-ABGames)
    $byExe = @{}; foreach ($g in $cur) { $byExe[$g.Exe.ToLowerInvariant()] = $g }
    $out = @($cur | Where-Object { Test-Path -LiteralPath $_.Exe })
    foreach ($f in $found) { if (-not $byExe.ContainsKey($f.Exe.ToLowerInvariant())) { $out += New-ABGameProfile $f } }
    $out = @($out | Sort-Object Name)
    Save-ABGames $out
    return $out
}

# ---------------------------------------------------------------------
#  Opções por jogo
# ---------------------------------------------------------------------
function Get-ABExeLeaf([string]$Exe) { return [IO.Path]::GetFileName($Exe) }

function Set-ABFsoLayer([string]$Exe, [bool]$On) {
    $p = 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
    $cur = Get-ABReg $p $Exe
    $tokens = @(); if ($cur) { $tokens = @(([string]$cur.Value -replace '^~\s*', '') -split '\s+' | Where-Object { $_ }) }
    $tokens = @($tokens | Where-Object { $_ -ne $Global:AB_FsoToken })
    if ($On) { $tokens += $Global:AB_FsoToken }
    if ($tokens.Count) { Write-ABRegRaw $p $Exe 'String' ('~ ' + ($tokens -join ' ')) } else { Remove-ABRegRaw $p $Exe }
}

function Test-ABGameOption($g, [string]$Opt, $DefList) {
    switch ($Opt) {
        'Prio'  { $v = Get-ABReg "$($Global:AB_IFEO)\$(Get-ABExeLeaf $g.Exe)\PerfOptions" 'CpuPriorityClass'; return [bool]($v -and [int]$v.Value -eq 3) }
        'Gpu'   { $v = Get-ABReg 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $g.Exe; return [bool]($v -and [string]$v.Value -match 'GpuPreference=2') }
        'DefEx' { return [bool](@($DefList) -contains $g.Dir) }
        'Fso'   { $v = Get-ABReg 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers' $g.Exe; return [bool]($v -and [string]$v.Value -match $Global:AB_FsoToken) }
        'Session' { return [bool]$g.Session }
    }
    return $false
}

function Set-ABGameOption($g, [string]$Opt, [bool]$On) {
    switch ($Opt) {
        'Prio' { if ($On) { Set-ABGamePriority (Get-ABExeLeaf $g.Exe) } else { Remove-ABGamePriority (Get-ABExeLeaf $g.Exe) } }
        'Gpu'  {
            if ($On) { Write-ABRegRaw 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $g.Exe 'String' 'GpuPreference=2;' }
            else { Remove-ABRegRaw 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $g.Exe }
        }
        'DefEx' {
            if (-not $g.Dir -or $g.Dir.Length -le 3) { throw 'Pasta do jogo inválida para exclusão.' }
            if ($On) { Add-MpPreference -ExclusionPath $g.Dir -ErrorAction Stop } else { Remove-MpPreference -ExclusionPath $g.Dir -ErrorAction Stop }
        }
        'Fso' { Set-ABFsoLayer $g.Exe $On }
        'Session' { }
    }
    $list = @(Get-ABGames)
    foreach ($x in $list) { if ($x.Exe -eq $g.Exe) { $x.$Opt = $On } }
    Save-ABGames $list
    Write-ABLog "Jogo '$($g.Name)': $Opt = $On"
}

# ---------------------------------------------------------------------
#  Sessão de jogo (temporária — tudo volta ao fechar o jogo)
# ---------------------------------------------------------------------
$Global:ABCloseCandidates = @(
    @{ N = 'OneDrive'; L = 'OneDrive (sincronização)' }
    @{ N = 'ms-teams'; L = 'Microsoft Teams (novo)' }
    @{ N = 'Teams'; L = 'Microsoft Teams (clássico)' }
    @{ N = 'GoogleDriveFS'; L = 'Google Drive' }
    @{ N = 'Dropbox'; L = 'Dropbox' }
    @{ N = 'Creative Cloud'; L = 'Adobe Creative Cloud' }
    @{ N = 'PhoneExperienceHost'; L = 'Vincular ao Celular' }
    @{ N = 'Widgets'; L = 'Widgets do Windows' }
    @{ N = 'Skype'; L = 'Skype' }
    @{ N = 'EpicGamesLauncher'; L = 'Epic Games Launcher (se o jogo não for da Epic)' }
)

function Get-ABSessionCfg {
    $def = [ordered]@{
        StopServices = $true
        Services = @('SysMain', 'WSearch', 'wuauserv', 'BITS', 'DoSvc', 'Spooler', 'DiagTrack', 'MapsBroker')
        PowerPlan = $true; PurgeRam = $true; SmartPurge = $false; Notifications = $true; HighPriority = $true; PCoresOnly = $false
        CloseApps = @(); RestartApps = $true
    }
    $f = Read-ABJsonFile $Global:AB_GameCfgFile
    if ($f) { foreach ($p in $f.PSObject.Properties) { if ($def.Contains($p.Name)) { $def[$p.Name] = $p.Value } } }
    $def.Services = @($def.Services); $def.CloseApps = @($def.CloseApps | Where-Object { $_ })
    return $def
}
function Save-ABSessionCfg($cfg) { Write-ABJsonFile $Global:AB_GameCfgFile $cfg }

function Get-ABActiveSession { return (Read-ABJsonFile $Global:AB_SessionFile) }

function Get-ABBestScheme {
    $list = (powercfg /list) | Out-String
    $g = Get-ABState 'PWR_AURORA'
    if ($g -and $list -match $g) { return $g }
    foreach ($c in 'e9a42b02-d5df-448d-aa00-03f14749eb61', '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') { if ($list -match $c) { return $c } }
    $m = [regex]::Matches($list, "($($Global:AB_GuidRx))\s+\(([^)]*)\)")
    foreach ($x in $m) { if ($x.Groups[2].Value -match '(?i)ultimate|m[aá]ximo|high perf|alto desempenho') { return $x.Groups[1].Value } }
    return $null
}

function Start-ABGameSession {
    param([string]$Proc, [int]$ProcId, [string]$Name)
    if ((Get-Command Test-ABPro -ErrorAction SilentlyContinue) -and -not (Test-ABPro)) { Add-ABSessionTrial }
    $cfg = Get-ABSessionCfg
    $s = [ordered]@{ Game = $Name; Proc = $Proc; Pid = $ProcId; Started = (Get-Date).ToString('o')
                     Services = @(); Scheme = ''; NotifSet = $false; NotifExisted = $false; Notif = 0; Closed = @(); Purges = 0; LastPurge = '' }
    Write-ABJsonFile $Global:AB_SessionFile $s
    if ($cfg.StopServices) {
        foreach ($n in $cfg.Services) {
            $g = Get-Service -Name $n -ErrorAction SilentlyContinue
            if ($g -and $g.Status -eq 'Running' -and $g.CanStop) {
                try { Stop-Service -Name $n -Force -NoWait -ErrorAction Stop; $s.Services += $n } catch {}
            }
        }
    }
    if ($cfg.PowerPlan) {
        $cur = [regex]::Match(((powercfg /getactivescheme) | Out-String), $Global:AB_GuidRx).Value
        $target = Get-ABBestScheme
        if ($target -and $cur -and $target -ne $cur) { $s.Scheme = $cur; powercfg -setactive $target | Out-Null }
    }
    if ($cfg.Notifications) {
        $p = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings'
        $v = Get-ABReg $p 'NOC_GLOBAL_SETTING_TOASTS_ENABLED'
        $s.NotifExisted = [bool]$v; if ($v) { $s.Notif = [int]$v.Value }
        Write-ABRegRaw $p 'NOC_GLOBAL_SETTING_TOASTS_ENABLED' 'DWord' 0
        $s.NotifSet = $true
    }
    foreach ($n in @($cfg.CloseApps)) {
        foreach ($pr in @(Get-Process -Name $n -ErrorAction SilentlyContinue)) {
            $path = $null; try { $path = $pr.Path } catch {}
            try { [void]$pr.CloseMainWindow(); if (-not $pr.WaitForExit(2500)) { $pr.Kill() } } catch {}
            if ($path -and $s.Closed -notcontains $path) { $s.Closed += $path }
        }
    }
    if ($cfg.PurgeRam) { try { [void][ABNative]::MemoryCommand(5) } catch {} }   # só o cache de baixa prioridade: o jogo não precisa reler tudo do disco
    if ($cfg.HighPriority) { try { (Get-Process -Id $ProcId -ErrorAction Stop).PriorityClass = 'High' } catch {} }
    if ($cfg.PCoresOnly) {
        try {
            $n = [ABCpuSets]::PreferPerformance($ProcId)
            if ($n -gt 0) { $s.PCores = $n; Write-ABLog "Sessão: jogo preso nos $n núcleos de desempenho (P-cores)" }
        } catch { Write-ABLog "Núcleos de desempenho: $($_.Exception.Message)" 'AVISO' }
    }
    Write-ABJsonFile $Global:AB_SessionFile $s
    Write-ABLog "Sessão de jogo iniciada: $Name ($Proc) — serviços pausados: $($s.Services -join ', ')"
    return "Sessão de jogo iniciada: $Name"
}

function Stop-ABGameSession {
    $s = Get-ABActiveSession
    if (-not $s) { return 'Nenhuma sessão ativa.' }
    $cfg = Get-ABSessionCfg
    foreach ($n in @($s.Services)) {
        $svc = Get-CimInstance Win32_Service -Filter "Name='$n'" -ErrorAction SilentlyContinue
        if ($svc -and $svc.StartMode -ne 'Disabled') { Start-Service -Name $n -ErrorAction SilentlyContinue }
    }
    if ($s.Scheme) { powercfg -setactive $s.Scheme | Out-Null }
    if ($s.NotifSet) {
        $p = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings'
        if ($s.NotifExisted) { Write-ABRegRaw $p 'NOC_GLOBAL_SETTING_TOASTS_ENABLED' 'DWord' ([int]$s.Notif) } else { Remove-ABRegRaw $p 'NOC_GLOBAL_SETTING_TOASTS_ENABLED' }
    }
    if ($cfg.RestartApps) {
        foreach ($path in @($s.Closed)) {
            if (-not (Test-Path -LiteralPath $path)) { continue }
            try {
                if ((Split-Path $path -Leaf) -ieq 'OneDrive.exe') { Start-Process -FilePath $path -ArgumentList '/background' }
                else { Start-Process -FilePath $path -WindowStyle Minimized }
            } catch {}
        }
    }
    $mins = 0; try { $mins = [math]::Round(((Get-Date) - [datetime]$s.Started).TotalMinutes) } catch {}
    Remove-Item -Path $Global:AB_SessionFile -Force -ErrorAction SilentlyContinue
    $msg = "Sessão de jogo encerrada: $($s.Game) — $mins min, $($s.Purges) limpezas automáticas de RAM. Tudo restaurado."
    Write-ABLog $msg
    return $msg
}

# Limpeza inteligente de RAM durante a sessão (no estilo do ISLC)
function Invoke-ABSessionTick($s) {
    $cfg = Get-ABSessionCfg
    if (-not $cfg.SmartPurge) { return }
    if ($s.LastPurge) { try { if (((Get-Date) - [datetime]$s.LastPurge).TotalSeconds -lt 30) { return } } catch {} }
    $m = Get-ABMemLists
    if ($m -and $m.Free -lt 1GB -and $m.Standby -gt 1GB) {
        try { [void][ABNative]::MemoryCommand(4) } catch {}
        $s.Purges = [int]$s.Purges + 1; $s.LastPurge = (Get-Date).ToString('o')
        Write-ABJsonFile $Global:AB_SessionFile $s
    }
}

# Retorna: idle | active | @{Start=...} | stopped
function Get-ABSessionAction {
    $s = Get-ABActiveSession
    if ($s) {
        $alive = Get-Process -Id ([int]$s.Pid) -ErrorAction SilentlyContinue
        if (-not $alive -or $alive.ProcessName -ne $s.Proc) {
            $again = @(Get-Process -Name $s.Proc -ErrorAction SilentlyContinue) | Select-Object -First 1
            if ($again) { $s.Pid = $again.Id; Write-ABJsonFile $Global:AB_SessionFile $s; return 'active' }
            return 'stop'
        }
        Invoke-ABSessionTick $s
        return 'active'
    }
    $games = @(Get-ABGames | Where-Object { $_.Session })
    if (-not $games.Count) { return 'idle' }
    # plano Grátis: 3 sessões de teste
    if ((Get-Command Get-ABSessionTrialsLeft -ErrorAction SilentlyContinue) -and (Get-ABSessionTrialsLeft) -le 0) { return 'idle' }
    $names = @($games | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_.Exe) })
    $p = @(Get-Process -Name $names -ErrorAction SilentlyContinue) | Select-Object -First 1
    if ($p) {
        $g = @($games | Where-Object { [IO.Path]::GetFileNameWithoutExtension($_.Exe) -eq $p.ProcessName })[0]
        return @{ Proc = $p.ProcessName; Pid = $p.Id; Name = $g.Name }
    }
    return 'idle'
}

# Monitor em segundo plano (Agendador de Tarefas, ao fazer logon)
function Test-ABWatcherRunning {
    $m = $null
    try { if ([Threading.Mutex]::TryOpenExisting('Global\SoapyBoostWatcher', [ref]$m)) { $m.Dispose(); return $true } } catch {}
    return $false
}
function Test-ABWatcherInstalled { return [bool](Get-ScheduledTask -TaskName $Global:AB_WatcherTask -ErrorAction SilentlyContinue) }

function Install-ABWatcher {
    $script = Join-Path $Global:AB_Root 'src\Watcher.ps1'
    $user = "$env:USERDOMAIN\$env:USERNAME"
    $act = New-ScheduledTaskAction -Execute "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
    $trg = New-ScheduledTaskTrigger -AtLogOn -User $user
    $pri = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $set = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $Global:AB_WatcherTask -Action $act -Trigger $trg -Principal $pri -Settings $set -Description 'Soapy Boost: aplica e desfaz a Sessão de jogo automaticamente.' -Force | Out-Null
    Start-ScheduledTask -TaskName $Global:AB_WatcherTask
    Write-ABLog 'Monitor de sessão em segundo plano instalado.'
}
function Uninstall-ABWatcher {
    try { Stop-ScheduledTask -TaskName $Global:AB_WatcherTask -ErrorAction SilentlyContinue } catch {}
    Unregister-ScheduledTask -TaskName $Global:AB_WatcherTask -Confirm:$false -ErrorAction SilentlyContinue
    Write-ABLog 'Monitor de sessão em segundo plano removido.'
}
