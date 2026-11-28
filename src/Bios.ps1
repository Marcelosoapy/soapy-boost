# =====================================================================
#  Soapy Boost — BIOS / UEFI
#  O Windows não consegue (com segurança) mudar opções da BIOS: elas ficam num chip
#  da placa-mãe e cada fabricante usa menus próprios. Então o Soapy Boost:
#    1. detecta a placa-mãe e o estado atual (XMP/EXPO, Resizable BAR, UEFI, Secure Boot...)
#    2. mostra o passo a passo exato para o fabricante encontrado
#    3. reinicia o PC direto na BIOS com um clique
# =====================================================================

if (-not ('ABFirmware' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class ABFirmware {
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetFirmwareType(out uint type);
    // 1 = BIOS legado, 2 = UEFI, 0 = desconhecido
    public static int Type() { uint t; try { if (GetFirmwareType(out t)) return (int)t; } catch { } return 0; }
}
'@
}

# ---------------------------------------------------------------------
#  Guias por fabricante (caminhos de menu das BIOS atuais)
# ---------------------------------------------------------------------
$Global:ABBiosVendors = @(
    @{ Id = 'asus'; Match = 'ASUS'; Name = 'ASUS (ROG / TUF / Prime / ProArt)'; Key = 'Del ou F2'
       Advanced = 'Se abrir o "EZ Mode", aperte F7 para o modo avançado.'; Save = 'F10 e confirme "OK".'
       Support = 'https://www.asus.com/br/support/'
       XMP = @('Vá em "Ai Tweaker".', 'Em "Ai Overclock Tuner" escolha "XMP I" (Intel) ou "EXPO I" (AMD, DDR5). Em placas antigas: "D.O.C.P.".')
       ReBar = @('Vá em "Advanced" > "PCI Subsystem Settings".', '"Above 4G Decoding" = Enabled.', '"Re-Size BAR Support" = Auto ou Enabled.')
       Csm = @('Vá em "Boot" > "CSM (Compatibility Support Module)".', '"Launch CSM" = Disabled.')
       Pbo = @('AMD: "Ai Tweaker" > "Precision Boost Overdrive" = Auto/Enabled (opcional; aumenta o boost com mais temperatura).') }
    @{ Id = 'msi'; Match = 'Micro-Star|MSI'; Name = 'MSI (MEG / MPG / MAG / PRO)'; Key = 'Del'
       Advanced = 'Se abrir o "EZ Mode", aperte F7 para o modo avançado.'; Save = 'F10 e confirme "Yes".'
       Support = 'https://br.msi.com/support'
       XMP = @('No EZ Mode, clique no botão "XMP" / "EXPO" no topo da tela. OU', 'Modo avançado: "OC" > "Extreme Memory Profile (XMP)" / "A-XMP" / "EXPO" = Profile 1.')
       ReBar = @('Vá em "Settings" > "Advanced" > "PCI Subsystem Settings".', '"Above 4G memory / Crypto Currency mining" = Enabled.', '"Re-Size BAR Support" = Enabled.')
       Csm = @('"Settings" > "Advanced" > "Windows OS Configuration".', '"BIOS UEFI/CSM Mode" = UEFI.')
       Pbo = @('AMD: "OC" > "Precision Boost Overdrive" = Enabled (opcional).') }
    @{ Id = 'gigabyte'; Match = 'Gigabyte|AORUS'; Name = 'Gigabyte / AORUS'; Key = 'Del'
       Advanced = 'Se abrir o "Easy Mode", aperte F2 para o modo avançado.'; Save = 'F10 e confirme "Yes".'
       Support = 'https://www.gigabyte.com/br/Support'
       XMP = @('Vá em "Tweaker".', '"Extreme Memory Profile (X.M.P.)" = Profile1 (em AMD DDR5 pode aparecer "EXPO").')
       ReBar = @('Vá em "Settings" > "IO Ports".', '"Above 4G Decoding" = Enabled.', '"Re-Size BAR Support" = Auto.')
       Csm = @('Vá em "Boot".', '"CSM Support" = Disabled.')
       Pbo = @('AMD: "Tweaker" > "Advanced CPU Settings" > "Precision Boost Overdrive" = Enabled (opcional).') }
    @{ Id = 'asrock'; Match = 'ASRock'; Name = 'ASRock'; Key = 'F2 ou Del'
       Advanced = 'Se abrir o "Easy Mode", aperte F6 para o modo avançado.'; Save = 'F10 e confirme "Yes".'
       Support = 'https://www.asrock.com/support/index.asp'
       XMP = @('Vá em "OC Tweaker" > "DRAM Configuration".', '"Load XMP Setting" / "Load EXPO Profile" = Profile 1.')
       ReBar = @('Vá em "Advanced" > "PCI Configuration" (ou "Chipset Configuration").', '"Above 4G Decoding" = Enabled.', '"Re-Size BAR Support" / "C.A.M. (Clever Access Memory)" = Enabled.')
       Csm = @('Vá em "Boot" > "CSM".', '"CSM" = Disabled.')
       Pbo = @('AMD: "OC Tweaker" > "Precision Boost Overdrive" = Enabled (opcional).') }
    @{ Id = 'biostar'; Match = 'BIOSTAR'; Name = 'Biostar'; Key = 'Del'
       Advanced = ''; Save = 'F10 e confirme.'; Support = 'https://www.biostar.com.tw/app/en/support/'
       XMP = @('Vá em "O.N.E." (ou "Tweaker") > "Memory".', '"XMP Profile" / "EXPO" = Profile 1.')
       ReBar = @('"Advanced" > "PCI Subsystem Settings": "Above 4G Decoding" e "Re-Size BAR" = Enabled.')
       Csm = @('"Boot": "CSM" = Disabled.')
       Pbo = @() }
    @{ Id = 'dell'; Match = 'Dell|Alienware'; Name = 'Dell / Alienware'; Key = 'F2 (aperte várias vezes ao ligar)'; Oem = $true
       Advanced = ''; Save = '"Apply" e depois "Exit".'; Support = 'https://www.dell.com/support/home/pt-br' }
    @{ Id = 'hp'; Match = 'HP|Hewlett'; Name = 'HP / OMEN / Victus'; Key = 'Esc e depois F10'; Oem = $true
       Advanced = ''; Save = 'F10 e confirme.'; Support = 'https://support.hp.com/br-pt' }
    @{ Id = 'lenovo'; Match = 'LENOVO'; Name = 'Lenovo / Legion / IdeaPad'; Key = 'F2 (ThinkPad: F1) — ou o botão "Novo" com o PC desligado'; Oem = $true
       Advanced = ''; Save = 'F10 e confirme.'; Support = 'https://pcsupport.lenovo.com/br/pt' }
    @{ Id = 'acer'; Match = 'Acer'; Name = 'Acer / Predator / Nitro'; Key = 'F2'; Oem = $true
       Advanced = ''; Save = 'F10 e confirme.'; Support = 'https://www.acer.com/br-pt/support' }
    @{ Id = 'samsung'; Match = 'Samsung'; Name = 'Samsung'; Key = 'F2'; Oem = $true
       Advanced = ''; Save = 'F10 e confirme.'; Support = 'https://www.samsung.com/br/support/' }
    @{ Id = 'positivo'; Match = 'Positivo|Vaio'; Name = 'Positivo / Vaio'; Key = 'Del ou F2'; Oem = $true
       Advanced = ''; Save = 'F10 e confirme.'; Support = 'https://www.meupositivo.com.br/' }
)

function Get-ABBiosVendor($Info) {
    $hay = "$($Info.Board.Maker) $($Info.Board.System)"
    foreach ($v in $Global:ABBiosVendors) { if ($hay -match $v.Match) { return $v } }
    return @{ Id = 'generic'; Name = $(if ($Info.Board.Maker) { $Info.Board.Maker } else { 'Fabricante não identificado' }); Key = 'Del, F2, F10 ou Esc (aparece na tela ao ligar)'
              Advanced = ''; Save = 'F10 e confirme.'; Support = ''
              XMP = @('Procure em menus chamados "OC", "Tweaker", "Overclocking" ou "Memory".', 'Ative "XMP", "EXPO" ou "DOCP" no Profile 1.')
              ReBar = @('Procure em "Advanced" > "PCI".', 'Ative "Above 4G Decoding" e "Re-Size BAR".')
              Csm = @('Procure "CSM" ou "Boot Mode" e deixe em UEFI.')
              Pbo = @() }
}

# Resizable BAR: NVIDIA pelo tamanho da BAR1 (nvidia-smi); AMD pelo Smart Access Memory (ADLX)
function Get-ABReBarState($Info) {
    $nv = @($Info.GPUs | Where-Object { $_.Vendor -eq 'NVIDIA' -and -not $_.Integrated })
    $amd = @($Info.GPUs | Where-Object { $_.Vendor -eq 'AMD' -and -not $_.Integrated })
    if ($nv.Count) {
        $smi = @("$env:ProgramFiles\NVIDIA Corporation\NVSMI\nvidia-smi.exe", "$env:windir\System32\nvidia-smi.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
        if ($smi) {
            try {
                $txt = (& $smi -q -d MEMORY 2>$null) | Out-String
                $m = [regex]::Match($txt, 'BAR1 Memory Usage\s+Total\s*:\s*(\d+)\s*MiB')
                if ($m.Success) { return [pscustomobject]@{ Known = $true; On = ([int]$m.Groups[1].Value -gt 512); How = "BAR1 = $($m.Groups[1].Value) MiB (nvidia-smi)" } }
            } catch {}
        }
    }
    if ($amd.Count -and (Test-Path (Get-ABAmdToolPath))) {
        try {
            $s = Get-ABAmdState
            if ($s.ok -and $s.sam.sup) { return [pscustomobject]@{ Known = $true; On = [bool]$s.sam.on; How = 'AMD Smart Access Memory (ADLX)' } }
        } catch {}
    }
    return [pscustomobject]@{ Known = $false; On = $false; How = '' }
}

function Get-ABBiosReport {
    $i = $Global:ABInfo
    if (-not $i) { $i = Get-ABSystemInfo; $Global:ABInfo = $i }
    $v = Get-ABBiosVendor $i
    $checks = New-Object System.Collections.ArrayList
    function Add-C($id, $title, $status, $detail, $steps) { [void]$checks.Add([pscustomobject]@{ Id = $id; Title = $title; Status = $status; Detail = $detail; Steps = @($steps) }) }
    $oem = [bool]$v.Oem -or $i.Power.Laptop

    # Modo de firmware
    $fw = [ABFirmware]::Type()
    if ($fw -eq 2) { Add-C 'uefi' 'Modo UEFI' 'ok' 'O Windows está instalado em modo UEFI — necessário para Resizable BAR e Secure Boot.' @() }
    elseif ($fw -eq 1) { Add-C 'uefi' 'Modo BIOS legado (CSM)' 'warn' 'O Windows foi instalado em modo legado (MBR). Resizable BAR e Secure Boot exigem UEFI. Não desligue o CSM antes de converter o disco para GPT (mbr2gpt) — senão o Windows não inicia.' (@('Converter exige cuidado: faça backup e use "mbr2gpt /validate /allowFullOS" e depois "mbr2gpt /convert /allowFullOS" num prompt de administrador.', 'Só depois desligue o CSM na BIOS:') + @($v.Csm)) }

    # XMP / EXPO
    if (-not $oem -and $i.RAM.Configured) {
        $low = ($i.RAM.Type -eq 'DDR4' -and $i.RAM.Configured -le 2666) -or ($i.RAM.Type -eq 'DDR5' -and $i.RAM.Configured -le 4800)
        $prof = $(if ($i.CPU.Vendor -eq 'AMD' -and $i.RAM.Type -eq 'DDR5') { 'EXPO' } else { 'XMP' })
        if ($low) { Add-C 'xmp' "Memória sem $prof (provável)" 'warn' "A RAM ($($i.RAM.Type)) está a $($i.RAM.Configured) MT/s, a velocidade padrão de fábrica. Se o seu kit é vendido como mais rápido (ex.: DDR4 3200/3600, DDR5 6000), ativar o perfil $prof é o ganho mais fácil da BIOS: mais FPS e 1% low melhor, principalmente em Ryzen." $v.XMP }
        else { Add-C 'xmp' "Memória a $($i.RAM.Configured) MT/s" 'ok' "A RAM já está acima da velocidade padrão: o perfil $prof (ou um ajuste manual) está ativo." @() }
    } elseif ($oem) {
        Add-C 'xmp' "Memória: $($i.RAM.Configured) MT/s" 'info' 'Notebooks e PCs de marca normalmente não têm opção de XMP: a velocidade é fixa. O que mais importa aqui é ter 2 pentes (dual channel).' @()
    }
    if ($i.RAM.Modules -eq 1) { Add-C 'dual' 'Apenas 1 pente de RAM' 'warn' 'Em single channel a memória tem metade da largura de banda. Adicionar um segundo pente igual é um upgrade barato com ganho grande. Na placa-mãe, use os slots indicados no manual (normalmente A2 e B2, o 2º e o 4º a partir da CPU).' @() }

    # Resizable BAR
    $rb = Get-ABReBarState $i
    $dGpu = @($i.GPUs | Where-Object { -not $_.Integrated })
    if ($dGpu.Count) {
        if ($rb.Known -and $rb.On) { Add-C 'rebar' 'Resizable BAR / Smart Access Memory ativo' 'ok' "A CPU acessa toda a memória da placa de vídeo de uma vez. ($($rb.How))" @() }
        elseif ($rb.Known) { Add-C 'rebar' 'Resizable BAR desligado' 'warn' "Com Resizable BAR (AMD: Smart Access Memory) muitos jogos ganham de 3% a 10% de FPS. Requer placa de vídeo RTX 30+/RX 5000+ (ou Intel Arc), CPU Ryzen 3000+/Intel 10ª geração+, BIOS atualizada e Windows em UEFI. ($($rb.How))" $(if ($oem) { @('Em notebooks e PCs de marca a opção só existe se o fabricante liberou via atualização de BIOS: atualize a BIOS pelo app do fabricante.') } else { @($v.ReBar) + @('O CSM precisa estar desligado (modo UEFI):') + @($v.Csm) }) }
        else { Add-C 'rebar' 'Resizable BAR: não foi possível confirmar' 'info' 'Confira no painel da placa: NVIDIA — Painel de Controle > Ajuda > Informações do sistema > "Resizable BAR"; AMD — AMD Software > Desempenho > Ajuste > "Smart Access Memory". Se estiver desligado:' $(if ($oem) { @('Atualize a BIOS pelo app do fabricante; nem todo notebook tem essa opção.') } else { $v.ReBar }) }
    }

    # Virtualização (pode ficar ligada; é necessária para WSL, emuladores Android e alguns anti-cheats)
    $virt = $null
    try {
        $cs = Get-CimInstance Win32_ComputerSystem
        if ($cs.HypervisorPresent) { $virt = $true } else { $virt = [bool](@(Get-CimInstance Win32_Processor)[0].VirtualizationFirmwareEnabled) }
    } catch {}
    if ($null -ne $virt) {
        if ($virt) { Add-C 'virt' 'Virtualização (SVM / VT-x) ligada' 'ok' 'Necessária para emuladores de Android, WSL e alguns anti-cheats (ex.: Valorant com VBS). Não afeta o FPS: pode deixar ligada.' @() }
        else { Add-C 'virt' 'Virtualização (SVM / VT-x) desligada' 'info' 'Não afeta o FPS. Só ligue se for usar emulador de Android (BlueStacks, LDPlayer), WSL ou se um jogo pedir.' @($(if ($i.CPU.Vendor -eq 'AMD') { 'Procure "SVM Mode" (ASUS: Advanced > CPU Configuration; MSI: OC > Advanced CPU Configuration; Gigabyte: Tweaker > Advanced CPU Settings) = Enabled.' } else { 'Procure "Intel Virtualization Technology" / "VT-x" (normalmente em Advanced > CPU Configuration) = Enabled.' })) }
    }

    # Secure Boot e TPM (exigidos por Windows 11 e por anti-cheats como Vanguard / FACEIT / Battlefield 6)
    $sb = $null; try { $sb = Confirm-SecureBootUEFI -ErrorAction Stop } catch {}
    $tpm = $null; try { $tpm = Get-Tpm -ErrorAction Stop } catch {}
    if ($sb -eq $true) { Add-C 'sb' 'Secure Boot ligado' 'ok' 'Exigido por alguns anti-cheats recentes (Valorant/Vanguard, Battlefield 6, FACEIT). Não afeta o FPS.' @() }
    elseif ($sb -eq $false) { Add-C 'sb' 'Secure Boot desligado' 'info' 'Não muda o FPS, mas jogos como Valorant (Vanguard), Battlefield 6 e FACEIT podem exigir. Requer modo UEFI e CSM desligado.' @('Procure em "Boot" > "Secure Boot" (ASUS: "OS Type" = Windows UEFI Mode; MSI/Gigabyte/ASRock: "Secure Boot" = Enabled; se pedir, use "Restore Factory Keys").') }
    if ($tpm) {
        if ($tpm.TpmPresent -and $tpm.TpmReady) { Add-C 'tpm' 'TPM 2.0 ativo' 'ok' 'Necessário para o Windows 11 e para alguns anti-cheats.' @() }
        elseif (-not $tpm.TpmPresent) { Add-C 'tpm' 'TPM desligado' 'info' 'Necessário para o Windows 11 e para alguns anti-cheats.' @($(if ($i.CPU.Vendor -eq 'AMD') { 'Ative "AMD fTPM" / "Firmware TPM" (normalmente em Advanced > Trusted Computing ou Settings > Security).' } else { 'Ative "Intel PTT" / "Platform Trust Technology" (normalmente em Advanced > PCH-FW Configuration ou Settings > Security).' })) }
    }

    # Idade da BIOS
    $age = $null
    if ($i.Board.BIOSDate) { try { $age = ((Get-Date) - [datetime]$i.Board.BIOSDate).Days } catch {} }
    if ($null -ne $age -and $age -gt 730) {
        Add-C 'update' "BIOS de $(([datetime]$i.Board.BIOSDate).ToString('MM/yyyy'))" 'warn' 'BIOS com mais de 2 anos. Atualizações trazem suporte a Resizable BAR, correções de estabilidade da memória (XMP/EXPO), novos microcódigos e segurança. Faça com o PC na tomada e sem desligar no meio.' @("Baixe a versão mais nova na página de suporte do fabricante (busque por: $($i.Board.Model)).", 'Use o atualizador da própria BIOS (ASUS EZ Flash, MSI M-Flash, Gigabyte Q-Flash, ASRock Instant Flash) com o arquivo num pendrive em FAT32.', 'Depois de atualizar, a BIOS volta ao padrão: ative o XMP/EXPO e o Resizable BAR de novo.')
    } elseif ($null -ne $age) {
        Add-C 'update' "BIOS $($i.Board.BIOS)" 'ok' "Versão de $(([datetime]$i.Board.BIOSDate).ToString('MM/yyyy')). Atualize apenas se o fabricante listar correções que te interessem." @()
    }

    # Extra para Ryzen
    if (-not $oem -and $i.CPU.Vendor -eq 'AMD' -and $v.Pbo -and @($v.Pbo).Count) {
        Add-C 'pbo' 'Ryzen: Precision Boost Overdrive (opcional)' 'info' 'O PBO deixa o processador ficar mais tempo em clocks altos se houver refrigeração. Ganho pequeno (2–5%) e mais temperatura; deixe desligado se o cooler for o de fábrica. Em Ryzen X3D, não ative overclock manual.' $v.Pbo
    }

    return [pscustomobject]@{
        Vendor = $v; Oem = $oem; Firmware = $fw
        Board = "$($i.Board.Maker) $($i.Board.Model)".Trim(); System = $i.Board.System
        BIOS = $i.Board.BIOS; BIOSDate = $i.Board.BIOSDate
        Checks = @($checks)
    }
}

# Reinicia direto na tela da BIOS/UEFI (Windows 10/11, modo UEFI)
function Restart-ABToBios {
    & shutdown.exe /r /fw /t 5 /c "Soapy Boost: reiniciando na BIOS" 2>&1 | Out-Null
    return ($LASTEXITCODE -eq 0)
}
