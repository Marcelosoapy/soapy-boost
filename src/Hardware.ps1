# =====================================================================
#  Soapy Boost — Leitura de hardware e diagnóstico de gargalos
# =====================================================================

# VRAM real (Win32_VideoController.AdapterRAM trava em 4 GB)
function Get-ABGpuVram {
    $map = @{}
    $base = 'HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    $k = Open-ABRegKey $base
    if ($k) {
        foreach ($n in $k.GetSubKeyNames()) {
            if ($n -notmatch '^\d{4}$') { continue }
            $desc = Get-ABReg "$base\$n" 'DriverDesc'
            $mem  = Get-ABReg "$base\$n" 'HardwareInformation.qwMemorySize'
            if (-not $mem) { $mem = Get-ABReg "$base\$n" 'HardwareInformation.MemorySize' }
            if ($desc -and $mem) {
                $v = $mem.Value
                if ($v -is [byte[]]) { $v = [BitConverter]::ToUInt32($v, 0) }
                $map[[string]$desc.Value] = [double]$v
            }
        }
        $k.Close()
    }
    return $map
}

function Get-ABStorage {
    $disks = @(); $vols = @(); $letters = @{}
    try {
        foreach ($p in @(Get-Partition -ErrorAction Stop | Where-Object { [string]$_.DriveLetter -match '^[A-Z]$' })) {
            $k = [string]$p.DiskNumber
            if (-not $letters.ContainsKey($k)) { $letters[$k] = @() }
            $letters[$k] += [string]$p.DriveLetter
        }
    } catch {}
    try {
        foreach ($d in @(Get-PhysicalDisk -ErrorAction Stop)) {
            $media = [string]$d.MediaType
            if ($media -notin 'SSD', 'HDD') { $media = $(if ([string]$d.BusType -eq 'NVMe') { 'SSD' } else { 'Desconhecido' }) }
            $l = @(); if ($letters.ContainsKey([string]$d.DeviceId)) { $l = $letters[[string]$d.DeviceId] }
            $disks += [pscustomobject]@{
                Name = [string]$d.FriendlyName; Media = $media; Bus = [string]$d.BusType
                SizeGB = [math]::Round($d.Size / 1GB); Health = [string]$d.HealthStatus; Letters = @($l)
            }
        }
    } catch {}
    try {
        $fixed = @(Get-Volume -ErrorAction Stop | Where-Object { [string]$_.DriveLetter -match '^[A-Z]$' -and [string]$_.DriveType -eq 'Fixed' -and $_.Size -gt 0 })
        foreach ($v in $fixed) {
            $L = [string]$v.DriveLetter; $media = 'Desconhecido'
            foreach ($d in $disks) { if ($d.Letters -contains $L) { $media = $d.Media } }
            $vols += [pscustomobject]@{
                Letter = $L; Label = [string]$v.FileSystemLabel; FS = [string]$v.FileSystem
                SizeGB = [math]::Round($v.Size / 1GB, 1); FreeGB = [math]::Round($v.SizeRemaining / 1GB, 1)
                FreePct = [int][math]::Round(100 * $v.SizeRemaining / $v.Size); Media = $media
            }
        }
    } catch {}
    return [pscustomobject]@{ Disks = $disks; Volumes = $vols }
}

function Get-ABTrimEnabled {
    $t = (fsutil behavior query DisableDeleteNotify 2>$null) | Out-String
    $m = [regex]::Match($t, 'NTFS DisableDeleteNotify\s*=\s*(\d)')
    if (-not $m.Success) { $m = [regex]::Match($t, 'DisableDeleteNotify\s*=\s*(\d)') }
    if ($m.Success) { return ($m.Groups[1].Value -eq '0') }
    return $null
}

