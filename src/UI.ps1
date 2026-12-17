# =====================================================================
#  Soapy Boost — Interface (WPF, vidro/acrylic)
# =====================================================================

# ---------------------------------------------------------------------
#  Utilitários de XAML
# ---------------------------------------------------------------------
function X([string]$s) {
    if ($null -eq $s) { return '' }
    return (([Security.SecurityElement]::Escape($s)) -replace "`r?`n", '&#10;')
}

function B([string]$c) { return (New-Object Windows.Media.BrushConverter).ConvertFromString($c) }

function New-ABElement([string]$Xaml) {
    $x = $Xaml -replace '^\s*<([\w:]+)', '<$1 xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"'
    return [Windows.Markup.XamlReader]::Parse($x)
}

function Add-ABPage($el) { [void]$Global:UI.PageHost.Children.Add($el) }

function Update-ABUI {
    try { $Global:Win.Dispatcher.Invoke([Action] {}, [Windows.Threading.DispatcherPriority]::Background) } catch {}
}

$Global:ABBadges = @{
    'Recomendado'  = @('#3DDC97', 'RECOMENDADO')
    'Situacional'  = @('#FFB547', 'SITUACIONAL')
    'Risco'        = @('#FF5C7A', 'RISCO')
    'Reinício'     = @('#6AA8FF', 'REQUER REINÍCIO')
    'Irreversível' = @('#FF5C7A', 'IRREVERSÍVEL')
    'Guia'         = @('#6AA8FF', 'GUIA')
    'Pro'          = @('#FACC15', 'PRO')
    'Gratis'       = @('#22D3EE', 'GRÁTIS')
}
function Get-ABBadgeXaml([string]$Level) {
    $c = $Global:ABBadges[$Level]
    if (-not $c) { return '' }
    $hex = $c[0].Substring(1)
    return "<Border CornerRadius='6' Padding='8,2' Margin='0,0,6,4' VerticalAlignment='Center' Background='#22$hex' BorderBrush='#55$hex' BorderThickness='1'><TextBlock Text='$($c[1])' FontSize='10.5' FontWeight='SemiBold' Foreground='$($c[0])'/></Border>"
}

# ---------------------------------------------------------------------
#  Status, notificações e diálogo
# ---------------------------------------------------------------------
function Set-ABStatus([string]$Text, [string]$Kind = 'ok') {
    $Global:UI.StatusText.Text = $Text
    $Global:UI.StatusDot.Fill = B $(switch ($Kind) { 'busy' { '#FFB547' } 'err' { '#FF5C7A' } default { '#3DDC97' } })
}

function Show-ABToast([string]$Text, [string]$Kind = 'ok') {
    $Global:UI.ToastText.Text = $Text
    $Global:UI.ToastBar.Background = B $(switch ($Kind) { 'err' { '#FF5C7A' } 'warn' { '#FFB547' } 'info' { '#6AA8FF' } default { '#3DDC97' } })
    $Global:UI.Toast.Visibility = 'Visible'
    Start-ABToastAnim
    $Global:ABToastTimer.Stop(); $Global:ABToastTimer.Start()
}

function Show-ABDialog {
    param([string]$Title, [string]$Text, [string]$Ok = 'Continuar', [string]$Cancel = 'Cancelar', [switch]$Danger)
    $Global:UI.DlgTitle.Text = $Title
    $Global:UI.DlgText.Text = $Text
    $Global:UI.DlgOk.Content = $Ok
    $Global:UI.DlgCancel.Content = $Cancel
    $Global:UI.DlgCancel.Visibility = $(if ($Cancel) { 'Visible' } else { 'Collapsed' })
    $Global:UI.DlgOk.Style = $Global:Win.FindResource($(if ($Danger) { 'DangerButton' } else { 'PrimaryButton' }))
    $Global:ABDlgResult = $false
    $Global:ABDlgFrame = New-Object System.Windows.Threading.DispatcherFrame
    $Global:UI.DialogOverlay.Visibility = 'Visible'
    [System.Windows.Threading.Dispatcher]::PushFrame($Global:ABDlgFrame)
    $Global:UI.DialogOverlay.Visibility = 'Collapsed'
    return $Global:ABDlgResult
}

# ---------------------------------------------------------------------
#  Tarefas em segundo plano (runspaces) — a interface nunca trava
# ---------------------------------------------------------------------
$Global:ABJobs = New-Object System.Collections.ArrayList

function Start-ABJob {
    param([string]$Label, [scriptblock]$Work, $Arg, [scriptblock]$Done, $Ctx)
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'; $rs.Open()
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    $boot = {
        param($root, $work, $arg)
        $Global:AB_Root = $root
        . (Join-Path $root 'src\Config.ps1')
        . (Join-Path $root 'src\Core.ps1')
        . (Join-Path $root 'src\Hardware.ps1')
        . (Join-Path $root 'src\Cleaner.ps1')
        . (Join-Path $root 'src\Games.ps1')
        . (Join-Path $root 'src\Bench.ps1')
        . (Join-Path $root 'src\Amd.ps1')
        . (Join-Path $root 'src\Updater.ps1')
        . (Join-Path $root 'src\Licensing.ps1')
        . (Join-Path $root 'src\Network.ps1')
        . (Join-Path $root 'src\Cs2.ps1')
        & ([scriptblock]::Create($work)) $arg
    }
    [void]$ps.AddScript($boot.ToString()).AddArgument($Global:AB_Root).AddArgument($Work.ToString()).AddArgument($Arg)
    $h = $ps.BeginInvoke()
    [void]$Global:ABJobs.Add(@{ PS = $ps; Handle = $h; Done = $Done; Label = $Label; Ctx = $Ctx })
    Update-ABBusy
}

function Update-ABBusy {
    if ($Global:ABJobs.Count -gt 0) {
        $Global:UI.BusyBar.Visibility = 'Visible'
        Set-ABStatus ((@($Global:ABJobs | ForEach-Object { $_.Label }) -join '  ·  ')) 'busy'
    } else {
        $Global:UI.BusyBar.Visibility = 'Collapsed'
        if ($Global:UI.StatusText.Text -notlike 'Erro*') { Set-ABStatus 'Pronto' }
    }
}

function Invoke-ABJobPoll {
    foreach ($j in @($Global:ABJobs)) {
        if (-not $j.Handle.IsCompleted) { continue }
        $res = $null; $err = $null
        try {
            $res = $j.PS.EndInvoke($j.Handle)
            if ($j.PS.Streams.Error.Count -gt 0 -and (-not $res -or $res.Count -eq 0)) { $err = [string]$j.PS.Streams.Error[0] }
        } catch { $err = $_.Exception.Message }
        try { $j.PS.Runspace.Dispose(); $j.PS.Dispose() } catch {}
        $Global:ABJobs.Remove($j)
        Update-ABBusy
        if ($err) { Write-ABLog "Tarefa '$($j.Label)': $err" 'ERRO' }
        if ($j.Done) {
            try { & $j.Done $res $err $j.Ctx }
            catch { Write-ABLog "Erro ao finalizar '$($j.Label)': $($_.Exception.Message)" 'ERRO' }
        }
    }
}

function Get-ABLast($res) { $a = @($res); if ($a.Count) { return $a[$a.Count - 1] }; return $null }

# ---------------------------------------------------------------------
#  Navegação
# ---------------------------------------------------------------------
function Show-ABPage([string]$Id) {
    $Global:ABCurrentPage = $Id
    $Global:ABMeters = $null
    if ($Id -ne 'monitor') { $Global:ABMonUi = $null }
    if ($Id -ne 'bench') { $Global:ABBenchUi = $null; $Global:ABBenchCmp = $null }
    if ($Id -ne 'games') { $Global:ABSessionUi = $null }
    if ($Id -ne 'search') { $Global:ABLastNav = $Id }
    $cat = @($Global:ABCategories | Where-Object { $_.Id -eq $Id })[0]
    $Global:UI.PageTitle.Text = $cat.Title
    $Global:UI.PageSubtitle.Text = $cat.Sub
    $Global:UI.PageHost.Children.Clear()
    $Global:Win.Cursor = [Windows.Input.Cursors]::Wait
    Update-ABUI
    try {
        switch ($Id) {
            'dash'     { Build-ABDashboard }
            'backup'   { Build-ABBackupPage }
            'profiles' { Build-ABProfilesPage }
            'games'    { Build-ABGamesPage }
            'bench'    { Build-ABBenchPage }
            'monitor'  { Build-ABMonitorPage }
            'account'  { Build-ABAccountPage }
            'driver'   { Build-ABDriverPage }
            'bios'     { Build-ABBiosPage }
            'gameprofiles' { Build-ABGameProfilesPage }
            'focus'    { Build-ABFocusPage }
            'cs2'      { Build-ABCs2Page }
            'health'   { Build-ABHealthPage }
            'verify'   { Build-ABVerifyPage }
            default    { Build-ABCategoryPage $cat }
        }
    } catch {
        Write-ABLog "Erro ao montar a página ${Id}: $($_.Exception.Message) $($_.ScriptStackTrace)" 'ERRO'
        Add-ABPage (New-ABElement "<Border Style='{DynamicResource Card}'><TextBlock Style='{DynamicResource Body}' Foreground='#FF5C7A' Text='Erro ao montar a página: $(X $_.Exception.Message)'/></Border>")
    } finally { $Global:Win.Cursor = $null }
    $Global:UI.Scroll.ScrollToTop()
    Update-ABResponsive
    Start-ABPageAnim
}

function Add-ABSection([string]$Title, [string]$Sub) {
    $sp = New-ABElement @"
<StackPanel Margin="0,10,0,10">
  <TextBlock Text="$(X $Title)" Style="{DynamicResource H2}" Margin="2,8,0,2"/>
  <TextBlock Text="$(X $Sub)" Style="{DynamicResource Muted}" Margin="2,0,0,0"/>
</StackPanel>
"@
    Add-ABPage $sp
}

function New-ABIntroCard($cat) {
    return New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#448B5CF6" Padding="24,20">
  <Border.Background>
    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#1E8B5CF6" Offset="0"/>
      <GradientStop Color="#0C22D3EE" Offset="1"/>
    </LinearGradientBrush>
  </Border.Background>
  <StackPanel>
    <TextBlock Text="$(X $cat.Intro)" Style="{DynamicResource Body}" FontSize="13.5" LineHeight="21" Foreground="#D6DCEA"/>
    <WrapPanel Margin="0,16,0,0">
      $(Get-ABBadgeXaml 'Recomendado')<TextBlock Text="seguro e com ganho comprovado" Style="{DynamicResource Muted}" VerticalAlignment="Center" Margin="0,0,18,4"/>
      $(Get-ABBadgeXaml 'Situacional')<TextBlock Text="depende do seu hardware: teste" Style="{DynamicResource Muted}" VerticalAlignment="Center" Margin="0,0,18,4"/>
      $(Get-ABBadgeXaml 'Risco')<TextBlock Text="troca segurança/estabilidade por desempenho" Style="{DynamicResource Muted}" VerticalAlignment="Center" Margin="0,0,0,4"/>
    </WrapPanel>
  </StackPanel>
</Border>
"@
}

# ---------------------------------------------------------------------
#  Cards de otimização
# ---------------------------------------------------------------------
function Get-ABCheckText($t) {
    $pb = $null; try { $pb = Get-ABPrefBlock $t } catch {}
    if ($pb) { return $pb }
    if (-not $t.Check -or -not $Global:ABInfo) { return $null }
    try { $r = & $t.Check $Global:ABInfo; if ($r) { return [string]$r } } catch {}
    return $null
}

