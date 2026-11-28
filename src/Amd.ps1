# =====================================================================
#  Soapy Boost — Central AMD Radeon
#  Diagnóstico de saúde do driver + correções dos problemas mais comuns:
#  driver trocado pelo Windows, versões incompatíveis, timeouts (TDR),
#  MPO, ULPS, economia de energia do PCIe e cache de shaders.
# =====================================================================

$Global:AB_DisplayClass = 'HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'

function Get-ABDisplayAdapters {
    $out = @()
    $k = Open-ABRegKey $Global:AB_DisplayClass
    if (-not $k) { return $out }
    foreach ($n in $k.GetSubKeyNames()) {
        if ($n -notmatch '^\d{4}$') { continue }
        $p = "$($Global:AB_DisplayClass)\$n"
        $desc = Get-ABReg $p 'DriverDesc'
        if (-not $desc) { continue }
        $get = { param($name) $v = Get-ABReg $p $name; if ($v) { [string]$v.Value } else { '' } }
        $out += [pscustomobject]@{
            Key = $p; Desc = [string]$desc.Value
            Provider = (& $get 'ProviderName'); Version = (& $get 'DriverVersion'); Date = (& $get 'DriverDate')
            Inf = (& $get 'InfPath'); Radeon = (& $get 'RadeonSoftwareVersion'); Ulps = (Get-ABReg $p 'EnableUlps')
        }
    }
    $k.Close()
    return $out
}

function Test-ABIsAmdAdapter($a) { return ($a.Provider -match '(?i)Advanced Micro Devices|^AMD|ATI Tech' -or $a.Desc -match '(?i)Radeon|AMD ') }
function Get-ABAmdDisplayKeys { return @(Get-ABDisplayAdapters | Where-Object { Test-ABIsAmdAdapter $_ } | ForEach-Object { $_.Key }) }

function Get-ABAdrenalinVersion {
    foreach ($p in 'HKLM\SOFTWARE\AMD\CN', 'HKLM\SOFTWARE\WOW6432Node\AMD\CN') {
        $k = Open-ABRegKey $p
        if (-not $k) { continue }
        try {
            foreach ($n in $k.GetValueNames()) {
                if ($n -match '(?i)version') {
                    $v = [string]$k.GetValue($n)
                    if ($v -match '^\d{2}\.\d{1,2}\.\d') { return $v }
                }
            }
        } finally { $k.Close() }
    }
    return $null
}

