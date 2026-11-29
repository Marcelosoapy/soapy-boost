# =====================================================================
#  Soapy Boost — Saúde do PC
#  Driver desatualizado, saúde dos discos (SMART), histórico de temperatura
#  e manutenção automática semanal.
# =====================================================================

$Global:AB_TempFile = Join-Path $Global:AB_Data 'temps.json'
$Global:AB_MaintTask = 'SoapyBoost - Manutencao semanal'

$Global:ABDriverLinks = @{
    NVIDIA = 'https://www.nvidia.com/pt-br/drivers/'
    AMD    = 'https://www.amd.com/pt/support/download/drivers.html'
    Intel  = 'https://www.intel.com.br/content/www/br/pt/support/detect.html'
}

# ---------------------------------------------------------------------
#  Drivers
# ---------------------------------------------------------------------
function Get-ABDriverReport {
    $i = $Global:ABInfo
    if (-not $i) { $i = Get-ABSystemInfo; $Global:ABInfo = $i }
    $out = @()
    foreach ($g in @($i.GPUs)) {
        $age = $null
        if ($g.DriverDate) { try { $age = [int]((Get-Date) - [datetime]$g.DriverDate).TotalDays } catch {} }
        $st = $(if ($null -eq $age) { 'info' } elseif ($age -gt 120) { 'warn' } else { 'ok' })
        $txt = $(if ($null -eq $age) { "Versão $($g.Driver)." } elseif ($age -gt 120) { "Driver de $([int]($age / 30)) meses atrás (versão $($g.Driver)). Drivers novos trazem otimizações para jogos recentes e correções de travamentos." } else { "Driver recente (versão $($g.Driver), de $([int]$age) dias atrás)." })
        $link = $Global:ABDriverLinks[[string]$g.Vendor]
        $out += [pscustomobject]@{ Title = "Placa de vídeo: $($g.Name)"; Status = $st; Text = $txt; Link = $link }
    }
    $cv = [string]$i.CPU.Vendor
    $chip = $(if ($cv -eq 'AMD') { @{ T = 'Chipset AMD'; X = 'Instale o "AMD Chipset Software" mais recente para a sua placa-mãe: melhora o gerenciamento de energia e o agendamento de núcleos em Ryzen (principalmente X3D e modelos com 2 CCDs).'; L = 'https://www.amd.com/pt/support/download/drivers.html' } } elseif ($cv -eq 'Intel') { @{ T = 'Chipset Intel'; X = 'O "Intel Driver & Support Assistant" encontra os drivers de chipset e gráficos integrados mais novos.'; L = $Global:ABDriverLinks.Intel } } else { $null })
    if ($chip) { $out += [pscustomobject]@{ Title = $chip.T; Status = 'info'; Text = $chip.X; Link = $chip.L } }
    return $out
}

# ---------------------------------------------------------------------
#  Discos (SMART via Windows Storage)
# ---------------------------------------------------------------------
function Get-ABDiskHealth {
    $out = @()
    foreach ($d in @(Get-PhysicalDisk -ErrorAction SilentlyContinue)) {
        $rc = $null; try { $rc = $d | Get-StorageReliabilityCounter -ErrorAction Stop } catch {}
        $wear = $null; $temp = $null; $tmax = $null; $hours = $null; $errs = $null
        if ($rc) { $wear = $rc.Wear; $temp = $rc.Temperature; $tmax = $rc.TemperatureMax; $hours = $rc.PowerOnHours; $errs = $rc.ReadErrorsUncorrected }
        $type = $(if ([string]$d.MediaType -eq 'HDD') { 'HD' } elseif ([string]$d.BusType -eq 'NVMe') { 'SSD NVMe' } elseif ([string]$d.MediaType -eq 'SSD') { 'SSD SATA' } else { [string]$d.MediaType })
        $st = 'ok'; $msg = @()
        if ([string]$d.HealthStatus -ne 'Healthy') { $st = 'bad'; $msg += "O Windows marcou este disco como «$($d.HealthStatus)». FAÇA BACKUP AGORA e planeje a troca." }
        if ($null -ne $wear -and $wear -ge 90) { $st = 'bad'; $msg += "Desgaste de $wear% da vida útil estimada. Faça backup e planeje a troca." }
        elseif ($null -ne $wear -and $wear -ge 70) { if ($st -eq 'ok') { $st = 'warn' }; $msg += "Desgaste de $wear% da vida útil estimada." }
        if ($null -ne $errs -and $errs -gt 0) { if ($st -eq 'ok') { $st = 'warn' }; $msg += "$errs erro(s) de leitura não corrigidos registrados." }
        if ($null -ne $temp -and $temp -ge 70) { if ($st -eq 'ok') { $st = 'warn' }; $msg += "Temperatura de $temp °C agora: SSDs acima de 70 °C reduzem a velocidade. Um dissipador no M.2 resolve." }
        if (-not $msg.Count) { $msg += 'Sem sinais de problema.' }
        $out += [pscustomobject]@{
            Name = [string]$d.FriendlyName; Type = $type; SizeGB = [math]::Round($d.Size / 1GB)
            Health = [string]$d.HealthStatus; Wear = $wear; Temp = $temp; TempMax = $tmax; Hours = $hours; Status = $st; Text = ($msg -join ' ')
        }
    }
    return $out
}