function Get-ABDetailXaml($t) {
    $lines = ''
    if ($t.Gain) { $lines += "<TextBlock Style='{DynamicResource Line}'><Run Text='▲  Ganho: ' Foreground='#3DDC97' FontWeight='SemiBold'/><Run Text='$(X $t.Gain)'/></TextBlock>" }
    if ($t.Warn) { $lines += "<TextBlock Style='{DynamicResource Line}'><Run Text='⚠  Atenção / gargalo: ' Foreground='#FFB547' FontWeight='SemiBold'/><Run Text='$(X $t.Warn)'/></TextBlock>" }
    if ($t.Laptop -and $Global:ABInfo -and $Global:ABInfo.Power.Laptop) {
        $lines += "<TextBlock Style='{DynamicResource Line}'><Run Text='◆  Notebook: ' Foreground='#6AA8FF' FontWeight='SemiBold'/><Run Text='$(X $t.Laptop)'/></TextBlock>"
    }
    $check = Get-ABCheckText $t
    if ($check) {
        $col = $(if ($check.StartsWith('⛔')) { '#FF7A92' } elseif ($check.StartsWith('✔')) { '#3DDC97' } else { '#FFC36B' })
        $lines += "<Border Margin='0,12,0,0' Padding='12,7' CornerRadius='8' Background='#0FFFFFFF' BorderBrush='#1AFFFFFF' BorderThickness='1' HorizontalAlignment='Left'><TextBlock TextWrapping='Wrap' Foreground='$col' FontSize='12.5'><Run Text='No seu PC  ·  ' FontWeight='SemiBold'/><Run Text='$(X $check)'/></TextBlock></Border>"
    }
    return $lines
}

function Get-ABHeaderXaml($t) {
    $badges = Get-ABBadgeXaml $t.Level
    if ($t.Reboot) { $badges += Get-ABBadgeXaml 'Reinício' }
    $kind = Get-ABItemKind $t
    if ($kind -ne 'info') {
        if (Test-ABItemAllowed $t) { if (-not (Test-ABPro) -and $kind -ne 'tool') { $badges += Get-ABBadgeXaml 'Gratis' } }
        else { $badges += Get-ABBadgeXaml 'Pro' }
    }
    return "<WrapPanel Margin='0,0,0,6'><TextBlock Text='$(X $t.Title)' Style='{DynamicResource CardTitle}' Margin='0,0,12,4' VerticalAlignment='Center'/>$badges</WrapPanel>"
}

function Get-ABItemKind($t) {
    if ($t.Run) { return 'cleaner' }
    if ($t.Kind -eq 'Tool') { return 'tool' }
    if ($t.Kind -eq 'Info') { return 'info' }
    return 'tweak'
}
function Test-ABItemAllowed($t) {
    $k = Get-ABItemKind $t
    if ($k -eq 'info') { return $true }
    if ($k -eq 'tool' -and $t.Id -eq 'amd_tool_reinstall') { return $true }
    return (Test-ABAllowed $k $t.Id)
}

function Set-ABCardState($st, [bool]$on) {
    if ($on) { $st.Text = '● Ativo'; $st.Foreground = B '#3DDC97' }
    else { $st.Text = '○ Padrão do Windows'; $st.Foreground = B '#7E879C' }
}

function New-ABTweakCard($t) {
    $supported = Test-ABTweakSupported $t
    $applied = $false
    if ($supported) { $applied = Test-ABTweak $t }
    $extra = ''
    if (-not $supported) { $extra = "<TextBlock Style='{DynamicResource Line}' Foreground='#7E879C' Text='$(X (Get-ABUnsupportedText $t))'/>" }
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="*"/>
      <ColumnDefinition Width="150"/>
    </Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,22,0">
      $(Get-ABHeaderXaml $t)
      <TextBlock Text="$(X $t.Desc)" Style="{DynamicResource Body}"/>
      $(Get-ABDetailXaml $t)
      $extra
    </StackPanel>
    <StackPanel Grid.Column="1" HorizontalAlignment="Right" VerticalAlignment="Center">
      <CheckBox x:Name="Sw" Style="{DynamicResource Switch}" HorizontalAlignment="Right"/>
      <TextBlock x:Name="St" Margin="0,9,0,0" FontSize="11.5" HorizontalAlignment="Right"/>
    </StackPanel>
  </Grid>
</Border>
"@
    $sw = $card.FindName('Sw'); $st = $card.FindName('St')
    $sw.IsChecked = $applied
    $sw.IsEnabled = $supported
    $sw.Tag = $t.Id
    $sw.DataContext = $st
    Set-ABCardState $st $applied
    if (-not $applied -and -not (Test-ABItemAllowed $t)) { $st.Text = '🔒 Plano Pro'; $st.Foreground = B '#FACC15'; $sw.Opacity = 0.55 }
    elseif ($applied -and -not (Test-ABItemAllowed $t)) {
        $st.Text = '● Ativo · desligar desfaz'; $st.Foreground = B '#FACC15'
        $sw.ToolTip = 'Aplicada quando o Pro estava ativo. Desligue para desfazer; para ligar de novo é preciso o Pro.'
    }
    $sw.Add_Click({ Invoke-ABToggle $this })
    return $card
}

function Invoke-ABToggle($sw) {
    $t = Get-ABTweak ([string]$sw.Tag)
    $want = [bool]$sw.IsChecked
    if ($want -and -not (Test-ABItemAllowed $t)) {
        $sw.IsChecked = $false
        Show-ABUpgrade $t.Title
        return
    }
    if ($want -and $t.Level -eq 'Risco') {
        $msg = "$($t.Desc)`n`n⚠  $($t.Warn)`n`nO valor original fica salvo no backup: desligar este botão desfaz a alteração."
        if (-not $Global:ABRestoreDone) { $msg += "`n`nAntes de aplicar, será criado um ponto de restauração do sistema." }
        if (-not (Show-ABDialog "Aplicar: $($t.Title)?" $msg 'Entendo o risco, aplicar' 'Cancelar' -Danger)) { $sw.IsChecked = $false; return }
        if (-not $Global:ABRestoreDone) {
            $sw.IsEnabled = $false
            Start-ABJob 'Criando ponto de restauração…' { if (New-ABRestorePoint 'Soapy Boost - antes de ajuste de risco') { 'OK' } else { 'FAIL' } } $null {
                param($res, $err, $ctx)
                if (((Get-ABLast $res) -eq 'OK')) { $Global:ABRestoreDone = $true }
                else { Show-ABToast 'Não foi possível criar o ponto de restauração (o backup interno continua valendo).' 'warn' }
                $ctx.IsEnabled = $true
                Complete-ABToggle $ctx $true
            } $sw
            return
        }
    }
    Complete-ABToggle $sw $want
}

function Complete-ABToggle($sw, [bool]$want) {
    $t = Get-ABTweak ([string]$sw.Tag)
    Set-ABStatus "$(if ($want) { 'Aplicando' } else { 'Revertendo' }): $($t.Title)…" 'busy'
    $Global:Win.Cursor = [Windows.Input.Cursors]::Wait
    Update-ABUI
    $r = Invoke-ABTweak $t -Revert:(-not $want)
    $Global:Win.Cursor = $null
    if ($r.Ok -and -not $want -and (Test-ABTweak $t)) {
        # o sistema continua com a opção ativa (é o padrão do Windows ou algo a religou)
        $sw.IsChecked = $true
        Set-ABCardState $sw.DataContext $true
        Show-ABToast "$($t.Title): essa configuração já é o padrão do seu Windows, então não há o que desligar." 'warn'
        Set-ABStatus 'Pronto'
        return
    }
    if ($r.Ok) {
        $sw.IsChecked = $want
        Set-ABCardState $sw.DataContext $want
        $msg = $(if ($want) { "✔  $($t.Title): aplicado e confirmado no Windows." } else { "↩  $($t.Title): desligado." })
        if ($t.Reboot) { $msg += ' Reinicie o PC para o efeito completo.'; $Global:ABNeedReboot = $true }
        Show-ABToast $msg 'ok'
        Set-ABStatus 'Pronto'
    } else {
        $sw.IsChecked = -not $want
        Show-ABToast "Não foi possível: $($r.Error)" 'err'
        Set-ABStatus 'Erro — detalhes no log (Backup e restauração)' 'err'
    }
}

function New-ABGuideCard($t) {
    return New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#386AA8FF">
  <StackPanel>
    <WrapPanel Margin="0,0,0,8"><TextBlock Text="$(X $t.Title)" Style="{DynamicResource CardTitle}" Margin="0,0,12,4" VerticalAlignment="Center"/>$(Get-ABBadgeXaml 'Guia')</WrapPanel>
    <TextBlock Text="$(X $t.Body.Trim())" Style="{DynamicResource Body}" LineHeight="21"/>
  </StackPanel>
</Border>
"@
}

# ---------------------------------------------------------------------
#  Cards de ação (limpeza / manutenção)
# ---------------------------------------------------------------------
function New-ABActionCard($c) {
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="*"/>
      <ColumnDefinition Width="Auto"/>
    </Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,22,0">
      $(Get-ABHeaderXaml $c)
      <TextBlock Text="$(X $c.Desc)" Style="{DynamicResource Body}"/>
      $(Get-ABDetailXaml $c)
      <TextBlock x:Name="Res" Margin="0,10,0,0" FontSize="12.5" Foreground="#3DDC97" TextWrapping="Wrap" Visibility="Collapsed"/>
    </StackPanel>
    <Button x:Name="Run" Grid.Column="1" Style="{DynamicResource GhostButton}" Content="$(X $c.Button)" VerticalAlignment="Center" MinWidth="130"/>
  </Grid>
</Border>
"@
    $btn = $card.FindName('Run')
    $btn.Tag = $c.Id
    $btn.DataContext = $card.FindName('Res')
    $btn.Add_Click({
        $c = Get-ABCleaner ([string]$this.Tag)
        if (-not (Test-ABItemAllowed $c)) { Show-ABUpgrade $c.Title; return }
        if ($c.Confirm -and -not (Show-ABDialog $c.Title $c.Confirm 'Continuar' 'Cancelar')) { return }
        $this.IsEnabled = $false
        $this.DataContext.Visibility = 'Visible'
        $this.DataContext.Foreground = B '#FFB547'
        $this.DataContext.Text = 'Executando…'
        Start-ABJob $c.Title $c.Run $null {
            param($res, $err, $ctx)
            $ctx.IsEnabled = $true
            $out = [string](Get-ABLast $res)
            if ($err -and -not $out) { $ctx.DataContext.Foreground = B '#FF5C7A'; $ctx.DataContext.Text = "Erro: $err"; Show-ABToast "Erro: $err" 'err' }
            else { $ctx.DataContext.Foreground = B '#3DDC97'; $ctx.DataContext.Text = "✔  $out"; Show-ABToast $out 'ok'; Write-ABLog "Ação concluída: $out" }
        } $this
    })
    return $card
}

