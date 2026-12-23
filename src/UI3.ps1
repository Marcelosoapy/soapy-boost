# =====================================================================
#  Soapy Boost — Interface: Minha conta, planos e atualizações
# =====================================================================

function Show-ABUpgrade([string]$What) {
    $txt = "«$What» faz parte do plano Pro.`n`n" +
        "No Grátis você tem as 10 otimizações essenciais, limpeza básica, monitor e 3 sessões de jogo para testar.`n`n" +
        "O Pro libera todas as otimizações, o painel do driver NVIDIA/AMD, perfis prontos, sessão de jogo ilimitada, ajustes por jogo, central AMD, limpezas avançadas, histórico de benchmarks e exportar/importar.`n`n" +
        "Já assinou? Gere o código na sua conta do site e cole em «Minha conta»."
    $r = Show-ABChoice 'Recurso do plano Pro ✨' $txt @('Ver planos e assinar', 'Já tenho um código de ativação', 'Agora não') '' 0
    if ($r -eq 0) { Start-Process $Global:AB_Config.PricingUrl }
    elseif ($r -eq 1) { Select-ABNav 'account' }
}

function Update-ABPlanChip {
    $plan = $(if (Test-ABPro) { $Global:ABLicense.PlanName } else { 'Grátis' })
    $Global:UI.FooterInfo.Text = "Soapy Boost v$(Get-ABAppVersion)  ·  $plan"
}