# ---------------------------------------------------------------------
#  Histórico de temperatura (gravado com o app aberto, a cada 2 minutos)
#  Guarda máximo e média por dia, dos últimos 30 dias.
# ---------------------------------------------------------------------
function Get-ABTempHistory {
    if (-not (Test-Path $Global:AB_TempFile)) { return @{} }
    try {
        $j = Get-Content -Path $Global:AB_TempFile -Raw | ConvertFrom-Json
        $h = @{}; foreach ($p in $j.PSObject.Properties) { $h[$p.Name] = $p.Value }
        return $h
    } catch { return @{} }
}

function Add-ABTempSample {
    try {
        $own = -not $Global:ABSens
        $s = Read-ABSensors
        if ($own -and -not ($Global:ABMonTimer -and $Global:ABMonTimer.IsEnabled) -and -not ($Global:ABBenchTimer -and $Global:ABBenchTimer.IsEnabled)) { Stop-ABSensors }
        $day = (Get-Date).ToString('yyyy-MM-dd')
        $h = Get-ABTempHistory
        $d = $h[$day]
        if (-not $d) { $d = [pscustomobject]@{ CpuMax = $null; CpuSum = 0; CpuN = 0; GpuMax = $null; GpuSum = 0; GpuN = 0 } }
        if (-not [double]::IsNaN($s.CpuTemp)) {
            $d.CpuSum = [double]$d.CpuSum + $s.CpuTemp; $d.CpuN = [int]$d.CpuN + 1
            if ($null -eq $d.CpuMax -or $s.CpuTemp -gt [double]$d.CpuMax) { $d.CpuMax = [math]::Round($s.CpuTemp) }
        }
        if (-not [double]::IsNaN($s.GpuTemp)) {
            $d.GpuSum = [double]$d.GpuSum + $s.GpuTemp; $d.GpuN = [int]$d.GpuN + 1
            if ($null -eq $d.GpuMax -or $s.GpuTemp -gt [double]$d.GpuMax) { $d.GpuMax = [math]::Round($s.GpuTemp) }
        }
        $h[$day] = $d
        $keep = @($h.Keys | Sort-Object -Descending | Select-Object -First 30)
        $o = [ordered]@{}; foreach ($k in ($keep | Sort-Object)) { $o[$k] = $h[$k] }
        ConvertTo-Json -InputObject $o -Depth 4 -Compress | Set-Content -Path $Global:AB_TempFile -Encoding UTF8
    } catch {}
}

function Initialize-ABTempRecorder {
    $Global:ABTempTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABTempTimer.Interval = [TimeSpan]::FromMinutes(2)
    $Global:ABTempTimer.Add_Tick({ Add-ABTempSample })
    $Global:ABTempTimer.Start()
}

# ---------------------------------------------------------------------
#  Manutenção automática semanal (tarefa agendada, plano Pro)
# ---------------------------------------------------------------------
function Test-ABMaintInstalled { return [bool](Get-ScheduledTask -TaskName $Global:AB_MaintTask -ErrorAction SilentlyContinue) }

function Install-ABMaintenance([int]$Hour = 12) {
    $script = Join-Path $Global:AB_Root 'src\Maintenance.ps1'
    $act = New-ScheduledTaskAction -Execute "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
    $trg = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At ([datetime]::Today.AddHours($Hour))
    $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 1)
    $pri = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName $Global:AB_MaintTask -Action $act -Trigger $trg -Settings $set -Principal $pri -Description 'Soapy Boost: limpeza de temporários, relatórios de erro, cache de entrega e TRIM do SSD.' -Force | Out-Null
    Write-ABLog 'Manutenção semanal agendada (domingo).'
}

function Uninstall-ABMaintenance {
    Unregister-ScheduledTask -TaskName $Global:AB_MaintTask -Confirm:$false -ErrorAction SilentlyContinue
    Write-ABLog 'Manutenção semanal removida.'
}