# ---------------------------------------------------------------------
#  Ferramentas
# ---------------------------------------------------------------------
function New-ABToolCard($t) {
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    $(Get-ABHeaderXaml $t)
    <TextBlock Text="$(X $t.Desc)" Style="{DynamicResource Body}"/>
    $(Get-ABDetailXaml $t)
    <StackPanel x:Name="Body" Margin="0,14,0,0"/>
  </StackPanel>
</Border>
"@
    $body = $card.FindName('Body')
    if (-not (Test-ABItemAllowed $t)) {
        $lock = New-ABElement "<WrapPanel><Button x:Name='U' Style='{DynamicResource PrimaryButton}' Content='🔒  Desbloquear no Pro'/></WrapPanel>"
        $lock.FindName('U').Tag = $t.Title
        $lock.FindName('U').Add_Click({ Show-ABUpgrade ([string]$this.Tag) })
        [void]$body.Children.Add($lock)
        return $card
    }
    switch ($t.Id) {
        'cpu_tool_prio' {
            $ui = New-ABElement @"
<StackPanel>
  <TextBlock Text="Nome do executável" Style="{DynamicResource Muted}" Margin="0,0,0,6"/>
  <WrapPanel>
    <TextBox x:Name="Exe" Style="{DynamicResource Input}" Width="320" Margin="0,0,10,8"/>
    <Button x:Name="A" Style="{DynamicResource PrimaryButton}" Content="Aplicar prioridade alta" Margin="0,0,8,8"/>
    <Button x:Name="R" Style="{DynamicResource GhostButton}" Content="Remover" Margin="0,0,8,8"/>
  </WrapPanel>
  <TextBlock x:Name="L" Style="{DynamicResource Muted}" Margin="0,4,0,0"/>
</StackPanel>
"@
            $lst = $ui.FindName('L'); $exe = $ui.FindName('Exe')
            $lst.Text = Format-ABPrioList
            foreach ($b in @($ui.FindName('A'), $ui.FindName('R'))) { $b.Tag = $exe; $b.DataContext = $lst }
            $ui.FindName('A').Add_Click({
                $n = Get-ABExeName $this.Tag.Text
                if (-not $n) { Show-ABToast 'Digite o nome do executável do jogo, por exemplo: cs2.exe' 'warn'; return }
                Set-ABGamePriority $n
                $this.DataContext.Text = Format-ABPrioList
                Show-ABToast "✔  $n vai abrir sempre com prioridade Alta." 'ok'
            })
            $ui.FindName('R').Add_Click({
                $n = Get-ABExeName $this.Tag.Text
                if (-not $n) { Show-ABToast 'Digite o nome do executável que quer remover.' 'warn'; return }
                Remove-ABGamePriority $n
                $this.DataContext.Text = Format-ABPrioList
                Show-ABToast "↩  Prioridade de $n voltou ao normal." 'ok'
            })
            [void]$body.Children.Add($ui)
        }
        'gpu_tool_pref' {
            $ui = New-ABElement @"
<StackPanel>
  <WrapPanel>
    <Button x:Name="A" Style="{DynamicResource PrimaryButton}" Content="Escolher jogo (.exe)…" Margin="0,0,8,8"/>
    <Button x:Name="R" Style="{DynamicResource GhostButton}" Content="Limpar jogos configurados" Margin="0,0,8,8"/>
  </WrapPanel>
  <TextBlock x:Name="L" Style="{DynamicResource Muted}" Margin="0,4,0,0"/>
</StackPanel>
"@
            $lst = $ui.FindName('L'); $lst.Text = Format-ABList 'GPUPREF' 'Nenhum jogo configurado ainda.'
            foreach ($b in @($ui.FindName('A'), $ui.FindName('R'))) { $b.DataContext = $lst }
            $ui.FindName('A').Add_Click({
                $dlg = New-Object Microsoft.Win32.OpenFileDialog
                $dlg.Filter = 'Executáveis (*.exe)|*.exe'
                $dlg.Title = 'Escolha o executável do jogo'
                if ($dlg.ShowDialog($Global:Win)) {
                    Set-ABGpuPreference $dlg.FileName
                    $this.DataContext.Text = Format-ABList 'GPUPREF' 'Nenhum jogo configurado ainda.'
                    Show-ABToast "✔  $([IO.Path]::GetFileName($dlg.FileName)) vai usar a GPU de alto desempenho." 'ok'
                }
            })
            $ui.FindName('R').Add_Click({
                Clear-ABGpuPreference
                $this.DataContext.Text = Format-ABList 'GPUPREF' 'Nenhum jogo configurado ainda.'
                Show-ABToast '↩  Preferências de GPU removidas.' 'ok'
            })
            [void]$body.Children.Add($ui)
        }
        'sec_tool_excl' {
            $ui = New-ABElement @"
<StackPanel>
  <WrapPanel>
    <Button x:Name="A" Style="{DynamicResource PrimaryButton}" Content="Escolher pasta de jogos…" Margin="0,0,8,8"/>
    <Button x:Name="R" Style="{DynamicResource GhostButton}" Content="Remover exclusões do Soapy" Margin="0,0,8,8"/>
  </WrapPanel>
  <TextBlock x:Name="L" Style="{DynamicResource Muted}" Margin="0,4,0,0"/>
</StackPanel>
"@
            $lst = $ui.FindName('L'); $lst.Text = Format-ABList 'DEFEXCL' 'Nenhuma pasta excluída pelo Soapy Boost.'
            foreach ($b in @($ui.FindName('A'), $ui.FindName('R'))) { $b.DataContext = $lst }
            $ui.FindName('A').Add_Click({
                $f = New-Object System.Windows.Forms.FolderBrowserDialog
                $f.Description = 'Escolha a pasta onde seus jogos estão instalados (ex.: SteamLibrary, Epic Games).'
                if ($f.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                    $p = $f.SelectedPath
                    if ($p.Length -le 3) { Show-ABToast 'Por segurança, não é permitido excluir a raiz de um disco.' 'err'; return }
                    try {
                        Add-MpPreference -ExclusionPath $p -ErrorAction Stop
                        $l = @(Get-ABList 'DEFEXCL'); if ($l -notcontains $p) { $l += $p }; Set-ABState 'DEFEXCL' $l
                        Write-ABLog "Defender: exclusão adicionada $p"
                        $this.DataContext.Text = Format-ABList 'DEFEXCL' 'Nenhuma pasta excluída pelo Soapy Boost.'
                        Show-ABToast "✔  $p excluída da verificação do Defender." 'ok'
                    } catch { Show-ABToast "Não foi possível: $($_.Exception.Message)" 'err' }
                }
            })
            $ui.FindName('R').Add_Click({
                foreach ($p in (Get-ABList 'DEFEXCL')) { try { Remove-MpPreference -ExclusionPath $p -ErrorAction Stop } catch {} }
                Remove-ABState 'DEFEXCL'
                $this.DataContext.Text = Format-ABList 'DEFEXCL' 'Nenhuma pasta excluída pelo Soapy Boost.'
                Show-ABToast '↩  Exclusões removidas.' 'ok'
            })
            [void]$body.Children.Add($ui)
        }
        'amd_tool_reinstall' {
            $steps = @(
                @('1', 'Crie um ponto de restauração', 'Garantia para voltar atrás se algo der errado.', 'Criar ponto', 'rp'),
                @('2', 'Proteja contra a troca automática de driver', 'Ativa as duas proteções: instalação automática de dispositivos e drivers pelo Windows Update.', 'Ativar proteções', 'protect'),
                @('3', 'Baixe o driver AMD mais recente', 'Página oficial da AMD — use a detecção automática ou escolha o modelo da sua placa. Só baixe por enquanto.', 'Abrir site da AMD', 'https://www.amd.com/en/support/download/drivers.html'),
                @('4', 'Rode o AMD Cleanup Utility', 'Ferramenta oficial da AMD: reinicia o PC em modo seguro e remove todos os restos de drivers e do Adrenalin.', 'Baixar Cleanup Utility', 'https://www.amd.com/en/support/kb/faq/gpu-601'),
                @('5', 'Instale o driver baixado e reinicie', 'Se o Adrenalin em si travar, reinstale escolhendo "Somente driver" (Driver Only).', 'Analisar de novo', 'rescan')
            )
            foreach ($st in $steps) {
                $row = New-ABElement @"
<Grid Margin="0,6">
  <Grid.ColumnDefinitions><ColumnDefinition Width="40"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
  <Border Width="28" Height="28" CornerRadius="14" Background="{DynamicResource Accent}" VerticalAlignment="Top"><TextBlock Text="$($st[0])" Foreground="White" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
  <StackPanel Grid.Column="1" Margin="0,0,14,0"><TextBlock Text="$(X $st[1])" Foreground="White" FontWeight="SemiBold"/><TextBlock Text="$(X $st[2])" Style="{DynamicResource Body}"/></StackPanel>
  <Button x:Name="B" Grid.Column="2" Style="{DynamicResource GhostButton}" Content="$(X $st[3])" VerticalAlignment="Center" Padding="12,7"/>
</Grid>
"@
                $b = $row.FindName('B'); $b.Tag = $st[4]
                $b.Add_Click({
                    switch -Regex ([string]$this.Tag) {
                        '^https' { Start-Process ([string]$this.Tag) }
                        '^rp$' {
                            Start-ABJob 'Criando ponto de restauração…' { if (New-ABRestorePoint 'Soapy Boost - antes de reinstalar driver AMD') { 'OK' } else { 'FAIL' } } $null {
                                param($res, $err, $ctx)
                                if ((Get-ABLast $res) -eq 'OK') { $Global:ABRestoreDone = $true; Show-ABToast '✔  Ponto de restauração criado.' 'ok' } else { Show-ABToast 'O Windows não permitiu criar o ponto de restauração.' 'err' }
                            }
                        }
                        '^protect$' {
                            if (-not (Test-ABPro)) { Show-ABUpgrade 'Proteção contra troca de driver'; return }
                            foreach ($id in 'amd_block_install', 'gpu_wu_drivers') { $t = Get-ABTweak $id; if ($t -and (Test-ABTweakSupported $t) -and -not (Test-ABTweak $t)) { [void](Invoke-ABTweak $t) } }
                            Show-ABToast '✔  Proteções ativadas: o Windows não vai mais trocar seu driver de vídeo.' 'ok'
                        }
                        '^rescan$' { Show-ABPage 'amd' }
                    }
                })
                [void]$body.Children.Add($row)
            }
        }
    }
    return $card
}

function Format-ABPrioList { $l = @(Get-ABGamePriority); if ($l.Count) { return 'Configurados: ' + ($l -join ',  ') }; return 'Nenhum jogo configurado ainda.' }
function Format-ABList([string]$Key, [string]$Empty) { $l = @(Get-ABList $Key); if ($l.Count) { return 'Configurados: ' + ($l -join '   ·   ') }; return $Empty }

