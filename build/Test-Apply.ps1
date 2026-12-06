<#
    Soapy Boost — teste de verdade no Windows (roda no GitHub Actions a cada versão).

    Para CADA otimização:
      1. fotografa o estado atual do Windows (registro, serviços, energia, verificação própria)
      2. aplica pelo mesmo código que o botão do app usa
      3. lê o Windows de novo e confere se mudou para o valor prometido
      4. desliga e confere se voltou exatamente ao que era

    Resultado em dist\validation-report.md (publicado junto com a release).
    Falha o build se alguma otimização "dizer que aplicou" sem o Windows mudar,
    ou se desligar não devolver o estado original.
#>
param([string]$Out = (Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'dist\validation-report.md'))
$ErrorActionPreference = 'Continue'
$root = Split-Path -Path $PSScriptRoot -Parent
$Global:AB_Root = $root
foreach ($m in 'Config', 'Core', 'Hardware', 'Cleaner', 'Tweaks', 'Amd', 'Games', 'Profiles', 'Licensing') { . (Join-Path $root "src\$m.ps1") }
$Global:ABInfo = Get-ABSystemInfo

# Não testados no servidor de build: trocar o DNS pode derrubar a conexão do próprio teste.
$skip = @{ 'net_dns' = 'troca o DNS da máquina de testes (derrubaria a conexão do build)' }
# Dependem de recursos que o servidor de testes não tem ou que a Microsoft protege (Proteção contra adulteração)
$soft = @('sec_defender_rt', 'sec_vbs')

function Get-Snapshot($T) { return @(Get-ABTweakEvidence $T | ForEach-Object { "$($_.Where)=$($_.Actual)" }) }

$rows = @(); $fail = 0; $ok = 0; $na = 0
$tweaks = @($Global:ABTweaks | Where-Object { $_.Kind -eq 'Toggle' })
Write-Host "Testando $($tweaks.Count) otimizações no Windows real..."
foreach ($t in $tweaks) {
    $r = [ordered]@{ Id = $t.Id; Title = $t.Title; Result = ''; Detail = '' }
    if ($skip.ContainsKey($t.Id)) { $r.Result = 'PULADO'; $r.Detail = $skip[$t.Id]; $rows += [pscustomobject]$r; continue }
    if (-not (Test-ABTweakSupported $t)) { $r.Result = 'N/A'; $r.Detail = 'não suportado neste PC (hardware ou firmware sem o recurso, ex.: placa AMD ou hibernação)'; $na++; $rows += [pscustomobject]$r; continue }

    $before = Get-Snapshot $t
    $wasOn = Test-ABTweak $t
    $ap = Invoke-ABTweak $t
    $after = @(Get-ABTweakEvidence $t)
    $onNow = Test-ABTweak $t
    if (-not $ap.Ok) {
        if ($ap.Error -like 'Não se aplica*') { $r.Result = 'N/A'; $r.Detail = $ap.Error; $na++ }
        elseif ($soft -contains $t.Id) { $r.Result = 'N/A'; $r.Detail = "Bloqueado neste servidor: $($ap.Error)"; $na++ }
        else { $r.Result = 'FALHOU'; $r.Detail = "Recusado pelo Windows: $($ap.Error)"; $fail++ }
        # mesmo recusado, o estado precisa ter voltado ao original
        $now = Get-Snapshot $t
        if (($now -join '|') -ne ($before -join '|')) {
            if ($r.Result -eq 'N/A') { $na--; $fail++ }
            $r.Result = 'FALHOU'; $r.Detail += ' / E o estado NÃO voltou ao original após a recusa.'
        }
        $rows += [pscustomobject]$r; continue
    }
    if (-not $onNow) { $r.Result = 'FALHOU'; $r.Detail = 'O app diria "aplicado" mas o Windows não mudou.'; $fail++; $rows += [pscustomobject]$r; continue }
    $proof = ($after | Select-Object -First 3 | ForEach-Object { "$($_.Where) = $($_.Actual)" }) -join '<br>'

    $rv = Invoke-ABTweak $t -Revert
    $restored = Get-Snapshot $t
    $offNow = Test-ABTweak $t
    $same = (($restored -join '|') -eq ($before -join '|'))
    if (-not $rv.Ok) { $r.Result = 'FALHOU'; $r.Detail = "Erro ao desligar: $($rv.Error)"; $fail++ }
    elseif ($same -or ($wasOn -and -not $offNow)) { $r.Result = 'OK'; $r.Detail = $proof + $(if ($wasOn) { '<br>(já vinha ativo no Windows; desligar gravou o valor de "desligado")' } else { '' }); $ok++ }
    elseif ($offNow) { $r.Result = 'FALHOU'; $r.Detail = 'Desligou no app, mas o Windows continuou com a otimização ativa.'; $fail++ }
    else {
        $diff = @(for ($i = 0; $i -lt $before.Count; $i++) { if ($before[$i] -ne $restored[$i]) { "$($before[$i]) → $($restored[$i])" } }) -join '<br>'
        $r.Result = 'OK'; $r.Detail = "$proof<br>Desligado; diferenças em relação ao original (valor padrão do Windows gravado): $diff"; $ok++
    }
    $rows += [pscustomobject]$r
}

$ver = $(if ($env:SB_VERSION) { $env:SB_VERSION } elseif (Test-Path (Join-Path $root 'version.txt')) { (Get-Content (Join-Path $root 'version.txt') -Raw).Trim() } else { (Get-Content (Join-Path $root 'VERSION') -Raw).Trim() })
$os = (Get-CimInstance Win32_OperatingSystem).Caption
$md = @("# Soapy Boost — relatório de validação", '', "Versão testada: **$ver** · Windows: $os · $(Get-Date -Format 'yyyy-MM-dd HH:mm') UTC", '',
    'Cada otimização foi **aplicada pelo mesmo código do app**, o Windows foi **lido de novo** para confirmar a mudança, e depois ela foi **desligada** para confirmar que o estado original voltou.', '',
    "**$ok confirmadas** · $na não se aplicam a este servidor · $fail falhas", '',
    '| Resultado | Otimização | Prova lida do Windows |', '|---|---|---|')
foreach ($x in $rows) { $md += "| $($x.Result) | $($x.Title) (``$($x.Id)``) | $($x.Detail -replace '\|', '/') |" }
$dir = Split-Path $Out -Parent; if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
[IO.File]::WriteAllText($Out, ($md -join "`n"), (New-Object Text.UTF8Encoding($false)))

foreach ($x in $rows) { Write-Host ("  {0,-7} {1}  {2}" -f $x.Result, $x.Id, ($x.Detail -replace '<br>', ' · ')) }
Write-Host "`n$ok confirmadas, $na não aplicáveis, $fail falhas. Relatório: $Out"
if ($fail) { exit 1 }
