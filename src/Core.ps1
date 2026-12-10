# =====================================================================
#  Soapy Boost — Núcleo
#  Registro com backup automático, serviços, energia, log e motor de tweaks
# =====================================================================

$Global:AB_Version = '2.3.0'
if ($Global:AB_Root -and (Test-Path (Join-Path $Global:AB_Root 'version.txt'))) {
    $vtxt = (Get-Content -Path (Join-Path $Global:AB_Root 'version.txt') -Raw).Trim()
    if ($vtxt) { $Global:AB_Version = $vtxt }
}
$Global:AB_Data    = Join-Path $env:ProgramData 'SoapyBoost'
$Global:AB_Backup  = Join-Path $Global:AB_Data 'backup.json'
$Global:AB_Log     = Join-Path $Global:AB_Data 'soapy.log'
$Global:AB_GuidRx  = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
# Migração da versão antiga (Aurora Boost): mantém backup, perfis e benchmarks
$legacyData = Join-Path $env:ProgramData ('Aurora' + 'Boost')
if ((Test-Path $legacyData) -and -not (Test-Path $Global:AB_Data)) {
    try { Move-Item -Path $legacyData -Destination $Global:AB_Data -ErrorAction Stop } catch { Copy-Item -Path $legacyData -Destination $Global:AB_Data -Recurse -Force -ErrorAction SilentlyContinue }
}
if (-not (Test-Path $Global:AB_Data)) { New-Item -ItemType Directory -Path $Global:AB_Data -Force | Out-Null }