# ---------------------------------------------------------------------
#  Página de categoria
# ---------------------------------------------------------------------
function Build-ABCategoryPage($cat) {
    Add-ABPage (New-ABIntroCard $cat)
    if ($cat.Id -eq 'storage') { Add-ABStorageOverview }
    if ($cat.Id -eq 'amd') { Add-ABGpuHealthSection }
    if ($cat.Id -eq 'network') { Add-ABNetTestSection }

    $tweaks  = @($Global:ABTweaks | Where-Object { $_.Cat -eq $cat.Id })
    $toggles = @($tweaks | Where-Object { $_.Kind -eq 'Toggle' })
    if ($toggles.Count) {
        Add-ABSection 'Otimizações' 'Ligue para aplicar · desligue para voltar exatamente ao valor anterior'
        if (@($toggles | Where-Object { $_.Level -eq 'Recomendado' }).Count) {
            $bar = New-ABElement @"
<WrapPanel Margin="0,0,0,12">
  <Button x:Name="Rec" Style="{DynamicResource PrimaryButton}" Content="$(if (Test-ABPro) { '⚡  Aplicar os recomendados desta seção' } else { '⚡  Aplicar os gratuitos desta seção' })"/>
</WrapPanel>
"@
            $b = $bar.FindName('Rec'); $b.Tag = $cat.Id
            $b.Add_Click({ Invoke-ABRecommended -Cat ([string]$this.Tag) })
            Add-ABPage $bar
        }
        foreach ($t in $toggles) { Add-ABPage (New-ABTweakCard $t); Update-ABUI }
    }

    $tools = @($tweaks | Where-Object { $_.Kind -eq 'Tool' })
    if ($tools.Count) {
        Add-ABSection 'Ferramentas' 'Ajustes aplicados a jogos ou pastas específicas'
        foreach ($t in $tools) { Add-ABPage (New-ABToolCard $t) }
    }

    $acts = @($Global:ABCleaners | Where-Object { $_.Cat -eq $cat.Id })
    if ($acts.Count) {
        $title = $(if ($cat.Id -eq 'network') { 'Ações rápidas' } else { 'Limpeza e manutenção' })
        Add-ABSection $title 'Rodam em segundo plano — você pode continuar usando o app'
        foreach ($c in $acts) { Add-ABPage (New-ABActionCard $c) }
    }

    if ($cat.Id -eq 'windows') { Add-ABDebloatSection; Add-ABStartupSection }

    if ($cat.Extra) {
        Add-ABSection 'Também resolvem problemas de driver' 'Ajustes de outras seções que fazem diferença aqui (são os mesmos botões — mudar aqui muda lá)'
        foreach ($id in $cat.Extra) { $t = Get-ABTweak $id; if ($t) { Add-ABPage (New-ABTweakCard $t) } }
    }

    $guides = @($tweaks | Where-Object { $_.Kind -eq 'Info' })
    if ($guides.Count) {
        Add-ABSection 'Guias' 'O que fazer fora do Windows para ganhar ainda mais'
        foreach ($t in $guides) { Add-ABPage (New-ABGuideCard $t) }
    }
}

# ---------------------------------------------------------------------
#  Aplicar recomendados
# ---------------------------------------------------------------------
function Invoke-ABRecommended {
    param([string]$Cat)
    $pro = Test-ABPro
    $cand = @($Global:ABTweaks | Where-Object {
        $_.Kind -eq 'Toggle' -and ($_.Level -eq 'Recomendado' -or (-not $pro -and $Global:ABFreeTweaks -contains $_.Id)) -and (-not $Cat -or $_.Cat -eq $Cat) -and (Test-ABTweakSupported $_)
    } | Where-Object {
        $chk = Get-ABCheckText $_
        -not ($chk -and $chk.StartsWith('⛔')) -and -not (Test-ABTweak $_)
    })
    $list = @($cand | Where-Object { Test-ABAllowed 'tweak' $_.Id })
    $locked = @($cand | Where-Object { -not (Test-ABAllowed 'tweak' $_.Id) })
    if (-not $list.Count) {
        if ($locked.Count) { Show-ABUpgrade "$($locked.Count) otimizações recomendadas para o seu PC" }
        else { Show-ABToast 'Tudo o que é recomendado aqui já está aplicado. 👌' 'ok' }
        return
    }
    $names = ($list | ForEach-Object { '•  ' + $_.Title }) -join "`n"
    $txt = "Serão aplicados $($list.Count) ajustes seguros:`n`n$names"
    if ($locked.Count) { $txt += "`n`nMais $($locked.Count) otimizações recomendadas para o seu PC estão no plano Pro." }
    if (-not $Global:ABRestoreDone) { $txt += "`n`nAntes, será criado um ponto de restauração do sistema." }
    $txt += "`n`nCada ajuste pode ser desfeito depois, individualmente ou todos de uma vez."
    if (-not (Show-ABDialog $(if ($pro) { 'Aplicar otimização recomendada' } else { 'Otimização gratuita' }) $txt 'Aplicar agora' 'Cancelar')) { return }
    if ($Global:ABRestoreDone) { Complete-ABRecommended $list; return }
    Start-ABJob 'Criando ponto de restauração…' { if (New-ABRestorePoint 'Soapy Boost - antes da otimização recomendada') { 'OK' } else { 'FAIL' } } $null {
        param($res, $err, $ctx)
        if (((Get-ABLast $res) -eq 'OK')) { $Global:ABRestoreDone = $true }
        elseif (-not (Show-ABDialog 'Ponto de restauração não criado' ('O Windows não permitiu criar o ponto de restauração (a Proteção do Sistema pode estar desligada por política).' + "`n`n" + 'O backup interno do Soapy Boost continua funcionando. Continuar mesmo assim?') 'Continuar' 'Cancelar')) { return }
        Complete-ABRecommended $ctx
    } $list
}

function Complete-ABRecommended($list) {
    $ok = 0; $fail = 0; $reboot = $false
    foreach ($t in $list) {
        Set-ABStatus "Aplicando: $($t.Title)…" 'busy'; Update-ABUI
        $r = Invoke-ABTweak $t
        if ($r.Ok) { $ok++; if ($t.Reboot) { $reboot = $true } } else { $fail++ }
    }
    if ($reboot) { $Global:ABNeedReboot = $true }
    $msg = "✔  $ok otimizações aplicadas."
    if ($fail) { $msg += " $fail falharam (veja o log)." }
    if ($reboot) { $msg += ' Reinicie o PC para o efeito completo.' }
    Set-ABStatus 'Pronto'
    Show-ABToast $msg $(if ($fail) { 'warn' } else { 'ok' })
    Show-ABPage $Global:ABCurrentPage
}

# Otimizações do Pro que continuam aplicadas sem o Pro ativo
function Get-ABProOnlyApplied {
    if (Test-ABPro) { return @() }
    $ids = @($Global:ABState.Keys | Where-Object { $_ -like 'APPLIED|*' } | ForEach-Object { $_.Substring(8) })
    return @($ids | ForEach-Object { Get-ABTweak $_ } | Where-Object { $_ -and -not (Test-ABItemAllowed $_) })
}

# Desfaz as otimizações Pro (o Grátis fica só com as gratuitas). Retorna quantas foram desfeitas.
function Invoke-ABRevertProOnly([switch]$Quiet) {
    $list = @(Get-ABProOnlyApplied)
    if (-not $list.Count) { return 0 }
    $n = 0
    foreach ($t in $list) {
        Set-ABStatus "Desfazendo (fim do Pro): $($t.Title)…" 'busy'; Update-ABUI
        try { $r = Invoke-ABTweak $t -Revert; if ($r.Ok) { $n++; if ($t.Reboot) { $Global:ABNeedReboot = $true } } } catch { Write-ABLog "Falha ao desfazer $($t.Id): $_" 'AVISO' }
    }
    Set-ABStatus 'Pronto'
    Write-ABLog "Plano Pro inativo: $n otimizações Pro desfeitas."
    if (-not $Quiet -and $n) {
        $msg = "↩  O Pro não está ativo neste PC: $n otimizações do Pro foram desfeitas. As gratuitas continuam aplicadas."
        if ($Global:Win.IsVisible) { Show-ABToast $msg 'info' } else { Show-ABTrayTip 'Plano Pro inativo' "$n otimizações do Pro foram desfeitas. Assine de novo para reativar." }
    }
    if ($Global:ABCurrentPage) { Show-ABPage $Global:ABCurrentPage }
    return $n
}

function Invoke-ABRevertAll {
    $ids = @($Global:ABState.Keys | Where-Object { $_ -like 'APPLIED|*' } | ForEach-Object { $_.Substring(8) })
    if (-not $ids.Count) { Show-ABToast 'Não há alterações do Soapy Boost para reverter.' 'info'; return }
    if (-not (Show-ABDialog 'Reverter todas as alterações?' "Isso desfaz $($ids.Count) otimizações aplicadas pelo Soapy Boost, restaurando os valores originais salvos no backup." 'Reverter tudo' 'Cancelar' -Danger)) { return }
    $n = 0
    foreach ($id in $ids) {
        $t = Get-ABTweak $id
        if (-not $t) { Remove-ABState "APPLIED|$id"; continue }
        Set-ABStatus "Revertendo: $($t.Title)…" 'busy'; Update-ABUI
        $r = Invoke-ABTweak $t -Revert
        if ($r.Ok) { $n++; if ($t.Reboot) { $Global:ABNeedReboot = $true } }
    }
    Set-ABStatus 'Pronto'
    Show-ABToast "↩  $n otimizações revertidas. Reinicie o PC para concluir." 'ok'
    Show-ABPage $Global:ABCurrentPage
}

# ---------------------------------------------------------------------
#  Painel (dashboard)
# ---------------------------------------------------------------------
function Start-ABSysInfo {
    if ($Global:ABInfoLoading) { return }
    $Global:ABInfoLoading = $true
    Start-ABJob 'Analisando hardware…' { Get-ABSystemInfo } $null {
        param($res, $err, $ctx)
        $Global:ABInfoLoading = $false
        $Global:ABInfo = Get-ABLast $res
        if ($Global:ABInfo) {
            $Global:ABDiag = @(Get-ABDiagnostics $Global:ABInfo)
            Update-ABFooter
        } else { Show-ABToast "Não foi possível ler o hardware: $err" 'err' }
        if ($Global:ABCurrentPage) { Show-ABPage $Global:ABCurrentPage }
        if (-not (Get-ABPrefs).Done) { Start-ABWizard }
    }
}

function Update-ABFooter {
    $i = $Global:ABInfo
    $Global:UI.FooterMachine.Text = $i.Computer
    $Global:UI.FooterInfo.Text = "$($i.OS.Name) $($i.OS.Version)  ·  admin ✔"
    if ($i.Power.Laptop) { $Global:UI.LaptopChip.Visibility = 'Visible' }
}

function Get-ABScore {
    $rec = @($Global:ABTweaks | Where-Object { $_.Kind -eq 'Toggle' -and $_.Level -eq 'Recomendado' -and (Test-ABTweakSupported $_) })
    if (-not $rec.Count) { return 0 }
    $ok = @($rec | Where-Object { Test-ABTweak $_ }).Count
    return [int][math]::Round(100 * $ok / $rec.Count)
}

function New-ABInfoCard([string]$Title, [string]$Glyph, $Rows, [string]$Margin = '0,0,12,12') {
    $rx = ''
    foreach ($r in $Rows) {
        if ($null -eq $r[1] -or [string]$r[1] -eq '') { continue }
        $rx += "<Grid Margin='0,4'><Grid.ColumnDefinitions><ColumnDefinition Width='132'/><ColumnDefinition Width='*'/></Grid.ColumnDefinitions><TextBlock Text='$(X ([string]$r[0]))' Foreground='#7E879C' FontSize='12.5'/><TextBlock Grid.Column='1' Text='$(X ([string]$r[1]))' Foreground='#E8ECF5' TextWrapping='Wrap'/></Grid>"
    }
    return New-ABElement @"
<Border Style="{DynamicResource Card}" Margin="$Margin">
  <StackPanel>
    <StackPanel Orientation="Horizontal" Margin="0,0,0,12">
      <Border Width="34" Height="34" CornerRadius="10" Background="#268B5CF6">
        <TextBlock Text="&#x$Glyph;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="#22D3EE" HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Border>
      <TextBlock Text="$(X $Title)" Style="{DynamicResource CardTitle}" VerticalAlignment="Center" Margin="12,0,0,0"/>
    </StackPanel>
    $rx
  </StackPanel>
</Border>
"@
}

