# =====================================================================
#  Soapy Boost — Perfis competitivos por jogo
#  Regras de segurança:
#    • só alteramos chaves que JÁ EXISTEM no arquivo do jogo (nunca inventamos chave)
#    • o arquivo original vai para %ProgramData%\SoapyBoost\gamecfg antes de qualquer mudança
#    • o jogo precisa estar fechado (ele reescreve o arquivo ao sair)
#  Jogos que guardam as configurações na nuvem (Valorant, LoL, Warzone, Apex) recebem guia
#  com os valores certos, porque editar o arquivo local seria desfeito pelo próprio jogo.
# =====================================================================

$Global:AB_GameCfgDir = Join-Path $Global:AB_Data 'gamecfg'

function Get-ABSteamRoot {
    $sp = Get-ABReg 'HKCU\Software\Valve\Steam' 'SteamPath'
    if (-not $sp) { $sp = Get-ABReg 'HKLM\SOFTWARE\WOW6432Node\Valve\Steam' 'InstallPath' }
    if (-not $sp) { return $null }
    return (([string]$sp.Value) -replace '/', '\')
}

function Get-ABSteamLibraries {
    $root = Get-ABSteamRoot
    if (-not $root) { return @() }
    $libs = @($root)
    $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) {
        foreach ($m in [regex]::Matches((Get-Content -Path $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') }
    }
    return @($libs | Select-Object -Unique)
}

# ---------------------------------------------------------------------
#  Leitura/escrita preservando a codificação original do arquivo
# ---------------------------------------------------------------------
function Read-ABTextFile([string]$Path) {
    $sr = New-Object System.IO.StreamReader($Path, $true)
    try { $t = $sr.ReadToEnd(); $enc = $sr.CurrentEncoding } finally { $sr.Close() }
    return @{ Text = $t; Encoding = $enc }
}
function Write-ABTextFile([string]$Path, [string]$Text, $Encoding) {
    $sw = New-Object System.IO.StreamWriter($Path, $false, $Encoding)
    try { $sw.Write($Text) } finally { $sw.Close() }
}

# Altera só chaves existentes. Format: 'vdf' ("chave" "valor") ou 'ini' (chave=valor)
function Set-ABConfigValues([string]$Path, [string]$Format, [hashtable]$Values) {
    $f = Read-ABTextFile $Path
    $t = $f.Text
    $changed = New-Object System.Collections.ArrayList
    foreach ($k in $Values.Keys) {
        $v = [string]$Values[$k]
        if ($Format -eq 'vdf') {
            $rx = '(?m)^(\s*"' + [regex]::Escape($k) + '"\s+")([^"]*)(")'
        } else {
            $rx = '(?m)^(' + [regex]::Escape($k) + '\s*=\s*)([^\r\n]*)()'
        }
        $m = [regex]::Match($t, $rx)
        if (-not $m.Success) { continue }
        if ($m.Groups[2].Value -ne $v) {
            [void]$changed.Add("$k : $($m.Groups[2].Value) → $v")
            $t = [regex]::Replace($t, $rx, { param($mm) $mm.Groups[1].Value + $v + $mm.Groups[3].Value }, 'None')
        }
    }
    if ($changed.Count) { Write-ABTextFile $Path $t $f.Encoding }
    return @($changed)
}

function Backup-ABGameFile([string]$GameId, [string]$Path) {
    if (-not (Test-Path $Global:AB_GameCfgDir)) { New-Item -ItemType Directory -Path $Global:AB_GameCfgDir -Force | Out-Null }
    $key = "GAMECFG|$GameId|$Path"
    if (Get-ABState $key) { return }   # guarda só o ORIGINAL (o primeiro backup)
    $dst = Join-Path $Global:AB_GameCfgDir ("{0}-{1:yyyyMMdd-HHmmss}-{2}" -f $GameId, (Get-Date), [IO.Path]::GetFileName($Path))
    Copy-Item -LiteralPath $Path -Destination $dst -Force
    Set-ABState $key $dst
}

function Restore-ABGameFiles([string]$GameId) {
    $n = 0
    foreach ($k in @($Global:ABState.Keys | Where-Object { $_ -like "GAMECFG|$GameId|*" })) {
        $orig = $k.Substring(("GAMECFG|$GameId|").Length)
        $bak = [string](Get-ABState $k)
        if ($orig.StartsWith('NEW|')) { Remove-Item -LiteralPath $orig.Substring(4) -Force -ErrorAction SilentlyContinue; $n++ }
        elseif ($bak -and (Test-Path $bak)) { Copy-Item -LiteralPath $bak -Destination $orig -Force; $n++ }
        Remove-ABState $k
    }
    if ($n) { Add-ABHistory "game_$GameId" 'revert' "Configuração original do jogo restaurada ($GameId)" }
    return $n
}

function Test-ABGameRunning([string[]]$Names) {
    foreach ($n in $Names) { if (Get-Process -Name $n -ErrorAction SilentlyContinue) { return $true } }
    return $false
}

# ---------------------------------------------------------------------
#  Counter-Strike 2
# ---------------------------------------------------------------------
function Get-ABCs2Paths {
    $o = @{ Installed = $false; Video = @(); CfgDir = $null }
    foreach ($lib in Get-ABSteamLibraries) {
        $g = Join-Path $lib 'steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg'
        if (Test-Path $g) { $o.Installed = $true; $o.CfgDir = $g; break }
    }
    $root = Get-ABSteamRoot
    if ($root -and (Test-Path (Join-Path $root 'userdata'))) {
        foreach ($u in @(Get-ChildItem -Path (Join-Path $root 'userdata') -Directory -ErrorAction SilentlyContinue)) {
            $v = Join-Path $u.FullName '730\local\cfg\cs2_video.txt'
            if (Test-Path $v) { $o.Video += $v }
        }
    }
    return $o
}

# Valores competitivos para CS2. Mantemos de propósito sombras e texturas:
# sombras de jogadores ajudam a ver inimigos, e textura quase não pesa com VRAM suficiente.
$Global:ABCs2Video = [ordered]@{
    'setting.mat_vsync'                    = '0'   # V-Sync desligado
    'setting.r_low_latency'                = '1'   # NVIDIA Reflex: ligado
    'setting.fullscreen'                   = '1'   # tela cheia exclusiva
    'setting.videocfg_fsr_detail'          = '0'   # FSR desligado (borra a imagem; só vale em PC muito fraco)
    'setting.videocfg_ao_detail'           = '0'   # oclusão de ambiente desligada
    'setting.videocfg_particle_detail'     = '0'   # partículas no mínimo
    'setting.shaderquality'                = '0'   # qualidade de shader baixa
}

function Set-ABCs2Profile {
    if (Test-ABGameRunning @('cs2')) { throw 'Feche o Counter-Strike 2 antes (ele reescreve as configurações ao sair).' }
    $p = Get-ABCs2Paths
    if (-not $p.Installed -and -not $p.Video.Count) { throw 'Counter-Strike 2 não encontrado neste PC.' }
    $log = New-Object System.Collections.ArrayList
    foreach ($v in $p.Video) {
        Backup-ABGameFile 'cs2' $v
        foreach ($c in (Set-ABConfigValues $v 'vdf' $Global:ABCs2Video)) { [void]$log.Add($c) }
    }
    if ($p.CfgDir) {
        $auto = Join-Path $p.CfgDir 'autoexec.cfg'
        if (Test-Path $auto) { Backup-ABGameFile 'cs2' $auto; $txt = Get-Content -LiteralPath $auto -Raw } else { $txt = ''; Set-ABState "GAMECFG|cs2|NEW|$auto" '1' }
        if ($txt -notmatch '(?m)^\s*fps_max\s') {
            $add = "`r`n// Soapy Boost: FPS sem limite (menor latência em jogo competitivo)`r`nfps_max 0`r`n"
            Set-Content -LiteralPath $auto -Value ($txt.TrimEnd() + $add) -Encoding ASCII
            [void]$log.Add('autoexec.cfg: fps_max 0')
        }
    }
    Add-ABHistory 'game_cs2' 'apply' 'Perfil competitivo do CS2'
    Write-ABLog "CS2: $($log.Count) alteração(ões)"
    return @($log)
}

# ---------------------------------------------------------------------
#  Fortnite
# ---------------------------------------------------------------------
function Get-ABFortniteIni { return (Join-Path $env:LOCALAPPDATA 'FortniteGame\Saved\Config\WindowsClient\GameUserSettings.ini') }

function Set-ABFortniteProfile([int]$Hz) {
    if (Test-ABGameRunning @('FortniteClient-Win64-Shipping', 'FortniteLauncher')) { throw 'Feche o Fortnite antes (ele reescreve as configurações ao sair).' }
    $ini = Get-ABFortniteIni
    if (-not (Test-Path $ini)) { throw 'Configuração do Fortnite não encontrada. Abra o jogo uma vez, feche e tente de novo.' }
    Backup-ABGameFile 'fortnite' $ini
    $fps = $(if ($Hz -ge 60) { '{0}.000000' -f $Hz } else { '0.000000' })
    $vals = [ordered]@{
        'PreferredRHI'          = 'dx11'      # com PreferredFeatureLevel=es31 = "Modo Desempenho"
        'PreferredFeatureLevel' = 'es31'
        'bUseVSync'             = 'False'
        'FrameRateLimit'        = $fps
        'sg.ShadowQuality'      = '0'
        'sg.PostProcessQuality' = '0'
        'sg.EffectsQuality'     = '0'
        'sg.FoliageQuality'     = '0'
        'bMotionBlur'           = 'False'
    }
    $log = Set-ABConfigValues $ini 'ini' $vals
    Add-ABHistory 'game_fortnite' 'apply' 'Perfil competitivo do Fortnite'
    return @($log)
}

# ---------------------------------------------------------------------
#  Catálogo exibido na página
# ---------------------------------------------------------------------
$Global:ABGameGuides = @(
    @{ Id = 'cs2'; Name = 'Counter-Strike 2'; Color = '#F59E0B'; Auto = $true
       Why = 'O CS2 depende muito mais do PROCESSADOR e da MEMÓRIA RAM do que da placa de vídeo. Por isso otimizações do Windows quase não mudam o FPS médio — o ganho aparece no input lag e no 1% low. Os maiores ganhos de FPS no CS2 vêm de: memória com XMP/EXPO ativo (aba BIOS), 2 pentes de RAM, Reflex ligado e gráficos certos.'
       Steps = @('Vídeo > Avançado: "Modo de latência baixa NVIDIA Reflex" = Ativado (ou Ativado + Boost se a GPU sobra).',
                 'Sincronização vertical = Desativada · Modo de exibição = Tela cheia.',
                 'Qualidade de sombras GLOBAIS = Alta (mostra sombras de inimigos) · Detalhe de texturas = Médio.',
                 'Oclusão de ambiente = Desativada · Partículas = Baixo · Shader = Baixo · FidelityFX Super Resolution = Desativado.',
                 'Opções de inicialização na Steam: deixe vazio ou só "+fps_max 0". Evite "-threads", "-high" e outras dicas antigas: no CS2 não ajudam e podem piorar.',
                 'Para medir: rode o mesmo mapa de benchmark da Oficina Steam (busque "CS2 FPS Benchmark") antes e depois, usando a aba Benchmark do Soapy Boost.') }
    @{ Id = 'fortnite'; Name = 'Fortnite'; Color = '#A78BFA'; Auto = $true
       Why = 'No Fortnite o maior salto de FPS é o "Modo Desempenho" (DirectX 11 com gráficos simplificados): costuma DOBRAR o FPS em PCs medianos. O Soapy Boost ativa esse modo e baixa sombras, pós-processamento, efeitos e vegetação.'
       Steps = @('Configurações > Vídeo > Modo de renderização = Desempenho.', 'Limite de quadros = Hz do monitor (ou ilimitado se você prefere latência mínima).', 'Sombras, efeitos, pós-processamento = Baixo · Distância de visão = Média (não abaixe: some inimigos ao longe).', 'NVIDIA Reflex = Ativado + Boost.') }
    @{ Id = 'valorant'; Name = 'Valorant'; Color = '#FF4655'; Auto = $false
       Why = 'O Valorant salva as configurações na sua conta Riot (nuvem): editar o arquivo local não adianta. Ajuste dentro do jogo com os valores abaixo — são os usados por jogadores competitivos.'
       Steps = @('Vídeo > Geral: Modo de exibição = Tela cheia · Limite de FPS = desligado (ou 2× o Hz do monitor).', 'Qualidade gráfica: Qualidade de material/textura/detalhe = Baixa · Qualidade da interface = Baixa.', 'Vinheta = Desligada · VSync = Desligado · Anti-aliasing = MSAA 2x · Filtragem anisotrópica = 4x.', 'Melhorar clareza = Ligado · Distorção = Desligada · Sombras em primeira pessoa = Desligadas.', 'NVIDIA Reflex Low Latency = Ligado + Boost.') }
    @{ Id = 'lol'; Name = 'League of Legends'; Color = '#22D3EE'; Auto = $false
       Why = 'O LoL guarda as configurações na conta e roda bem até em PCs fracos. Os engasgos costumam vir de programas em segundo plano (use o "Antes da partida") e de limite de FPS errado.'
       Steps = @('Vídeo: Resolução nativa · Modo de janela = Tela cheia.', 'Taxa de quadros = Hz do monitor ou "Sem limite" · Aguardar sincronização vertical = Desligado.', 'Qualidade de personagem/ambiente/efeitos = Médio · Sombras = Desligadas.', 'Desative "Anti-aliasing" se o FPS cair em lutas grandes.') }
    @{ Id = 'warzone'; Name = 'Call of Duty: Warzone'; Color = '#3DDC97'; Auto = $false
       Why = 'O Warzone usa muita VRAM e CPU. As configurações ficam na conta; ajuste no jogo. O que mais pesa: sombras, oclusão, reflexos e "streaming de texturas sob demanda".'
       Steps = @('Gráficos: Modo de exibição = Tela cheia exclusiva · NVIDIA Reflex = Ativado + Boost · V-Sync = Desligado.', 'Upscaling: DLSS (NVIDIA) ou FSR em "Qualidade" se o FPS estiver baixo.', 'Qualidade: Texturas = Normal · Sombras = Baixo · Oclusão ambiente = Desligada · Reflexos de espaço de tela = Desligados.', 'Streaming de texturas sob demanda = Desligado (reduz engasgos e uso de internet).', 'Desfoque de movimento e profundidade de campo = Desligados.') }
    @{ Id = 'apex'; Name = 'Apex Legends'; Color = '#FF7A1A'; Auto = $false
       Why = 'O Apex é sensível a limite de FPS e V-Sync. Ajuste no jogo e use a opção de inicialização para destravar o FPS.'
       Steps = @('Vídeo: Modo de exibição = Tela cheia · Sincronização vertical = Desativada · NVIDIA Reflex = Ativado + Boost.', 'Sombras do sol/locais = Baixa ou Desativada · Oclusão de ambiente = Desativada · Efeitos = Baixo.', 'Orçamento de streaming de texturas = conforme a VRAM (ex.: 6 GB → Muito alto não; use Alto).', 'Opções de inicialização (Steam/EA app): "+fps_max 0" (ou o Hz do monitor para frametime mais estável).') }
)

function Get-ABGameGuideStatus([string]$Id) {
    switch ($Id) {
        'cs2' { $p = Get-ABCs2Paths; return [pscustomobject]@{ Found = ($p.Installed -or $p.Video.Count -gt 0); Applied = [bool](@($Global:ABState.Keys | Where-Object { $_ -like 'GAMECFG|cs2|*' }).Count) } }
        'fortnite' { return [pscustomobject]@{ Found = (Test-Path (Get-ABFortniteIni)); Applied = [bool](@($Global:ABState.Keys | Where-Object { $_ -like 'GAMECFG|fortnite|*' }).Count) } }
        default { return [pscustomobject]@{ Found = $true; Applied = $false } }
    }
}