# ---------------------------------------------------------------------
#  Diagnóstico (roda em segundo plano)
# ---------------------------------------------------------------------
function Get-ABGpuHealth {
    $f = New-Object System.Collections.ArrayList
    function Add-F($sev, $title, $text, $fix) { [void]$f.Add([pscustomobject]@{ Sev = $sev; Title = $title; Text = $text; Fix = $fix }) }

    $all = @(Get-ABDisplayAdapters | Where-Object { $_.Desc -notmatch '(?i)Basic Display|Remote|Virtual|Parsec|Hyper-V' })
    $amd = @($all | Where-Object { Test-ABIsAmdAdapter $_ })
    $adrenalinExe = Join-Path $env:ProgramFiles 'AMD\CNext\CNext\RadeonSoftware.exe'
    $adrenalin = Test-Path $adrenalinExe
    $cnVer = Get-ABAdrenalinVersion

    if (-not $amd.Count) {
        Add-F 'info' 'Nenhuma GPU AMD Radeon detectada' 'As correções específicas de AMD ficam desativadas. Os diagnósticos de travamento do driver abaixo continuam valendo para qualquer placa.' $null
    }
    foreach ($a in $amd) {
        $d = $null
        try { $d = [datetime]::ParseExact($a.Date, 'M-d-yyyy', [Globalization.CultureInfo]::InvariantCulture) } catch {}
        if ($a.Provider -and $a.Provider -notmatch '(?i)Advanced Micro Devices|^AMD|ATI Tech') {
            Add-F 'bad' "Driver de terceiros na $($a.Desc)" "Provedor do driver: $($a.Provider). Isso indica um driver instalado pelo Windows Update ou pelo fabricante do notebook — não o driver AMD Adrenalin. É a origem mais comum de travamentos e de recursos faltando." 'reinstall'
        }
        if ($d -and ((Get-Date) - $d).TotalDays -gt 180) {
            Add-F 'warn' "Driver AMD antigo ($($a.Version), de $($d.ToString('dd/MM/yyyy')))" 'A AMD lança correções de estabilidade e desempenho com frequência. Atualize pelo site oficial — de preferência com a reinstalação limpa guiada abaixo.' 'reinstall'
        }
        if (-not $adrenalin) {
            Add-F 'warn' 'AMD Software: Adrenalin Edition não encontrado' 'Sem o Adrenalin você não tem Anti-Lag, FreeSync configurável, cache de shaders e atualizações do driver. Em notebooks, alguns fabricantes bloqueiam — nesse caso use o driver do site da AMD se for compatível.' 'reinstall'
        } elseif ($cnVer -and $a.Radeon -and ($cnVer -ne $a.Radeon)) {
            Add-F 'bad' "Versões incompatíveis: Adrenalin $cnVer × driver $($a.Radeon)" 'O Windows (ou outro instalador) trocou o driver por baixo do Adrenalin. Sintomas: "Radeon Software and driver versions do not match", Adrenalin não abre, telas pretas. Solução: bloquear a troca automática e reinstalar o driver limpo.' 'amd_block_install'
        }
    }
    if ($amd.Count -and $all.Count -gt 1) {
        $ulpsOn = @($amd | Where-Object { -not $_.Ulps -or [int]$_.Ulps.Value -ne 0 }).Count
        if ($ulpsOn) { Add-F 'info' 'Mais de uma GPU e ULPS ligado' 'Com GPU integrada + dedicada (ou duas placas), o modo de energia ultrabaixa (ULPS) é associado a tela preta ao acordar e travamentos. Teste desligá-lo.' 'amd_ulps' }
    }

    # Timeouts do driver (TDR) — evento 4101 no log do Sistema
    $ev = @()
    try { $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 4101; StartTime = (Get-Date).AddDays(-30) } -ErrorAction Stop) } catch {}
    $tdr = $ev.Count
    if ($tdr) {
        $last = $ev[0].TimeCreated
        $drv = ''
        $txt = ($ev | Select-Object -First 5 | ForEach-Object { $_.Message }) -join ' '
        if ($txt -match '(?i)amdkmdag|amdwddmg') { $drv = 'driver AMD (amdkmdag)' } elseif ($txt -match '(?i)nvlddmkm') { $drv = 'driver NVIDIA (nvlddmkm)' } elseif ($txt -match '(?i)igdkmd') { $drv = 'driver Intel' }
        Add-F $(if ($tdr -ge 3) { 'bad' } else { 'warn' }) "O driver de vídeo travou $tdr vez(es) nos últimos 30 dias" "Último: $($last.ToString('dd/MM/yyyy HH:mm'))$(if ($drv) { " — $drv" }). O Windows reiniciou o driver (TDR = tela preta/congelada por alguns segundos, 'driver timeout'). Teste nesta ordem: desfazer overclock/undervolt da GPU no Adrenalin, desativar MPO, desligar a economia de energia do PCIe, reinstalação limpa do driver." 'tdr'
    }
    $wd = @(Get-ChildItem -Path "$env:windir\LiveKernelReports\WATCHDOG" -Filter '*.dmp' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt (Get-Date).AddDays(-30) })
    if ($wd.Count) { Add-F 'warn' "$($wd.Count) relatório(s) de travamento de vídeo (LiveKernelEvent)" 'O Windows registrou travamentos graves da GPU (código 141/117). Geralmente aparecem junto com timeouts do driver ou instabilidade de overclock.' 'tdr' }
    $kp = @()
    try { $kp = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = (Get-Date).AddDays(-30) } -ErrorAction Stop) } catch {}
    if ($kp.Count) { Add-F 'warn' "$($kp.Count) desligamento(s) inesperado(s) em 30 dias" 'O PC reiniciou ou desligou sem aviso. Se acontece jogando: fonte insuficiente/defeituosa, temperatura ou overclock instável (CPU, GPU ou RAM/XMP).' $null }

    # Proteção contra troca de driver
    $soc = Get-ABReg 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching' 'SearchOrderConfig'
    $exw = Get-ABReg 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'ExcludeWUDriversInQualityUpdate'
    if ($amd.Count -and -not (($soc -and [int]$soc.Value -eq 0) -or ($exw -and [int]$exw.Value -eq 1))) {
        Add-F 'warn' 'O Windows pode trocar o seu driver AMD sozinho' 'Ative a proteção abaixo para impedir que o Windows Update ou a instalação automática de dispositivos substituam o Adrenalin.' 'amd_block_install'
    }
    $mpo = Get-ABReg 'HKLM\SOFTWARE\Microsoft\Windows\Dwm' 'OverlayTestMode'
    if ($tdr -and -not ($mpo -and [int]$mpo.Value -eq 5)) { Add-F 'info' 'MPO ligado' 'Com timeouts frequentes, desativar o MPO (Multiplane Overlay) é uma das correções mais eficazes — a própria NVIDIA indica para problemas de MPO, e muitos usuários de Radeon relatam melhora.' 'gpu_mpo' }

    # Driver de chipset (CPU Ryzen)
    $cpu = [string](@(Get-CimInstance Win32_Processor)[0].Name)
    if ($cpu -match 'AMD') {
        $chip = @()
        try { $chip = @(Get-CimInstance Win32_PnPSignedDriver -Filter "Manufacturer LIKE '%Advanced Micro Devices%'" -ErrorAction Stop | Where-Object { $_.DeviceName -match '(?i)PSP|PPM|SMBus|GPIO|I2C|3D V-Cache|PCI' }) } catch {}
        if (-not $chip.Count) { Add-F 'warn' 'Driver de chipset AMD não encontrado' 'Processadores Ryzen precisam do driver de chipset da AMD para gerenciar energia e núcleos corretamente (essencial em Ryzen X3D e 7000/9000). Baixe em amd.com › Drivers › Chipsets.' 'chipset' }
    }

    if (-not @($f | Where-Object { $_.Sev -in 'bad', 'warn' }).Count) { Add-F 'ok' 'Nenhum problema de driver encontrado' 'Driver estável nos últimos 30 dias e sem sinais de troca indevida.' $null }
    $order = @{ bad = 0; warn = 1; info = 2; ok = 3 }
    return [pscustomobject]@{
        Adapters = @($all); AmdCount = $amd.Count; Adrenalin = $adrenalin; AdrenalinVersion = $cnVer; Tdr = $tdr
        Findings = @($f | Sort-Object { $order[$_.Sev] })
    }
}

