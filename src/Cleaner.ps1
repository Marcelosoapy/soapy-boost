# =====================================================================
#  Soapy Boost — Limpeza, manutenção, debloat e inicialização
#  (Os blocos Run rodam em segundo plano, sem travar a interface)
# =====================================================================

# Limpeza com prioridade de disco "em segundo plano": o Windows atende primeiro o jogo e os outros programas
if (-not ('ABIoPrio' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class ABIoPrio {
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentThread();
    [DllImport("kernel32.dll")] static extern bool SetThreadPriority(IntPtr h, int p);
    public static bool Begin() { return SetThreadPriority(GetCurrentThread(), 0x00010000); }  // THREAD_MODE_BACKGROUND_BEGIN
    public static bool End()   { return SetThreadPriority(GetCurrentThread(), 0x00020000); }  // THREAD_MODE_BACKGROUND_END
}
'@
}

function Format-ABSize([double]$b) {
    if ($b -ge 1GB) { return ('{0:N2} GB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N0} MB' -f ($b / 1MB)) }
    return ('{0:N0} KB' -f ($b / 1KB))
}

function Get-ABPathSize {
    param([string[]]$Paths)
    $sum = 0
    foreach ($p in $Paths) {
        if ($p -and (Test-Path -LiteralPath $p)) {
            $s = (Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            if ($s) { $sum += $s }
        }
    }
    return [double]$sum
}

function Clear-ABPaths {
    param([string[]]$Paths)
    $Paths = @($Paths | Where-Object { $_ } | Select-Object -Unique)
    $bg = $false; try { $bg = [ABIoPrio]::Begin() } catch {}
    try {
        $before = Get-ABPathSize $Paths
        foreach ($p in $Paths) {
            if (Test-Path -LiteralPath $p) {
                $n = 0
                Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue | ForEach-Object {
                    Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
                    # pausa curta a cada lote: o disco nunca fica 100% ocupado só com a limpeza
                    if ((++$n % 200) -eq 0) { Start-Sleep -Milliseconds 30 }
                }
            }
        }
        $after = Get-ABPathSize $Paths
        return [math]::Max(0, $before - $after)
    } finally { if ($bg) { try { [void][ABIoPrio]::End() } catch {} } }
}

function Get-ABMemLists {
    $m = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -ErrorAction SilentlyContinue
    if (-not $m) { return $null }
    $standby = [double]$m.StandbyCacheCoreBytes + [double]$m.StandbyCacheNormalPriorityBytes + [double]$m.StandbyCacheReserveBytes
    return [pscustomobject]@{ Free = [double]$m.FreeAndZeroPageListBytes; Standby = $standby }
}

# ---------------------------------------------------------------------
#  Catálogo de ações (Cat = aba onde aparecem)
# ---------------------------------------------------------------------
$Global:ABCleaners = @(
    @{
        Id = 'clean_temp'; Cat = 'memory'; Level = 'Recomendado'; Button = 'Limpar'
        Title = 'Arquivos temporários'
        Desc = 'Apaga o conteúdo das pastas Temp do seu usuário e do Windows. Arquivos em uso são ignorados automaticamente.'
        Gain = 'Libera espaço; pastas Temp gigantes deixam instaladores e alguns launchers lentos.'
        Run = {
            $freed = Clear-ABPaths @($env:TEMP, "$env:LOCALAPPDATA\Temp", "$env:windir\Temp")
            "Liberado: $(Format-ABSize $freed)"
        }
    }
    @{
        Id = 'clean_wu'; Cat = 'memory'; Level = 'Recomendado'; Button = 'Limpar'
        Title = 'Cache do Windows Update'
        Desc = 'Para o Windows Update por alguns segundos, apaga os pacotes já baixados (SoftwareDistribution\Download) e religa o serviço.'
        Gain = 'Costuma liberar de centenas de MB a vários GB.'
        Warn = 'Atualizações baixadas e ainda não instaladas serão baixadas de novo.'
        Run = {
            $svcs = 'wuauserv', 'bits', 'dosvc'; $was = @{}
            foreach ($s in $svcs) { $g = Get-Service $s -ErrorAction SilentlyContinue; if ($g) { $was[$s] = [string]$g.Status; Stop-Service $s -Force -ErrorAction SilentlyContinue } }
            $freed = Clear-ABPaths @("$env:windir\SoftwareDistribution\Download")
            foreach ($s in $svcs) { if ($was[$s] -eq 'Running') { Start-Service $s -ErrorAction SilentlyContinue } }
            "Liberado: $(Format-ABSize $freed)"
        }
    }
    @{
        Id = 'clean_do'; Cat = 'memory'; Level = 'Recomendado'; Button = 'Limpar'
        Title = 'Cache da Otimização de Entrega'
        Desc = 'Apaga os pedaços de atualizações que o Windows guarda para compartilhar com outros PCs.'
        Gain = 'Libera espaço sem efeito colateral.'
        Run = {
            $p = "$env:windir\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache"
            $b = Get-ABPathSize @($p)
            try { Delete-DeliveryOptimizationCache -Force -ErrorAction Stop } catch {}
            $a = Get-ABPathSize @($p)
            "Liberado: $(Format-ABSize ([math]::Max(0, $b - $a)))"
        }
    }
    @{
        Id = 'clean_wer'; Cat = 'memory'; Level = 'Recomendado'; Button = 'Limpar'
        Title = 'Relatórios de erro e despejos de memória'
        Desc = 'Remove relatórios do Relatório de Erros do Windows e crash dumps de programas antigos.'
        Gain = 'Libera espaço; esses arquivos só servem para diagnóstico de travamentos passados.'
        Run = {
            $freed = Clear-ABPaths @("$env:ProgramData\Microsoft\Windows\WER\ReportArchive", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue", "$env:LOCALAPPDATA\CrashDumps", "$env:LOCALAPPDATA\Microsoft\Windows\WER")
            "Liberado: $(Format-ABSize $freed)"
        }
    }
    @{
        Id = 'clean_recycle'; Cat = 'memory'; Level = 'Situacional'; Button = 'Esvaziar'
        Title = 'Esvaziar a Lixeira'
        Desc = 'Apaga definitivamente os arquivos da Lixeira.'
        Warn = 'Não há como recuperar os arquivos depois.'
        Confirm = 'Os arquivos da Lixeira serão apagados para sempre. Continuar?'
        Run = {
            $size = 0
            try { $sh = New-Object -ComObject Shell.Application; foreach ($it in $sh.NameSpace(10).Items()) { $size += [double]$it.ExtendedProperty('Size') } } catch {}
            Clear-RecycleBin -Force -ErrorAction SilentlyContinue
            "Lixeira esvaziada: $(Format-ABSize $size)"
        }
    }
    @{
        Id = 'clean_ram'; Cat = 'memory'; Level = 'Situacional'; Button = 'Limpar RAM'
        Title = 'Limpar RAM (cache em espera)'
        Desc = 'Libera a memória que o Windows mantém como cache de arquivos (lista standby). Não força os programas abertos a devolverem memória: isso mandaria tudo para o arquivo de paginação e deixaria o disco em 100%.'
        Gain = 'Útil em PCs com 8–16 GB quando um jogo começa a engasgar depois de muito tempo aberto com navegador/Discord.'
        Warn = 'O efeito é temporário: o Windows volta a encher o cache — isso é normal e bom. Programas em segundo plano podem demorar um pouco mais na próxima vez que você abrir. Não é "FPS grátis".'
        Run = {
            $b = Get-ABMemLists
            $r2 = [ABNative]::MemoryCommand(4)
            Start-Sleep -Milliseconds 600
            $a = Get-ABMemLists
            if ($r2 -ne 0) { 'Não foi possível limpar a lista standby (código 0x{0:X8}).' -f $r2 }
            elseif ($b -and $a) { 'RAM livre: {0} → {1}  ·  cache standby liberado: {2}' -f (Format-ABSize $b.Free), (Format-ABSize $a.Free), (Format-ABSize ([math]::Max(0, $b.Standby - $a.Standby))) }
            else { 'Memória limpa.' }
        }
    }
    @{
        Id = 'clean_shader'; Cat = 'memory'; Level = 'Situacional'; Button = 'Limpar'
        Title = 'Cache de shaders (DirectX / NVIDIA / AMD / Intel)'
        Desc = 'Apaga os shaders já compilados pelos jogos.'
        Gain = 'Resolve glitches gráficos e stutter persistente depois de atualizar o driver de vídeo.'
        Warn = 'Os jogos vão recompilar os shaders: as primeiras partidas terão MAIS travadas. Use apenas após trocar/atualizar o driver ou se um jogo apresentar erros gráficos.'
        Confirm = 'Depois disso, cada jogo vai recompilar shaders e as primeiras partidas podem engasgar. Continuar?'
        Run = {
            $l = $env:LOCALAPPDATA
            $freed = Clear-ABPaths @("$l\D3DSCache", "$l\NVIDIA\DXCache", "$l\NVIDIA\GLCache", "$l\AMD\DxCache", "$l\AMD\DxcCache", "$l\AMD\GLCache", "$l\AMD\VkCache", "$l\Intel\ShaderCache", "$env:ProgramData\NVIDIA Corporation\NV_Cache")
            "Liberado: $(Format-ABSize $freed)"
        }
    }
    @{
        Id = 'clean_dism'; Cat = 'memory'; Level = 'Recomendado'; Button = 'Executar'
        Title = 'Limpeza de componentes do Windows (DISM)'
        Desc = 'Remove versões antigas de componentes substituídas por atualizações (WinSxS). É o mesmo que a Limpeza de Disco faz em "Limpeza de atualizações do Windows".'
        Gain = 'Normalmente libera de 1 a 5 GB.'
        Warn = 'Pode levar de 5 a 15 minutos. Depois disso, atualizações já instaladas não podem ser desinstaladas.'
        Run = {
            $drv = $env:SystemDrive.TrimEnd(':')
            $before = (Get-PSDrive $drv).Free
            Start-Process -FilePath "$env:windir\System32\dism.exe" -ArgumentList '/Online', '/Cleanup-Image', '/StartComponentCleanup' -Wait -WindowStyle Hidden
            $after = (Get-PSDrive $drv).Free
            "Concluído. Espaço recuperado: $(Format-ABSize ([math]::Max(0, $after - $before)))"
        }
    }
    @{
        Id = 'clean_repair'; Cat = 'memory'; Level = 'Situacional'; Button = 'Verificar e reparar'
        Title = 'Verificar e reparar os arquivos do Windows (DISM + SFC)'
        Desc = 'Confere a imagem do Windows e baixa da Microsoft o que estiver corrompido (DISM /RestoreHealth). Em seguida verifica e restaura os arquivos protegidos do sistema (sfc /scannow).'
        Gain = 'Corrige travamentos, telas azuis e erros causados por arquivos do Windows danificados. Não aumenta FPS num sistema saudável.'
        Warn = 'Leva de 10 a 30 minutos e precisa de internet. Pode continuar usando o PC, mas evite jogar enquanto roda. Se algo for reparado, reinicie depois.'
        Run = {
            $sys = "$env:windir\System32"
            $dism = Start-Process -FilePath "$sys\dism.exe" -ArgumentList '/Online', '/Cleanup-Image', '/RestoreHealth' -Wait -WindowStyle Hidden -PassThru
            $log = Join-Path $env:TEMP 'soapyboost-sfc.txt'
            $sfc = Start-Process -FilePath "$sys\sfc.exe" -ArgumentList '/scannow' -Wait -WindowStyle Hidden -PassThru -RedirectStandardOutput $log
            $txt = ''
            try { $txt = ([IO.File]::ReadAllText($log, [Text.Encoding]::Unicode)) -replace '\x00', '' } catch {}
            Remove-Item -Path $log -Force -ErrorAction SilentlyContinue
            $d = $(if ($dism.ExitCode -eq 0) { 'Imagem do Windows OK' } else { "DISM terminou com código $($dism.ExitCode) (sem internet?)" })
            $s = $(if ($txt -match 'n[aã]o encontrou nenhuma viola|did not find any integrity violations') { 'nenhum arquivo corrompido' }
                elseif ($txt -match 'encontrou arquivos corrompidos e os reparou|found corrupt files and successfully repaired') { 'arquivos corrompidos encontrados e REPARADOS — reinicie o PC' }
                elseif ($txt -match 'n[aã]o p[oô]de corrigir|unable to fix') { 'há arquivos que o SFC não conseguiu reparar (detalhes em C:\Windows\Logs\CBS\CBS.log)' }
                else { "SFC terminou (código $($sfc.ExitCode)); detalhes em C:\Windows\Logs\CBS\CBS.log" })
            "$d · SFC: $s"
        }
    }
    @{
        Id = 'sto_trim'; Cat = 'storage'; Level = 'Recomendado'; Button = 'Otimizar SSDs'
        Title = 'Otimizar SSDs (TRIM)'
        Desc = 'Avisa o SSD quais blocos estão livres para ele limpar internamente. O Windows faz isso semanalmente; aqui você força agora.'
        Gain = 'Mantém a velocidade de escrita do SSD estável.'
        Warn = 'Nunca desfragmente um SSD — só TRIM.'
        Run = {
            $out = @()
            foreach ($v in @((Get-ABStorage).Volumes)) {
                if ($v.Media -eq 'SSD') {
                    try { Optimize-Volume -DriveLetter $v.Letter -ReTrim -ErrorAction Stop; $out += "$($v.Letter): ok" } catch { $out += "$($v.Letter): falhou" }
                }
            }
            if (-not $out) { 'Nenhum SSD identificado.' } else { 'TRIM executado — ' + ($out -join '  ·  ') }
        }
    }
    @{
        Id = 'sto_defrag'; Cat = 'storage'; Level = 'Situacional'; Button = 'Desfragmentar HDs'
        Title = 'Desfragmentar HDs mecânicos'
        Desc = 'Reorganiza os arquivos em HDs mecânicos para leitura sequencial. SSDs são ignorados automaticamente.'
        Gain = 'Carregamentos mais rápidos em jogos instalados em HD.'
        Warn = 'Pode levar horas em discos grandes e deixa o PC lento enquanto roda.'
        Run = {
            $out = @()
            foreach ($v in @((Get-ABStorage).Volumes)) {
                if ($v.Media -eq 'HDD') {
                    try { Optimize-Volume -DriveLetter $v.Letter -Defrag -ErrorAction Stop; $out += "$($v.Letter): ok" } catch { $out += "$($v.Letter): falhou" }
                }
            }
            if (-not $out) { 'Nenhum HD mecânico encontrado (SSD não deve ser desfragmentado).' } else { 'Desfragmentação concluída — ' + ($out -join '  ·  ') }
        }
    }
    @{
        Id = 'net_flushdns'; Cat = 'network'; Level = 'Recomendado'; Button = 'Limpar DNS'
        Title = 'Limpar cache de DNS'
        Desc = 'Apaga endereços de sites/servidores memorizados pelo Windows.'
        Gain = 'Resolve falhas de login/conexão depois que um servidor muda de endereço.'
        Run = {
            Clear-DnsClientCache -ErrorAction SilentlyContinue
            ipconfig /flushdns | Out-Null
            'Cache de DNS limpo.'
        }
    }
    @{
        Id = 'net_reset'; Cat = 'network'; Level = 'Situacional'; Button = 'Redefinir rede'
        Title = 'Redefinir Winsock e pilha TCP/IP'
        Desc = 'Volta a configuração de rede do Windows ao padrão de fábrica.'
        Gain = 'Resolve conexões instáveis causadas por programas/VPNs que alteraram a rede.'
        Warn = 'Use só se tiver problemas de conexão. VPNs e alguns softwares de rede podem precisar ser reinstalados. Requer reinício.'
        Confirm = 'Isso redefine as configurações de rede do Windows e exige reiniciar o PC. Continuar?'
        Run = {
            netsh winsock reset | Out-Null
            netsh int ip reset | Out-Null
            'Rede redefinida. Reinicie o PC.'
        }
    }
)

function Get-ABCleaner([string]$Id) { foreach ($c in $Global:ABCleaners) { if ($c.Id -eq $Id) { return $c } }; return $null }

# ---------------------------------------------------------------------
#  Debloat — apps pré-instalados (C = marcado por padrão)
# ---------------------------------------------------------------------
$Global:ABBloat = @(
    @{ N = 'Microsoft.BingNews'; L = 'Notícias'; C = $true }
    @{ N = 'Microsoft.BingWeather'; L = 'Clima'; C = $true }
    @{ N = 'Microsoft.BingSearch'; L = 'Pesquisa Bing'; C = $true }
    @{ N = 'Microsoft.GetHelp'; L = 'Obter Ajuda'; C = $true }
    @{ N = 'Microsoft.Getstarted'; L = 'Dicas'; C = $true }
    @{ N = 'Microsoft.MicrosoftSolitaireCollection'; L = 'Solitaire Collection'; C = $true }
    @{ N = 'Microsoft.MicrosoftOfficeHub'; L = 'Microsoft 365 (Office Hub)'; C = $true }
    @{ N = 'Microsoft.People'; L = 'Pessoas'; C = $true }
    @{ N = 'Microsoft.WindowsFeedbackHub'; L = 'Hub de Comentários'; C = $true }
    @{ N = 'Microsoft.WindowsMaps'; L = 'Mapas'; C = $true }
    @{ N = 'Microsoft.ZuneVideo'; L = 'Filmes e TV'; C = $true }
    @{ N = 'Clipchamp.Clipchamp'; L = 'Clipchamp'; C = $true }
    @{ N = 'MicrosoftTeams'; L = 'Teams (pessoal, antigo)'; C = $true }
    @{ N = 'MSTeams'; L = 'Teams (novo)'; C = $false; Note = 'usado no trabalho/escola' }
    @{ N = 'Microsoft.Todos'; L = 'Microsoft To Do'; C = $true }
    @{ N = 'Microsoft.PowerAutomateDesktop'; L = 'Power Automate'; C = $true }
    @{ N = 'Microsoft.549981C3F5F10'; L = 'Cortana'; C = $true }
    @{ N = 'Microsoft.Copilot'; L = 'Copilot'; C = $true }
    @{ N = 'Microsoft.Windows.DevHome'; L = 'Dev Home'; C = $true }
    @{ N = 'Microsoft.Microsoft3DViewer'; L = 'Visualizador 3D'; C = $true }
    @{ N = 'Microsoft.MixedReality.Portal'; L = 'Portal de Realidade Misturada'; C = $true }
    @{ N = 'Microsoft.SkypeApp'; L = 'Skype'; C = $true }
    @{ N = 'MicrosoftCorporationII.MicrosoftFamily'; L = 'Family Safety'; C = $true }
    @{ N = 'Microsoft.OutlookForWindows'; L = 'Outlook (novo)'; C = $false }
    @{ N = 'Microsoft.YourPhone'; L = 'Vincular ao Celular'; C = $false }
    @{ N = 'MicrosoftCorporationII.QuickAssist'; L = 'Assistência Rápida'; C = $false }
    @{ N = 'Microsoft.MicrosoftStickyNotes'; L = 'Notas Autoadesivas'; C = $false }
    @{ N = 'Microsoft.WindowsSoundRecorder'; L = 'Gravador de Som'; C = $false }
    @{ N = 'Microsoft.WindowsAlarms'; L = 'Relógio'; C = $false }
    @{ N = 'Microsoft.ZuneMusic'; L = 'Media Player'; C = $false }
    @{ N = 'Microsoft.GamingApp'; L = 'App Xbox'; C = $false; Note = 'necessário para Game Pass' }
    @{ N = 'Microsoft.XboxGamingOverlay'; L = 'Xbox Game Bar'; C = $false; Note = 'overlay Win+G' }
)

function Get-ABInstalledBloat {
    $installed = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name -Unique)
    $prov = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Select-Object -ExpandProperty DisplayName)
    foreach ($b in $Global:ABBloat) {
        if ($installed -contains $b.N -or $prov -contains $b.N) {
            [pscustomobject]@{ N = $b.N; L = $b.L; C = [bool]$b.C; Note = [string]$b.Note }
        }
    }
}

function Remove-ABBloat {
    param([string[]]$Names)
    # A remoção roda num PowerShell separado: o módulo Appx costuma falhar dentro de tarefas em segundo plano.
    $script = @'
param([string]$List)
$ErrorActionPreference = 'Continue'
$out = foreach ($n in ($List -split ',')) {
    if (-not $n) { continue }
    $err = $null
    foreach ($pkg in @(Get-AppxPackage -AllUsers -Name $n -ErrorAction SilentlyContinue)) {
        try { Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop }
        catch {
            try { Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop }
            catch { $err = $_.Exception.Message }
        }
    }
    foreach ($pp in @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq $n })) {
        try { Remove-AppxProvisionedPackage -Online -PackageName $pp.PackageName -ErrorAction Stop | Out-Null } catch { if (-not $err) { $err = $_.Exception.Message } }
    }
    $left = @(Get-AppxPackage -Name $n -ErrorAction SilentlyContinue).Count
    [pscustomobject]@{ N = $n; Ok = ($left -eq 0); Err = [string]$err }
}
$out | ConvertTo-Json -Compress
'@
    $tmp = Join-Path $env:TEMP "soapy-debloat-$PID.ps1"
    Set-Content -Path $tmp -Value $script -Encoding UTF8
    $ok = 0; $fail = @(); $why = ''
    try {
        $sys = $(if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { 'Sysnative' } else { 'System32' })
        $ps = Join-Path $env:SystemRoot "$sys\WindowsPowerShell\v1.0\powershell.exe"
        $raw = & $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $tmp -List ($Names -join ',') 2>$null
        $res = @(($raw -join '') | ConvertFrom-Json)
        foreach ($r in $res) {
            if ($r.Ok) { $ok++; Write-ABLog "Debloat: removido $($r.N)" }
            else { $fail += $r.N; if (-not $why -and $r.Err) { $why = $r.Err }; Write-ABLog "Debloat: falha em $($r.N) — $($r.Err)" 'AVISO' }
        }
    } catch {
        $fail = $Names; $why = $_.Exception.Message
        Write-ABLog "Debloat: erro geral — $why" 'AVISO'
    } finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
    $msg = "$ok app(s) removido(s)."
    if ($fail.Count) {
        $msg += " Não removidos: $($fail -join ', ')."
        if ($why) { $msg += " Motivo: $(($why -split "`n")[0].Trim())" }
    }
    return $msg
}

# ---------------------------------------------------------------------
#  Programas na inicialização — liga/desliga do mesmo jeito que o Gerenciador de Tarefas
#  (chaves "StartupApproved"): nada é apagado, dá para religar a qualquer momento.
# ---------------------------------------------------------------------
$Global:AB_StartupApproved = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'

# Peso estimado no início do Windows e na RAM durante o jogo
$Global:ABStartupHeavy = 'steam|epicgames|eadesktop|origin|ubisoft|upc\.exe|uplay|battle\.net|riotclient|discord|spotify|onedrive|teams|slack|zoom|skype|dropbox|googledrive|creative cloud|adobe|ccxprocess|icue|corsair|razer|synapse|lghub|logitech|armoury|armourycrate|steelseries|nzxt|wallpaper|overwolf|opera|chrome|msedge|brave|firefox|whatsapp|telegram|utorrent|qbittorrent|ccleaner|java update|itunes|nahimic'
$Global:ABStartupKeep  = 'securityhealth|windowsdefender|msmpeng|realtek|rtkaud|rthdvcpl|waves|maxxaudio|nvidia|nvcontainer|nvbackend|radeon|amdrs|amd software|igfx|intel|synaptics|elan|bluetooth|antivirus|avast|avg|kaspersky|eset|norton|mcafee|bitdefender|malwarebytes|onboard|touchpad|keyboard'

function Get-ABStartupImpact([string]$Text) {
    if ($Text -match "(?i)$($Global:ABStartupKeep)") { return 'Manter' }
    if ($Text -match "(?i)$($Global:ABStartupHeavy)") { return 'Alto' }
    return 'Médio'
}

function Get-ABStartupState([string]$Hive, [string]$Sub, [string]$Name) {
    $v = Get-ABReg "$Hive\$($Global:AB_StartupApproved)\$Sub" $Name
    if (-not $v -or -not $v.Value) { return $true }
    $b = [byte[]]$v.Value
    return (($b[0] -band 1) -eq 0)
}

function Get-ABStartupItems {
    $out = New-Object System.Collections.Generic.List[object]
    $runs = @(
        @{ Hive = 'HKCU'; Path = 'Software\Microsoft\Windows\CurrentVersion\Run'; Sub = 'Run'; Where = 'Usuário' }
        @{ Hive = 'HKLM'; Path = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Sub = 'Run'; Where = 'Todos os usuários' }
        @{ Hive = 'HKLM'; Path = 'SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Sub = 'Run32'; Where = 'Todos os usuários' }
    )
    foreach ($r in $runs) {
        $k = $null
        try {
            $k = Open-ABRegKey -Path "$($r.Hive)\$($r.Path)"
            if (-not $k) { continue }
            foreach ($n in $k.GetValueNames()) {
                if (-not $n) { continue }
                $cmd = [string]$k.GetValue($n)
                $out.Add([pscustomobject]@{
                    Name = $n; Command = $cmd; Location = $r.Where; Hive = $r.Hive; Sub = $r.Sub; Key = $n
                    Enabled = (Get-ABStartupState $r.Hive $r.Sub $n); Impact = (Get-ABStartupImpact "$n $cmd")
                })
            }
        } catch {} finally { if ($k) { $k.Close() } }
    }
    $folders = @(
        @{ Hive = 'HKCU'; Dir = [Environment]::GetFolderPath('Startup'); Where = 'Pasta Inicializar' }
        @{ Hive = 'HKLM'; Dir = [Environment]::GetFolderPath('CommonStartup'); Where = 'Pasta Inicializar (todos)' }
    )
    foreach ($f in $folders) {
        if (-not $f.Dir -or -not (Test-Path -LiteralPath $f.Dir)) { continue }
        foreach ($file in @(Get-ChildItem -LiteralPath $f.Dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' })) {
            $out.Add([pscustomobject]@{
                Name = [IO.Path]::GetFileNameWithoutExtension($file.Name); Command = $file.FullName; Location = $f.Where
                Hive = $f.Hive; Sub = 'StartupFolder'; Key = $file.Name
                Enabled = (Get-ABStartupState $f.Hive 'StartupFolder' $file.Name); Impact = (Get-ABStartupImpact "$($file.Name)")
            })
        }
    }
    $rank = @{ 'Alto' = 0; 'Médio' = 1; 'Manter' = 2 }
    return @($out | Sort-Object @{ Expression = { -not $_.Enabled } }, @{ Expression = { $rank[$_.Impact] } }, Name)
}

# Liga ou desliga um item (12 bytes: 02 = ligado, 03 = desligado + data, igual ao Gerenciador de Tarefas)
function Set-ABStartupItem($Item, [bool]$Enabled) {
    $path = "$($Item.Hive)\$($Global:AB_StartupApproved)\$($Item.Sub)"
    $bytes = New-Object byte[] 12
    if ($Enabled) { $bytes[0] = 2 }
    else {
        $bytes[0] = 3
        $ft = [BitConverter]::GetBytes((Get-Date).ToFileTimeUtc())
        [Array]::Copy($ft, 0, $bytes, 4, 8)
    }
    # direto na chave: passar byte[] por função do PowerShell desmonta o array
    $k = Open-ABRegKey -Path $path -Create
    try { $k.SetValue([string]$Item.Key, [byte[]]$bytes, [Microsoft.Win32.RegistryValueKind]::Binary) } finally { $k.Close() }
    Write-ABLog "Inicialização: '$($Item.Name)' $(if ($Enabled) { 'ligado' } else { 'desligado' })"
}