function Format-ABDate($d) { try { if ($d) { return ([datetime]$d).ToString('dd/MM/yyyy') } } catch {}; return '' }

function Build-ABDashboard {
    if (-not $Global:ABInfo) {
        Add-ABPage (New-ABElement @"
<Border Style="{DynamicResource Card}" Padding="26,24">
  <StackPanel>
    <TextBlock Text="Analisando o seu hardware…" Style="{DynamicResource CardTitle}"/>
    <TextBlock Text="Lendo processador, placa de vídeo, memória, discos, tela e configurações do Windows. Leva alguns segundos." Style="{DynamicResource Body}" Margin="0,6,0,0"/>
  </StackPanel>
</Border>
"@)
        Start-ABSysInfo
        return
    }
    $i = $Global:ABInfo
    $score = Get-ABScore

    # ---- Hero
    $hero = New-ABElement @"
<Border Style="{DynamicResource Card}" Padding="28,24" BorderBrush="#448B5CF6">
  <Border.Background>
    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#2E8B5CF6" Offset="0"/>
      <GradientStop Color="#1422D3EE" Offset="1"/>
    </LinearGradientBrush>
  </Border.Background>
  <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="*"/>
      <ColumnDefinition Width="270"/>
    </Grid.ColumnDefinitions>
    <StackPanel>
      <TextBlock Text="SEU COMPUTADOR" FontSize="11" FontWeight="SemiBold" Foreground="#22D3EE"/>
      <TextBlock Text="$(X $i.Computer)" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="28" FontWeight="SemiBold" Foreground="White" Margin="0,4,0,2"/>
      <TextBlock Text="$(X ("$($i.OS.Name) $($i.OS.Version)  ·  build $($i.OS.Build)  ·  ligado há $($i.OS.Uptime)"))" Style="{DynamicResource Body}"/>
      <WrapPanel Margin="0,20,0,0">
        <Button x:Name="QRec" Style="{DynamicResource PrimaryButton}" Content="$(if (Test-ABPro) { '⚡  Otimização recomendada' } else { '⚡  Otimização gratuita' })" Margin="0,0,10,8"/>
        <Button x:Name="QClean" Style="{DynamicResource GhostButton}" Content="Limpeza rápida" Margin="0,0,10,8"/>
        <Button x:Name="QRestore" Style="{DynamicResource GhostButton}" Content="Criar ponto de restauração" Margin="0,0,10,8"/>
        <Button x:Name="QRescan" Style="{DynamicResource GhostButton}" Content="Reanalisar" Margin="0,0,10,8"/>
      </WrapPanel>
    </StackPanel>
    <StackPanel Grid.Column="1" VerticalAlignment="Center">
      <TextBlock Text="$score%" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="46" FontWeight="Bold" Foreground="White" HorizontalAlignment="Right"/>
      <TextBlock Text="das otimizações recomendadas já estão ativas" Style="{DynamicResource Muted}" HorizontalAlignment="Right" TextAlignment="Right"/>
      <ProgressBar Style="{DynamicResource Meter}" Value="$score" Margin="0,12,0,0"/>
    </StackPanel>
  </Grid>
</Border>
"@
    $hero.FindName('QRec').Add_Click({ Invoke-ABRecommended })
    $hero.FindName('QClean').Add_Click({ Invoke-ABQuickClean })
    $hero.FindName('QRestore').Add_Click({
        Start-ABJob 'Criando ponto de restauração…' { if (New-ABRestorePoint 'Soapy Boost - manual') { 'OK' } else { 'FAIL' } } $null {
            param($res, $err, $ctx)
            if (((Get-ABLast $res) -eq 'OK')) { $Global:ABRestoreDone = $true; Show-ABToast '✔  Ponto de restauração criado.' 'ok' }
            else { Show-ABToast 'O Windows não permitiu criar o ponto de restauração. Veja o log.' 'err' }
        }
    })
    $hero.FindName('QRescan').Add_Click({ $Global:ABInfo = $null; Show-ABPage 'dash' })
    Add-ABPage $hero

    try { Add-ABAntiCheatDashCard } catch {}

    # ---- Driver de vídeo trocado: sugere limpar o cache de shaders
    try {
        $drv = (@($i.GPUs | ForEach-Object { "$($_.Name)=$($_.Driver)" }) -join ';')
        $seen = [string](Get-ABState 'GPU_DRV_SEEN')
        if (-not $seen) { Set-ABState 'GPU_DRV_SEEN' $drv }
        elseif ($drv -and $seen -ne $drv) {
            $nv = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#66FACC15">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,18,0">
      <TextBlock Text="O driver de vídeo foi atualizado" Style="{DynamicResource CardTitle}"/>
      <TextBlock Style="{DynamicResource Body}" Margin="0,4,0,0" Text="Depois de trocar o driver, os shaders antigos guardados pelos jogos podem causar travadas e erros gráficos. Limpar o cache faz cada jogo recompilar do zero: as primeiras partidas carregam um pouco mais devagar e depois fica tudo liso."/>
    </StackPanel>
    <StackPanel Grid.Column="1" VerticalAlignment="Center">
      <Button x:Name="Go" Style="{DynamicResource PrimaryButton}" Content="Limpar cache de shaders" Margin="0,0,0,8"/>
      <Button x:Name="No" Style="{DynamicResource GhostButton}" Content="Agora não"/>
    </StackPanel>
  </Grid>
</Border>
"@
            $nv.FindName('No').Tag = $drv
            $nv.FindName('No').DataContext = $nv
            $nv.FindName('No').Add_Click({ Set-ABState 'GPU_DRV_SEEN' ([string]$this.Tag); $this.DataContext.Visibility = 'Collapsed' })
            $nv.FindName('Go').Tag = $drv
            $nv.FindName('Go').DataContext = $nv
            $nv.FindName('Go').Add_Click({
                $c = Get-ABCleaner 'clean_shader'
                if (-not (Test-ABItemAllowed $c)) { Show-ABUpgrade $c.Title; return }
                Set-ABState 'GPU_DRV_SEEN' ([string]$this.Tag); $this.DataContext.Visibility = 'Collapsed'
                Start-ABJob $c.Title $c.Run $null {
                    param($res, $err, $ctx)
                    $out = [string](Get-ABLast $res)
                    if ($err -and -not $out) { Show-ABToast "Erro: $err" 'err' } else { Show-ABToast "✔  $out" 'ok'; Write-ABLog "Ação concluída: $out" }
                } $null
            })
            Add-ABPage $nv
        }
    } catch {}

    # ---- Medidores ao vivo
    $sysL = $env:SystemDrive.Substring(0, 1)
    $sys = @($i.Volumes | Where-Object { $_.Letter -eq $sysL })[0]
    $diskPct = 0; $diskTxt = ''
    if ($sys) { $diskPct = 100 - $sys.FreePct; $diskTxt = "$($sys.FreeGB) GB livres de $($sys.SizeGB) GB ($($sys.Media))" }
    $meters = New-ABElement @"
<UniformGrid Columns="3" Margin="0,0,-12,0">
  <Border Style="{DynamicResource Card}" Margin="0,0,12,12">
    <StackPanel>
      <DockPanel><TextBlock Text="PROCESSADOR" Style="{DynamicResource Muted}" FontWeight="SemiBold" VerticalAlignment="Center"/><TextBlock x:Name="CpuVal" Text="—" HorizontalAlignment="Right" FontSize="22" FontWeight="SemiBold" Foreground="White"/></DockPanel>
      <ProgressBar x:Name="CpuBar" Style="{DynamicResource Meter}" Margin="0,10,0,8"/>
      <TextBlock Text="uso em tempo real" Style="{DynamicResource Muted}"/>
    </StackPanel>
  </Border>
  <Border Style="{DynamicResource Card}" Margin="0,0,12,12">
    <StackPanel>
      <DockPanel><TextBlock Text="MEMÓRIA RAM" Style="{DynamicResource Muted}" FontWeight="SemiBold" VerticalAlignment="Center"/><TextBlock x:Name="RamVal" Text="—" HorizontalAlignment="Right" FontSize="22" FontWeight="SemiBold" Foreground="White"/></DockPanel>
      <ProgressBar x:Name="RamBar" Style="{DynamicResource Meter}" Margin="0,10,0,8"/>
      <TextBlock x:Name="RamSub" Text="" Style="{DynamicResource Muted}"/>
    </StackPanel>
  </Border>
  <Border Style="{DynamicResource Card}" Margin="0,0,12,12">
    <StackPanel>
      <DockPanel><TextBlock Text="DISCO DO SISTEMA ($sysL`:)" Style="{DynamicResource Muted}" FontWeight="SemiBold" VerticalAlignment="Center"/><TextBlock Text="$diskPct%" HorizontalAlignment="Right" FontSize="22" FontWeight="SemiBold" Foreground="White"/></DockPanel>
      <ProgressBar Style="{DynamicResource Meter}" Value="$diskPct" Margin="0,10,0,8"/>
      <TextBlock Text="$(X $diskTxt)" Style="{DynamicResource Muted}"/>
    </StackPanel>
  </Border>
</UniformGrid>
"@
    $Global:ABMeters = @{ CpuVal = $meters.FindName('CpuVal'); CpuBar = $meters.FindName('CpuBar'); RamVal = $meters.FindName('RamVal'); RamBar = $meters.FindName('RamBar'); RamSub = $meters.FindName('RamSub') }
    Add-ABPage $meters
    Update-ABMeters

    # ---- Gargalos
    Add-ABSection 'Gargalos e alertas deste PC' 'Análise automática do seu hardware e das configurações atuais do Windows'
    $rows = ''
    $sevMap = @{ bad = @('#FF5C7A', 'GARGALO'); warn = @('#FFB547', 'ATENÇÃO'); info = @('#6AA8FF', 'DICA'); ok = @('#3DDC97', 'OK') }
    foreach ($d in @($Global:ABDiag)) {
        $c = $sevMap[$d.Sev]
        $hex = $c[0].Substring(1)
        $rows += "<Grid Margin='0,7'><Grid.ColumnDefinitions><ColumnDefinition Width='96'/><ColumnDefinition Width='*'/></Grid.ColumnDefinitions><Border CornerRadius='6' Padding='0,3' Width='84' HorizontalAlignment='Left' VerticalAlignment='Top' Background='#22$hex' BorderBrush='#55$hex' BorderThickness='1'><TextBlock Text='$($c[1])' FontSize='10.5' FontWeight='SemiBold' Foreground='$($c[0])' HorizontalAlignment='Center'/></Border><StackPanel Grid.Column='1'><TextBlock Text='$(X $d.Title)' FontWeight='SemiBold' Foreground='White' TextWrapping='Wrap'/><TextBlock Text='$(X $d.Text)' Style='{DynamicResource Body}' Margin='0,2,0,0'/></StackPanel></Grid>"
    }
    Add-ABPage (New-ABElement "<Border Style='{DynamicResource Card}'><StackPanel>$rows</StackPanel></Border>")

    # ---- Hardware
    Add-ABSection 'Configuração da máquina' 'Detectado automaticamente'
    $grid = New-ABElement '<UniformGrid Columns="2" Margin="0,0,-12,0"/>'

    $c = $i.CPU
    $clock = $(if ($c.MaxClock) { '{0:N2} GHz (base informada)' -f ($c.MaxClock / 1000) } else { '' })
    $cache = $(if ($c.L3) { "L2 $([math]::Round($c.L2/1024,1)) MB  ·  L3 $([math]::Round($c.L3/1024)) MB" } else { '' })
    [void]$grid.Children.Add((New-ABInfoCard 'Processador' 'EC4A' @(
        @('Modelo', $c.Name), @('Núcleos / threads', "$($c.Cores) núcleos  ·  $($c.Threads) threads"),
        @('Clock', $clock), @('Cache', $cache), @('Soquete', $c.Socket),
        @('Virtualização', $(if ($c.Virt) { 'Ativada na BIOS' } else { 'Desativada' }))
    )))

    $grows = @()
    foreach ($g in @($i.GPUs)) {
        $tipo = $(if ($g.Integrated) { 'integrada' } else { 'dedicada' })
        $vr = $(if ($g.VRAM_GB) { "  ·  $($g.VRAM_GB) GB VRAM" } else { '' })
        $tipoCap = $tipo.Substring(0, 1).ToUpper() + $tipo.Substring(1)
        $grows += , @($tipoCap, "$($g.Name)$vr")
        $grows += , @('Driver', "$($g.Driver)  ($(Format-ABDate $g.DriverDate))")
    }
    $grows += , @('HAGS', $(if ($i.Features.HAGS) { 'Ativado' } else { 'Desativado' }))
    [void]$grid.Children.Add((New-ABInfoCard 'Placa de vídeo' 'E7FC' $grows))

    $r = $i.RAM
    [void]$grid.Children.Add((New-ABInfoCard 'Memória RAM' 'E950' @(
        @('Total', "$($r.TotalGB) GB"), @('Tipo', $r.Type),
        @('Velocidade', "$($r.Configured) MT/s em uso  ·  $($r.Speed) MT/s nominal"),
        @('Pentes', "$($r.Modules) de $($r.Slots) slots  ·  $(if ($r.Modules -ge 2) { 'dual channel provável' } else { 'single channel provável' })"),
        @('Módulos', $r.Detail)
    )))

    $srows = @()
    foreach ($dk in @($i.Disks)) {
        $hl = $(switch ($dk.Health) { 'Healthy' { 'saudável' } 'Warning' { 'ATENÇÃO' } 'Unhealthy' { 'COM FALHA' } default { $dk.Health } })
        $lt = $(if (@($dk.Letters).Count) { '  ·  ' + ((@($dk.Letters) | ForEach-Object { "${_}:" }) -join ' ') } else { '' })
        $srows += , @("$($dk.Media) $($dk.Bus)", "$($dk.Name)  ·  $($dk.SizeGB) GB  ·  $hl$lt")
    }
    $srows += , @('TRIM', $(if ($i.Features.TRIM -eq $true) { 'Ativado' } elseif ($i.Features.TRIM -eq $false) { 'DESATIVADO' } else { '' }))
    [void]$grid.Children.Add((New-ABInfoCard 'Armazenamento' 'EDA2' $srows))

    $dp = $i.Display
    [void]$grid.Children.Add((New-ABInfoCard 'Tela principal' 'E7F4' @(
        @('Resolução', "$($dp.W) × $($dp.H)"),
        @('Taxa atual', "$($dp.Hz) Hz"),
        @('Máxima suportada', "$($dp.MaxHz) Hz$(if ($dp.MaxHz -gt $dp.Hz) { '  ← ajuste nas Configurações de Tela!' })")
    )))

    $vbsTxt = $(if ($i.Features.VBS) { if ($i.Features.VBS.Running) { 'Ativo' + $(if ($i.Features.VBS.HVCI) { ' (com Integridade de Memória)' } else { '' }) } else { 'Desligado' } } else { 'Indisponível' })
    [void]$grid.Children.Add((New-ABInfoCard 'Sistema' 'E770' @(
        @('Windows', "$($i.OS.Name) $($i.OS.Version)"), @('Build', "$($i.OS.Build)  ·  $($i.OS.Arch)"),
        @('Ligado há', $i.OS.Uptime), @('Modo de Jogo', $(if ($i.Features.GameMode) { 'Ativado' } else { 'Desativado' })),
        @('VBS', $vbsTxt), @('Usuário', $i.User)
    )))

    $b = $i.Board
    [void]$grid.Children.Add((New-ABInfoCard 'Placa-mãe e BIOS' 'E9D9' @(
        @('Placa-mãe', "$($b.Maker) $($b.Model)"), @('Sistema', $b.System),
        @('BIOS', "$($b.BIOS)  ($(Format-ABDate $b.BIOSDate))")
    )))

    $p = $i.Power
    $bt = $(if ($null -ne $p.BatteryPct) { "$($p.BatteryPct)%  ·  $(if ($p.OnBattery) { 'na bateria' } else { 'na tomada' })" } else { '' })
    [void]$grid.Children.Add((New-ABInfoCard 'Energia' 'E7E8' @(
        @('Tipo', $(if ($p.Laptop) { 'Notebook' } else { 'Desktop' })), @('Plano ativo', $p.Plan), @('Bateria', $bt)
    )))

    Add-ABPage $grid
}

function Update-ABMeters {
    $m = $Global:ABMeters
    if (-not $m) { return }
    try {
        $cpu = [math]::Round([ABNative]::CpuUsage())
        $mem = [ABNative]::Memory()
        $used = $mem[0] - $mem[1]
        $m.CpuVal.Text = "$cpu%"; $m.CpuBar.Value = $cpu
        $m.RamVal.Text = "$([int]$mem[2])%"; $m.RamBar.Value = $mem[2]
        $m.RamSub.Text = '{0:N1} GB em uso de {1:N1} GB' -f ($used / 1GB), ($mem[0] / 1GB)
        $m.CpuBar.Foreground = $(if ($cpu -ge 90) { B '#FF5C7A' } else { $Global:Win.FindResource('Accent') })
        $m.RamBar.Foreground = $(if ($mem[2] -ge 88) { B '#FF5C7A' } else { $Global:Win.FindResource('Accent') })
    } catch {}
}

function Invoke-ABQuickClean {
    $ids = $(if (Test-ABPro) { @('clean_temp', 'clean_wer', 'clean_do', 'net_flushdns') } else { @('clean_temp', 'net_flushdns') })
    $lst = ($ids | ForEach-Object { '•  ' + (Get-ABCleaner $_).Title }) -join "`n"
    $extra = $(if (Test-ABPro) { '' } else { "`n`nNo Pro a limpeza rápida também apaga relatórios de erro e o cache de entrega." })
    if (-not (Show-ABDialog 'Limpeza rápida' "Vai rodar:`n`n$lst`n`nNada pessoal é apagado.$extra" 'Limpar agora' 'Cancelar')) { return }
    Start-ABJob 'Limpeza rápida…' {
        param($ids)
        $o = @()
        foreach ($id in $ids) {
            $c = Get-ABCleaner $id
            $r = @(& $c.Run)
            $o += "•  $($c.Title): $($r[$r.Count - 1])"
        }
        $o -join "`n"
    } $ids {
        param($res, $err, $ctx)
        $out = [string](Get-ABLast $res)
        Write-ABLog "Limpeza rápida: $out"
        [void](Show-ABDialog 'Limpeza concluída' $out 'Fechar' '')
    }
}

# ---------------------------------------------------------------------
#  Seções especiais
# ---------------------------------------------------------------------
function Add-ABStorageOverview {
    if (-not $Global:ABInfo) { return }
    $rows = ''
    foreach ($v in @($Global:ABInfo.Volumes)) {
        $used = 100 - $v.FreePct
        $col = $(if ($v.FreePct -lt 12) { '#FF5C7A' } else { '#E8ECF5' })
        $label = $(if ($v.Label) { " — $($v.Label)" } else { '' })
        $rows += "<StackPanel Margin='0,8'><DockPanel><TextBlock Text='$(X "$($v.Letter):$label  ·  $($v.Media)  ·  $($v.FS)")' Foreground='White' FontWeight='SemiBold'/><TextBlock Text='$(X "$($v.FreeGB) GB livres de $($v.SizeGB) GB")' Foreground='$col' HorizontalAlignment='Right'/></DockPanel><ProgressBar Style='{DynamicResource Meter}' Value='$used' Margin='0,8,0,0'/></StackPanel>"
    }
    $trim = $(switch ($Global:ABInfo.Features.TRIM) { $true { '✔ TRIM ativado no Windows' } $false { '⛔ TRIM DESATIVADO — rode: fsutil behavior set DisableDeleteNotify 0' } default { '' } })
    Add-ABPage (New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Text="Suas unidades" Style="{DynamicResource CardTitle}"/>
    $rows
    <TextBlock Text="$(X $trim)" Style="{DynamicResource Muted}" Margin="0,8,0,0"/>
  </StackPanel>
</Border>
"@)
}

function Add-ABDebloatSection {
    Add-ABSection 'Debloat — apps pré-instalados' 'Marque o que quer remover. Os desmarcados por padrão são apps que muita gente usa.'
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <WrapPanel Margin="0,0,0,6"><TextBlock Text="Remover apps da Microsoft que você não usa" Style="{DynamicResource CardTitle}" Margin="0,0,12,4" VerticalAlignment="Center"/>$(Get-ABBadgeXaml 'Situacional')$(Get-ABBadgeXaml 'Irreversível')</WrapPanel>
    <TextBlock Style="{DynamicResource Body}" Text="Apps como Notícias, Clima, Clipchamp e Dicas mantêm tarefas em segundo plano, notificações e atualizações pela Store. Removê-los libera disco e alguns processos."/>
    <TextBlock Style="{DynamicResource Line}"><Run Text="⚠  Atenção: " Foreground="#FFB547" FontWeight="SemiBold"/><Run Text="a remoção vale para todos os usuários do PC. Para voltar, reinstale pela Microsoft Store. Nunca removemos Store, Calculadora, Fotos, Bloco de Notas, Terminal ou componentes do sistema."/></TextBlock>
    <WrapPanel x:Name="List" Margin="0,16,0,0"><TextBlock Text="Procurando apps instalados…" Style="{DynamicResource Muted}"/></WrapPanel>
    <StackPanel Orientation="Horizontal" Margin="0,14,0,0">
      <Button x:Name="Go" Style="{DynamicResource PrimaryButton}" Content="Remover selecionados" IsEnabled="False"/>
      <TextBlock x:Name="Res" Style="{DynamicResource Muted}" VerticalAlignment="Center" Margin="14,0,0,0"/>
    </StackPanel>
  </StackPanel>
</Border>
"@
    $list = $card.FindName('List'); $go = $card.FindName('Go'); $resTb = $card.FindName('Res')
    $go.Tag = $list; $go.DataContext = $resTb
    $go.Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Remover apps pré-instalados (debloat)'; return }
        $names = @($this.Tag.Children | Where-Object { $_ -is [System.Windows.Controls.CheckBox] -and $_.IsChecked } | ForEach-Object { [string]$_.Tag })
        if (-not $names.Count) { Show-ABToast 'Nenhum app selecionado.' 'info'; return }
        if (-not (Show-ABDialog 'Remover apps?' "Serão removidos $($names.Count) apps para todos os usuários. Para voltar, será preciso reinstalar pela Microsoft Store." 'Remover' 'Cancelar' -Danger)) { return }
        $this.IsEnabled = $false
        $this.DataContext.Text = 'Removendo… pode levar alguns minutos.'
        Start-ABJob 'Removendo apps…' { param($n) Remove-ABBloat $n } $names {
            param($res, $err, $ctx)
            $out = [string](Get-ABLast $res)
            $ctx.DataContext.Text = $out
            Show-ABToast "✔  $out" 'ok'
            Fill-ABBloatList $ctx
        } $this
    })
    Add-ABPage $card
    Fill-ABBloatList $go
}