# ---------------------------------------------------------------------
#  Otimizações / correções (aba AMD Radeon)
# ---------------------------------------------------------------------
Add-ABTweak @{
    Id = 'amd_block_install'; Cat = 'amd'; Level = 'Recomendado'; Needs = 'AMD'
    Title = 'Impedir o Windows de trocar o driver AMD'
    Desc = 'Desliga a busca automática de drivers do Windows (instalação de dispositivos e metadados da internet). O Windows deixa de colocar um driver genérico ou mais antigo por cima do Adrenalin.'
    Gain = 'Elimina a causa nº 1 de problemas com Radeon: versões incompatíveis, Adrenalin que não abre, telas pretas depois de uma atualização do Windows.'
    Warn = 'Dispositivos novos que você conectar não baixam drivers sozinhos. Combine com "Não instalar drivers pelo Windows Update" logo abaixo.'
    Reg = @(
        @{ P = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching'; N = 'SearchOrderConfig'; V = 0; D = 1 }
        @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Device Metadata'; N = 'PreventDeviceMetadataFromNetwork'; V = 1 }
    )
}

Add-ABTweak @{
    Id = 'amd_ulps'; Cat = 'amd'; Level = 'Situacional'; Reboot = $true; Needs = 'AMD'
    Title = 'Desativar ULPS (Ultra Low Power State)'
    Desc = 'O ULPS desliga quase totalmente a GPU AMD quando ociosa. Em alguns sistemas ela não "acorda" direito.'
    Gain = 'Corrige tela preta ao voltar da suspensão/ao abrir jogo, travamentos em PCs com 2 GPUs (integrada + dedicada ou CrossFire) e falhas de overclock no Afterburner.'
    Warn = 'A GPU consome alguns watts a mais em repouso.'
    Laptop = 'Em notebooks com Ryzen + Radeon, reduz a autonomia da bateria.'
    Apply = {
        $ks = Get-ABAmdDisplayKeys
        if (-not $ks.Count) { throw 'Nenhuma GPU AMD encontrada no registro.' }
        foreach ($k in $ks) { Set-ABReg $k 'EnableUlps' 'DWord' 0 }
    }
    Revert = {
        foreach ($k in @($Global:ABState.Keys | Where-Object { $_ -like 'REG|*{4d36e968-e325-11ce-bfc1-08002be10318}*|EnableUlps' })) {
            $parts = $k.Split('|'); Restore-ABReg $parts[1] $parts[2] $null
        }
    }
    Test = {
        $ks = Get-ABAmdDisplayKeys
        if (-not $ks.Count) { return $false }
        foreach ($k in $ks) { if (-not (Test-ABRegValue $k 'EnableUlps' 0)) { return $false } }
        return $true
    }
}

Add-ABTweak @{
    Id = 'amd_aspm'; Cat = 'amd'; Level = 'Situacional'
    Title = 'Desligar economia de energia do PCI Express (ASPM)'
    Desc = 'Impede que o link PCIe entre a placa-mãe e a GPU entre em modo de economia (Gerenciamento de Energia do Estado do Link = Desligado, na tomada).'
    Gain = 'Associado à correção de telas pretas, "driver timeout" e engasgos ao sair do repouso em várias combinações de Radeon e placas-mãe. Vale para NVIDIA também.'
    Warn = 'Alguns watts a mais em repouso.'
    Laptop = 'Afeta só o modo na tomada; na bateria nada muda.'
    Pwr = @( @{ Sub = 'SUB_PCIEXPRESS'; S = 'ASPM'; Ac = 0; Dc = $null } )
}

Add-ABTweak @{
    Id = 'amd_tdr'; Cat = 'amd'; Level = 'Situacional'; Reboot = $true
    Title = 'Dar mais tempo ao driver antes do reset (TDR Delay)'
    Desc = 'Aumenta de 2 para 8 segundos o tempo que o Windows espera a GPU responder antes de reiniciar o driver (chave TdrDelay documentada pela Microsoft).'
    Gain = 'Picos longos (compilação de shaders, cargas pesadas) deixam de virar "driver timeout" e tela preta.'
    Warn = 'Não corrige a causa: num travamento real a imagem fica congelada por até 8 s antes de voltar. Use como paliativo enquanto aplica as outras correções.'
    Reg = @(
        @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; N = 'TdrDelay'; V = 8 }
        @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; N = 'TdrDdiDelay'; V = 10 }
    )
}