# ---------------------------------------------------------------------
#  Funções nativas (Win32) — CPU, RAM, limpeza de memória, vidro, tela
# ---------------------------------------------------------------------
if (-not ('ABNative' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ABNative
{
    // ---------- Uso de CPU (GetSystemTimes) ----------
    [StructLayout(LayoutKind.Sequential)]
    public struct FILETIME { public uint Low; public uint High; }

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetSystemTimes(out FILETIME idle, out FILETIME kernel, out FILETIME user);

    static ulong lastIdle, lastKernel, lastUser;
    static ulong U(FILETIME f) { return ((ulong)f.High << 32) | f.Low; }

    public static double CpuUsage()
    {
        FILETIME i, k, u;
        if (!GetSystemTimes(out i, out k, out u)) return 0;
        ulong idle = U(i), kern = U(k), usr = U(u);
        ulong dIdle = idle - lastIdle, dKern = kern - lastKernel, dUser = usr - lastUser;
        lastIdle = idle; lastKernel = kern; lastUser = usr;
        ulong total = dKern + dUser;
        if (total == 0) return 0;
        double v = (double)(total - dIdle) * 100.0 / total;
        if (v < 0) v = 0; if (v > 100) v = 100;
        return v;
    }

    // ---------- Memória (GlobalMemoryStatusEx) ----------
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    public class MEMORYSTATUSEX
    {
        public uint dwLength; public uint dwMemoryLoad;
        public ulong ullTotalPhys; public ulong ullAvailPhys;
        public ulong ullTotalPageFile; public ulong ullAvailPageFile;
        public ulong ullTotalVirtual; public ulong ullAvailVirtual; public ulong ullAvailExtendedVirtual;
        public MEMORYSTATUSEX() { dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX)); }
    }
    [DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    static extern bool GlobalMemoryStatusEx([In, Out] MEMORYSTATUSEX m);

    // retorna { total, disponível, carga% }
    public static double[] Memory()
    {
        MEMORYSTATUSEX m = new MEMORYSTATUSEX();
        GlobalMemoryStatusEx(m);
        return new double[] { m.ullTotalPhys, m.ullAvailPhys, m.dwMemoryLoad };
    }

    // ---------- Privilégios + limpeza de listas de memória ----------
    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    struct TokPriv1Luid { public int Count; public long Luid; public int Attr; }
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool OpenProcessToken(IntPtr h, int acc, out IntPtr tok);
    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool LookupPrivilegeValue(string host, string name, ref long luid);
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool AdjustTokenPrivileges(IntPtr tok, bool disall, ref TokPriv1Luid newst, int len, IntPtr prev, IntPtr relen);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("ntdll.dll")] static extern int NtSetSystemInformation(int cls, ref int info, int len);

    public static bool EnablePrivilege(string name)
    {
        IntPtr tok;
        if (!OpenProcessToken(GetCurrentProcess(), 0x28, out tok)) return false;
        TokPriv1Luid tp; tp.Count = 1; tp.Luid = 0; tp.Attr = 2;
        bool ok = LookupPrivilegeValue(null, name, ref tp.Luid) && AdjustTokenPrivileges(tok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
        CloseHandle(tok);
        return ok;
    }

    [DllImport("powrprof.dll")] private static extern byte GetPwrCapabilities(IntPtr caps);
    // SYSTEM_POWER_CAPABILITIES: o 7º BOOLEAN (offset 6) é SystemS4 = hibernação suportada
    public static bool CanHibernate() {
        IntPtr p = Marshal.AllocHGlobal(512);
        try { for (int i = 0; i < 512; i++) Marshal.WriteByte(p, i, 0); if (GetPwrCapabilities(p) == 0) return true; return Marshal.ReadByte(p, 6) != 0; }
        catch { return true; }
        finally { Marshal.FreeHGlobal(p); }
    }
    // 2 = esvaziar working sets, 3 = gravar lista modificada, 4 = limpar standby, 5 = limpar standby de baixa prioridade
    public static int MemoryCommand(int cmd)
    {
        EnablePrivilege("SeProfileSingleProcessPrivilege");
        EnablePrivilege("SeIncreaseQuotaPrivilege");
        int c = cmd;
        return NtSetSystemInformation(80, ref c, 4);
    }

    // ---------- Vidro (Acrylic/Blur) e cantos arredondados ----------
    [StructLayout(LayoutKind.Sequential)]
    struct AccentPolicy { public int AccentState; public int AccentFlags; public uint GradientColor; public int AnimationId; }
    [StructLayout(LayoutKind.Sequential)]
    struct WinCompAttrData { public int Attribute; public IntPtr Data; public int SizeOfData; }
    [DllImport("user32.dll")] static extern int SetWindowCompositionAttribute(IntPtr hwnd, ref WinCompAttrData data);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);

    // state: 3 = blur (Win10), 4 = acrylic (Win11). color = AABBGGRR
    public static void EnableBlur(IntPtr hwnd, int state, uint color)
    {
        AccentPolicy accent = new AccentPolicy();
        accent.AccentState = state; accent.AccentFlags = 2; accent.GradientColor = color;
        int size = Marshal.SizeOf(accent);
        IntPtr p = Marshal.AllocHGlobal(size);
        Marshal.StructureToPtr(accent, p, false);
        WinCompAttrData d = new WinCompAttrData();
        d.Attribute = 19; d.Data = p; d.SizeOfData = size;
        SetWindowCompositionAttribute(hwnd, ref d);
        Marshal.FreeHGlobal(p);
    }
    public static void RoundCorners(IntPtr h) { int v = 2; DwmSetWindowAttribute(h, 33, ref v, 4); }

    // ---------- Identidade própria na barra de tarefas (ícone do Soapy, não do PowerShell) ----------
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SetCurrentProcessExplicitAppUserModelID(string id);
    public static void SetAppId(string id) { try { SetCurrentProcessExplicitAppUserModelID(id); } catch { } }

    // ---------- Redimensionar janela sem moldura (bordas/cantos) ----------
    [DllImport("user32.dll")] static extern bool ReleaseCapture();
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
    // dir: 1 esq, 2 dir, 3 topo, 4 topo-esq, 5 topo-dir, 6 base, 7 base-esq, 8 base-dir
    public static void StartResize(IntPtr h, int dir) { ReleaseCapture(); SendMessage(h, 0x0112, (IntPtr)(0xF000 + dir), IntPtr.Zero); }

    // ---------- Mouse (aplica sem precisar relogar) ----------
    [DllImport("user32.dll", SetLastError = true)]
    static extern bool SystemParametersInfo(uint action, uint param, int[] vparam, uint winIni);
    public static bool SetMouseAccel(int t1, int t2, int speed)
    {
        return SystemParametersInfo(0x0004, 0, new int[] { t1, t2, speed }, 3);
    }

    // ---------- Monitor: resolução, Hz atual e Hz máximo suportado ----------
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DEVMODE
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra;
        public int dmFields; public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation; public int dmDisplayFixedOutput;
        public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight;
        public int dmDisplayFlags; public int dmDisplayFrequency;
        public int dmICMMethod; public int dmICMIntent; public int dmMediaType; public int dmDitherType;
        public int dmReserved1; public int dmReserved2; public int dmPanningWidth; public int dmPanningHeight;
    }
    [DllImport("user32.dll", CharSet = CharSet.Ansi)]
    static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);

    // retorna { largura, altura, Hz atual, Hz máximo na resolução atual }
    public static int[] DisplayModes()
    {
        DEVMODE dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettings(null, -1, ref dm)) return new int[] { 0, 0, 0, 0 };
        int w = dm.dmPelsWidth, h = dm.dmPelsHeight, hz = dm.dmDisplayFrequency, max = hz;
        DEVMODE m = new DEVMODE(); m.dmSize = dm.dmSize;
        int i = 0;
        while (EnumDisplaySettings(null, i, ref m))
        {
            if (m.dmPelsWidth == w && m.dmPelsHeight == h && m.dmDisplayFrequency > max) max = m.dmDisplayFrequency;
            i++;
        }
        return new int[] { w, h, hz, max };
    }
}
'@
}