function Fill-ABBloatList($go) {
    Start-ABJob 'Listando apps instalados…' { Get-ABInstalledBloat } $null {
        param($res, $err, $ctx)
        $list = $ctx.Tag
        $list.Children.Clear()
        $items = @($res)
        if (-not $items.Count) {
            [void]$list.Children.Add((New-ABElement '<TextBlock Text="Nenhum app da lista encontrado: seu Windows já está limpo. 👌" Style="{DynamicResource Muted}"/>'))
            $ctx.IsEnabled = $false
            return
        }
        foreach ($a in $items) {
            $cb = New-Object System.Windows.Controls.CheckBox
            $cb.Style = $Global:Win.FindResource('Check')
            $cb.Content = $(if ($a.Note) { "$($a.L)  ($($a.Note))" } else { $a.L })
            $cb.Tag = $a.N
            $cb.IsChecked = [bool]$a.C
            [void]$list.Children.Add($cb)
        }
        $ctx.IsEnabled = $true
    } $go
}

function Add-ABStartupSection {
    Add-ABSection 'Programas na inicialização' 'Cada programa que abre junto com o Windows rouba RAM e CPU do jogo'
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Style="{DynamicResource Body}" Text="Desligue launchers que você não usa sempre (Epic, EA, Ubisoft), atualizadores, apps de RGB e de periféricos. Mantenha áudio, vídeo e o antivírus. Desligar não desinstala nada: o programa só deixa de abrir sozinho, e você religa aqui mesmo quando quiser."/>
    <StackPanel x:Name="List" Margin="0,12,0,0"><TextBlock Text="Lendo programas…" Style="{DynamicResource Muted}"/></StackPanel>
    <WrapPanel Margin="0,12,0,0">
      <Button x:Name="Heavy" Style="{DynamicResource PrimaryButton}" Content="Desligar os de impacto alto" Margin="0,0,10,0"/>
      <Button x:Name="Open" Style="{DynamicResource GhostButton}" Content="Abrir gerenciador de inicialização"/>
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $card.FindName('Open').Add_Click({ Start-Process 'taskmgr.exe' -ArgumentList '/0 /startup' })
    $Global:ABStartupList = $card.FindName('List')
    $card.FindName('Heavy').Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Gerenciar programas da inicialização'; return }
        $h = @($Global:ABStartupItems | Where-Object { $_.Enabled -and $_.Impact -eq 'Alto' })
        if (-not $h.Count) { Show-ABToast 'Nenhum programa de impacto alto ligado. 👌' 'ok'; return }
        $txt = "Vão deixar de abrir com o Windows:`n`n" + (($h | ForEach-Object { "•  $($_.Name)" }) -join "`n") + "`n`nVocê pode religar qualquer um depois."
        if (-not (Show-ABDialog "Desligar $($h.Count) programa(s)?" $txt 'Desligar' 'Cancelar')) { return }
        foreach ($x in $h) { try { Set-ABStartupItem $x $false; $x.Enabled = $false } catch {} }
        Show-ABToast "✔  $($h.Count) programa(s) não abrem mais com o Windows." 'ok'
        Update-ABStartupList
    })
    Add-ABPage $card
    Start-ABJob 'Lendo programas de inicialização…' { Get-ABStartupItems } $null {
        param($res, $err, $ctx)
        $Global:ABStartupItems = @($res)
        Update-ABStartupList
    } $null
}