Add-ABTweak @{
    Id = 'amd_tool_reinstall'; Cat = 'amd'; Kind = 'Tool'; Level = 'Recomendado'
    Title = 'Reinstalação limpa do driver AMD (guiada)'
    Desc = 'O método que mais resolve problemas de driver Radeon. Siga na ordem — os botões abrem as páginas oficiais da AMD:'
    Gain = 'Remove restos de drivers antigos, do Windows Update e de instalações corrompidas.'
    Warn = 'A tela pisca e fica em baixa resolução durante a instalação. Salve tudo antes.'
}

Add-ABTweak @{
    Id = 'amd_info_adrenalin'; Cat = 'amd'; Kind = 'Info'
    Title = 'Adrenalin: configurações para estabilidade e FPS'
    Body = @'
Se você tem travamentos, tela preta ou "driver timeout", comece por aqui (Adrenalin › Jogos › Gráficos e › Desempenho › Ajuste):

•  Ajuste de desempenho: clique em "Redefinir" — undervolt/overclock instável da GPU é a causa nº 1 de timeouts. Teste estável primeiro, ajuste depois.
•  Sincronização Aprimorada (Enhanced Sync): DESLIGADA — conhecida por causar telas pretas e engasgos.
•  Radeon Boost e Radeon Chill: desligados (alteram resolução/FPS dinamicamente e confundem benchmarks).
•  Radeon Anti-Lag: ligado (Anti-Lag 2 nos jogos compatíveis) — reduz input lag sem custo de FPS.
•  FreeSync: ligado no Adrenalin E no menu do monitor; limite de FPS (Frame Rate Target Control) 3 abaixo do refresh.
•  Radeon Image Sharpening e Radeon Super Resolution: desligue se notar instabilidade.
•  Instant Replay / gravação: desligue se não usa (consome encoder e VRAM).
•  Smart Access Memory (Resizable BAR): mantenha ligado na BIOS com BIOS atualizada — dá FPS em Radeon RX 6000/7000/9000.
•  Cache de sombreador: deixe em "Otimizado pela AMD". Se um jogo começar a ter glitches, use "Redefinir cache de shaders" nesta página.

Ainda instável? Teste a RAM sem XMP/EXPO por um dia e confira se a fonte tem potência e conectores PCIe separados (não use cabo "rabicho" Y em placas de alto consumo).
'@
}