# ---------------------------------------------------------------------
#  Log
# ---------------------------------------------------------------------
function Write-ABLog {
    param([string]$Message, [string]$Level = 'INFO')
    $line = '{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}' -f (Get-Date), $Level, $Message
    try { Add-Content -Path $Global:AB_Log -Value $line -Encoding UTF8 } catch {}
}

# ---------------------------------------------------------------------
#  Estado / backup (JSON em %ProgramData%\SoapyBoost\backup.json)
# ---------------------------------------------------------------------
$Global:ABState = @{}

function Import-ABState {
    $Global:ABState = @{}
    if (Test-Path $Global:AB_Backup) {
        try {
            $obj = Get-Content -Path $Global:AB_Backup -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($obj) { foreach ($p in $obj.PSObject.Properties) { $Global:ABState[$p.Name] = $p.Value } }
        } catch { Write-ABLog "Falha ao ler o backup: $($_.Exception.Message)" 'ERRO' }
    }
}
function Save-ABState {
    try { ($Global:ABState | ConvertTo-Json -Depth 8) | Set-Content -Path $Global:AB_Backup -Encoding UTF8 }
    catch { Write-ABLog "Falha ao salvar o backup: $($_.Exception.Message)" 'ERRO' }
}
function Get-ABState([string]$Key) { if ($Global:ABState.ContainsKey($Key)) { return $Global:ABState[$Key] }; return $null }
function Set-ABState([string]$Key, $Value) { $Global:ABState[$Key] = $Value; Save-ABState }
function Remove-ABState([string]$Key) { if ($Global:ABState.ContainsKey($Key)) { $Global:ABState.Remove($Key); Save-ABState } }
function Get-ABList([string]$Key) { return @(Get-ABState $Key | Where-Object { $_ }) }

Import-ABState

