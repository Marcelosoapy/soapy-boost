# =====================================================================
#  Soapy Boost — Verificador de anti-cheat (FACEIT, Gamers Club, Vanguard)
#  Só LÊ o Windows: TPM 2.0, Secure Boot, Integridade da memória (VBS),
#  IOMMU e versão do Windows. Nada é alterado automaticamente.
#  Grátis para todos.
# =====================================================================

# Regras por plataforma (conferidas em 10/12/2026 nas páginas oficiais;
# revisar junto com soapyboost.com.br/anticheat)
#   Req = obrigatório hoje · Soft = a plataforma está ligando aos poucos / pode pedir
$Global:ABAntiCheatRules = @(
    @{ Id = 'faceit';   Name = 'FACEIT';      Req = @('tpm', 'sb');  Soft = @('vbs', 'iommu') }
    @{ Id = 'gc';       Name = 'Gamers Club'; Req = @('sb');         Soft = @('tpm', 'vbs', 'iommu') }
    @{ Id = 'valorant'; Name = 'Valorant';    Req = @();             Soft = @('tpm', 'sb', 'vbs', 'iommu'); Win11Req = @('tpm', 'sb') }
)

# Lê o estado do Windows. Cada item: Ok = $true / $false / $null (não deu para ler)
function Get-ABAntiCheatFacts {
    $f = [ordered]@{}

    # TPM 2.0
    $tpmOk = $null; $tpmTxt = 'Não foi possível ler o TPM.'
    try {
        $t = Get-Tpm -ErrorAction Stop
        $ver = ''
        try { $ver = [string](Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftTpm' -ClassName Win32_Tpm -ErrorAction Stop).SpecVersion } catch {}
        $is2 = ($ver -match '^\s*2\.0') -or (-not $ver -and $t.TpmPresent)
        if (-not $t.TpmPresent) { $tpmOk = $false; $tpmTxt = 'Desligado na BIOS (ou o PC não tem).' }
        elseif (-not $is2) { $tpmOk = $false; $tpmTxt = "Versão $(($ver -split ',')[0].Trim()) — os anti-cheats pedem a 2.0." }
        elseif (-not $t.TpmReady) { $tpmOk = $false; $tpmTxt = 'Presente, mas não está pronto para uso.' }
        else { $tpmOk = $true; $tpmTxt = 'Ativo, versão 2.0.' }
    } catch {}
    $f.tpm = [pscustomobject]@{ Ok = $tpmOk; Text = $tpmTxt }

    # Secure Boot (+ modo UEFI e disco GPT, pré-requisitos)
    $fw = 0; try { $fw = [ABFirmware]::Type() } catch {}
    $gpt = $null
    try {
        $d = @(Get-Disk -ErrorAction Stop | Where-Object { $_.IsBoot -or $_.IsSystem }) | Select-Object -First 1
        if ($d) { $gpt = ([string]$d.PartitionStyle -eq 'GPT') }
    } catch {}
    $sb = $null; try { $sb = [bool](Confirm-SecureBootUEFI -ErrorAction Stop) } catch { if ($fw -eq 1) { $sb = $false } }
    $sbTxt = $(if ($sb -eq $true) { 'Ativado (modo UEFI).' } elseif ($fw -eq 1 -or $gpt -eq $false) { 'Desligado: o Windows está em modo legado (MBR). Converta o disco antes de ligar.' } elseif ($sb -eq $false) { 'Desligado na BIOS.' } else { 'Não foi possível ler o Secure Boot.' })
    $f.sb = [pscustomobject]@{ Ok = $sb; Text = $sbTxt; Legacy = ($fw -eq 1 -or $gpt -eq $false); Uefi = ($fw -eq 2) }

    # VBS / Integridade da memória (HVCI) e virtualização na BIOS
    $vbsOk = $null; $vbsTxt = 'Não foi possível ler a Integridade da memória.'; $dma = $null; $virt = $null
    try {
        $dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction Stop
        $running = ($dg.VirtualizationBasedSecurityStatus -eq 2)
        $hvci = (@($dg.SecurityServicesRunning) -contains 2)
        $vbsOk = ($running -and $hvci)
        $vbsTxt = $(if ($vbsOk) { 'Em execução.' } elseif ($running) { 'A VBS roda, mas a Integridade da memória está desligada.' } else { 'Desligada.' })
        $dma = (@($dg.AvailableSecurityProperties) -contains 3)
    } catch {}
    try {
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $virt = $(if ($cs.HypervisorPresent) { $true } else { [bool](@(Get-CimInstance Win32_Processor -ErrorAction Stop)[0].VirtualizationFirmwareEnabled) })
    } catch {}
    $f.vbs = [pscustomobject]@{ Ok = $vbsOk; Text = $vbsTxt; Virt = $virt }

    # IOMMU (proteção de DMA disponível para o Windows)
    $f.iommu = [pscustomobject]@{ Ok = $dma; Text = $(if ($dma -eq $true) { 'Ativo.' } elseif ($dma -eq $false) { 'Desligado na BIOS (ou sem suporte).' } else { 'Não foi possível ler o IOMMU.' }) }

    # Windows
    $build = 0; $disp = ''
    try { $build = [int](Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).BuildNumber } catch {}
    try { $disp = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).DisplayVersion } catch {}
    $f.win = [pscustomobject]@{ Win11 = ($build -ge 22000); Build = $build; Display = $disp }

    # O próprio Soapy Boost desligou a VBS?
    $own = $false
    try { $t = Get-ABTweak 'sec_vbs'; if ($t) { $own = [bool](Test-ABTweak $t) } } catch {}
    $f.ownVbsOff = $own

    return [pscustomobject]$f
}

# Junta os fatos com as regras: status por plataforma ('ok' | 'warn' | 'bad') e o que falta
function Get-ABAntiCheatVerdict($Facts) {
    $out = @()
    foreach ($r in $Global:ABAntiCheatRules) {
        $req = @($r.Req); $soft = @($r.Soft)
        if ($r.Win11Req -and $Facts.win.Win11) { $req = @($req + $r.Win11Req | Select-Object -Unique); $soft = @($soft | Where-Object { $req -notcontains $_ }) }
        $missReq = @($req | Where-Object { $Facts.$_.Ok -eq $false })
        $missSoft = @($soft | Where-Object { $Facts.$_.Ok -eq $false })
        $unknown = @(($req + $soft) | Where-Object { $null -eq $Facts.$_.Ok })
        $st = $(if ($missReq.Count) { 'bad' } elseif ($missSoft.Count) { 'warn' } else { 'ok' })
        $note = ''
        if ($r.Id -eq 'faceit' -and -not $Facts.win.Win11) { $note = 'Windows 10: a FACEIT aceita até outubro de 2027 (22H2 com atualizações estendidas).'; if ($st -eq 'ok') { $st = 'warn' } }
        $out += [pscustomobject]@{ Id = $r.Id; Name = $r.Name; Status = $st; MissingReq = $missReq; MissingSoft = $missSoft; Unknown = $unknown; Note = $note }
    }
    return $out
}

function Get-ABAntiCheatReport([switch]$Refresh) {
    if ($Refresh -or -not $Global:ABAntiCheatReport) {
        $facts = Get-ABAntiCheatFacts
        $Global:ABAntiCheatReport = [pscustomobject]@{ Facts = $facts; Platforms = @(Get-ABAntiCheatVerdict $facts); At = Get-Date }
        $bad = @($Global:ABAntiCheatReport.Platforms | Where-Object { $_.Status -eq 'bad' } | ForEach-Object { $_.Name })
        try { Set-ABState 'ANTICHEAT_LAST' $(if ($bad.Count) { 'bad:' + ($bad -join ', ') } else { 'ok' }) } catch {}
    }
    return $Global:ABAntiCheatReport
}

# Passo a passo para ligar cada item, com o caminho da BIOS do fabricante quando conhecido
function Get-ABAntiCheatSteps([string]$Id, $Facts) {
    $i = $Global:ABInfo; $amd = ($i -and $i.CPU.Vendor -eq 'AMD')
    $v = $null; try { if ($i) { $v = Get-ABBiosVendor $i } } catch {}
    $vid = $(if ($v) { $v.Id } else { 'generic' })
    switch ($Id) {
        'tpm' {
            if ($amd) { return @('Na BIOS, ative "AMD fTPM" / "Firmware TPM" (geralmente em Advanced > Trusted Computing, Settings > Security ou Advanced > AMD fTPM Configuration).') }
            return @('Na BIOS, ative "Intel PTT" / "Platform Trust Technology" (geralmente em Advanced > PCH-FW Configuration ou Settings > Security).')
        }
        'sb' {
            if ($Facts.sb.Legacy) {
                return @('Seu Windows está em modo legado (MBR). NÃO ligue o Secure Boot antes de converter, senão o PC não inicia.',
                         'Faça backup e, num prompt de administrador, rode "mbr2gpt /validate /allowFullOS" e depois "mbr2gpt /convert /allowFullOS".',
                         'Só depois, na BIOS, desligue o CSM e ligue o Secure Boot.')
            }
            $p = $(switch ($vid) {
                'asus'     { 'Boot > Secure Boot: "OS Type" = Windows UEFI Mode. Se pedir chaves, use "Key Management" > "Install Default Secure Boot Keys".' }
                'msi'      { 'Settings > Advanced > Windows OS Configuration > Secure Boot = Enabled (se pedir, "Restore Factory Keys").' }
                'gigabyte' { 'Boot > "Secure Boot" = Enabled (com "CSM Support" = Disabled). Se pedir, "Restore Factory Keys".' }
                'asrock'   { 'Security > Secure Boot = Enabled (se pedir, "Install Default Secure Boot keys").' }
                default    { 'Procure em Boot ou Security a opção "Secure Boot" = Enabled (com CSM desligado). Se pedir, restaure as chaves de fábrica.' }
            })
            return @($p, 'Se o PC não iniciar depois, volte o Secure Boot para Disabled e atualize a BIOS antes de tentar de novo.')
        }
        'vbs' {
            $s = @()
            if ($Facts.vbs.Virt -eq $false) { $s += 'Ordem certa: 1) ligue a virtualização na BIOS, 2) desfaça o ajuste do Soapy Boost (se estiver ligado), 3) ligue a Integridade da memória no Windows e reinicie.' }
            if ($Facts.ownVbsOff) { $s += 'O ajuste "Desativar VBS e Integridade de Memória" do Soapy Boost está ligado: desfaça ele (botão abaixo) e reinicie.' }
            $s += 'A Integridade da memória pode custar um pouco de FPS em alguns PCs. Se hoje a plataforma ainda não pede, você pode deixar desligada e ligar quando o anti-cheat pedir.'
            if ($Facts.vbs.Virt -eq $false) { $s += $(if ($amd) { 'Na BIOS, ligue "SVM Mode" (ASUS: Advanced > CPU Configuration; MSI: OC > Advanced CPU Configuration; Gigabyte: Tweaker > Advanced CPU Settings).' } else { 'Na BIOS, ligue "Intel Virtualization Technology" / "VT-x" (geralmente em Advanced > CPU Configuration).' }) }
            $s += 'No Windows: Segurança do Windows > Segurança do dispositivo > Isolamento de núcleo > ligue "Integridade da memória" e reinicie. Se o Windows apontar drivers incompatíveis, atualize ou remova esses drivers.'
            return $s
        }
        'iommu' {
            if ($amd) {
                $p = $(switch ($vid) {
                    'asus'     { 'Advanced > AMD CBS > NBIO Common Options > IOMMU = Enabled.' }
                    'msi'      { 'Settings > Advanced > AMD CBS > NBIO Common Options > IOMMU = Enabled.' }
                    'gigabyte' { 'Settings > Miscellaneous > IOMMU = Enabled.' }
                    'asrock'   { 'Advanced > AMD CBS > NBIO Common Options > IOMMU = Enabled.' }
                    default    { 'Procure "IOMMU" (às vezes em AMD CBS > NBIO Common Options) = Enabled.' }
                })
                return @($p)
            }
            return @('Procure "VT-d" / "Intel VT for Directed I/O" (geralmente em Advanced > System Agent (SA) Configuration) = Enabled.')
        }
    }
    return @()
}

# ---------------------------------------------------------------------
#  Interface: bloco no topo da página "Antes da partida"
# ---------------------------------------------------------------------
function Add-ABAntiCheatSection {
    Add-ABSection 'Pronto para o anti-cheat' 'FACEIT, Gamers Club e Valorant (Vanguard) · só lê o Windows, não muda nada · grátis'
    $r = $null
    try { $r = Get-ABAntiCheatReport } catch { Add-ABPage (New-ABStatusCard 'info' 'Não foi possível conferir agora' "O Windows não respondeu às consultas de segurança. Detalhe: $($_.Exception.Message)"); return }
    $f = $r.Facts

    # Quadro das plataformas
    $tiles = ''
    foreach ($p in $r.Platforms) {
        $col = $(switch ($p.Status) { 'ok' { '#3DDC97' } 'warn' { '#FFB547' } default { '#FF5C7A' } })
        $txt = $(switch ($p.Status) {
            'ok'   { '✔  Pronto' }
            'warn' { if ($p.MissingSoft.Count -eq 1) { '⚠  Pode pedir 1 item' } elseif ($p.MissingSoft.Count) { "⚠  Pode pedir $($p.MissingSoft.Count) itens" } else { '⚠  Pronto, com aviso' } }
            default { if ($p.MissingReq.Count -eq 1) { '✖  Falta 1 obrigatório' } else { "✖  Faltam $($p.MissingReq.Count) obrigatórios" } }
        })
        $tiles += "<Border CornerRadius='12' Padding='14,10' Margin='0,0,10,0' Background='#18$($col.Substring(1))' BorderBrush='#55$($col.Substring(1))' BorderThickness='1'><StackPanel><TextBlock Text='$(X $p.Name)' FontSize='12' Foreground='#AEB4CC'/><TextBlock Text='$(X $txt)' FontSize='15' FontWeight='SemiBold' Foreground='$col' Margin='0,2,0,0'/></StackPanel></Border>"
    }
    $head = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <UniformGrid Columns="3">$tiles</UniformGrid>
    <TextBlock x:Name="Note" Style="{DynamicResource Body}" TextWrapping="Wrap" Margin="0,12,0,0"/>
    <WrapPanel Margin="0,12,0,0">
      <Button x:Name="Re" Style="{DynamicResource GhostButton}" Content="Conferir de novo" Margin="0,0,10,6"/>
      <Button x:Name="Guide" Style="{DynamicResource GhostButton}" Content="O que cada plataforma pede" Margin="0,0,10,6"/>
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $notes = @($r.Platforms | Where-Object { $_.Note } | ForEach-Object { $_.Note } | Select-Object -Unique)
    $notes += "Conferido às $($r.At.ToString('HH:mm')). As plataformas ligam requisitos aos poucos: «Pode pedir» quer dizer que hoje nem todo jogador é cobrado, mas é melhor deixar pronto."
    $head.FindName('Note').Text = ($notes -join "`n")
    $head.FindName('Re').Add_Click({ $Global:ABAntiCheatReport = $null; Show-ABPage 'focus' })
    $head.FindName('Guide').Add_Click({ Start-Process 'https://soapyboost.com.br/anticheat' })
    Add-ABPage $head

    # Um cartão por requisito
    $names = [ordered]@{ tpm = 'TPM 2.0'; sb = 'Secure Boot'; vbs = 'Integridade da memória (VBS)'; iommu = 'IOMMU' }
    foreach ($k in $names.Keys) {
        $it = $f.$k
        $who = @($r.Platforms | Where-Object { $_.MissingReq -contains $k } | ForEach-Object { $_.Name })
        $st = $(if ($it.Ok -eq $true) { 'ok' } elseif ($it.Ok -eq $false -and $who.Count) { 'bad' } elseif ($it.Ok -eq $false) { 'warn' } else { 'info' })
        $txt = $it.Text
        if ($who.Count) { $txt += " Obrigatório para: $($who -join ', ')." }
        if ($it.Ok -eq $false) { $txt += "`n`n• " + ((Get-ABAntiCheatSteps $k $f) -join "`n• ") }
        $card = New-ABStatusCard $st $names[$k] $txt
        $act = $card.FindName('Act')
        if ($it.Ok -eq $false) {
            if ($k -eq 'vbs') {
                if ($f.ownVbsOff) {
                    [void](Add-ABButton $act 'Desfazer «Desativar VBS»' {
                        $res = Invoke-ABTweak (Get-ABTweak 'sec_vbs') -Revert
                        if ($res.Ok) { Show-ABToast '✔  VBS religada. Reinicie o PC para valer.' 'ok' } else { Show-ABToast "Não foi possível desfazer: $($res.Error)" 'err' }
                        $Global:ABAntiCheatReport = $null; Show-ABPage 'focus'
                    } $null -Primary)
                }
                [void](Add-ABButton $act 'Abrir Isolamento de núcleo' { Start-Process 'windowsdefender://coreisolation' })
            }
            if ($k -ne 'vbs' -or $f.vbs.Virt -eq $false) {
                if ($f.sb.Uefi) {
                    [void](Add-ABButton $act 'Reiniciar direto na BIOS' {
                        if (-not (Show-ABDialog 'Reiniciar na BIOS agora?' "Salve o que estiver aberto. O PC reinicia em 5 segundos e abre direto a tela da BIOS/UEFI.`n`nSe algo der errado (o PC não ligar), entre de novo na BIOS e use «Load Optimized Defaults» (geralmente F5 ou F9)." 'Reiniciar agora' 'Cancelar')) { return }
                        if (-not (Restart-ABToBios)) { Show-ABToast 'O Windows não aceitou reiniciar na BIOS. Use a tecla indicada ao ligar o PC.' 'err' }
                    })
                }
            }
        }
        Add-ABPage $card
    }
}

# Cartão no Painel: convite enquanto nunca conferiu; aviso se a última conferência achou item obrigatório faltando.
# Usa o resultado guardado: não roda as consultas ao abrir o Painel.
function Add-ABAntiCheatDashCard {
    $last = [string](Get-ABState 'ANTICHEAT_LAST')
    if ($last -eq 'ok') { return }
    if ($last -like 'bad:*') { $c = New-ABStatusCard 'warn' 'Anti-cheat: falta item obrigatório' "Na última conferência faltou algo para: $($last.Substring(4)). Sem isso o anti-cheat não deixa entrar na partida." }
    else { $c = New-ABStatusCard 'info' 'Joga FACEIT, Gamers Club ou Valorant?' 'Confira em segundos se o seu PC passa nos requisitos do anti-cheat (TPM 2.0, Secure Boot, Integridade da memória e IOMMU). É grátis e não muda nada no PC.' }
    [void](Add-ABButton $c.FindName('Act') 'Conferir agora' { Show-ABPage 'focus' } $null -Primary)
    Add-ABPage $c
}