function Update-ABStartupList {
    $ctx = $Global:ABStartupList
    if (-not $ctx) { return }
    $ctx.Children.Clear()
    $items = @($Global:ABStartupItems)
    if (-not $items.Count) { [void]$ctx.Children.Add((New-ABElement '<TextBlock Text="Nenhum programa encontrado." Style="{DynamicResource Muted}"/>')); return }
    foreach ($s in $items) {
        $col = switch ($s.Impact) { 'Alto' { '#FF8A1F' } 'Manter' { '#3DDC97' } default { '#B2BACB' } }
        $lbl = switch ($s.Impact) { 'Alto' { 'Impacto alto' } 'Manter' { 'Manter ligado' } default { 'Impacto médio' } }
        $row = New-ABElement @"
<Grid Margin="0,5">
  <Grid.ColumnDefinitions><ColumnDefinition Width="220"/><ColumnDefinition Width="120"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
  <TextBlock Text="$(X $s.Name)" Foreground="$(if ($s.Enabled) { 'White' } else { '#7E879C' })" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
  <TextBlock Grid.Column="1" Text="$lbl" Foreground="$col" FontSize="12" VerticalAlignment="Center"/>
  <TextBlock Grid.Column="2" Text="$(X $s.Command)" Foreground="#7E879C" FontSize="11.5" TextTrimming="CharacterEllipsis" VerticalAlignment="Center" Margin="0,0,10,0"/>
  <Button x:Name="Tg" Grid.Column="3" Style="{DynamicResource GhostButton}" Padding="10,4" FontSize="11.5" Content="$(if ($s.Enabled) { 'Desligar' } else { 'Religar' })"/>
</Grid>
"@
        $b = $row.FindName('Tg'); $b.Tag = $s
        $b.Add_Click({
            if (-not (Test-ABPro)) { Show-ABUpgrade 'Gerenciar programas da inicialização'; return }
            $it = $this.Tag
            try { Set-ABStartupItem $it (-not $it.Enabled); $it.Enabled = -not $it.Enabled }
            catch { Show-ABToast "Não foi possível alterar: $($_.Exception.Message)" 'err'; return }
            Show-ABToast $(if ($it.Enabled) { "↩  $($it.Name) volta a abrir com o Windows." } else { "✔  $($it.Name) não abre mais com o Windows." }) 'ok'
            Update-ABStartupList
        })
        [void]$ctx.Children.Add($row)
    }
}
function Build-ABBackupPage {
    $cat = @($Global:ABCategories | Where-Object { $_.Id -eq 'backup' })[0]
    Add-ABPage (New-ABIntroCard $cat)

    $act = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Text="Ações" Style="{DynamicResource CardTitle}" Margin="0,0,0,12"/>
    <WrapPanel>
      <Button x:Name="RP" Style="{DynamicResource PrimaryButton}" Content="Criar ponto de restauração" Margin="0,0,10,8"/>
      <Button x:Name="RA" Style="{DynamicResource DangerButton}" Content="Reverter TODAS as alterações" Margin="0,0,10,8"/>
      <Button x:Name="SR" Style="{DynamicResource GhostButton}" Content="Abrir Restauração do Sistema" Margin="0,0,10,8"/>
      <Button x:Name="OF" Style="{DynamicResource GhostButton}" Content="Abrir pasta de backup e log" Margin="0,0,10,8"/>
      <Button x:Name="RB" Style="{DynamicResource GhostButton}" Content="Reiniciar o PC" Margin="0,0,10,8"/>
      <Button x:Name="SC" Style="{DynamicResource GhostButton}" Content="Criar atalhos (Área de Trabalho e Iniciar)" Margin="0,0,10,8"/>
    </WrapPanel>
    <TextBlock Text="Backup: $(X $Global:AB_Backup)" Style="{DynamicResource Muted}" Margin="0,6,0,0"/>
  </StackPanel>
</Border>
"@
    $act.FindName('RP').Add_Click({
        Start-ABJob 'Criando ponto de restauração…' { if (New-ABRestorePoint 'Soapy Boost - manual') { 'OK' } else { 'FAIL' } } $null {
            param($res, $err, $ctx)
            if (((Get-ABLast $res) -eq 'OK')) { $Global:ABRestoreDone = $true; Show-ABToast '✔  Ponto de restauração criado.' 'ok' }
            else { Show-ABToast 'O Windows não permitiu criar o ponto de restauração. Veja o log.' 'err' }
        }
    })
    $act.FindName('RA').Add_Click({ Invoke-ABRevertAll })
    $act.FindName('SR').Add_Click({ Start-Process 'rstrui.exe' })
    $act.FindName('OF').Add_Click({ Start-Process 'explorer.exe' -ArgumentList $Global:AB_Data })
    $act.FindName('SC').Add_Click({
        Start-ABJob 'Criando executável e atalhos…' { & (Join-Path $Global:AB_Root 'build\Build-Exe.ps1') -Shortcuts } $null {
            param($res, $err, $ctx)
            $out = [string](Get-ABLast $res)
            if ($err -and -not $out) { Show-ABToast "Falha: $err" 'err' } else { Show-ABToast "✔  $out" 'ok' }
        }
    })
    $act.FindName('RB').Add_Click({ if (Show-ABDialog 'Reiniciar agora?' 'Salve seus trabalhos abertos antes de continuar.' 'Reiniciar' 'Cancelar') { Restart-Computer -Force } })
    Add-ABPage $act

    Add-ABSection 'Otimizações aplicadas pelo Soapy Boost' 'Desfaça uma a uma desligando o botão na aba correspondente'
    $rows = ''
    $keys = @($Global:ABState.Keys | Where-Object { $_ -like 'APPLIED|*' } | Sort-Object)
    foreach ($k in $keys) {
        $t = Get-ABTweak $k.Substring(8)
        if (-not $t) { continue }
        $cat2 = @($Global:ABCategories | Where-Object { $_.Id -eq $t.Cat })[0]
        $when = ''; try { $when = ([datetime]$Global:ABState[$k]).ToString('dd/MM/yyyy HH:mm') } catch {}
        $rows += "<Grid Margin='0,5'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='170'/><ColumnDefinition Width='130'/></Grid.ColumnDefinitions><TextBlock Text='$(X $t.Title)' Foreground='White' TextTrimming='CharacterEllipsis'/><TextBlock Grid.Column='1' Text='$(X $cat2.Title)' Foreground='#7E879C'/><TextBlock Grid.Column='2' Text='$when' Foreground='#7E879C' HorizontalAlignment='Right'/></Grid>"
    }
    if (-not $rows) { $rows = "<TextBlock Text='Nenhuma otimização aplicada ainda.' Style='{DynamicResource Muted}'/>" }
    Add-ABPage (New-ABElement "<Border Style='{DynamicResource Card}'><StackPanel>$rows</StackPanel></Border>")

    Add-ABHistorySection

    Add-ABSection 'Log de atividades' 'Últimas 150 linhas'
    $log = ''
    if (Test-Path $Global:AB_Log) { $log = (Get-Content -Path $Global:AB_Log -Tail 150 -Encoding UTF8) -join "`n" }
    $lc = New-ABElement @"
<Border Style="{DynamicResource Card}" Padding="6">
  <TextBox x:Name="Log" Style="{DynamicResource Input}" IsReadOnly="True" FontFamily="Cascadia Mono, Consolas" FontSize="11.5" Height="300" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" BorderThickness="0" Background="Transparent"/>
</Border>
"@
    $tb = $lc.FindName('Log'); $tb.Text = $log; $tb.ScrollToEnd()
    Add-ABPage $lc
}