$Global:ABCleaners += @(
    @{
        Id = 'amd_shader_reset'; Cat = 'amd'; Level = 'Situacional'; Button = 'Redefinir'
        Title = 'Redefinir cache de shaders AMD'
        Desc = 'Apaga os caches DirectX, Vulkan e OpenGL do driver Radeon (o mesmo que o botão "Redefinir cache de sombreador" do Adrenalin).'
        Gain = 'Resolve glitches gráficos e travamentos que começaram depois de atualizar o driver ou o jogo.'
        Warn = 'As primeiras partidas depois disso vão ter mais engasgos enquanto os shaders são recompilados.'
        Confirm = 'Os jogos vão recompilar os shaders na próxima vez que abrirem. Continuar?'
        Run = {
            $l = $env:LOCALAPPDATA
            $freed = Clear-ABPaths @("$l\AMD\DxCache", "$l\AMD\DxcCache", "$l\AMD\VkCache", "$l\AMD\GLCache", "$l\AMD\Dx9Cache", "$l\D3DSCache")
            "Cache de shaders AMD redefinido: $(Format-ABSize $freed)"
        }
    }
    @{
        Id = 'gpu_restart_driver'; Cat = 'amd'; Level = 'Situacional'; Button = 'Reiniciar driver'
        Title = 'Reiniciar o driver de vídeo (sem reiniciar o PC)'
        Desc = 'Reinicia a placa de vídeo pelo Gerenciador de Dispositivos (pnputil). Útil quando o Adrenalin parou de abrir, a imagem ficou travada em baixa resolução ou o FreeSync deixou de funcionar.'
        Gain = 'Resolve na hora vários estados "presos" do driver.'
        Warn = 'A tela apaga por alguns segundos. Feche jogos antes.'
        Confirm = 'A tela vai apagar por alguns segundos. Feche os jogos antes de continuar.'
        Run = {
            $devs = @(Get-PnpDevice -Class Display -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'OK' -and $_.FriendlyName -notmatch '(?i)Basic|Remote|Virtual' })
            if (-not $devs.Count) { 'Nenhuma placa de vídeo ativa encontrada.' }
            else {
                $ok = 0
                foreach ($d in $devs) { $o = (pnputil /restart-device "$($d.InstanceId)" 2>&1) | Out-String; if ($LASTEXITCODE -eq 0) { $ok++ } }
                if ($ok) { "Driver reiniciado ($ok dispositivo(s))." } else { 'Seu Windows não suporta reinício pelo pnputil (requer Windows 10 2004+). Use Win+Ctrl+Shift+B.' }
            }
        }
    }
)
