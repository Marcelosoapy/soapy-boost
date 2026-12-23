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
    foreach ($m in 'Config', 'Core', 'Hardware', 'Cleaner', 'Tweaks', 'Amd', 'Games', 'Bench', 'Sensors', 'Stress', 'Profiles', 'Drivers', 'Bios', 'GameProfiles', 'Network', 'Focus', 'Health', 'Background', 'Licensing', 'Updater', 'Overlay', 'AntiCheat') {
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

Write-Host '7) Teste de estresse (curto, no servidor de testes)'
try {
    [ABStress]::Start($true, $true, $true, $true, 256, (Join-Path $env:TEMP 'sb-test-stress.tmp'), 64, $true)
    Start-Sleep -Seconds 15
    $c = [ABStress]::CpuMflop; $rb = [ABStress]::RamBytes; $re = [ABStress]::RamErrors; $sb = [ABStress]::SsdBytes; $g = [ABStress]::GpuMflop
    $ge = [ABStress]::GpuError; $se = [ABStress]::SsdError; $me = [ABStress]::RamError; $ga = [ABStress]::GpuActive
    [ABStress]::Stop()
    if ($c -gt 0) { Ok "CPU: $c MFLOP em $([ABStress]::CpuThreads) threads" } else { Bad 'CPU: nenhuma conta feita' }
    if ($me) { Bad "RAM: $me" } elseif ($rb -gt 0 -and $re -eq 0) { Ok "RAM: $([math]::Round($rb / 1MB)) MB gravados/conferidos sem erro ($([ABStress]::RamPasses) passada(s))" } else { Bad "RAM: bytes=$rb erros=$re" }
    if ($se) { Bad "SSD: $se" } elseif ($sb -gt 64MB) { Ok "SSD: $([math]::Round($sb / 1MB)) MB lidos/gravados sem cache" } else { Bad "SSD: só $sb bytes" }
    if (Test-Path (Join-Path $env:TEMP 'sb-test-stress.tmp')) { Bad 'SSD: arquivo temporário ficou no disco' } else { Ok 'SSD: arquivo temporário apagado sozinho' }
    if ($ge) { Bad "GPU (WARP): $ge" } elseif ($g -gt 0) { Ok "GPU (WARP): $g MFLOP pelo Direct3D 11" } else { Bad "GPU (WARP): sem trabalho concluído (ativa=$ga)" }
    if ([ABStress]::Running) { Bad 'continuou rodando depois de parar' } else { Ok 'parou corretamente' }
    $o = @(Get-ABStressVerdict ([pscustomobject]@{ Kind = 'done'; Reason = $null; Seconds = 600; Cpu = $true; Ram = $true; Ssd = $true; Gpu = $true; RamErrors = 3; RamPasses = 2; RamGB = 8; RamError = $null; SsdError = $null; GpuError = $null; GpuName = 'X'
        Stat = @{ CpuLimit = @{ Min = 0; Max = 22; Sum = 100; N = 10 }; CpuClock = @{ Min = 3000; Max = 4500; Sum = 40000; N = 10 }; GpuTemp = @{ Min = 60; Max = 88; Sum = 800; N = 10 } } }))
    if (($o -join ' ') -match 'ERROS' -and ($o -join ' ') -match '22%') { Ok 'Veredito do teste de estresse' } else { Bad "Veredito inesperado: $($o -join ' | ')" }
} catch { Bad "Teste de estresse: $($_.Exception.Message) $($_.ScriptStackTrace)" }

if ($fail) { Write-Host "`n$fail falha(s)." -ForegroundColor Red; exit 1 }
Write-Host "`nTudo certo." -ForegroundColor Green
