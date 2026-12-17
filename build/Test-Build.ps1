<#
    Soapy Boost — testes automáticos (rodam no GitHub Actions, em Windows real).
    1. Todos os .ps1 passam no parser do PowerShell 5.1
    2. Os módulos sem interface carregam (compila o C# do Add-Type)
    3. A janela XAML é válida para o WPF
    4. Catálogo de otimizações consistente (IDs únicos, plano Grátis aponta para IDs reais)
    5. Verificação de licença: rejeita lixo e assinatura falsa
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
$fail = 0
function Ok($m) { Write-Host "  OK   $m" -ForegroundColor Green }
function Bad($m) { Write-Host "  FALHA $m" -ForegroundColor Red; $script:fail++ }

Write-Host '1) Sintaxe'
foreach ($f in Get-ChildItem -Path $root -Recurse -Filter '*.ps1' | Where-Object { $_.FullName -notmatch '\\dist\\' }) {
    $tok = $null; $errs = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tok, [ref]$errs)
    if ($errs -and $errs.Count) { foreach ($e in $errs) { Bad "$($f.Name):$($e.Extent.StartLineNumber) $($e.Message)" } }
    else { Ok $f.Name }
}

Write-Host '2) Módulos'
try {
    $Global:AB_Root = $root
    foreach ($m in 'Config', 'Core', 'Hardware', 'Cleaner', 'Tweaks', 'Amd', 'Games', 'Bench', 'Sensors', 'Profiles', 'Drivers', 'Bios', 'GameProfiles', 'Network', 'Focus', 'Health', 'Background', 'Licensing', 'Updater', 'Overlay', 'AntiCheat', 'Cs2') {
        . (Join-Path $root "src\$m.ps1"); Ok "$m carregado"
    }
} catch { Bad "Carregar módulos: $($_.Exception.Message) $($_.ScriptStackTrace)" }

Write-Host '3) XAML'
try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    $xaml = [IO.File]::ReadAllText((Join-Path $root 'ui\MainWindow.xaml'), [Text.Encoding]::UTF8) -replace '^\s*<\?xml[^>]*\?>', ''
    $w = [Windows.Markup.XamlReader]::Parse($xaml)
    foreach ($n in 'NavPanel', 'PageHost', 'DialogOverlay', 'FooterInfo', 'SearchBox', 'DlgChoices') { if (-not $w.FindName($n)) { Bad "XAML sem $n" } }
    Ok 'MainWindow.xaml'
} catch { Bad "XAML: $($_.Exception.Message)" }