function Get-ABSystemInfo {
    $os  = Get-CimInstance Win32_OperatingSystem
    $cs  = Get-CimInstance Win32_ComputerSystem
    $cpus = @(Get-CimInstance Win32_Processor)
    $cpu = $cpus[0]
    $cv  = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $disp = Get-ABReg $cv 'DisplayVersion'; $ubr = Get-ABReg $cv 'UBR'
    $up = (Get-Date) - $os.LastBootUpTime

    # --- CPU
    $cpuName = ([string]$cpu.Name -replace '\s+', ' ').Trim()
    $cpuObj = [pscustomobject]@{
        Name     = $cpuName
        Cores    = [int](($cpus | Measure-Object -Property NumberOfCores -Sum).Sum)
        Threads  = [int](($cpus | Measure-Object -Property NumberOfLogicalProcessors -Sum).Sum)
        MaxClock = [int]$cpu.MaxClockSpeed
        L2       = [int]$cpu.L2CacheSize
        L3       = [int]$cpu.L3CacheSize
        Socket   = [string]$cpu.SocketDesignation
        Virt     = [bool]$cpu.VirtualizationFirmwareEnabled
        Hybrid   = ($cpuName -match '1[2-4]th Gen|Core\(TM\) Ultra|Core Ultra')
        X3D      = ($cpuName -match 'X3D')
        Vendor   = $(if ($cpuName -match 'AMD') { 'AMD' } elseif ($cpuName -match 'Intel') { 'Intel' } else { 'Outro' })
    }

    # --- GPU
    $vram = Get-ABGpuVram
    $gpus = @()
    foreach ($g in @(Get-CimInstance Win32_VideoController)) {
        $gn = [string]$g.Name
        if ($gn -match 'Microsoft Basic|Remote Display|Virtual|Parsec|Citrix|Mirror|Hyper-V|Meta ') { continue }
        $mem = $null
        if ($vram.ContainsKey($gn)) { $mem = $vram[$gn] } elseif ($g.AdapterRAM -gt 0) { $mem = [double]$g.AdapterRAM }
        $vendor = $(if ($gn -match 'NVIDIA|GeForce|Quadro') { 'NVIDIA' } elseif ($gn -match 'AMD|Radeon') { 'AMD' } elseif ($gn -match 'Intel') { 'Intel' } else { 'Outro' })
        $integrated = ($vendor -eq 'Intel' -and $gn -notmatch 'Arc\(TM\) [AB]\d{3}|Arc [AB]\d{3}') -or ($gn -match 'Radeon\(TM\) Graphics|Radeon.*\d+M Graphics|Radeon Graphics|Vega \d+ Graphics')
        $gpus += [pscustomobject]@{
            Name = $gn; Vendor = $vendor; Integrated = $integrated
            VRAM_GB = $(if ($mem) { [math]::Round($mem / 1GB, 1) } else { $null })
            Driver = [string]$g.DriverVersion; DriverDate = $g.DriverDate
        }
    }

    # --- RAM
    $mods = @(Get-CimInstance Win32_PhysicalMemory)
    $typeMap = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
    $ramType = $null
    if ($mods.Count) { $ramType = $typeMap[[int]$mods[0].SMBIOSMemoryType] }
    $slots = (@(Get-CimInstance Win32_PhysicalMemoryArray) | Measure-Object -Property MemoryDevices -Sum).Sum
    $ramObj = [pscustomobject]@{
        TotalGB    = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
        Modules    = $mods.Count
        Slots      = [int]$slots
        Type       = $(if ($ramType) { $ramType } else { 'DDR' })
        Speed      = [int](($mods | Measure-Object -Property Speed -Maximum).Maximum)
        Configured = [int](($mods | Measure-Object -Property ConfiguredClockSpeed -Maximum).Maximum)
        Detail     = (($mods | ForEach-Object { '{0} GB {1} {2}' -f [math]::Round($_.Capacity / 1GB), "$($_.Manufacturer)".Trim(), "$($_.PartNumber)".Trim() }) -join '  |  ')
    }

    # --- Armazenamento
    $st = Get-ABStorage

    # --- Tela
    $dm = [ABNative]::DisplayModes()
    $dispObj = [pscustomobject]@{ W = $dm[0]; H = $dm[1]; Hz = $dm[2]; MaxHz = $dm[3] }

    # --- Placa-mãe / BIOS
    $bb = Get-CimInstance Win32_BaseBoard; $bios = Get-CimInstance Win32_BIOS
    $boardObj = [pscustomobject]@{
        Maker = [string]$bb.Manufacturer; Model = [string]$bb.Product
        System = ("$($cs.Manufacturer) $($cs.Model)").Trim()
        BIOS = [string]$bios.SMBIOSBIOSVersion; BIOSDate = $bios.ReleaseDate
    }

    # --- Energia / notebook
    $chassis = @((Get-CimInstance Win32_SystemEnclosure -ErrorAction SilentlyContinue).ChassisTypes)
    $bat = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue)
    $isLaptop = (@($chassis | Where-Object { $_ -in 8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32 }).Count -gt 0) -or ($bat.Count -gt 0)
    $scheme = (powercfg /getactivescheme) | Out-String
    $powerObj = [pscustomobject]@{
        Laptop     = $isLaptop
        OnBattery  = $(if ($bat.Count) { $bat[0].BatteryStatus -eq 1 } else { $false })
        BatteryPct = $(if ($bat.Count) { [int]$bat[0].EstimatedChargeRemaining } else { $null })
        Plan       = [regex]::Match($scheme, '\((.+)\)').Groups[1].Value
        PlanGuid   = [regex]::Match($scheme, $Global:AB_GuidRx).Value
    }

    # --- Recursos do Windows que afetam jogos
    $vbs = $null
    try {
        $dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction Stop
        $vbs = [pscustomobject]@{ Running = ($dg.VirtualizationBasedSecurityStatus -eq 2); HVCI = (@($dg.SecurityServicesRunning) -contains 2) }
    } catch {}
    $hags = Get-ABReg 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode'
    $gm   = Get-ABReg 'HKCU\Software\Microsoft\GameBar' 'AutoGameModeEnabled'
    $featObj = [pscustomobject]@{
        VBS = $vbs
        HAGS = ($hags -and [int]$hags.Value -eq 2)
        GameMode = (-not $gm -or [int]$gm.Value -eq 1)
        TRIM = Get-ABTrimEnabled
    }

    return [pscustomobject]@{
        Computer = $env:COMPUTERNAME
        User     = $env:USERNAME
        OS       = [pscustomobject]@{
            Name = ([string]$os.Caption -replace 'Microsoft ', '')
            Version = $(if ($disp) { [string]$disp.Value } else { '' })
            Build = "$($os.BuildNumber).$(if ($ubr) { $ubr.Value } else { 0 })"
            Arch = [string]$os.OSArchitecture
            Uptime = ('{0}d {1}h {2}min' -f $up.Days, $up.Hours, $up.Minutes)
        }
        CPU = $cpuObj; GPUs = $gpus; RAM = $ramObj
        Disks = $st.Disks; Volumes = $st.Volumes
        Display = $dispObj; Board = $boardObj; Power = $powerObj; Features = $featObj
    }
}