# ---------------------------------------------------------------------
#  Registro (visão 64 bits, tipos exatos)
# ---------------------------------------------------------------------
function Open-ABRegKey {
    param([string]$Path, [switch]$Create, [switch]$Write)
    $hive, $sub = $Path -split '\\', 2
    $h = switch ($hive) {
        'HKLM' { [Microsoft.Win32.RegistryHive]::LocalMachine }
        'HKCU' { [Microsoft.Win32.RegistryHive]::CurrentUser }
        'HKCR' { [Microsoft.Win32.RegistryHive]::ClassesRoot }
        default { throw "Hive inválido: $hive" }
    }
    $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($h, [Microsoft.Win32.RegistryView]::Registry64)
    if ($Create) { return $base.CreateSubKey($sub) }
    return $base.OpenSubKey($sub, [bool]$Write)
}

function Get-ABReg {
    param([string]$Path, [string]$Name)
    $k = $null
    try {
        $k = Open-ABRegKey -Path $Path
        if ($null -eq $k) { return $null }
        if (-not ($k.GetValueNames() -contains $Name)) { return $null }
        return [pscustomobject]@{
            Kind  = $k.GetValueKind($Name).ToString()
            Value = $k.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }
    } catch { return $null }
    finally { if ($k) { $k.Close() } }
}

function ConvertTo-ABRegValue {
    param($Value, [string]$Kind)
    switch ($Kind) {
        'DWord'       { $v = [int64]$Value; if ($v -gt [int32]::MaxValue) { $v = $v - 4294967296 }; return [int32]$v }
        'QWord'       { return [int64]$Value }
        'Binary'      { return ,([byte[]]@($Value)) }
        'MultiString' { return ,([string[]]@($Value)) }
        default       { return [string]$Value }
    }
}

function Write-ABRegRaw {
    param([string]$Path, [string]$Name, [string]$Kind, $Value)
    $k = Open-ABRegKey -Path $Path -Create
    try { $k.SetValue($Name, (ConvertTo-ABRegValue $Value $Kind), [Microsoft.Win32.RegistryValueKind]$Kind) }
    finally { $k.Close() }
}

function Remove-ABRegRaw {
    param([string]$Path, [string]$Name)
    $k = Open-ABRegKey -Path $Path -Write
    if ($k) { try { $k.DeleteValue($Name, $false) } finally { $k.Close() } }
}

# Grava um valor guardando o original no backup (só na 1ª vez)
function Set-ABReg {
    param([string]$Path, [string]$Name, [string]$Kind = 'DWord', $Value)
    $key = "REG|$Path|$Name"
    if (-not $Global:ABState.ContainsKey($key)) {
        $cur = Get-ABReg $Path $Name
        if ($cur) { $Global:ABState[$key] = @{ Exists = $true; Kind = $cur.Kind; Value = $cur.Value } }
        else      { $Global:ABState[$key] = @{ Exists = $false } }
        Save-ABState
    }
    Write-ABRegRaw $Path $Name $Kind $Value
}

# Restaura do backup; sem backup usa o padrão do Windows (D) ou apaga o valor
function Restore-ABReg {
    param([string]$Path, [string]$Name, $Def)
    $key = "REG|$Path|$Name"
    $b = Get-ABState $key
    if ($b) {
        if ($b.Exists) { Write-ABRegRaw $Path $Name $b.Kind $b.Value } else { Remove-ABRegRaw $Path $Name }
        Remove-ABState $key
    } elseif ($Def -and $Def.ContainsKey('D') -and $null -ne $Def.D) {
        Write-ABRegRaw $Path $Name $Def.T $Def.D
    } else {
        Remove-ABRegRaw $Path $Name
    }
}

function Test-ABRegValue {
    param([string]$Path, [string]$Name, $Expected)
    $c = Get-ABReg $Path $Name
    if ($null -eq $c) { return $false }
    try { return ([string](@($c.Value) -join ',') -eq [string](@(ConvertTo-ABRegValue $Expected $c.Kind) -join ',')) }
    catch { return $false }
}

# ---------------------------------------------------------------------
#  Serviços (via valor Start do registro — funciona até em serviços protegidos)
# ---------------------------------------------------------------------
function Get-ABStartCode([string]$Mode) {
    switch ($Mode) { 'Automatic' { 2 } 'Manual' { 3 } 'Disabled' { 4 } default { 3 } }
}

