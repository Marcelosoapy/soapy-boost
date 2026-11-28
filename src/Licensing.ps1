# =====================================================================
#  Soapy Boost — Licença e planos (Grátis × Pro)
#
#  Código de ativação = "SB1.<dados>.<assinatura>" assinado com RSA-2048/SHA-256.
#  O app só tem a chave PÚBLICA (Config.ps1): consegue conferir, nunca criar códigos.
#  Os códigos são emitidos pelo dono do produto (kit privado) e, depois,
#  pelo servidor de licenças ligado à plataforma de pagamento.
# =====================================================================

$Global:AB_LicenseFile = Join-Path $Global:AB_Data 'license.txt'

# As 10 otimizações do plano Grátis (escolhidas por gerar efeito perceptível)
$Global:ABFreeTweaks = @(
    'in_mouse_accel', 'cpu_power_plan', 'gpu_gamedvr', 'gpu_gamemode', 'gpu_hags',
    'gpu_windowed', 'cpu_priority', 'in_sticky', 'net_do', 'win_ai'
)
# Limpezas liberadas no Grátis
$Global:ABFreeCleaners = @('clean_temp', 'clean_recycle', 'net_flushdns')
$Global:ABFreeSessionTrials = 3
$Global:ABFreeBenchKeep = 3

$Global:ABPlanNames = @{
    monthly = 'Pro Mensal'; annual = 'Pro Anual'; lifetime = 'Pro Vitalício'; founder = 'Fundador'
}

# ---------------------------------------------------------------------
#  Identidade do PC (sem dados pessoais: só um resumo do hardware/Windows)
# ---------------------------------------------------------------------
function Get-ABMachineId {
    $guid = Get-ABReg 'HKLM\SOFTWARE\Microsoft\Cryptography' 'MachineGuid'
    $board = ''
    try { $board = [string](Get-CimInstance Win32_BaseBoard -ErrorAction Stop).SerialNumber } catch {}
    $raw = "soapy|$(if ($guid) { $guid.Value })|$board"
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $hex = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($raw)) | ForEach-Object { $_.ToString('X2') })
    return ($hex.Substring(0, 4) + '-' + $hex.Substring(4, 4) + '-' + $hex.Substring(8, 4) + '-' + $hex.Substring(12, 4))
}

function ConvertFrom-ABB64Url([string]$s) {
    $s = $s.Replace('-', '+').Replace('_', '/')
    switch ($s.Length % 4) { 2 { $s += '==' } 3 { $s += '=' } }
    return [Convert]::FromBase64String($s)
}

function Test-ABSignature([byte[]]$Data, [byte[]]$Sig) {
    $k = $Global:AB_Config.LicenseKey
    $rsa = New-Object System.Security.Cryptography.RSACng
    $rsa.FromXmlString("<RSAKeyValue><Modulus>$($k.Modulus)</Modulus><Exponent>$($k.Exponent)</Exponent></RSAKeyValue>")
    try {
        return $rsa.VerifyData($Data, $Sig, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    } finally { $rsa.Dispose() }
}

# Confere um código e devolve o resultado (não grava nada)
function Read-ABLicenseToken([string]$Token) {
    $r = [pscustomobject]@{ Valid = $false; Plan = ''; PlanName = 'Grátis'; Email = ''; Exp = $null; Machine = ''; Reason = ''; Token = $Token }
    $t = ([string]$Token).Trim() -replace '\s', ''
    if (-not $t) { $r.Reason = 'Nenhum código informado.'; return $r }
    $parts = $t.Split('.')
    if ($parts.Count -ne 3 -or $parts[0] -ne 'SB1') { $r.Reason = 'Código em formato inválido.'; return $r }
    try {
        $data = ConvertFrom-ABB64Url $parts[1]
        $sig = ConvertFrom-ABB64Url $parts[2]
        if (-not (Test-ABSignature $data $sig)) { $r.Reason = 'Assinatura inválida: este código não foi emitido pelo Soapy Boost.'; return $r }
        $p = [Text.Encoding]::UTF8.GetString($data) | ConvertFrom-Json
    } catch { $r.Reason = 'Não foi possível ler o código.'; return $r }
    $r.Plan = [string]$p.plan; $r.Email = [string]$p.email; $r.Machine = [string]$p.mid
    $r.PlanName = $(if ($Global:ABPlanNames.ContainsKey($r.Plan)) { $Global:ABPlanNames[$r.Plan] } else { 'Pro' })
    if ($p.exp) {
        try { $r.Exp = [datetime]::ParseExact([string]$p.exp, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } catch {}
    }
    if ($r.Machine -and $r.Machine -ne '*' -and $r.Machine -ne (Get-ABMachineId)) { $r.Reason = 'Este código pertence a outro PC.'; return $r }
    if ($r.Exp -and $r.Exp.AddDays(1) -lt (Get-Date)) { $r.Reason = "Licença expirada em $($r.Exp.ToString('dd/MM/yyyy'))."; return $r }
    $r.Valid = $true
    return $r
}

function Update-ABLicense {
    $tok = ''
    if (Test-Path $Global:AB_LicenseFile) { $tok = (Get-Content -Path $Global:AB_LicenseFile -Raw -ErrorAction SilentlyContinue) }
    $Global:ABLicense = Read-ABLicenseToken $tok
    if (-not $tok) { $Global:ABLicense.Reason = '' }
    return $Global:ABLicense
}

function Set-ABLicenseToken([string]$Token) {
    $r = Read-ABLicenseToken $Token
    if ($r.Valid) {
        Set-Content -Path $Global:AB_LicenseFile -Value $r.Token.Trim() -Encoding ASCII
        $Global:ABLicense = $r
        Write-ABLog "Licença ativada: $($r.PlanName) ($($r.Email))"
    }
    return $r
}

function Remove-ABLicense {
    Remove-Item -Path $Global:AB_LicenseFile -Force -ErrorAction SilentlyContinue
    Update-ABLicense | Out-Null
    Write-ABLog 'Licença removida deste PC.'
}

function Test-ABPro { return [bool]($Global:ABLicense -and $Global:ABLicense.Valid) }

# O que cada plano pode usar
function Test-ABAllowed([string]$Kind, [string]$Id) {
    if (Test-ABPro) { return $true }
    switch ($Kind) {
        'tweak'   { return ($Global:ABFreeTweaks -contains $Id) }
        'cleaner' { return ($Global:ABFreeCleaners -contains $Id) }
        default   { return $false }
    }
}

function Get-ABSessionTrialsLeft {
    if (Test-ABPro) { return 999 }
    $used = [int](Get-ABState 'SESSION_TRIALS')
    return [math]::Max(0, $Global:ABFreeSessionTrials - $used)
}
function Add-ABSessionTrial { Set-ABState 'SESSION_TRIALS' ([int](Get-ABState 'SESSION_TRIALS') + 1) }

Update-ABLicense | Out-Null
