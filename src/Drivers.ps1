# =====================================================================
#  Soapy Boost — Painel do driver de vídeo (NVIDIA e AMD) sem abrir o painel do fabricante
#
#  NVIDIA: API oficial NVAPI (perfil global "Base Profile" do Painel de Controle NVIDIA),
#          a mesma usada pelo NVIDIA Profile Inspector.
#  AMD:    SDK oficial ADLX (configurações globais do AMD Software: Adrenalin),
#          através do bin\SoapyAmd.exe compilado no build.
# =====================================================================

if (-not ('ABNvApi' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ABNvApi {
    [DllImport("nvapi64.dll", EntryPoint = "nvapi_QueryInterface", CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr QueryInterface(uint id);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate int DInit();
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate int DCreate(out IntPtr session);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate int DSession(IntPtr session);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate int DBase(IntPtr session, out IntPtr profile);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate int DGet(IntPtr session, IntPtr profile, uint id, IntPtr setting);
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)] private delegate int DSet(IntPtr session, IntPtr profile, IntPtr setting);

    // NVDRS_SETTING_V1: 12320 bytes, versão = tamanho | (1 << 16)
    private const int SIZE = 12320;
    private const uint VERSION = 12320u | (1u << 16);
    private const int OFF_ID = 4100, OFF_TYPE = 4104, OFF_CURRENT = 8220;
    public const int NOT_FOUND = -160;

    private static T Fn<T>(uint id) where T : class {
        IntPtr p = QueryInterface(id);
        if (p == IntPtr.Zero) throw new Exception("NVAPI: funcao 0x" + id.ToString("X8") + " indisponivel");
        return (T)(object)Marshal.GetDelegateForFunctionPointer(p, typeof(T));
    }

    public static bool Available() {
        try { return Fn<DInit>(0x0150E828)() == 0; } catch { return false; }
    }

    private static IntPtr Open(out IntPtr profile) {
        if (Fn<DInit>(0x0150E828)() != 0) throw new Exception("NVAPI nao inicializou (driver NVIDIA ausente?)");
        IntPtr s;
        int r = Fn<DCreate>(0x0694D52E)(out s);
        if (r != 0) throw new Exception("NVAPI CreateSession: " + r);
        r = Fn<DSession>(0x375DBD6B)(s);
        if (r != 0) { Fn<DSession>(0xDAD9CFF8)(s); throw new Exception("NVAPI LoadSettings: " + r); }
        r = Fn<DBase>(0xDA8466A0)(s, out profile);
        if (r != 0) { Fn<DSession>(0xDAD9CFF8)(s); throw new Exception("NVAPI GetBaseProfile: " + r); }
        return s;
    }

    // Para cada id devolve [status, valor]. status 0 = definido no perfil, -160 = usando o padrão do driver.
    public static long[] Get(uint[] ids) {
        IntPtr prof;
        IntPtr s = Open(out prof);
        IntPtr buf = Marshal.AllocHGlobal(SIZE);
        long[] res = new long[ids.Length * 2];
        try {
            DGet get = Fn<DGet>(0x73BF8338);
            for (int i = 0; i < ids.Length; i++) {
                Marshal.Copy(new byte[SIZE], 0, buf, SIZE);
                Marshal.WriteInt32(buf, 0, unchecked((int)VERSION));
                int r = get(s, prof, ids[i], buf);
                res[i * 2] = r;
                res[i * 2 + 1] = (r == 0) ? (long)(uint)Marshal.ReadInt32(buf, OFF_CURRENT) : 0;
            }
        } finally { Marshal.FreeHGlobal(buf); Fn<DSession>(0xDAD9CFF8)(s); }
        return res;
    }

    // Grava valores DWORD no perfil global e salva. Devolve 0 se tudo certo.
    public static int Set(uint[] ids, uint[] values) {
        IntPtr prof;
        IntPtr s = Open(out prof);
        IntPtr buf = Marshal.AllocHGlobal(SIZE);
        try {
            DSet set = Fn<DSet>(0x577DD202);
            for (int i = 0; i < ids.Length; i++) {
                Marshal.Copy(new byte[SIZE], 0, buf, SIZE);
                Marshal.WriteInt32(buf, 0, unchecked((int)VERSION));
                Marshal.WriteInt32(buf, OFF_ID, unchecked((int)ids[i]));
                Marshal.WriteInt32(buf, OFF_TYPE, 0); // NVDRS_DWORD_TYPE
                Marshal.WriteInt32(buf, OFF_CURRENT, unchecked((int)values[i]));
                int r = set(s, prof, buf);
                if (r != 0) return r;
            }
            return Fn<DSession>(0xFCBC7E14)(s);
        } finally { Marshal.FreeHGlobal(buf); Fn<DSession>(0xDAD9CFF8)(s); }
    }
}
'@
}

# ---------------------------------------------------------------------
#  NVIDIA — configurações expostas (IDs e valores do NvApiDriverSettings.h oficial)
# ---------------------------------------------------------------------
$Global:ABNvSettings = @(
    @{ Key = 'power'; Id = 0x1057EB71; Default = 5; Rec = 1
       Title = 'Modo de gerenciamento de energia'
       Desc = 'Em "Preferir desempenho máximo" a GPU não baixa o clock entre quadros: menos engasgos e frametime mais estável. Gasta um pouco mais de energia com o PC parado.'
       Options = @(@('Ideal (padrão)', 5), @('Adaptável', 0), @('Preferir desempenho máximo', 1)) }
    @{ Key = 'lowlat'; Id = 0x007BA09E; Default = 0; Rec = 1
       Title = 'Modo de baixa latência'
       Desc = 'Limita a fila de quadros prontos a 1: reduz input lag quando a GPU está no limite. Se o jogo tem NVIDIA Reflex, use o Reflex no jogo (ele tem prioridade).'
       Options = @(@('Desligado (o jogo decide)', 0), @('Ligado', 1)) }
    @{ Key = 'vsync'; Id = 0x00A879CF; Default = 0x60925292; Rec = 0x60925292
       Title = 'Sincronização vertical (V-Sync)'
       Desc = 'Deixe o jogo decidir e desligue o V-Sync dentro do jogo para o menor input lag. Com G-SYNC, a combinação clássica é V-Sync ligado aqui + limite de FPS 3 abaixo do Hz.'
       Options = @(@('Usar a configuração do jogo (padrão)', 0x60925292), @('Desligado', 0x08416747), @('Ligado', 0x47814940), @('Rápido (Fast Sync)', 0x18888888)) }
    @{ Key = 'texq'; Id = 0x00CE2691; Default = 0; Rec = 20
       Title = 'Filtragem de textura — qualidade'
       Desc = '"Alto desempenho" dá alguns FPS a mais com diferença visual mínima. Para jogos competitivos vale a pena.'
       Options = @(@('Alta qualidade', 4294967286), @('Qualidade (padrão)', 0), @('Desempenho', 10), @('Alto desempenho', 20)) }
    @{ Key = 'thread'; Id = 0x20C1221E; Default = 0; Rec = 0
       Title = 'Otimização encadeada'
       Desc = 'Permite ao driver usar mais núcleos da CPU. Em "Auto" o driver escolhe por jogo — o recomendado.'
       Options = @(@('Auto (padrão)', 0), @('Ligada', 1), @('Desligada', 2)) }
    @{ Key = 'shader'; Id = 0x00198FFF; Default = 1; Rec = 1
       Title = 'Cache de shaders'
       Desc = 'Guarda os shaders compilados no disco para o jogo não recompilar (e travar) toda vez. Mantenha ligado.'
       Options = @(@('Ligado (padrão)', 1), @('Desligado', 0)) }
    @{ Key = 'vrr'; Id = 0x1194F158; Default = 1; Rec = 1
       Title = 'G-SYNC / VRR'
       Desc = 'Em quais modos a taxa de atualização variável age. "Tela cheia e janela" ajuda jogos em modo sem bordas, mas alguns apps podem piscar.'
       Options = @(@('Somente tela cheia (padrão)', 1), @('Tela cheia e janela', 2), @('Desativado', 0)) }
    @{ Key = 'fps'; Id = 0x10835002; Default = 0; Rec = $null
       Title = 'Taxa de quadros máxima (limitador do driver)'
       Desc = 'Limitar o FPS deixa o frametime mais estável e reduz temperatura. Com G-SYNC/FreeSync use 3 abaixo do Hz do monitor; sem VRR, prefira o limitador do próprio jogo.'
       Options = @(@('Desligado (padrão)', 0), @('60', 60), @('75', 75), @('117 (monitor 120 Hz)', 117), @('141 (monitor 144 Hz)', 141), @('162 (monitor 165 Hz)', 162), @('237 (monitor 240 Hz)', 237), @('357 (monitor 360 Hz)', 357)) }
)

function Test-ABNvidiaPresent {
    return (Test-Path "$env:windir\System32\nvapi64.dll") -and [ABNvApi]::Available()
}

function Get-ABNvState {
    $ids = [uint32[]]@($Global:ABNvSettings | ForEach-Object { [uint32]$_.Id })
    $raw = [ABNvApi]::Get($ids)
    $out = @{}
    for ($i = 0; $i -lt $ids.Count; $i++) {
        $s = $Global:ABNvSettings[$i]
        $st = $raw[$i * 2]
        $out[$s.Key] = $(if ($st -eq 0) { [uint32]$raw[$i * 2 + 1] } else { [uint32]$s.Default })
    }
    return $out
}

function Set-ABNvValue([string]$Key, [uint32]$Value) {
    $s = @($Global:ABNvSettings | Where-Object { $_.Key -eq $Key })[0]
    if (-not $s) { throw "Configuração NVIDIA desconhecida: $Key" }
    $bk = "NV|$Key"
    if (-not (Get-ABState $bk)) { Set-ABState $bk ([string](Get-ABNvState)[$Key]) }
    $r = [ABNvApi]::Set([uint32[]]@([uint32]$s.Id), [uint32[]]@($Value))
    if ($r -ne 0) { throw "O driver NVIDIA recusou a alteração (código $r)." }
    Add-ABHistory "nv_$Key" 'apply' "NVIDIA: $($s.Title)"
    Write-ABLog "NVIDIA: $($s.Title) = $Value"
}

function Restore-ABNvAll {
    foreach ($s in $Global:ABNvSettings) {
        $bk = "NV|$($s.Key)"
        $orig = Get-ABState $bk
        if ($null -ne $orig) {
            [void][ABNvApi]::Set([uint32[]]@([uint32]$s.Id), [uint32[]]@([uint32]$orig))
            Remove-ABState $bk
        }
    }
    Add-ABHistory 'nv_restore' 'revert' 'NVIDIA: valores originais restaurados'
    Write-ABLog 'NVIDIA: valores originais restaurados.'
}

# ---------------------------------------------------------------------
#  AMD — via bin\SoapyAmd.exe (ADLX)
# ---------------------------------------------------------------------
$Global:ABAmdSettings = @(
    @{ Key = 'antilag'; Kind = 'bool'; Rec = 1; Title = 'Radeon Anti-Lag'
       Desc = 'Reduz o input lag quando a GPU está no limite. Não funciona junto com o Radeon Chill (ligar um desliga o outro).' }
    @{ Key = 'chill'; Kind = 'bool'; Rec = 0; Title = 'Radeon Chill'
       Desc = 'Baixa o FPS quando você fica parado para economizar energia. Aumenta a latência: deixe desligado para jogos competitivos.' }
    @{ Key = 'boost'; Kind = 'bool'; Rec = 0; Title = 'Radeon Boost'
       Desc = 'Reduz a resolução durante movimentos rápidos para ganhar FPS. A imagem fica borrada nessas horas; a maioria prefere desligado.' }
    @{ Key = 'ris'; Kind = 'bool'; Rec = 1; Title = 'Radeon Image Sharpening'
       Desc = 'Deixa a imagem mais nítida quase sem custo. Ótimo junto com FSR ou resolução reduzida.' }
    @{ Key = 'esync'; Kind = 'bool'; Rec = 0; Title = 'Enhanced Sync'
       Desc = 'Alternativa ao V-Sync com menos latência, mas pode causar engasgos quando o FPS fica abaixo do Hz. Com FreeSync, prefira deixar desligado e limitar o FPS.' }
    @{ Key = 'vsync'; Kind = 'list'; Rec = 1; Title = 'Aguardar atualização vertical (V-Sync)'
       Desc = 'Deixe "desligado, a menos que o jogo peça" e controle pelo jogo.'
       Options = @(@('Sempre desligado', 0), @('Desligado, a menos que o jogo peça (padrão)', 1), @('Ligado, a menos que o jogo peça', 2), @('Sempre ligado', 3)) }
    @{ Key = 'tess'; Kind = 'list'; Rec = 0; Title = 'Modo de tesselação'
       Desc = '"Otimizado pela AMD" evita tesselação exagerada que só pesa sem melhorar a imagem.'
       Options = @(@('Otimizado pela AMD (padrão)', 0), @('Usar a configuração do jogo', 1), @('Substituir a configuração do jogo', 2)) }
    @{ Key = 'frtc'; Kind = 'bool'; Rec = $null; Title = 'Frame Rate Target Control (limite de FPS)'
       Desc = 'Limita o FPS no driver. Com FreeSync, use alguns quadros abaixo do Hz do monitor. Escolha o valor abaixo.' }
)

function Get-ABAmdToolPath { return (Join-Path $Global:AB_Root 'bin\SoapyAmd.exe') }

function Invoke-ABAmdTool([string[]]$ArgList) {
    $exe = Get-ABAmdToolPath
    if (-not (Test-Path $exe)) { throw 'Componente AMD não encontrado (bin\SoapyAmd.exe). Atualize o Soapy Boost.' }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe; $psi.Arguments = ($ArgList -join ' ')
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEnd()
    if (-not $p.WaitForExit(15000)) { try { $p.Kill() } catch {}; throw 'O componente AMD não respondeu.' }
    return [pscustomobject]@{ Code = $p.ExitCode; Out = $out.Trim() }
}

function Get-ABAmdState {
    $r = Invoke-ABAmdTool @('get')
    try { return ($r.Out | ConvertFrom-Json) } catch { throw "Resposta inválida do componente AMD: $($r.Out)" }
}

function Set-ABAmdValue([string]$Key, [int]$Value, $Before) {
    $bk = "AMD|$Key"
    if ($null -eq (Get-ABState $bk) -and $Before) {
        $orig = $(if ($Key -eq 'sharp') { $Before.ris.sharp } elseif ($Key -eq 'fps') { $Before.frtc.fps } elseif ($Key -in 'vsync', 'tess') { $Before.$Key.mode } else { $Before.$Key.on })
        if ($null -ne $orig) { Set-ABState $bk ([string]$orig) }
    }
    $r = Invoke-ABAmdTool @('set', $Key, [string]$Value)
    if ($r.Code -ne 0) { throw $(if ($r.Code -eq 3) { 'Esta placa/driver não suporta essa opção.' } else { "O driver AMD recusou a alteração: $($r.Out)" }) }
    Add-ABHistory "amd_$Key" 'apply' "AMD: $Key = $Value"
    Write-ABLog "AMD (ADLX): $Key = $Value"
}

function Restore-ABAmdAll {
    foreach ($k in @('antilag', 'chill', 'boost', 'ris', 'sharp', 'esync', 'vsync', 'tess', 'frtc', 'fps')) {
        $orig = Get-ABState "AMD|$k"
        if ($null -ne $orig) { [void](Invoke-ABAmdTool @('set', $k, [string]$orig)); Remove-ABState "AMD|$k" }
    }
    Add-ABHistory 'amd_restore' 'revert' 'AMD: valores originais restaurados'
}
