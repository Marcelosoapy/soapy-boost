# =====================================================================
#  Soapy Boost — iniciar com o Windows e rodar em segundo plano
#  • Tarefa agendada "ao fazer logon" com privilégio máximo: abre sem pedir
#    permissão de administrador (UAC) a cada vez que o PC liga.
#  • Fica perto do relógio; fechar a janela só esconde.
#  • Vigia: a cada 30 min confere se o Windows desfez alguma otimização
#    (atualizações do Windows costumam fazer isso) e reaplica.
# =====================================================================

$Global:AB_AutostartTask = 'SoapyBoost - Iniciar com o Windows'

function Get-ABPref([string]$Name, $Default) {
    $v = Get-ABState "PREF|$Name"
    if ($null -eq $v) { return $Default }
    return $v
}
function Set-ABPref([string]$Name, $Value) { Set-ABState "PREF|$Name" $Value }

function Test-ABAutostart { return [bool](Get-ScheduledTask -TaskName $Global:AB_AutostartTask -ErrorAction SilentlyContinue) }

function Install-ABAutostart {
    $exe = Join-Path $Global:AB_Root 'Soapy Boost.exe'
    if (Test-Path $exe) { $act = New-ScheduledTaskAction -Execute $exe -Argument '-Tray' -WorkingDirectory $Global:AB_Root }
    else {
        $ps1 = Join-Path $Global:AB_Root 'SoapyBoost.ps1'
        $act = New-ScheduledTaskAction -Execute "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$ps1`" -Tray" -WorkingDirectory $Global:AB_Root
    }
    $user = "$env:USERDOMAIN\$env:USERNAME"
    $trg = New-ScheduledTaskTrigger -AtLogOn -User $user
    $trg.Delay = 'PT20S'   # espera o Windows terminar de carregar
    $pri = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -StartWhenAvailable
    Register-ScheduledTask -TaskName $Global:AB_AutostartTask -Action $act -Trigger $trg -Principal $pri -Settings $set -Description 'Abre o Soapy Boost em segundo plano ao entrar no Windows.' -Force | Out-Null
    Set-ABPref 'Autostart' $true
    Write-ABLog 'Início com o Windows ativado.'
}

function Uninstall-ABAutostart {
    Unregister-ScheduledTask -TaskName $Global:AB_AutostartTask -Confirm:$false -ErrorAction SilentlyContinue
    Set-ABPref 'Autostart' $false
    Write-ABLog 'Início com o Windows desativado.'
}

# Atualiza o caminho da tarefa se a pasta do app mudou
function Sync-ABAutostart {
    if (-not (Test-ABAutostart)) { return }
    try {
        $t = Get-ScheduledTask -TaskName $Global:AB_AutostartTask
        $cur = [string]$t.Actions[0].Execute
        if ($cur -notlike "$($Global:AB_Root)*" -and $cur -notlike '*powershell.exe') { Install-ABAutostart }
    } catch {}
}

# ---------------------------------------------------------------------
#  Vigia de otimizações desfeitas pelo Windows
# ---------------------------------------------------------------------
function Invoke-ABDriftCheck([switch]$Manual) {
    $drift = @(Get-ABDriftedTweaks)
    $Global:ABLastDriftCheck = Get-Date
    if (-not $drift.Count) { if ($Manual) { Show-ABToast '✔  Todas as otimizações aplicadas continuam ativas no Windows.' 'ok' }; return @() }
    $names = ($drift | ForEach-Object { $_.Title }) -join ', '
    Write-ABLog "Vigia: o Windows desfez $($drift.Count) otimização(ões): $names" 'AVISO'
    if ((Get-ABPref 'AutoReapply' $true) -and (Test-ABPro)) {
        $ok = 0
        foreach ($t in $drift) { if ((Invoke-ABTweak $t).Ok) { $ok++ } }
        Show-ABTrayTip 'Otimizações restauradas' "O Windows tinha desfeito $($drift.Count) ajuste(s); $ok reaplicado(s) e confirmado(s)."
        Write-ABLog "Vigia: $ok de $($drift.Count) reaplicadas."
    } else {
        Show-ABTrayTip 'O Windows desfez otimizações' "$($drift.Count) ajuste(s) voltaram ao padrão ($names). Abra a aba Verificação para reaplicar."
    }
    if ($Global:ABCurrentPage -eq 'verify') { Show-ABPage 'verify' }
    return $drift
}

function Initialize-ABBackground {
    # primeira abertura: liga o início com o Windows (pode ser desligado em Minha conta)
    if ($null -eq (Get-ABState 'PREF|Autostart')) {
        try { Install-ABAutostart; $Global:ABAutostartJustEnabled = $true } catch { Write-ABLog "Não foi possível ativar o início com o Windows: $($_.Exception.Message)" 'AVISO'; Set-ABPref 'Autostart' $false }
    } else { Sync-ABAutostart }

    $Global:ABDriftTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABDriftTimer.Interval = [TimeSpan]::FromMinutes(30)
    $Global:ABDriftTimer.Add_Tick({ try { [void](Invoke-ABDriftCheck) } catch {} })
    $Global:ABDriftTimer.Start()
    $Global:ABDriftFirst = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABDriftFirst.Interval = [TimeSpan]::FromMinutes(2)
    $Global:ABDriftFirst.Add_Tick({ $Global:ABDriftFirst.Stop(); try { [void](Invoke-ABDriftCheck) } catch {} })
    $Global:ABDriftFirst.Start()

    # fechar a janela = continuar rodando perto do relógio
    $Global:Win.Add_Closing({
        param($s, $e)
        if (-not $Global:ABQuitting -and $Global:ABTray -and (Get-ABPref 'MinToTray' $true)) {
            $e.Cancel = $true
            $Global:Win.Hide()
            if (-not $Global:ABTrayHintShown) {
                $Global:ABTrayHintShown = $true
                Show-ABTrayTip 'O Soapy Boost continua ativo' 'Ele segue vigiando suas otimizações perto do relógio. Clique com o botão direito no ícone para sair.'
            }
        }
    })
}

function Exit-ABApp {
    $Global:ABQuitting = $true
    $Global:Win.Close()
}