function Set-ABService {
    param([string]$Name, [string]$Mode)
    $p = "HKLM\SYSTEM\CurrentControlSet\Services\$Name"
    $cur = Get-ABReg $p 'Start'
    if ($null -eq $cur) { Write-ABLog "Serviço $Name não existe neste PC — ignorado"; return }
    $key = "SVC|$Name"
    if (-not $Global:ABState.ContainsKey($key)) { Set-ABState $key @{ Start = [int]$cur.Value } }
    try { Write-ABRegRaw $p 'Start' 'DWord' (Get-ABStartCode $Mode) }
    catch { Write-ABLog "Sem permissão para alterar o serviço $Name (protegido pelo Windows)" 'AVISO'; return }
    if ($Mode -eq 'Disabled') { Stop-Service -Name $Name -Force -ErrorAction SilentlyContinue }
}

function Restore-ABService {
    param([string]$Name, $Def)
    $p = "HKLM\SYSTEM\CurrentControlSet\Services\$Name"
    if ($null -eq (Get-ABReg $p 'Start')) { return }
    $b = Get-ABState "SVC|$Name"
    $code = $null
    if ($b) { $code = [int]$b.Start } elseif ($Def -and $Def.D) { $code = Get-ABStartCode $Def.D }
    if ($null -ne $code) {
        try { Write-ABRegRaw $p 'Start' 'DWord' $code } catch { Write-ABLog "Sem permissão para restaurar $Name" 'AVISO' }
        if ($code -eq 2) { Start-Service -Name $Name -ErrorAction SilentlyContinue }
    }
    Remove-ABState "SVC|$Name"
}

function Test-ABService {
    param([string]$Name, [string]$Mode)
    $c = Get-ABReg "HKLM\SYSTEM\CurrentControlSet\Services\$Name" 'Start'
    if ($null -eq $c) { return $null }
    return ([int]$c.Value -eq (Get-ABStartCode $Mode))
}

# ---------------------------------------------------------------------
#  Energia (powercfg) — plano ativo
# ---------------------------------------------------------------------
function Get-ABPowerValue {
    param([string]$Sub, [string]$Setting)
    # /qh inclui configurações ocultas (o /query comum não devolve nada para elas)
    $out = (powercfg /qh SCHEME_CURRENT $Sub $Setting 2>$null) | Out-String
    $m = [regex]::Matches($out, '0x[0-9a-fA-F]{8}')
    if ($m.Count -lt 2) { return $null }
    return @([Convert]::ToInt32($m[$m.Count - 2].Value, 16), [Convert]::ToInt32($m[$m.Count - 1].Value, 16))
}

function Set-ABPower {
    param([string]$Sub, [string]$Setting, $Ac, $Dc)
    $key = "PWR|$Sub|$Setting"
    # revela a configuração antes de ler: oculta, o powercfg não devolve o valor e o backup ficava vazio
    powercfg -attributes $Sub $Setting -ATTRIB_HIDE 2>$null | Out-Null
    if (-not $Global:ABState.ContainsKey($key)) {
        $cur = Get-ABPowerValue $Sub $Setting
        if ($cur) { Set-ABState $key @{ Ac = $cur[0]; Dc = $cur[1] } }
    }
    if ($null -ne $Ac) { powercfg /setacvalueindex SCHEME_CURRENT $Sub $Setting $Ac 2>$null | Out-Null }
    if ($null -ne $Dc) { powercfg /setdcvalueindex SCHEME_CURRENT $Sub $Setting $Dc 2>$null | Out-Null }
    powercfg /setactive SCHEME_CURRENT 2>$null | Out-Null
}

