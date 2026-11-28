# =====================================================================
#  Soapy Boost — Perfis prontos, preferências do usuário, exportar/importar
# =====================================================================

# '@rec' = todas as otimizações RECOMENDADAS. Itens marcados ⛔ para o PC são pulados sozinhos.
$Global:ABPresets = @(
    @{ Id = 'balanced'; Title = 'Equilibrado'; Tag = 'Recomendado para todos'; Color = '#3DDC97'
       Desc = 'Aplica todas as otimizações recomendadas (verdes). Seguro para qualquer PC e o melhor ponto de partida.'
       On = @('@rec'); Off = @() }
    @{ Id = 'competitive'; Title = 'Competitivo'; Tag = 'Máximo FPS e mínima latência'; Color = '#FF5C7A'
       Desc = 'Recomendados + ajustes situacionais de latência: core parking, Power Throttling, timer global, dynamic tick, compressão de memória (só com 16 GB+), limitação de rede, Nagle e apps da Store em segundo plano. O que não combinar com o seu hardware é pulado automaticamente.'
       On = @('@rec', 'cpu_parking', 'cpu_throttling', 'in_timer_global', 'in_dyntick', 'mem_compression', 'net_throttling', 'net_nagle', 'win_bgapps'); Off = @() }
    @{ Id = 'streamer'; Title = 'Streamer / criador'; Tag = 'Jogo + OBS + Discord estáveis'; Color = '#8B5CF6'
       Desc = 'Recomendados + impede que OBS, Discord e o navegador sejam rebaixados em segundo plano (Power Throttling), libera a rede durante mídia e usa timer global para gravação mais estável. Mantém notificações de apps.'
       On = @('@rec', 'cpu_throttling', 'net_throttling', 'in_timer_global'); Off = @('win_bgapps') }
    @{ Id = 'laptop'; Title = 'Notebook: silencioso e bateria'; Tag = 'Menos calor, ruído e consumo'; Color = '#6AA8FF'
       Desc = 'Recomendados que não aumentam consumo + menos processos de fundo e animações. Desfaz ajustes do Soapy que deixam a CPU sempre no máximo (plano máximo, boost agressivo, estado mínimo 100%, core parking, dynamic tick).'
       On = @('@rec', 'win_bgapps', 'win_visual'); Off = @('cpu_power_plan', 'cpu_boost', 'cpu_minstate', 'cpu_parking', 'in_dyntick', 'cpu_throttling', 'in_timer_global') }
)

# Itens bloqueados pelas respostas do assistente
$Global:ABAvoid = @{
    win_xbox = @('gamepass'); sec_update_off = @('gamepass', 'work'); net_dns = @('work'); win_bgapps = @('work')
    sec_defender_rt = @('work'); sec_vbs = @('work'); sec_spectre = @('work')
    cpu_minstate = @('quiet'); cpu_parking = @('quiet'); in_dyntick = @('quiet'); cpu_throttling = @('quiet')
}

function Get-ABPrefs {
    $p = Get-ABState 'PREFS'
    if (-not $p) { return [pscustomobject]@{ Done = $false; GamePass = $false; Work = $false; Goal = 'balanced' } }
    return $p
}

function Get-ABPrefBlock($t) {
    $p = Get-ABPrefs
    if (-not $p.Done) { return $null }
    $av = $Global:ABAvoid[$t.Id]
    if (-not $av) { return $null }
    if ($p.GamePass -and $av -contains 'gamepass') { return '⛔ Você joga pelo app Xbox / Game Pass: este ajuste quebraria login, saves na nuvem ou atualizações dos jogos.' }
    if ($p.Work -and $av -contains 'work') { return '⛔ PC de trabalho/escola: este ajuste pode quebrar VPN, rede interna, segurança exigida pela empresa ou notificações do Teams.' }
    if ($p.Goal -eq 'laptop' -and $av -contains 'quiet') { return '⛔ Seu objetivo é silêncio/bateria: este ajuste aumenta consumo e temperatura.' }
    return $null
}

function Expand-ABIds($ids) {
    $out = @()
    foreach ($id in $ids) {
        if ($id -eq '@rec') { $out += @($Global:ABTweaks | Where-Object { $_.Kind -eq 'Toggle' -and $_.Level -eq 'Recomendado' } | ForEach-Object { $_.Id }) }
        else { $out += $id }
    }
    return @($out | Select-Object -Unique)
}

# Plano: o que será ligado, desligado e pulado (com motivo)
function Get-ABPlan {
    param($On, $Off)
    $off = @($Off)
    $apply = @(); $revert = @(); $skip = @()
    foreach ($id in (Expand-ABIds $On)) {
        if ($off -contains $id) { continue }
        $t = Get-ABTweak $id
        if (-not $t -or $t.Kind -ne 'Toggle') { continue }
        if (-not (Test-ABTweakSupported $t)) { $skip += [pscustomobject]@{ T = $t; Why = (Get-ABUnsupportedText $t) }; continue }
        $chk = Get-ABCheckText $t
        if ($chk -and $chk.StartsWith('⛔')) { $skip += [pscustomobject]@{ T = $t; Why = $chk.TrimStart('⛔ ') }; continue }
        if (-not (Test-ABTweak $t)) { $apply += $t }
    }
    foreach ($id in $off) {
        $t = Get-ABTweak $id
        if ($t -and $Global:ABState.ContainsKey("APPLIED|$id") -and (Test-ABTweak $t)) { $revert += $t }
    }
    return [pscustomobject]@{ Apply = $apply; Revert = $revert; Skip = $skip }
}

function Format-ABPlan($plan) {
    $txt = ''
    if ($plan.Apply.Count) { $txt += "Ativar ($($plan.Apply.Count)):`n" + (($plan.Apply | ForEach-Object { "   +  $($_.Title)" }) -join "`n") + "`n`n" }
    if ($plan.Revert.Count) { $txt += "Desfazer ($($plan.Revert.Count)):`n" + (($plan.Revert | ForEach-Object { "   −  $($_.Title)" }) -join "`n") + "`n`n" }
    if ($plan.Skip.Count) { $txt += "Pulados neste PC ($($plan.Skip.Count)):`n" + (($plan.Skip | ForEach-Object { "   ·  $($_.T.Title) — $($_.Why)" }) -join "`n") }
    return $txt.Trim()
}

# ---------------------------------------------------------------------
#  Exportar / importar configuração
# ---------------------------------------------------------------------
function Export-ABConfig([string]$Path) {
    $applied = @($Global:ABState.Keys | Where-Object { $_ -like 'APPLIED|*' } | ForEach-Object { $_.Substring(8) })
    $o = [ordered]@{
        App = 'SoapyBoost'; Version = $Global:AB_Version; Exported = (Get-Date).ToString('s'); Computer = $env:COMPUTERNAME
        Applied = $applied
        Games = @(Get-ABGames)
        Session = Get-ABSessionCfg
        Prefs = Get-ABPrefs
    }
    ConvertTo-Json -InputObject $o -Depth 6 | Set-Content -Path $Path -Encoding UTF8
    Write-ABLog "Configuração exportada para $Path"
}

function Read-ABConfig([string]$Path) {
    $o = Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($o.App -notin 'SoapyBoost', ('Aurora' + 'Boost')) { throw 'Este arquivo não é uma configuração do Soapy Boost.' }
    return $o
}