Write-Host '4) Catálogo'
try {
    $ids = @($Global:ABTweaks | ForEach-Object { $_.Id }) + @($Global:ABCleaners | ForEach-Object { $_.Id })
    $dup = @($ids | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
    if ($dup.Count) { Bad "IDs repetidos: $($dup -join ', ')" } else { Ok "$($ids.Count) itens, sem IDs repetidos" }
    foreach ($id in $Global:ABFreeTweaks) { if (-not (Get-ABTweak $id)) { Bad "Plano Grátis cita tweak inexistente: $id" } }
    foreach ($id in $Global:ABFreeCleaners) { if (-not (Get-ABCleaner $id)) { Bad "Plano Grátis cita limpeza inexistente: $id" } }
    if ($Global:ABFreeTweaks.Count -ne 10) { Bad "Plano Grátis deveria ter 10 otimizações (tem $($Global:ABFreeTweaks.Count))" } else { Ok 'Plano Grátis com 10 otimizações' }
    foreach ($t in $Global:ABTweaks) { if ($t.Cat -and -not @($Global:ABCategories | Where-Object { $_.Id -eq $t.Cat }).Count) { Bad "$($t.Id): categoria $($t.Cat) não existe" } }
} catch { Bad "Catálogo: $($_.Exception.Message)" }

Write-Host '5) Licença'
try {
    if ((Read-ABLicenseToken 'lixo').Valid) { Bad 'aceitou código inválido' } else { Ok 'rejeita código inválido' }
    $fake = 'SB1.' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{"plan":"lifetime","mid":"*"}')).TrimEnd('=') + '.AAAA'
    if ((Read-ABLicenseToken $fake).Valid) { Bad 'aceitou assinatura falsa' } else { Ok 'rejeita assinatura falsa' }
    if ((Get-ABMachineId) -match '^[0-9A-F]{4}(-[0-9A-F]{4}){3}$') { Ok "ID do PC: $(Get-ABMachineId)" } else { Bad 'ID do PC em formato inesperado' }
    if ($env:SB_TEST_TOKEN) {
        if ((Read-ABLicenseToken $env:SB_TEST_TOKEN).Valid) { Ok 'aceita código assinado de teste' } else { Bad "código de teste recusado: $((Read-ABLicenseToken $env:SB_TEST_TOKEN).Reason)" }
    }
} catch { Bad "Licença: $($_.Exception.Message)" }

Write-Host '5b) Editor de configuração de jogos'
try {
    $tmp = Join-Path $env:TEMP 'sb-test-video.txt'
    [IO.File]::WriteAllText($tmp, "`"video.cfg`"`r`n{`r`n`t`"setting.mat_vsync`"`t`t`"1`"`r`n`t`"setting.r_low_latency`"`t`t`"0`"`r`n}`r`n", (New-Object Text.UTF8Encoding($false)))
    $ch = @(Set-ABConfigValues $tmp 'vdf' ([ordered]@{ 'setting.mat_vsync' = '0'; 'setting.r_low_latency' = '1'; 'setting.inexistente' = '5' }))
    $t = Get-Content $tmp -Raw
    if ($ch.Count -eq 2 -and $t -match '"setting.mat_vsync"\s+"0"' -and $t -match '"setting.r_low_latency"\s+"1"' -and $t -notmatch 'inexistente') { Ok 'VDF: altera só chaves existentes' } else { Bad "VDF: resultado inesperado ($($ch.Count)) $t" }
    $ini = Join-Path $env:TEMP 'sb-test.ini'
    [IO.File]::WriteAllText($ini, "[ScalabilityGroups]`r`nsg.ShadowQuality=3`r`nbUseVSync=True`r`n", (New-Object Text.UnicodeEncoding($false, $true)))
    $ch = @(Set-ABConfigValues $ini 'ini' ([ordered]@{ 'sg.ShadowQuality' = '0'; 'bUseVSync' = 'False'; 'Nada' = '1' }))
    $r = Read-ABTextFile $ini
    if ($ch.Count -eq 2 -and $r.Text -match 'sg.ShadowQuality=0' -and $r.Text -match 'bUseVSync=False' -and $r.Encoding.WebName -eq 'utf-16') { Ok 'INI: altera e preserva a codificação' } else { Bad "INI: resultado inesperado ($($ch.Count), $($r.Encoding.WebName))" }
    Remove-Item $tmp, $ini -Force -ErrorAction SilentlyContinue
} catch { Bad "Editor de configuração: $($_.Exception.Message)" }
try { $d = @(Get-ABDiskHealth); Ok "Saúde dos discos: $($d.Count) disco(s)" } catch { Write-Host "  AVISO discos: $($_.Exception.Message)" -ForegroundColor Yellow }

Write-Host '6) Driver e BIOS (informativo: o servidor de testes não tem GPU)'
try { Write-Host "  NVIDIA presente: $(Test-ABNvidiaPresent)"; Ok 'NVAPI carregada sem erros' } catch { Bad "NVAPI: $($_.Exception.Message)" }
try {
    $Global:ABInfo = Get-ABSystemInfo
    $rep = Get-ABBiosReport
    Ok "BIOS: $($rep.Vendor.Name), $(@($rep.Checks).Count) verificações"
    foreach ($c in $rep.Checks) { Write-Host "       [$($c.Status)] $($c.Title)" }
} catch { Write-Host "  AVISO BIOS: $($_.Exception.Message) $($_.ScriptStackTrace)" -ForegroundColor Yellow }

Write-Host '7) Recursos novos (2.5)'
try {
    $fc = New-Object ABFrameCounter
    $fc.Feed('Application,ProcessID,SwapChainAddress,PresentRuntime,MsBetweenPresents')
    for ($k = 0; $k -lt 200; $k++) { $fc.Feed("jogo.exe,4242,0x1,DXGI,10.0") }
    $st = $fc.Stats(4242)
    if ([math]::Abs($st[0] - 100) -lt 0.5 -and [math]::Abs($st[1] - 100) -lt 0.5) { Ok "Contador de FPS: 10 ms por quadro = $([math]::Round($st[0])) FPS" } else { Bad "Contador de FPS calculou $($st[0]) / $($st[1])" }
    if ($fc.Busiest() -eq 4242) { Ok 'Contador acha o processo que está renderizando' } else { Bad 'Busiest() não achou o jogo' }
    if ([double]::IsNaN($fc.Stats(1)[0])) { Ok 'Sem quadros = sem número' } else { Bad 'Stats de processo sem quadros deveria ser NaN' }
    # jogo (10 ms) + sobreposição da Steam no mesmo processo (33 ms): a média tem que ser só do jogo
    $fc2 = New-Object ABFrameCounter
    $fc2.Feed('Application,ProcessID,SwapChainAddress,PresentRuntime,MsBetweenPresents')
    for ($k = 0; $k -lt 300; $k++) { $fc2.Feed("jogo.exe,77,0x00AA,DXGI,10.0"); if ($k % 3 -eq 0) { $fc2.Feed("jogo.exe,77,0x00BB,DXGI,33.3") } }
    $s2 = $fc2.Stats(77)
    if ([math]::Abs($s2[0] - 100) -lt 0.5 -and [math]::Abs($s2[1] - 100) -lt 0.5) { Ok 'Contador separa a sobreposição do jogo (100 FPS, 1% low 100)' } else { Bad "Contador misturou cadeias: $($s2[0]) / $($s2[1])" }
    $null = [ABFrameCounter]::ForegroundFullscreen(); Ok 'Detecção de tela cheia carregada'
    # verificador de anti-cheat: regras com fatos simulados
    $fk = { param($tpm, $sb, $vbs, $io, $w11) [pscustomobject]@{ tpm = [pscustomobject]@{ Ok = $tpm }; sb = [pscustomobject]@{ Ok = $sb }; vbs = [pscustomobject]@{ Ok = $vbs }; iommu = [pscustomobject]@{ Ok = $io }; win = [pscustomobject]@{ Win11 = $w11 }; ownVbsOff = $false } }
    $v1 = Get-ABAntiCheatVerdict (& $fk $true $true $true $true $true)
    $v2 = Get-ABAntiCheatVerdict (& $fk $true $false $true $false $true)
    $v3 = Get-ABAntiCheatVerdict (& $fk $false $true $true $true $false)
    $s = { param($v, $id) ($v | Where-Object { $_.Id -eq $id }).Status }
    if ((& $s $v1 'faceit') -eq 'ok' -and (& $s $v1 'gc') -eq 'ok' -and (& $s $v1 'valorant') -eq 'ok') { Ok 'Anti-cheat: tudo ligado = pronto nas 3 plataformas' } else { Bad 'Anti-cheat: tudo ligado deveria dar pronto' }
    if ((& $s $v2 'faceit') -eq 'bad' -and (& $s $v2 'gc') -eq 'bad' -and (& $s $v2 'valorant') -eq 'bad') { Ok 'Anti-cheat: sem Secure Boot no Windows 11 = bloqueado nas 3' } else { Bad "Anti-cheat: sem Secure Boot deu $((& $s $v2 'faceit')) / $((& $s $v2 'gc')) / $((& $s $v2 'valorant'))" }
    if ((& $s $v3 'faceit') -eq 'bad' -and (& $s $v3 'gc') -eq 'warn' -and (& $s $v3 'valorant') -eq 'warn') { Ok 'Anti-cheat: sem TPM no Windows 10 = FACEIT bloqueia, GC e Valorant avisam' } else { Bad "Anti-cheat: sem TPM no Win10 deu $((& $s $v3 'faceit')) / $((& $s $v3 'gc')) / $((& $s $v3 'valorant'))" }
    $rf = Get-ABAntiCheatFacts
    if ($rf -and $rf.win.Build -gt 0) { Ok "Anti-cheat: leitura real ok (TPM $($rf.tpm.Ok), Secure Boot $($rf.sb.Ok), VBS $($rf.vbs.Ok), IOMMU $($rf.iommu.Ok))" } else { Bad 'Anti-cheat: leitura real falhou' }
    $fcx = Get-ABOverlayFsoConflicts
    if ($null -ne $fcx -and $null -ne $fcx.Any) { Ok "Conflito de tela cheia verificado (global: $($fcx.Global), jogos: $(@($fcx.Games).Count))" } else { Bad 'Verificação de conflito de tela cheia falhou' }
    # contagem pelo relógio do PresentMon (TimeInSeconds): 200 quadros a cada 5 ms = 200 FPS, mesmo com frametime errado na coluna
    $fc3 = New-Object ABFrameCounter
    $fc3.Feed('Application,ProcessID,SwapChainAddress,Runtime,SyncInterval,PresentFlags,Dropped,TimeInSeconds,MsBetweenPresents')
    for ($k = 0; $k -lt 400; $k++) { $fc3.Feed(("jogo.exe,88,0x1,DXGI,0,0,0,{0},5.0" -f ([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.000000}', $k * 0.005)))) }
    $s3 = $fc3.Stats(88)
    if ([math]::Abs($s3[0] - 200) -lt 1) { Ok "FPS contado pelo relógio do PresentMon: $([math]::Round($s3[0]))" } else { Bad "FPS por contagem errado: $($s3[0])" }
} catch { Bad "Contador de FPS: $($_.Exception.Message)" }
try { $h = [ABCpuSets]::IsHybrid(); Ok "CPU Sets: híbrido = $h ($([ABCpuSets]::PerformanceIds().Count) núcleos P)" } catch { Bad "CPU Sets: $($_.Exception.Message)" }
try {
    $items = @(Get-ABStartupItems)
    Ok "Inicialização: $($items.Count) programa(s) lidos"
    $fake = [pscustomobject]@{ Name = 'SoapyTeste'; Hive = 'HKCU'; Sub = 'Run'; Key = 'SoapyTeste' }
    Set-ABStartupItem $fake $false
    if (-not (Get-ABStartupState 'HKCU' 'Run' 'SoapyTeste')) { Ok 'Inicialização: desligar grava 03 (igual ao Gerenciador de Tarefas)' } else { Bad 'Inicialização: item continuou ligado' }
    Set-ABStartupItem $fake $true
    if (Get-ABStartupState 'HKCU' 'Run' 'SoapyTeste') { Ok 'Inicialização: religar volta para 02' } else { Bad 'Inicialização: item continuou desligado' }
    Remove-ABRegRaw "HKCU\$($Global:AB_StartupApproved)\Run" 'SoapyTeste'
} catch { Bad "Inicialização: $($_.Exception.Message)" }
try {
    Write-ABRegRaw 'HKCU\Software\SoapyBoostTeste' 'Bin' 'Binary' ([byte[]](2, 0, 0, 0))
    Write-ABRegRaw 'HKCU\Software\SoapyBoostTeste' 'Multi' 'MultiString' @('a', 'b')
    $bv = Get-ABReg 'HKCU\Software\SoapyBoostTeste' 'Bin'; $mv = Get-ABReg 'HKCU\Software\SoapyBoostTeste' 'Multi'
    if ($bv.Kind -eq 'Binary' -and @($bv.Value).Count -eq 4 -and $mv.Kind -eq 'MultiString' -and @($mv.Value).Count -eq 2) { Ok 'Registro: grava Binary e MultiString' } else { Bad 'Registro: Binary/MultiString gravados errado' }
    Remove-Item 'HKCU:\Software\SoapyBoostTeste' -Recurse -Force -ErrorAction SilentlyContinue
} catch { Bad "Registro Binary/MultiString: $($_.Exception.Message)" }
try { $cfg = Get-ABSessionCfg; if ($cfg.Contains('PCoresOnly') -and -not $cfg.PCoresOnly) { Ok 'Sessão: opção de núcleos P desligada por padrão' } else { Bad 'Sessão: PCoresOnly ausente' } } catch { Bad "Sessão: $($_.Exception.Message)" }
try { $o = Get-ABConfigObject; if ($o.App -eq 'SoapyBoost') { Ok 'Configuração para a conta: objeto montado' } else { Bad 'Get-ABConfigObject sem App' } } catch { Bad "Configuração: $($_.Exception.Message)" }


Write-Host '8) CS2: histórico Premier e clipes'
try {
    $txt = Get-ABCs2GsiText 'tok123' 21477
    if ($txt -match '"uri"\s+"http://127\.0\.0\.1:21477/"' -and $txt -match '"token" "tok123"' -and $txt -match '"player_match_stats"\s+"1"') { Ok 'CS2: arquivo de integração GSI' } else { Bad "CS2: texto do GSI inesperado`n$txt" }
    $me = '76561190000000001'; $other = '76561190000000002'
    $gs = {
        param([string]$mode, [string]$phase, [int]$round, [int]$ct, [int]$tt, [string]$rphase, [string]$pid2, [int]$k, [int]$a, [int]$d, [int]$rk, [string]$tok = 'tok123')
        $o = @{ auth = @{ token = $tok }; provider = @{ steamid = $me }; map = @{ mode = $mode; name = 'de_mirage'; phase = $phase; round = $round; team_ct = @{ score = $ct }; team_t = @{ score = $tt } } }
        if ($rphase) { $o.round = @{ phase = $rphase } }
        if ($pid2) { $o.player = @{ steamid = $pid2; team = 'CT'; match_stats = @{ kills = $k; assists = $a; deaths = $d; mvps = 2; score = 30 }; state = @{ round_kills = $rk } } }
        return ($o | ConvertTo-Json -Depth 6 | ConvertFrom-Json)
    }
    $live = New-ABCs2Live; $t0 = Get-Date '2026-12-16T20:00:00'; $all = New-Object System.Collections.Generic.List[object]
    $feed = { param($g, $sec) foreach ($e in (Update-ABCs2Gsi $live $g $t0.AddSeconds($sec) 'tok123' 3)) { $all.Add($e) } }
    & $feed (& $gs 'premier' 'warmup' 0 0 0 '' $me 0 0 0 0) 0
    & $feed (& $gs 'premier' 'live' 0 0 0 'freezetime' $me 0 0 0 0) 60
    & $feed (& $gs 'premier' 'live' 0 0 0 'live' $me 1 0 0 1) 80
    & $feed (& $gs 'premier' 'live' 0 0 0 'live' $me 2 0 0 2) 82
    & $feed (& $gs 'premier' 'live' 0 0 0 'live' $me 3 0 0 3) 84
    & $feed (& $gs 'premier' 'live' 0 1 0 'over' $me 3 0 0 3) 86
    & $feed (& $gs 'premier' 'live' 1 1 0 'freezetime' $me 3 0 0 0) 90
    & $feed (& $gs 'premier' 'live' 5 2 3 'live' $other 0 0 0 0) 500     # morto: GSI mostra outro jogador
    & $feed (& $gs 'premier' 'live' 21 12 9 'live' $me 21 4 15 0) 2400
    & $feed (& $gs 'premier' 'gameover' 22 13 9 'over' $me 22 5 15 1) 2500
    $types = @($all | ForEach-Object { $_.Type })
    $end = @($all | Where-Object { $_.Type -eq 'end' })[0]
    $clip = @($all | Where-Object { $_.Type -eq 'clip' })[0]
    if ($types -contains 'start' -and $types -contains 'live') { Ok 'CS2: começo da partida Premier detectado' } else { Bad "CS2: eventos $($types -join ',')" }
    if ($clip -and [int]$clip.Kills -eq 3) { Ok 'CS2: clipe automático no 3K (no fim da rodada)' } else { Bad 'CS2: clipe do 3K não disparou' }
    if ($end -and $end.Match.Result -eq 'W' -and $end.Match.My -eq 13 -and $end.Match.Their -eq 9 -and $end.Match.K -eq 22 -and $end.Match.D -eq 15 -and $end.Match.K3 -eq 1 -and $end.Match.Map -eq 'de_mirage') { Ok 'CS2: partida terminada 13x9, vitória, 22/5/15, um 3K' } else { Bad "CS2: resultado errado: $($end.Match | ConvertTo-Json -Compress)" }
    if (-not $live.Match) { Ok 'CS2: nada fica aberto depois do fim' } else { Bad 'CS2: partida continuou aberta' }
    # competitivo / FACEIT / Gamers Club (servidores da comunidade aparecem como competitive): fora
    $l2 = New-ABCs2Live; $ev2 = @(Update-ABCs2Gsi $l2 (& $gs 'competitive' 'live' 3 2 1 'live' $me 4 0 1 0) $t0 'tok123' 3)
    if (-not $l2.Match -and @($ev2 | Where-Object { $_.Type -eq 'start' }).Count -eq 0 -and $l2.LastMode -eq 'competitive') { Ok 'CS2: competitivo/FACEIT/GC não entram no histórico' } else { Bad 'CS2: partida não-Premier entrou' }
    $l3 = New-ABCs2Live; $ev3 = @(Update-ABCs2Gsi $l3 (& $gs 'premier' 'live' 3 2 1 'live' $me 4 0 1 0 'outro') $t0 'tok123' 3)
    if (-not $l3.Match -and -not $ev3.Count) { Ok 'CS2: ignora envio sem o token certo' } else { Bad 'CS2: aceitou token errado' }
    # derrota e empate
    $l4 = New-ABCs2Live
    [void](Update-ABCs2Gsi $l4 (& $gs 'premier' 'live' 5 3 2 'live' $me 4 0 1 0) $t0 'tok123' 0)
    $e4 = @(Update-ABCs2Gsi $l4 (& $gs 'premier' 'gameover' 23 11 13 'over' $me 15 2 19 0) $t0.AddMinutes(40) 'tok123' 0) | Where-Object { $_.Type -eq 'end' }
    if ($e4 -and $e4.Match.Result -eq 'L' -and $e4.Match.Minutes -eq 40) { Ok 'CS2: derrota 11x13 e duração' } else { Bad 'CS2: derrota não reconhecida' }
    # segmentos do clipe
    $csv = @('seg001.ts,10.000000,12.000000', 'seg002.ts,12.000000,14.000000', 'seg003.ts,14.000000,16.000000', 'seg000.ts,8.000000,10.000000')
    $sel = @(Select-ABClipSegments $csv 5)
    if ($sel.Count -eq 3 -and $sel[0].File -eq 'seg001.ts' -and $sel[2].File -eq 'seg003.ts') { Ok 'CS2: clipe pega os segmentos certos, em ordem' } else { Bad "CS2: segmentos $(@($sel | ForEach-Object { $_.File }) -join ',')" }
    $sm = Get-ABCs2Summary @([pscustomobject]@{ Result = 'W'; K = 20; D = 10; Fps = 300; Low = 150 }, [pscustomobject]@{ Result = 'L'; K = 10; D = 20; Fps = 200; Low = 100 }, [pscustomobject]@{ Result = 'X'; K = 1; D = 1 }) 20
    if ($sm.Count -eq 2 -and $sm.WinRate -eq 50 -and $sm.KD -eq 1 -and $sm.Fps -eq 250 -and $sm.Low -eq 125) { Ok 'CS2: resumo (vitórias, K/D, FPS)' } else { Bad "CS2: resumo $($sm | ConvertTo-Json -Compress)" }
    if ((Get-ABCs2MapName 'de_ancient') -eq 'Ancient' -and (Get-ABCs2MapName 'de_novo') -eq 'Novo') { Ok 'CS2: nomes dos mapas' } else { Bad 'CS2: nome de mapa' }
    # FPS da partida inteira acumulado pelo contador
    $fa = New-Object ABFrameCounter
    $fa.Feed('Application,ProcessID,SwapChainAddress,PresentRuntime,MsBetweenPresents')
    $fa.AccumStart(99)
    for ($k = 0; $k -lt 990; $k++) { $fa.Feed('cs2.exe,99,0x1,DXGI,4.0') }
    for ($k = 0; $k -lt 10; $k++) { $fa.Feed('cs2.exe,99,0x1,DXGI,20.0') }
    $r = $fa.AccumResult()
    if ([math]::Abs($r[0] - 1000 * 1000 / (990 * 4 + 200)) -lt 0.5 -and [math]::Abs($r[1] - 50) -lt 0.5) { Ok "CS2: FPS da partida $([math]::Round($r[0])) / 1% low $([math]::Round($r[1]))" } else { Bad "CS2: acumulado $($r[0]) / $($r[1])" }
} catch { Bad "CS2: $($_.Exception.Message) $($_.ScriptStackTrace)" }
try {
    $srv = New-Object ABGsiServer
    if ($srv.Start(21479)) {
        Invoke-WebRequest -Uri 'http://127.0.0.1:21479/' -Method Post -Body '{"provider":{"steamid":"1"}}' -ContentType 'application/json' -UseBasicParsing | Out-Null
        Start-Sleep -Milliseconds 300
        $got = $srv.Next(); $srv.Stop()
        if ($got -match 'steamid') { Ok 'CS2: servidor local recebe o envio do jogo' } else { Bad 'CS2: servidor não recebeu' }
    } else { Write-Host "  AVISO servidor GSI: $($srv.Error)" -ForegroundColor Yellow }
} catch { Write-Host "  AVISO servidor GSI: $($_.Exception.Message)" -ForegroundColor Yellow }
try { $lb = New-Object ABLoopback; Ok 'CS2: captura de som (WASAPI) compilada' } catch { Bad "CS2: ABLoopback $($_.Exception.Message)" }

Write-Host '9) Aba CS2 (monta a página de verdade)'
try {
    $xaml9 = [IO.File]::ReadAllText((Join-Path $root 'ui\MainWindow.xaml'), [Text.Encoding]::UTF8) -replace '^\s*<\?xml[^>]*\?>', ''
    $Global:Win = [Windows.Markup.XamlReader]::Parse($xaml9)
    $Global:UI = @{ PageHost = New-Object System.Windows.Controls.StackPanel }
    foreach ($m in 'UI', 'UI5', 'UI7') { . (Join-Path $root "src\$m.ps1") }
    if (-not (Get-Command New-ABComboItem -ErrorAction SilentlyContinue)) { function New-ABComboItem([string]$Text, $Tag) { $i = New-Object System.Windows.Controls.ComboBoxItem; $i.Content = $Text; $i.Tag = $Tag; return $i } }
    $Global:ABCs2Live = New-ABCs2Live
    $Global:AB_Cs2Matches = Join-Path $env:TEMP 'sb-test-premier.json'
    $clipF = Join-Path $env:TEMP 'sb-test-clip.mp4'; Set-Content $clipF 'x'
    $fakeM = @(
        [pscustomobject]@{ Id = 'a1'; Date = (Get-Date).ToString('o'); Map = 'de_mirage'; Mode = 'premier'; Result = 'W'; Team = 'CT'; My = 13; Their = 9; Rounds = 22; K = 22; A = 5; D = 15; Mvp = 4; Score = 50; K3 = 1; K4 = 1; K5 = 0; Fps = 312; Low = 141; Minutes = 41; Clips = @($clipF); Ended = '' }
        [pscustomobject]@{ Id = 'a2'; Date = (Get-Date).AddHours(-2).ToString('o'); Map = 'de_anubis'; Mode = 'premier'; Result = 'X'; Team = ''; My = 0; Their = 0; Rounds = 4; K = 2; A = 0; D = 3; Mvp = 0; Score = 5; K3 = 0; K4 = 0; K5 = 0; Fps = $null; Low = $null; Minutes = 6; Clips = @(); Ended = '' }
    )
    Write-ABJsonFile $Global:AB_Cs2Matches $fakeM
    Build-ABCs2Page
    $n = $Global:UI.PageHost.Children.Count
    if ($n -ge 8) { Ok "Aba CS2 montada ($n blocos: status, resumo, 2 partidas, clipes)" } else { Bad "Aba CS2 montou só $n blocos" }
    Remove-Item $Global:AB_Cs2Matches, $clipF -Force -ErrorAction SilentlyContinue
} catch { Bad "Aba CS2: $($_.Exception.Message) $($_.ScriptStackTrace)" }

Write-Host '10) Clipes: ffmpeg real (download, recursos e montagem do clipe)'
$ffOk = $false
try { $nm = Install-ABFfmpeg; $ffOk = [bool](Get-ABFfmpegPath); Ok "ffmpeg baixado: $nm" } catch { Write-Host "  AVISO download do ffmpeg: $($_.Exception.Message)" -ForegroundColor Yellow }
if ($ffOk) {
    try {
        $ff = Get-ABFfmpegPath
        $filters = (& $ff -hide_banner -filters 2>&1) -join "`n"
        $encs = (& $ff -hide_banner -encoders 2>&1) -join "`n"
        if ($filters -match '\bddagrab\b') { Ok 'ffmpeg tem a captura de tela do Windows (ddagrab)' } else { Bad 'ffmpeg sem ddagrab' }
        foreach ($e in 'h264_nvenc', 'h264_amf', 'h264_qsv') { if ($encs -match "\b$e\b") { Ok "ffmpeg tem $e" } else { Bad "ffmpeg sem $e" } }
        # simula a gravação contínua (vídeo + som em segmentos de 2 s) e monta um clipe dos últimos 6 s
        $d = Join-Path $env:TEMP 'sb-test-ring'; if (Test-Path $d) { Remove-Item $d -Recurse -Force }; New-Item -ItemType Directory $d | Out-Null
        $seg = '-f segment -segment_time 2 -segment_wrap 6 -segment_list buf.csv -segment_list_type csv -segment_list_size 6 -reset_timestamps 1 -segment_format mpegts seg%03d.ts'
        $p = Start-Process -FilePath $ff -ArgumentList "-hide_banner -loglevel error -nostdin -f lavfi -i testsrc=size=640x360:rate=30 -f lavfi -i sine=frequency=440:sample_rate=48000 -t 16 -map 0:v -map 1:a -c:v mpeg4 -g 30 -bsf:v dump_extra=freq=keyframe -c:a aac -b:a 128k $seg" -WorkingDirectory $d -WindowStyle Hidden -PassThru -Wait
        $sel = @(Select-ABClipSegments @(Get-Content (Join-Path $d 'buf.csv')) 6)
        if ($p.ExitCode -eq 0 -and $sel.Count -ge 3) { Ok "Gravação em segmentos: $($sel.Count) segmentos para 6 s" } else { Bad "Segmentos: saída $($p.ExitCode), $($sel.Count) selecionados" }
        Set-Content -Path (Join-Path $d 'list.txt') -Value ($sel | ForEach-Object { "file '$($_.File)'" }) -Encoding ASCII
        $out = Join-Path $d 'clipe.mp4'
        $p2 = Start-Process -FilePath $ff -ArgumentList "-hide_banner -loglevel error -nostdin -y -f concat -safe 0 -i list.txt -c copy -movflags +faststart `"$out`"" -WorkingDirectory $d -WindowStyle Hidden -PassThru -Wait
        $probe = Join-Path (Split-Path $ff) 'ffprobe.exe'
        $dur = 0; if (Test-Path $probe) { $dtxt = ((& $probe -v error -show_entries format=duration -of csv=p=0 $out) | Out-String); $mm = [regex]::Match($dtxt, '\d+(\.\d+)?'); if ($mm.Success) { $dur = [double]::Parse($mm.Value, [Globalization.CultureInfo]::InvariantCulture) } }
        $streams = (& $probe -v error -show_entries stream=codec_type -of csv=p=0 $out) -join ','
        if ($p2.ExitCode -eq 0 -and $dur -ge 5 -and $dur -le 9 -and $streams -match 'video' -and $streams -match 'audio') { Ok "Clipe montado: $([math]::Round($dur, 1)) s com vídeo e som" } else { Bad "Clipe: saída $($p2.ExitCode), duração $dur, faixas $streams" }
        Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue
    } catch { Bad "Clipes: $($_.Exception.Message) $($_.ScriptStackTrace)" }
}

if ($fail) { Write-Host "`n$fail falha(s)." -ForegroundColor Red; exit 1 }
Write-Host "`nTudo certo." -ForegroundColor Green