function Restore-ABPower {
    param([string]$Sub, [string]$Setting, $Def)
    $b = Get-ABState "PWR|$Sub|$Setting"
    $ac = $null; $dc = $null
    if ($b) { $ac = $b.Ac; $dc = $b.Dc } elseif ($Def) { $ac = $Def.DAc; $dc = $Def.DDc }
    if ($null -ne $ac) { powercfg /setacvalueindex SCHEME_CURRENT $Sub $Setting $ac 2>$null | Out-Null }
    if ($null -ne $dc) { powercfg /setdcvalueindex SCHEME_CURRENT $Sub $Setting $dc 2>$null | Out-Null }
    powercfg /setactive SCHEME_CURRENT 2>$null | Out-Null
    Remove-ABState "PWR|$Sub|$Setting"
}

function Get-ABBcd { return ((bcdedit /enum '{current}' 2>$null) | Out-String) }

# ---------------------------------------------------------------------
#  Ponto de restauração
# ---------------------------------------------------------------------
function New-ABRestorePoint {
    param([string]$Description = 'Soapy Boost')
    try {
        Enable-ComputerRestore -Drive "$($env:SystemDrive)\" -ErrorAction SilentlyContinue
        Write-ABRegRaw 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'SystemRestorePointCreationFrequency' 'DWord' 0
        Checkpoint-Computer -Description $Description -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        Write-ABLog "Ponto de restauração criado: $Description"
        return $true
    } catch {
        Write-ABLog "Falha ao criar ponto de restauração: $($_.Exception.Message)" 'ERRO'
        return $false
    }
}

# ---------------------------------------------------------------------
#  Motor de otimizações
# ---------------------------------------------------------------------
$cvBuild = Get-ABReg 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'CurrentBuild'
$Global:AB_Build = $(if ($cvBuild) { [int]$cvBuild.Value } else { [Environment]::OSVersion.Version.Build })

$Global:ABTweaks = New-Object System.Collections.ArrayList

function Add-ABTweak {
    param([hashtable]$T)
    foreach ($k in 'Reg', 'Svc', 'Pwr') { if (-not $T.ContainsKey($k)) { $T[$k] = @() } }
    foreach ($r in $T.Reg) { if (-not $r.ContainsKey('T')) { $r.T = 'DWord' } }
    if (-not $T.ContainsKey('Kind'))   { $T.Kind = 'Toggle' }
    if (-not $T.ContainsKey('Reboot')) { $T.Reboot = $false }
    [void]$Global:ABTweaks.Add($T)
}

function Get-ABTweak([string]$Id) {
    foreach ($t in $Global:ABTweaks) { if ($t.Id -eq $Id) { return $t } }
    return $null
}

function Test-ABTweakSupported($T) {
    if ($T.MinBuild -and ($Global:AB_Build -lt $T.MinBuild)) { return $false }
    if ($T.Needs -eq 'AMD' -and $Global:ABInfo -and -not @($Global:ABInfo.GPUs | Where-Object { $_.Vendor -eq 'AMD' }).Count) { return $false }
    if ($T.Needs -eq 'Hibernate' -and -not [ABNative]::CanHibernate()) { return $false }
    return $true
}
function Get-ABUnsupportedText($T) {
    if ($T.MinBuild -and ($Global:AB_Build -lt $T.MinBuild)) { return 'Indisponível nesta versão do Windows.' }
    if ($T.Needs -eq 'AMD') { return 'Requer placa de vídeo AMD Radeon (não detectada neste PC).' }
    return 'Indisponível neste PC.'
}

# ---------------------------------------------------------------------
#  Histórico (desfazer) — history.json, últimas 300 ações
# ---------------------------------------------------------------------
$Global:AB_HistFile = Join-Path $Global:AB_Data 'history.json'
function Get-ABHistory {
    if (-not (Test-Path $Global:AB_HistFile)) { return @() }
    try { $x = Get-Content -Path $Global:AB_HistFile -Raw -Encoding UTF8 | ConvertFrom-Json; return @($x) } catch { return @() }
}
function Add-ABHistory([string]$Id, [string]$Action, [string]$Title) {
    $h = @([pscustomobject]@{ When = (Get-Date).ToString('s'); Id = $Id; Action = $Action; Title = $Title }) + @(Get-ABHistory)
    if ($h.Count -gt 300) { $h = $h[0..299] }
    try { ConvertTo-Json -InputObject $h -Depth 3 | Set-Content -Path $Global:AB_HistFile -Encoding UTF8 } catch {}
}

