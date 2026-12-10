# =====================================================================
#  Soapy Boost — Atualização automática
#  A cada commit na branch main, o GitHub Actions publica uma release com
#  SoapyBoost.zip + latest.json. O app confere o latest.json, avisa o cliente,
#  baixa, confere o SHA-256 e aplica sem reinstalar.
# =====================================================================

$Global:AB_UpdateDir = Join-Path $Global:AB_Data 'update'

function Get-ABAppVersion {
    $f = Join-Path $Global:AB_Root 'version.txt'
    if (Test-Path $f) { $v = (Get-Content -Path $f -Raw).Trim(); if ($v) { return $v } }
    return $Global:AB_Version
}

function ConvertTo-ABVersion([string]$s) {
    $v = $null
    if ([version]::TryParse(($s -replace '[^\d\.]', ''), [ref]$v)) { return $v }
    return [version]'0.0.0'
}

# Consulta o latest.json publicado (roda em segundo plano)
function Read-ABManifest([string]$Url) {
    $raw = Invoke-WebRequest -Uri $Url -Headers @{ 'User-Agent' = 'SoapyBoost' } -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop
    $txt = $(if ($raw.Content -is [byte[]]) { [Text.Encoding]::UTF8.GetString($raw.Content) } else { [string]$raw.Content })
    return ($txt.TrimStart([char]0xFEFF) | ConvertFrom-Json)
}

function Test-ABBetaMachine {
    $ids = @($Global:AB_Config.BetaMachines)
    if (-not $ids.Count) { return $false }
    try { return ($ids -contains (Get-ABMachineId)) } catch { return $false }
}

function Get-ABLatestRelease {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $j = Read-ABManifest $Global:AB_Config.UpdateUrl
    # PCs de teste: usa a versão de teste quando ela for mais nova que a oficial
    if ($Global:AB_Config.BetaUrl -and (Get-Command Get-ABMachineId -ErrorAction SilentlyContinue) -and (Test-ABBetaMachine)) {
        try {
            $b = Read-ABManifest $Global:AB_Config.BetaUrl
            if ((ConvertTo-ABVersion ([string]$b.version)) -gt (ConvertTo-ABVersion ([string]$j.version))) { $j = $b }
        } catch {}
    }
    $cur = Get-ABAppVersion
    return [pscustomobject]@{
        Current = $cur; Latest = [string]$j.version; Url = [string]$j.url; Sha256 = [string]$j.sha256
        Notes = [string]$j.notes; Date = [string]$j.date
        Newer = ((ConvertTo-ABVersion ([string]$j.version)) -gt (ConvertTo-ABVersion $cur))
    }
}

# Baixa, confere e prepara a atualização (roda em segundo plano)
function Save-ABUpdate($Info) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if (Test-Path $Global:AB_UpdateDir) { Remove-Item -Path $Global:AB_UpdateDir -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $Global:AB_UpdateDir -Force | Out-Null
    $zip = Join-Path $Global:AB_UpdateDir 'SoapyBoost.zip'
    Invoke-WebRequest -Uri $Info.Url -OutFile $zip -UseBasicParsing -TimeoutSec 300 -ErrorAction Stop
    $hash = (Get-FileHash -Path $zip -Algorithm SHA256).Hash
    if ($Info.Sha256 -and $hash -ne $Info.Sha256.ToUpperInvariant()) {
        Remove-Item $zip -Force -ErrorAction SilentlyContinue
        throw 'O arquivo baixado não confere com a assinatura (SHA-256). Atualização cancelada por segurança.'
    }
    $stage = Join-Path $Global:AB_UpdateDir 'staged'
    Expand-Archive -Path $zip -DestinationPath $stage -Force
    $src = $stage
    $inner = @(Get-ChildItem -Path $stage -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'SoapyBoost.ps1') })
    if ($inner.Count) { $src = $inner[0].FullName }
    if (-not (Test-Path (Join-Path $src 'SoapyBoost.ps1'))) { throw 'Pacote de atualização incompleto.' }
    $pending = @{ Version = $Info.Latest; Source = $src; Target = $Global:AB_Root }
    ConvertTo-Json -InputObject $pending | Set-Content -Path (Join-Path $Global:AB_UpdateDir 'pending.json') -Encoding UTF8
    Write-ABLog "Atualização $($Info.Latest) baixada e conferida."
    return 'OK'
}

# Fecha o app e aplica a atualização com um script separado
function Start-ABApplyUpdate {
    $script = Join-Path $Global:AB_Root 'src\Apply-Update.ps1'
    $tmp = Join-Path $env:TEMP 'SoapyBoost-Apply-Update.ps1'
    Copy-Item -Path $script -Destination $tmp -Force
    $argLine = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$tmp`" -WaitPid $PID -Pending `"$(Join-Path $Global:AB_UpdateDir 'pending.json')`""
    Start-Process -FilePath "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $argLine -WindowStyle Hidden
}

# ---------------------------------------------------------------------
#  Licença: pede ao servidor um código renovado (assinaturas Mensal/Anual)
# ---------------------------------------------------------------------
# Configuração na conta: guarda / baixa o mesmo conteúdo do "Exportar configuração"
function Invoke-ABCloudConfig([string]$Token, [string]$Action, $Settings) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $o = @{ action = $Action; token = $Token.Trim() }
    if ($Action -eq 'settings_put') { $o.settings = $Settings; $o.computer = $env:COMPUTERNAME }
    $body = ConvertTo-Json -InputObject $o -Depth 10 -Compress
    $hdr = @{ apikey = $Global:AB_Config.LicenseApiKey }
    try {
        return Invoke-RestMethod -Uri $Global:AB_Config.LicenseApi -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json; charset=utf-8' -Headers $hdr -UseBasicParsing -TimeoutSec 25 -ErrorAction Stop
    } catch {
        $msg = $_.Exception.Message
        try { $j = $_.ErrorDetails.Message | ConvertFrom-Json; if ($j.error) { $msg = $j.error } } catch {}
        throw $msg
    }
}

function Get-ABLicenseRefresh([string]$Token) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $body = @{ action = 'refresh'; token = $Token.Trim() } | ConvertTo-Json -Compress
    $hdr = @{ apikey = $Global:AB_Config.LicenseApiKey }
    $r = Invoke-RestMethod -Uri $Global:AB_Config.LicenseApi -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($body)) -ContentType 'application/json; charset=utf-8' -Headers $hdr -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop
    return $r
}
