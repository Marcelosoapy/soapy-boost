<#
    Soapy Boost — manutenção semanal (roda pela tarefa agendada, sem janela).
    Limpa temporários, relatórios de erro e cache da Otimização de Entrega e faz TRIM nos SSDs.
    Só roda com licença Pro ativa.
#>
$ErrorActionPreference = 'Continue'
$Global:AB_Root = Split-Path -Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'Config.ps1')
. (Join-Path $PSScriptRoot 'Core.ps1')
. (Join-Path $PSScriptRoot 'Hardware.ps1')
. (Join-Path $PSScriptRoot 'Cleaner.ps1')
. (Join-Path $PSScriptRoot 'Licensing.ps1')

if (-not (Test-ABPro)) { Write-ABLog 'Manutenção semanal ignorada: requer plano Pro.' 'AVISO'; exit 0 }
foreach ($id in 'clean_temp', 'clean_wer', 'clean_do', 'sto_trim') {
    $c = Get-ABCleaner $id
    if (-not $c) { continue }
    try { $r = @(& $c.Run) -join ' '; Write-ABLog "Manutenção semanal — $($c.Title): $r" }
    catch { Write-ABLog "Manutenção semanal — $($c.Title): $($_.Exception.Message)" 'ERRO' }
}
Set-ABState 'MAINT_LAST' (Get-Date).ToString('s')