# $true = otimização está ativa no PC
# Valor que deixa a opção DESLIGADA: 'Off' explícito, senão o padrão do Windows (D), senão o inverso de 0/1
function Get-ABRegOffValue($r) {
    if ($r.ContainsKey('Off')) { return $r.Off }
    if ($r.ContainsKey('D') -and $null -ne $r.D -and [string]$r.D -ne [string]$r.V) { return $r.D }
    if ([string]$r.V -eq '1') { return $(if ($r.T -eq 'String') { '0' } else { 0 }) }
    if ([string]$r.V -eq '0') { return $(if ($r.T -eq 'String') { '1' } else { 1 }) }
    return $null
}

function Test-ABTweak {
    param($T)
    try {
        if ($T.Test) { return [bool](& $T.Test) }
        $any = $false
        foreach ($r in $T.Reg) { $any = $true; if (-not (Test-ABRegValue $r.P $r.N $r.V)) { return $false } }
        foreach ($s in $T.Svc) {
            $res = Test-ABService $s.N $s.S
            if ($null -ne $res) { $any = $true; if (-not $res) { return $false } }
        }
        foreach ($p in $T.Pwr) {
            $any = $true
            $v = Get-ABPowerValue $p.Sub $p.S
            if ($null -eq $v -or $v[0] -ne $p.Ac) { return $false }
        }
        return $any
    } catch { return $false }
}

# Prova do que está no Windows AGORA para cada item de uma otimização (lido do sistema, não da interface)
function Get-ABTweakEvidence {
    param($T)
    $out = @()
    foreach ($r in $T.Reg) {
        $c = Get-ABReg $r.P $r.N
        $out += [pscustomobject]@{ Kind = 'Registro'; Where = "$($r.P)\$($r.N)"; Expected = [string]$r.V
            Actual = $(if ($c) { [string](@($c.Value) -join ',') } else { '(não existe)' }); Ok = (Test-ABRegValue $r.P $r.N $r.V); Path = $r.P }
    }
    foreach ($sv in $T.Svc) {
        $c = Get-ABReg "HKLM\SYSTEM\CurrentControlSet\Services\$($sv.N)" 'Start'
        $mode = $(if ($null -eq $c) { '(serviço não existe neste PC)' } else { switch ([int]$c.Value) { 2 { 'Automatic' } 3 { 'Manual' } 4 { 'Disabled' } default { "código $($c.Value)" } } })
        $out += [pscustomobject]@{ Kind = 'Serviço'; Where = "Serviço $($sv.N)"; Expected = $sv.S; Actual = $mode; Ok = (Test-ABService $sv.N $sv.S); Path = "HKLM\SYSTEM\CurrentControlSet\Services\$($sv.N)" }
    }
    foreach ($pw in $T.Pwr) {
        $v = Get-ABPowerValue $pw.Sub $pw.S
        $out += [pscustomobject]@{ Kind = 'Energia'; Where = "Plano de energia ativo ($($pw.Sub) / $($pw.S))"; Expected = [string]$pw.Ac
            Actual = $(if ($v) { [string]$v[0] } else { '(indisponível)' }); Ok = [bool]($v -and $v[0] -eq $pw.Ac); Path = $null }
    }
    if ($T.Test) {
        $ok = $false; try { $ok = [bool](& $T.Test) } catch {}
        $out += [pscustomobject]@{ Kind = 'Verificação'; Where = 'Consulta direta ao Windows (comando de verificação desta otimização)'; Expected = 'ativo'; Actual = $(if ($ok) { 'ativo' } else { 'inativo' }); Ok = $ok; Path = $null }
    }
    return $out
}