function Build-ABAccountPage {
    $l = $Global:ABLicense
    $pro = Test-ABPro
    $mid = Get-ABMachineId
    $planTxt = $(if ($pro) { $l.PlanName } else { 'Grátis' })
    $exp = $(if ($pro -and $l.Exp) { "Válida até $($l.Exp.ToString('dd/MM/yyyy'))" } elseif ($pro) { 'Sem data de expiração' } else { "$($Global:ABFreeTweaks.Count) otimizações liberadas  ·  $(Get-ABSessionTrialsLeft) de $($Global:ABFreeSessionTrials) sessões de jogo de teste" })
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="$(if ($pro) { '#66FACC15' } else { '#4422D3EE' })">
  <StackPanel>
    <TextBlock Text="SEU PLANO" Style="{DynamicResource Muted}" FontWeight="SemiBold"/>
    <TextBlock Text="$(X $planTxt)" FontSize="28" FontWeight="Bold" Foreground="$(if ($pro) { '#FACC15' } else { '#22D3EE' })" Margin="0,4,0,2"/>
    <TextBlock Text="$(X $exp)" Style="{DynamicResource Body}"/>
    $(if ($pro -and $l.Email) { "<TextBlock Text='$(X $l.Email)' Style='{DynamicResource Muted}' Margin='0,4,0,0'/>" })
    <WrapPanel Margin="0,16,0,0">
      $(if (-not $pro) { '<Button x:Name="Plans" Style="{DynamicResource PrimaryButton}" Content="✨  Ver planos Pro" Margin="0,0,10,8"/>' } else { '<Button x:Name="Plans" Style="{DynamicResource GhostButton}" Content="Gerenciar assinatura" Margin="0,0,10,8"/>' })
      $(if ($pro) { '<Button x:Name="Rm" Style="{DynamicResource GhostButton}" Content="Remover licença deste PC" Margin="0,0,10,8"/>' })
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $card.FindName('Plans').Add_Click({ Start-Process $Global:AB_Config.PricingUrl })
    $rm = $card.FindName('Rm')
    if ($rm) {
        $rm.Add_Click({
            if (Show-ABDialog 'Remover licença?' 'O Soapy Boost volta ao plano Grátis neste PC. As otimizações do Pro que estiverem aplicadas serão desfeitas (as gratuitas continuam). Você pode ativar de novo depois gerando um código na sua conta.' 'Remover' 'Cancelar') {
                Remove-ABLicense; Update-ABPlanChip
                $n = Invoke-ABRevertProOnly -Quiet
                Show-ABPage 'account'
                Show-ABToast $(if ($n) { "Licença removida. $n otimizações do Pro foram desfeitas." } else { 'Licença removida deste PC.' }) 'ok'
            }
        })
    }
    Add-ABPage $card

    $act = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Text="Ativar o Pro" Style="{DynamicResource CardTitle}" Margin="0,0,0,6"/>
    <TextBlock Style="{DynamicResource Body}" Text="Depois da compra, entre na sua conta no site, cole o ID deste PC e clique em «Gerar código». Cole aqui o código (começa com SB1). Nas assinaturas, ele se renova sozinho."/>
    <TextBlock Text="ID deste PC" Style="{DynamicResource Muted}" Margin="0,14,0,4"/>
    <WrapPanel>
      <TextBox x:Name="Mid" Style="{DynamicResource Input}" Width="230" IsReadOnly="True" FontFamily="Consolas" Margin="0,0,10,8"/>
      <Button x:Name="Cp" Style="{DynamicResource GhostButton}" Content="Copiar" Margin="0,0,10,8"/>
      <Button x:Name="Acc" Style="{DynamicResource GhostButton}" Content="Abrir minha conta no site" Margin="0,0,10,8"/>
    </WrapPanel>
    <TextBlock Text="Código de ativação" Style="{DynamicResource Muted}" Margin="0,8,0,4"/>
    <TextBox x:Name="Tok" Style="{DynamicResource Input}" Height="70" TextWrapping="Wrap" AcceptsReturn="False" VerticalContentAlignment="Top" FontFamily="Consolas" FontSize="11"/>
    <WrapPanel Margin="0,10,0,0">
      <Button x:Name="Go" Style="{DynamicResource PrimaryButton}" Content="Ativar" Margin="0,0,10,8"/>
    </WrapPanel>
    <TextBlock x:Name="Res" Style="{DynamicResource Body}" Visibility="Collapsed" Margin="0,4,0,0"/>
  </StackPanel>
</Border>
"@
    $act.FindName('Mid').Text = $mid
    $act.FindName('Cp').Add_Click({ [System.Windows.Clipboard]::SetText((Get-ABMachineId)); Show-ABToast 'ID do PC copiado.' 'ok' })
    $act.FindName('Acc').Add_Click({ [System.Windows.Clipboard]::SetText((Get-ABMachineId)); Show-ABToast 'ID do PC copiado. Cole no site para gerar o código.' 'ok'; Start-Process $Global:AB_Config.AccountUrl })
    $go = $act.FindName('Go')
    $go.DataContext = @{ Tok = $act.FindName('Tok'); Res = $act.FindName('Res') }
    $go.Add_Click({
        $c = $this.DataContext
        $r = Set-ABLicenseToken $c.Tok.Text
        $c.Res.Visibility = 'Visible'
        if ($r.Valid) {
            Update-ABPlanChip
            Show-ABToast "✨  $($r.PlanName) ativado. Obrigado por apoiar o Soapy Boost!" 'ok'
            Show-ABPage 'account'
        } else { $c.Res.Foreground = B '#FF5C7A'; $c.Res.Text = "✖  $($r.Reason)" }
    })
    Add-ABPage $act

    $cmp = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Text="Grátis × Pro" Style="{DynamicResource CardTitle}" Margin="0,0,0,10"/>
    <Grid x:Name="G">
      <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="110"/><ColumnDefinition Width="110"/></Grid.ColumnDefinitions>
    </Grid>
  </StackPanel>
</Border>
"@
    $g = $cmp.FindName('G')
    $rows = @(
        @('', 'GRÁTIS', 'PRO'),
        @('Otimizações essenciais (10)', '✔', '✔'),
        @("Todas as otimizações ($(@($Global:ABTweaks | Where-Object { $_.Kind -eq 'Toggle' }).Count))", '—', '✔'),
        @('Limpeza de temporários, lixeira e DNS', '✔', '✔'),
        @('Limpezas avançadas e manutenção', '—', '✔'),
        @('Monitor ao vivo e benchmark', '✔', '✔'),
        @('Teste de estresse (CPU, RAM, SSD e GPU)', '✔', '✔'),
        @('Contador de FPS no jogo + Ctrl+Alt+F', '✔', '✔'),
        @('Histórico de benchmarks', "Últimos $($Global:ABFreeBenchKeep)", 'Ilimitado'),
        @('Sessão de jogo automática', "$($Global:ABFreeSessionTrials) testes", 'Ilimitada'),
        @('Perfis prontos e ajustes por jogo', '—', '✔'),
        @('Central AMD Radeon', 'Diagnóstico', 'Completa'),
        @('Painel do driver NVIDIA / AMD', 'Ver', 'Alterar'),
        @('Guia da BIOS para a sua placa-mãe', '✔', '✔'),
        @('Perfis por jogo (CS2, Fortnite...)', 'Guias', 'Aplica sozinho'),
        @('Modo «antes da partida» + Ctrl+Alt+G', '✔', '✔ + libera RAM'),
        @('Teste de rede e DNS mais rápido', '✔', '✔'),
        @('Saúde do PC (drivers, discos, temperatura)', '✔', '✔'),
        @('Manutenção automática semanal', '—', '✔'),
        @('Imagem do benchmark para compartilhar', '✔', '✔'),
        @('Programas da inicialização', 'Ver', 'Ligar / desligar'),
        @('Configuração salva na sua conta', '—', '✔'),
        @('Exportar / importar configuração', '—', '✔'),
        @('Backup e desfazer tudo', '✔', '✔')
    )
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $g.RowDefinitions.Add((New-Object System.Windows.Controls.RowDefinition))
        for ($j = 0; $j -lt 3; $j++) {
            $tb = New-Object System.Windows.Controls.TextBlock
            $tb.Text = $rows[$i][$j]; $tb.Margin = '0,5,0,5'; $tb.FontSize = 12.5
            $tb.Foreground = B $(if ($i -eq 0) { '#7E879C' } elseif ($j -eq 2) { '#FACC15' } else { '#E8ECF5' })
            if ($i -eq 0) { $tb.FontWeight = 'SemiBold' }
            if ($j -gt 0) { $tb.HorizontalAlignment = 'Center' }
            [System.Windows.Controls.Grid]::SetRow($tb, $i); [System.Windows.Controls.Grid]::SetColumn($tb, $j)
            [void]$g.Children.Add($tb)
        }
    }
    Add-ABPage $cmp

    $upd = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Text="Atualizações" Style="{DynamicResource CardTitle}" Margin="0,0,0,6"/>
    <TextBlock x:Name="V" Style="{DynamicResource Body}"/>
    <WrapPanel Margin="0,12,0,0">
      <Button x:Name="Chk" Style="{DynamicResource GhostButton}" Content="Procurar atualizações" Margin="0,0,10,8"/>
      <Button x:Name="Site" Style="{DynamicResource GhostButton}" Content="Site e suporte" Margin="0,0,10,8"/>
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $upd.FindName('V').Text = "Versão instalada: $(Get-ABAppVersion). O Soapy Boost procura atualizações sozinho ao abrir e avisa quando houver uma nova — sem precisar reinstalar."
    $upd.FindName('Chk').Add_Click({ Start-ABUpdateCheck -Manual })
    $upd.FindName('Site').Add_Click({ Start-Process $Global:AB_Config.SiteUrl })
    Add-ABPage $upd
    Add-ABBackgroundSettings
}

