# =====================================================================
#  Soapy Boost — Monitor de Sessão em segundo plano
#  Iniciado pelo Agendador de Tarefas no logon. Detecta jogos com
#  "Sessão de jogo" ligada, aplica a sessão e desfaz tudo quando o jogo fecha.
# =====================================================================
$Global:AB_Root = Split-Path -Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'Config.ps1')
. (Join-Path $PSScriptRoot 'Core.ps1')
. (Join-Path $PSScriptRoot 'Licensing.ps1')
. (Join-Path $PSScriptRoot 'Cleaner.ps1')
. (Join-Path $PSScriptRoot 'Games.ps1')

$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Global\SoapyBoostWatcher', [ref]$created)
if (-not $created) { exit }

Write-ABLog 'Monitor de sessão em segundo plano iniciado.'
while ($true) {
    try {
        $a = Get-ABSessionAction
        if ($a -is [hashtable]) { [void](Start-ABGameSession $a.Proc $a.Pid $a.Name) }
        elseif ($a -eq 'stop') { [void](Stop-ABGameSession) }
    } catch { Write-ABLog "Monitor de sessão: $($_.Exception.Message)" 'ERRO' }
    Start-Sleep -Seconds 4
}