# Desfaz as alterações de uma otimização (usado pelo "desligar" e quando o Windows recusa a mudança)
function Undo-ABTweakChanges {
    param($T)
    if ($T.Revert) { & $T.Revert }
    foreach ($r in $T.Reg) { Restore-ABReg $r.P $r.N $r }
    foreach ($s in $T.Svc) { Restore-ABService $s.N $s }
    foreach ($p in $T.Pwr) { Restore-ABPower $p.Sub $p.S $p }
}

function Invoke-ABTweak {
    param($T, [switch]$Revert, [switch]$NoVerify)
    try {
        if (-not $Revert) {
            try {
                foreach ($r in $T.Reg) { Set-ABReg $r.P $r.N $r.T $r.V }
                foreach ($s in $T.Svc) { Set-ABService $s.N $s.S }
                foreach ($p in $T.Pwr) { Set-ABPower $p.Sub $p.S $p.Ac $p.Dc }
                if ($T.Apply) { & $T.Apply }
            } catch {
                # deu erro no meio: desfaz o que já tinha mudado para não deixar o Windows pela metade
                $err = $_.Exception.Message
                try { Undo-ABTweakChanges $T } catch {}
                throw $err
            }
            # Confere no próprio Windows se a mudança pegou. Se não pegou, desfaz e avisa:
            # o botão nunca mostra "aplicado" sem o sistema confirmar.
            if (-not $NoVerify -and -not (Test-ABTweak $T)) {
                $ev = @(Get-ABTweakEvidence $T)
                $bad = @($ev | Where-Object { $_.Ok -eq $false })
                $missing = @($bad | Where-Object { $_.Actual -like '(serviço não existe*' -or $_.Actual -eq '(indisponível)' })
                try { Undo-ABTweakChanges $T } catch {}
                if ($bad.Count -and $missing.Count -eq $bad.Count) { throw 'Não se aplica a este PC: os componentes do Windows que esta otimização ajusta não existem nesta instalação.' }
                $det = ($bad | Select-Object -First 3 | ForEach-Object { "$($_.Where) (esperado $($_.Expected), ficou $($_.Actual))" }) -join '; '
                throw "O Windows não aceitou a mudança e nada foi alterado. $det"
            }
            Set-ABState "APPLIED|$($T.Id)" (Get-Date).ToString('s')
            Add-ABHistory $T.Id 'apply' $T.Title
            Write-ABLog "Aplicado e confirmado no Windows: $($T.Title)"
        } else {
            Undo-ABTweakChanges $T
            # O Windows já vinha com a opção ligada? Restaurar o original não desliga nada:
            # grava o valor de "desligado" para o botão refletir o que o usuário pediu.
            if ($T.Reg -and (Test-ABTweak $T)) {
                foreach ($r in $T.Reg) {
                    $off = Get-ABRegOffValue $r
                    if ($null -ne $off) { Write-ABRegRaw $r.P $r.N $(if ($r.T) { $r.T } else { 'DWord' }) $off }
                }
                Write-ABLog "Desligado explicitamente (já vinha ativo no Windows): $($T.Title)"
            }
            Remove-ABState "APPLIED|$($T.Id)"
            Add-ABHistory $T.Id 'revert' $T.Title
            Write-ABLog "Revertido: $($T.Title)"
        }
        return @{ Ok = $true }
    } catch {
        Write-ABLog "Erro em '$($T.Title)': $($_.Exception.Message)" 'ERRO'
        return @{ Ok = $false; Error = $_.Exception.Message }
    }
}

# Otimizações marcadas como aplicadas que o Windows desfez depois (ex.: uma atualização do Windows)
function Get-ABDriftedTweaks {
    $out = @()
    foreach ($k in @($Global:ABState.Keys | Where-Object { $_ -like 'APPLIED|*' })) {
        $t = Get-ABTweak $k.Substring(8)
        if ($t -and (Test-ABTweakSupported $t) -and -not (Test-ABTweak $t)) { $out += $t }
    }
    return $out
}