# ---------------------------------------------------------------------
#  Janela
# ---------------------------------------------------------------------
# Área útil (sem a barra de tarefas) do monitor onde a janela está, em unidades do WPF
function Get-ABMonitorWorkArea {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
        $h = (New-Object System.Windows.Interop.WindowInteropHelper($Global:Win)).Handle
        $scr = [System.Windows.Forms.Screen]::FromHandle($h)
        $src = [System.Windows.PresentationSource]::FromVisual($Global:Win)
        $m = $(if ($src -and $src.CompositionTarget) { $src.CompositionTarget.TransformFromDevice } else { [System.Windows.Media.Matrix]::Identity })
        $wa = $scr.WorkingArea
        return New-Object System.Windows.Rect(($wa.Left * $m.M11), ($wa.Top * $m.M22), ($wa.Width * $m.M11), ($wa.Height * $m.M22))
    } catch { return [System.Windows.SystemParameters]::WorkArea }
}

function Set-ABMaxBounds {
    $wa = Get-ABMonitorWorkArea
    $Global:Win.MaxHeight = $wa.Height + 2; $Global:Win.MaxWidth = $wa.Width + 2
}

function Switch-ABMax {
    if ($Global:Win.WindowState -eq 'Maximized') { $Global:Win.WindowState = 'Normal' }
    else {
        Set-ABMaxBounds
        $Global:Win.WindowState = 'Maximized'
    }
}

function Close-ABApp {
    if ($Global:ABNeedReboot) {
        if (Show-ABDialog 'Reiniciar o PC?' 'Algumas otimizações só têm efeito completo depois de reiniciar o Windows. Reiniciar agora?' 'Reiniciar agora' 'Depois') {
            Restart-Computer -Force
        }
    }
    $Global:Win.Close()
}

function Start-ABApp {
    [ABNative]::SetAppId('SoapyBoost.App')
    $xaml = [IO.File]::ReadAllText((Join-Path $Global:AB_Root 'ui\MainWindow.xaml'), [Text.Encoding]::UTF8)
    $xaml = $xaml -replace '^\s*<\?xml[^>]*\?>', ''
    $Global:Win = [Windows.Markup.XamlReader]::Parse($xaml)
    $Global:UI = @{}
    foreach ($n in @('RootBorder', 'RootGrid', 'NavPanel', 'PageHost', 'PageTitle', 'PageSubtitle', 'Scroll', 'StatusText', 'StatusDot',
                     'BusyBar', 'BtnMin', 'BtnMax', 'BtnClose', 'TitleBar', 'LogoArea', 'DialogOverlay', 'DlgTitle', 'DlgText',
                     'DlgOk', 'DlgCancel', 'Toast', 'ToastText', 'ToastBar', 'FooterMachine', 'FooterInfo', 'LaptopChip',
                     'SearchBox', 'SearchHint', 'DlgStep', 'DlgChoices', 'DlgButtons')) {
        $Global:UI[$n] = $Global:Win.FindName($n)
    }

    # Ícone (janela, barra de tarefas e logo da barra lateral)
    try {
        $ico = Join-Path $Global:AB_Root 'assets\SoapyBoost.ico'
        if (Test-Path $ico) { $Global:Win.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object System.Uri($ico))) }
        $png = Join-Path $Global:AB_Root 'assets\logo.png'
        if (Test-Path $png) {
            $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmp.BeginInit(); $bmp.UriSource = New-Object System.Uri($png); $bmp.CacheOption = 'OnLoad'; $bmp.EndInit(); $bmp.Freeze()
            $Global:Win.FindName('LogoImg').Source = $bmp
        }
    } catch { Write-ABLog "Ícone não carregado: $($_.Exception.Message)" 'AVISO' }
    Invoke-ABMigration

    # Cantos e recorte (Win11 arredonda; Win10 fica reto para casar com o blur)
    $Global:AB_Radius = $(if ($Global:AB_Build -ge 22000) { 12 } else { 0 })
    $Global:UI.RootBorder.CornerRadius = New-Object System.Windows.CornerRadius($Global:AB_Radius)
    $Global:UI.RootGrid.Add_SizeChanged({
        $rect = New-Object System.Windows.Rect(0, 0, $this.ActualWidth, $this.ActualHeight)
        $this.Clip = New-Object System.Windows.Media.RectangleGeometry($rect, $Global:AB_Radius, $Global:AB_Radius)
    })

    # Vidro: Acrylic no Windows 11, Blur no Windows 10
    $Global:Win.Add_SourceInitialized({
        try {
            $h = (New-Object System.Windows.Interop.WindowInteropHelper($Global:Win)).Handle
            if ($Global:AB_Build -ge 22000) { [ABNative]::RoundCorners($h); [ABNative]::EnableBlur($h, 4, [uint32]0x30140F0C) }
            else { [ABNative]::EnableBlur($h, 3, [uint32]0) }
        } catch { Write-ABLog "Efeito de vidro indisponível: $($_.Exception.Message)" 'AVISO' }
    })

    # Barra de título / botões
    $drag = {
        param($s, $e)
        if ($e.ClickCount -eq 2) { Switch-ABMax } else { try { $Global:Win.DragMove() } catch {} }
    }
    $Global:UI.TitleBar.Add_MouseLeftButtonDown($drag)
    $Global:UI.LogoArea.Add_MouseLeftButtonDown($drag)
    $Global:UI.BtnMin.Add_Click({ $Global:Win.WindowState = 'Minimized' })
    $Global:UI.BtnMax.Add_Click({ Switch-ABMax })
    $Global:UI.BtnClose.Add_Click({ Close-ABApp })

    # Diálogo
    $Global:UI.DlgOk.Add_Click({ $Global:ABDlgResult = $true; if ($Global:ABDlgFrame) { $Global:ABDlgFrame.Continue = $false } })
    $Global:UI.DlgCancel.Add_Click({ $Global:ABDlgResult = $(if ($Global:ABChoiceMode) { -1 } else { $false }); if ($Global:ABDlgFrame) { $Global:ABDlgFrame.Continue = $false } })

    # Timers
    $Global:ABToastTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABToastTimer.Interval = [TimeSpan]::FromSeconds(5)
    $Global:ABToastTimer.Add_Tick({ $Global:UI.Toast.Visibility = 'Collapsed'; $Global:ABToastTimer.Stop() })

    $Global:ABJobTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABJobTimer.Interval = [TimeSpan]::FromMilliseconds(250)
    $Global:ABJobTimer.Add_Tick({ Invoke-ABJobPoll })
    $Global:ABJobTimer.Start()

    $Global:ABLiveTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABLiveTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
    $Global:ABLiveTimer.Add_Tick({ Update-ABMeters })
    $Global:ABLiveTimer.Start()
    [void][ABNative]::CpuUsage()

    $Global:ABMonTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABMonTimer.Interval = [TimeSpan]::FromSeconds(1)
    $Global:ABMonTimer.Add_Tick({ Update-ABMonitor })

    $Global:ABBenchTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABBenchTimer.Interval = [TimeSpan]::FromSeconds(1)
    $Global:ABBenchTimer.Add_Tick({ Invoke-ABBenchTick })

    # Sessão de jogo: monitor dentro do app (o monitor em segundo plano tem prioridade quando instalado)
    $Global:ABSessionTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABSessionTimer.Interval = [TimeSpan]::FromSeconds(4)
    $Global:ABSessionTimer.Add_Tick({ Invoke-ABSessionWatchTick })
    $Global:ABSessionTimer.Start()

    # Busca (espera 350 ms depois da última tecla)
    $Global:ABSearchTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABSearchTimer.Interval = [TimeSpan]::FromMilliseconds(350)
    $Global:ABSearchTimer.Add_Tick({
        $Global:ABSearchTimer.Stop()
        $q = $Global:UI.SearchBox.Text.Trim()
        if ($q.Length -ge 2) { Show-ABSearch $q }
        elseif ($Global:ABCurrentPage -eq 'search') { Show-ABPage $(if ($Global:ABLastNav) { $Global:ABLastNav } else { 'dash' }) }
    })
    $Global:UI.SearchBox.Add_TextChanged({
        $Global:UI.SearchHint.Visibility = $(if ($Global:UI.SearchBox.Text) { 'Collapsed' } else { 'Visible' })
        $Global:ABSearchTimer.Stop(); $Global:ABSearchTimer.Start()
    })
    $Global:UI.SearchBox.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Escape') { $Global:UI.SearchBox.Text = '' } })

    # Menu lateral
    foreach ($c in $Global:ABCategories) {
        $rb = New-Object System.Windows.Controls.RadioButton
        $rb.Style = $Global:Win.FindResource('NavButton')
        $rb.Content = $c.Title
        $rb.Tag = $c.Glyph
        $rb.GroupName = 'nav'
        $rb.CommandParameter = $c.Id
        $rb.Add_Checked({ Show-ABPage ([string]$this.CommandParameter) })
        [void]$Global:UI.NavPanel.Children.Add($rb)
    }

    $Global:UI.FooterMachine.Text = $env:COMPUTERNAME
    Update-ABPlanChip
    Write-ABLog "Soapy Boost $($Global:AB_Version) iniciado (build $($Global:AB_Build))"

    $Global:Win.Add_Closed({
        $Global:ABJobTimer.Stop(); $Global:ABLiveTimer.Stop(); try { $Global:ABUpdateTimer.Stop() } catch {}; try { $Global:ABTempTimer.Stop() } catch {}; Stop-ABTray; try { Exit-ABOverlay } catch {}; try { Exit-ABCs2 } catch {}; $Global:ABMonTimer.Stop(); $Global:ABSessionTimer.Stop(); $Global:ABBenchTimer.Stop()
        try { Stop-ABSensors } catch {}
        foreach ($j in @($Global:ABJobs)) { try { $j.PS.Stop(); $j.PS.Dispose() } catch {} }
        try { $Global:ABDriftTimer.Stop(); $Global:ABShowTimer.Stop() } catch {}
        $Global:Win.Dispatcher.InvokeShutdown()
    })
    $Global:Win.Add_ContentRendered({ $Global:UI.NavPanel.Children[0].IsChecked = $true })

    Initialize-ABWindow
    Initialize-ABUpdater
    Initialize-ABTray
    try { Initialize-ABOverlay } catch { Write-ABLog "Contador no jogo indisponível: $($_.Exception.Message)" 'AVISO' }
    try { Initialize-ABCs2 } catch { Write-ABLog "CS2 (histórico e clipes) indisponível: $($_.Exception.Message)" 'AVISO' }
    Initialize-ABBackground
    Initialize-ABTempRecorder
    Initialize-ABShortcuts
    # outra cópia do app pediu para mostrar a janela (o usuário abriu o atalho de novo)
    $Global:ABShowTimer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABShowTimer.Interval = [TimeSpan]::FromMilliseconds(400)
    $Global:ABShowTimer.Add_Tick({ if ($Global:AB_ShowEvent -and $Global:AB_ShowEvent.WaitOne(0)) { Show-ABMainWindow } })
    $Global:ABShowTimer.Start()
    if ($Global:ABAutostartJustEnabled) { Show-ABToast 'O Soapy Boost agora abre junto com o Windows e fica perto do relógio vigiando suas otimizações. Dá para desligar em «Minha conta».' 'ok' }
    if ($Global:AB_StartInTray -and $Global:ABTray) { Write-ABLog 'Iniciado em segundo plano.' } else { $Global:Win.Show() }
    [System.Windows.Threading.Dispatcher]::Run()
}