# ---------------------------------------------------------------------
#  Atualização automática
# ---------------------------------------------------------------------
function Start-ABUpdateCheck([switch]$Manual) {
    if ($Global:ABUpdating) { return }
    Start-ABJob 'Procurando atualizações…' { Get-ABLatestRelease } $null {
        param($res, $err, $ctx)
        $info = Get-ABLast $res
        if (-not $info) {
            Write-ABLog "Verificação de atualização falhou: $err" 'AVISO'
            if ($ctx) { Show-ABToast 'Não foi possível verificar atualizações agora. Confira sua conexão.' 'warn' }
            return
        }
        if ($info.Newer) { Show-ABUpdateOffer $info }
        elseif ($ctx) { Show-ABToast "Você já está na versão mais recente ($($info.Current)). 👌" 'ok' }
    } $Manual.IsPresent
}

function Show-ABUpdateOffer($info) {
    if ($Global:ABUpdateOffered -eq $info.Latest -and -not $info.Force) { return }
    if (-not $Global:Win.IsVisible) {
        # rodando escondido: avisa perto do relógio e oferece quando a janela abrir
        $Global:ABPendingUpdate = $info; $Global:ABUpdateOffered = $info.Latest
        Show-ABTrayTip "Atualização $($info.Latest) disponível" 'Clique aqui para atualizar o Soapy Boost.'
        return
    }
    $Global:ABUpdateOffered = $info.Latest
    $notes = $(if ($info.Notes) { "`n`nO que mudou:`n$($info.Notes)" } else { '' })
    $txt = "Versão $($info.Latest) disponível (você está na $($info.Current)).$notes`n`nO download é pequeno e conferido. O app fecha, atualiza e abre de novo em segundos. Suas otimizações, backup e licença continuam iguais."
    if (-not (Show-ABDialog 'Atualização disponível 🚀' $txt 'Atualizar agora' 'Depois')) {
        Show-ABToast 'Tudo bem. Você pode atualizar depois em «Minha conta».' 'ok'
        return
    }
    if (Test-ABSessionActiveSafe) {
        Show-ABToast 'Há uma Sessão de jogo ativa. Feche o jogo e atualize depois.' 'warn'; $Global:ABUpdateOffered = $null; return
    }
    $Global:ABUpdating = $true
    Start-ABJob "Baixando a versão $($info.Latest)…" { param($i) Save-ABUpdate $i } $info {
        param($res, $err, $ctx)
        $Global:ABUpdating = $false
        if ((Get-ABLast $res) -ne 'OK') {
            Show-ABToast "Falha na atualização: $err" 'err'; Write-ABLog "Atualização falhou: $err" 'ERRO'; $Global:ABUpdateOffered = $null; return
        }
        Show-ABToast 'Atualização pronta. Reiniciando o Soapy Boost…' 'ok'
        Update-ABUI
        Start-ABApplyUpdate
        $Global:ABQuitting = $true
        $Global:Win.Close()
    }
}