# ---------------------------------------------------------------------
#  Diagnóstico: gargalos e alertas para ESTE PC
#  Sev: bad (gargalo sério) · warn (atenção) · info (dica) · ok
# ---------------------------------------------------------------------
function Get-ABDiagnostics {
    param($i)
    $d = New-Object System.Collections.ArrayList
    function Add-D($sev, $title, $text) { [void]$d.Add([pscustomobject]@{ Sev = $sev; Title = $title; Text = $text }) }

    # RAM
    if ($i.RAM.TotalGB -lt 7.5) {
        Add-D 'bad' "Pouca memória RAM ($($i.RAM.TotalGB) GB)" 'Jogos atuais pedem 16 GB. Com 8 GB ou menos o Windows usa o disco como memória e surgem travadas (stutter). Feche navegador e Discord antes de jogar ou faça upgrade.'
    } elseif ($i.RAM.TotalGB -lt 15) {
        Add-D 'warn' "RAM de $($i.RAM.TotalGB) GB" '16 GB é o recomendado atual. Entre 8 e 12 GB pode limitar jogos pesados e multitarefa (jogo + Discord + navegador).'
    }
    if ($i.RAM.Modules -eq 1) {
        Add-D 'warn' 'Provável memória em single channel' 'Só há 1 pente de RAM. Com 2 pentes iguais (dual channel) a largura de banda dobra — em jogos que dependem de CPU e em gráficos integrados o ganho pode passar de 20% de FPS.'
    }
    if (-not $i.Power.Laptop -and $i.RAM.Configured) {
        $low = ($i.RAM.Type -eq 'DDR4' -and $i.RAM.Configured -le 2666) -or ($i.RAM.Type -eq 'DDR5' -and $i.RAM.Configured -le 4800)
        if ($low) {
            Add-D 'warn' "RAM rodando a $($i.RAM.Configured) MT/s" 'Essa é a velocidade padrão (JEDEC). Se o seu kit é vendido como 3200+ (DDR4) ou 6000+ (DDR5), ative o perfil XMP/EXPO na BIOS — ganho real e seguro, principalmente em Ryzen.'
        }
    }

    # Disco
    $sysL = $env:SystemDrive.Substring(0, 1)
    $sys = @($i.Volumes | Where-Object { $_.Letter -eq $sysL }) | Select-Object -First 1
    if ($sys) {
        if ($sys.Media -eq 'HDD') { Add-D 'bad' 'Windows instalado em HD mecânico' 'É o maior gargalo de fluidez do sistema. Um SSD (mesmo SATA) reduz carregamentos e stutter de forma drástica.' }
        if ($sys.FreePct -lt 12) { Add-D 'warn' "Pouco espaço livre em ${sysL}: ($($sys.FreePct)%)" 'Com menos de 10–15% livre o Windows perde desempenho (paginação, atualizações, TRIM menos eficiente). Use Memória e limpeza.' }
    }
    foreach ($v in @($i.Volumes)) {
        if ($v.Media -eq 'HDD' -and $v.Letter -ne $sysL) { Add-D 'info' "Unidade $($v.Letter): é HD mecânico" 'Evite instalar jogos atuais nela: jogos modernos carregam texturas durante a partida e travam em HD.' }
    }
    foreach ($dk in @($i.Disks)) {
        if ($dk.Health -and $dk.Health -notin 'Healthy', '0') { Add-D 'bad' "Disco com problema: $($dk.Name)" "Status de saúde: $($dk.Health). Faça backup dos seus arquivos o quanto antes." }
    }
    if ($i.Features.TRIM -eq $false) { Add-D 'bad' 'TRIM desativado' 'SSDs perdem desempenho sem TRIM. Rode no Prompt (admin): fsutil behavior set DisableDeleteNotify 0' }

    # Tela
    if ($i.Display.MaxHz -gt $i.Display.Hz) {
        Add-D 'bad' "Monitor a $($i.Display.Hz) Hz, mas ele suporta $($i.Display.MaxHz) Hz" 'Você está desperdiçando fluidez. Ajuste em Configurações › Sistema › Tela › Tela avançada › Escolher taxa de atualização.'
    }

    # Energia
    if ($i.Power.Laptop -and $i.Power.OnBattery) { Add-D 'warn' 'Notebook na bateria' 'Na bateria, CPU e GPU reduzem clocks e o FPS cai muito. Jogue sempre conectado à tomada.' }
    if ($i.Power.Plan -notmatch 'Alto|High|M[aá]ximo|Ultimate|Soapy|Aurora|Desempenho|Performance') {
        Add-D 'warn' "Plano de energia: $($i.Power.Plan)" 'O plano equilibrado derruba clocks entre um quadro e outro. Ative o plano de desempenho máximo em Processador.'
    }

    # GPU
    $dedicated = @($i.GPUs | Where-Object { -not $_.Integrated })
    if (-not $dedicated.Count) { Add-D 'warn' 'Somente gráficos integrados' 'Use resolução menor e FSR/XeSS no modo Desempenho. RAM rápida em dual channel é essencial para GPU integrada.' }
    foreach ($g in @($i.GPUs)) {
        if ($g.DriverDate -and ((Get-Date) - [datetime]$g.DriverDate).TotalDays -gt 180) {
            Add-D 'warn' "Driver de vídeo antigo — $($g.Name)" "Driver de $(([datetime]$g.DriverDate).ToString('dd/MM/yyyy')). Drivers novos trazem otimizações para jogos recentes: atualize pelo site da NVIDIA, AMD ou Intel."
        }
    }
    if ($dedicated.Count -and @($i.GPUs).Count -gt 1 -and $i.Power.Laptop) {
        Add-D 'info' 'Notebook com duas GPUs' 'Garanta que os jogos usem a GPU dedicada: Placa de vídeo › Forçar GPU dedicada em um jogo.'
    }
    if (-not $i.Features.HAGS -and $dedicated.Count -and ($dedicated[0].Name -match 'RTX|RX [6-9]\d{3}|Arc')) {
        Add-D 'info' 'Agendamento de GPU (HAGS) desligado' 'Sua GPU se beneficia dele (e o Frame Generation da NVIDIA exige). Ative em Placa de vídeo.'
    }

    # Windows
    if ($i.Features.VBS -and $i.Features.VBS.Running) { Add-D 'info' 'VBS / Integridade de memória ativos' 'Recurso de segurança que pode reduzir FPS em alguns jogos. Veja prós e contras em Segurança e atualizações.' }
    if (-not $i.Features.GameMode) { Add-D 'warn' 'Modo de Jogo desligado' 'Ative em Placa de vídeo: ele prioriza o jogo e segura atualizações durante a partida.' }

    # CPU
    if ($i.CPU.Threads -le 4) { Add-D 'warn' "CPU com $($i.CPU.Threads) threads" 'Jogos atuais usam 6–8+ threads: a CPU tende a ser o gargalo. Feche tudo em segundo plano e limite o FPS para evitar travadas.' }
    if ($i.CPU.X3D)    { Add-D 'info' 'Ryzen X3D detectado' 'Mantenha o driver de chipset AMD atualizado e o Modo de Jogo ligado: eles mandam o jogo para os núcleos com 3D V-Cache. Não desative o core parking.' }
    if ($i.CPU.Hybrid) { Add-D 'info' 'CPU Intel híbrida (P-cores + E-cores)' 'O Windows 11 + Modo de Jogo usam o Thread Director para manter o jogo nos P-cores. Evite desativar o core parking.' }

    if (-not @($d | Where-Object { $_.Sev -in 'bad', 'warn' }).Count) {
        Add-D 'ok' 'Nenhum gargalo sério encontrado' 'Seu hardware está bem configurado. Aplique as otimizações recomendadas para extrair o restante.'
    }
    $order = @{ bad = 0; warn = 1; info = 2; ok = 3 }
    return @($d | Sort-Object { $order[$_.Sev] })
}
