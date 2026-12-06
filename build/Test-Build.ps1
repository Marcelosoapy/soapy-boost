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
    foreach ($m in 'Config', 'Core', 'Hardware', 'Cleaner', 'Tweaks', 'Amd', 'Games', 'Bench', 'Sensors', 'Profiles', 'Drivers', 'Bios', 'GameProfiles', 'Network', 'Focus', 'Health', 'Background', 'Licensing', 'Updater') {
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

if ($fail) { Write-Host "`n$fail falha(s)." -ForegroundColor Red; exit 1 }
Write-Host "`nTudo certo." -ForegroundColor Green