function Test-ABSessionActiveSafe { try { return [bool](Get-ABActiveSession) } catch { return $false } }

# ---------------------------------------------------------------------
#  Renovação automática da licença (assinaturas)
# ---------------------------------------------------------------------
function Start-ABLicenseRefresh([switch]$Force) {
    if ($Global:ABLicenseRefreshing -or -not $Global:AB_Config.LicenseApi) { return }
    $tok = ''
    if (Test-Path $Global:AB_LicenseFile) { $tok = [string](Get-Content -Path $Global:AB_LicenseFile -Raw -ErrorAction SilentlyContinue) }
    $tok = $tok.Trim()
    if (-not $tok) { [void](Invoke-ABRevertProOnly); return }        # sem licença: Grátis
    $cur = Read-ABLicenseToken $tok
    if (-not $cur.Exp) { if (-not $cur.Valid) { [void](Invoke-ABRevertProOnly) }; return }   # vitalício/fundador: não vence
    if (-not $Force -and ($cur.Exp - (Get-Date)).TotalDays -gt 10) { return }
    if (-not $cur.Valid -and $cur.Reason -notlike '*expirada*') { [void](Invoke-ABRevertProOnly); return }
    $Global:ABLicenseRefreshing = $true
    Start-ABJob 'Conferindo a assinatura…' { param($t) Get-ABLicenseRefresh $t } $tok {
        param($res, $err, $ctx)
        $Global:ABLicenseRefreshing = $false
        $r = Get-ABLast $res
        if (-not $r) { Write-ABLog "Renovação da licença falhou: $err" 'AVISO'; return }
        if ($r.ok -and $r.token) {
            $before = Test-ABPro
            $n = Set-ABLicenseToken ([string]$r.token)
            if ($n.Valid) {
                Write-ABLog "Licença renovada até $($n.Exp)"
                Update-ABPlanChip
                if (-not $before) { Show-ABToast "✨  $($n.PlanName) renovado. Obrigado!" 'ok' }
            }
        } else {
            if ($r.message) { Write-ABLog "Licença não renovada: $($r.message)" 'AVISO' }
            # o servidor confirmou que não há Pro ativo: quando o código vencer, desfaz as do Pro
            if (-not (Test-ABPro)) { [void](Invoke-ABRevertProOnly) }
        }
    } $null
}

function Initialize-ABUpdater {
    $Global:ABUpdateTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABUpdateTimer.Interval = [TimeSpan]::FromHours(3)
    $Global:ABUpdateTimer.Add_Tick({ Start-ABUpdateCheck; Start-ABLicenseRefresh })
    $Global:ABUpdateTimer.Start()
    # primeira verificação alguns segundos depois de abrir
    $Global:ABUpdateFirst = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABUpdateFirst.Interval = [TimeSpan]::FromSeconds(6)
    $Global:ABUpdateFirst.Add_Tick({ $Global:ABUpdateFirst.Stop(); Start-ABUpdateCheck; Start-ABLicenseRefresh })
    $Global:ABUpdateFirst.Start()
}

# Primeira abertura pelo pacote baixado: cria atalhos na Área de Trabalho e no Menu Iniciar
function Initialize-ABShortcuts {
    if (Get-ABState 'SHORTCUTS') { return }
    $exe = Join-Path $Global:AB_Root 'Soapy Boost.exe'
    if (-not (Test-Path $exe)) { return }
    try {
        $ws = New-Object -ComObject WScript.Shell
        foreach ($d in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) {
            if (-not $d -or -not (Test-Path $d)) { continue }
            $lnk = $ws.CreateShortcut((Join-Path $d 'Soapy Boost.lnk'))
            $lnk.TargetPath = $exe; $lnk.WorkingDirectory = $Global:AB_Root
            $lnk.IconLocation = "$exe,0"; $lnk.Description = 'Soapy Boost — otimizador de PC para jogos'
            $lnk.Save()
        }
        Set-ABState 'SHORTCUTS' $Global:AB_Root
    } catch { Write-ABLog "Atalhos não criados: $($_.Exception.Message)" 'AVISO' }
}
