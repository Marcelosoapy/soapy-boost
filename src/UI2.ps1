# =====================================================================
#  Soapy Boost — Interface (parte 2)
#  Perfis · Jogos · Benchmark · Monitor · Central AMD · Busca · Assistente · Histórico
# =====================================================================

# ---------------------------------------------------------------------
#  Animações e navegação
# ---------------------------------------------------------------------
function New-ABAnim([double]$From, [double]$To, [int]$Ms) {
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation
    $a.From = $From; $a.To = $To
    $a.Duration = New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds($Ms))
    $e = New-Object System.Windows.Media.Animation.CubicEase; $e.EasingMode = 'EaseOut'
    $a.EasingFunction = $e
    return $a
}

function Start-ABPageAnim {
    try {
        $ph = $Global:UI.PageHost
        $ph.BeginAnimation([System.Windows.UIElement]::OpacityProperty, (New-ABAnim 0 1 240))
        $ph.RenderTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, (New-ABAnim 16 0 280))
    } catch {}
}

function Start-ABToastAnim {
    try {
        $t = $Global:UI.Toast
        $t.BeginAnimation([System.Windows.UIElement]::OpacityProperty, (New-ABAnim 0 1 200))
        $t.RenderTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, (New-ABAnim 40 0 260))
    } catch {}
}

function Select-ABNav([string]$Id) {
    foreach ($rb in $Global:UI.NavPanel.Children) {
        if ([string]$rb.CommandParameter -eq $Id) {
            if ($rb.IsChecked) { Show-ABPage $Id } else { $rb.IsChecked = $true }
            return
        }
    }
}

# ---------------------------------------------------------------------
#  Diálogo de escolha (assistente)
# ---------------------------------------------------------------------
function Show-ABChoice {
    param([string]$Title, [string]$Text, [string[]]$Options, [string]$Step = '', [int]$Recommended = -1, [switch]$AllowSkip)
    $u = $Global:UI
    $u.DlgTitle.Text = $Title; $u.DlgText.Text = $Text
    $u.DlgStep.Text = $Step; $u.DlgStep.Visibility = $(if ($Step) { 'Visible' } else { 'Collapsed' })
    $u.DlgChoices.Children.Clear()
    for ($i = 0; $i -lt $Options.Count; $i++) {
        $b = New-Object System.Windows.Controls.Button
        $b.Style = $Global:Win.FindResource($(if ($i -eq $Recommended) { 'PrimaryButton' } else { 'GhostButton' }))
        $b.Margin = '0,0,0,8'; $b.Padding = '16,12'
        $b.Content = $Options[$i]; $b.Tag = $i
        $b.Add_Click({ $Global:ABDlgResult = [int]$this.Tag; $Global:ABDlgFrame.Continue = $false })
        [void]$u.DlgChoices.Children.Add($b)
    }
    $u.DlgChoices.Visibility = 'Visible'
    $u.DlgOk.Visibility = 'Collapsed'
    $u.DlgCancel.Content = 'Pular'
    $u.DlgButtons.Visibility = $(if ($AllowSkip) { 'Visible' } else { 'Collapsed' })
    $Global:ABChoiceMode = $true
    $Global:ABDlgResult = -1
    $Global:ABDlgFrame = New-Object System.Windows.Threading.DispatcherFrame
    $u.DialogOverlay.Visibility = 'Visible'
    [System.Windows.Threading.Dispatcher]::PushFrame($Global:ABDlgFrame)
    $u.DialogOverlay.Visibility = 'Collapsed'
    $Global:ABChoiceMode = $false
    $u.DlgChoices.Visibility = 'Collapsed'; $u.DlgStep.Visibility = 'Collapsed'
    $u.DlgOk.Visibility = 'Visible'; $u.DlgButtons.Visibility = 'Visible'
    return [int]$Global:ABDlgResult
}

# ---------------------------------------------------------------------
#  Assistente de primeiro uso
# ---------------------------------------------------------------------
function Get-ABPreset([string]$Id) { return @($Global:ABPresets | Where-Object { $_.Id -eq $Id })[0] }

function Start-ABWizard {
    $r = Show-ABChoice 'Bem-vindo ao Soapy Boost 👋' "São só 3 perguntas. Com elas o app entende como você usa o PC e bloqueia automaticamente o que poderia atrapalhar.`n`nVocê joga pelo app Xbox, Game Pass ou Microsoft Store?" @('Sim, uso Game Pass / app Xbox', 'Não') 'PASSO 1 DE 3' -1 -AllowSkip
    if ($r -lt 0) { Set-ABState 'PREFS' @{ Done = $true; GamePass = $false; Work = $false; Goal = 'balanced' }; return }
    $gp = ($r -eq 0)
    $r = Show-ABChoice 'Uso do PC' 'Este PC também é usado para trabalho ou escola (VPN, rede da empresa, Teams, políticas de segurança)?' @('Sim, também uso para trabalho/escola', 'Não, é para jogos e uso pessoal') 'PASSO 2 DE 3' -1 -AllowSkip
    if ($r -lt 0) { return }
    $work = ($r -eq 0)
    $ids = @('competitive', 'balanced', 'streamer', 'laptop')
    $opts = @('Competitivo — máximo FPS e mínima latência', 'Equilibrado — o melhor com segurança (recomendado)', 'Streamer — jogo + OBS + Discord estáveis', 'Notebook — silêncio, temperatura e bateria')
    $rec = $(if ($Global:ABInfo -and $Global:ABInfo.Power.Laptop) { 3 } else { 1 })
    $r = Show-ABChoice 'Seu objetivo' 'O que é mais importante para você? (dá para trocar depois em Perfis)' $opts 'PASSO 3 DE 3' $rec -AllowSkip
    if ($r -lt 0) { return }
    $goal = $ids[$r]
    Set-ABState 'PREFS' @{ Done = $true; GamePass = $gp; Work = $work; Goal = $goal }
    Write-ABLog "Assistente: GamePass=$gp Trabalho=$work Objetivo=$goal"
    $p = Get-ABPreset $goal
    if (-not (Test-ABPro)) {
        Show-ABPage 'dash'
        Show-ABToast 'Preferências salvas. Comece pela «Otimização gratuita» no Painel: são as 10 que mais fazem diferença.' 'ok'
        return
    }
    $plan = Get-ABPlan $p.On $p.Off
    $txt = Format-ABPlan $plan
    if (-not $txt) { Show-ABToast "Preferências salvas. O PC já está no perfil $($p.Title)." 'ok'; return }
    if (Show-ABDialog "Aplicar o perfil $($p.Title) agora?" "$txt`n`nSerá criado um ponto de restauração antes. Tudo pode ser desfeito depois." 'Aplicar agora' 'Depois') {
        Invoke-ABPlan $plan $p.Id
    } else { Show-ABPage $Global:ABCurrentPage }
}

# ---------------------------------------------------------------------
#  Aplicar um plano (perfil / importação)
# ---------------------------------------------------------------------
function Invoke-ABPlan($plan, [string]$Label) {
    if (-not ($plan.Apply.Count + $plan.Revert.Count)) { Show-ABToast 'Nada a mudar: o PC já está assim. 👌' 'ok'; return }
    if ($Global:ABRestoreDone) { Complete-ABPlan $plan $Label; return }
    Start-ABJob 'Criando ponto de restauração…' { if (New-ABRestorePoint 'Soapy Boost - antes de aplicar perfil') { 'OK' } else { 'FAIL' } } $null {
        param($res, $err, $ctx)
        if ((Get-ABLast $res) -eq 'OK') { $Global:ABRestoreDone = $true }
        else { Show-ABToast 'Ponto de restauração não criado (o backup interno continua valendo).' 'warn' }
        Complete-ABPlan $ctx.Plan $ctx.Label
    } @{ Plan = $plan; Label = $Label }
}

function Complete-ABPlan($plan, [string]$Label) {
    $ok = 0; $fail = 0; $reboot = $false
    foreach ($t in @($plan.Apply)) {
        Set-ABStatus "Aplicando: $($t.Title)…" 'busy'; Update-ABUI
        $r = Invoke-ABTweak $t
        if ($r.Ok) { $ok++; if ($t.Reboot) { $reboot = $true } } else { $fail++ }
    }
    foreach ($t in @($plan.Revert)) {
        Set-ABStatus "Desfazendo: $($t.Title)…" 'busy'; Update-ABUI
        $r = Invoke-ABTweak $t -Revert
        if ($r.Ok) { $ok++; if ($t.Reboot) { $reboot = $true } } else { $fail++ }
    }
    if ($Label) { Set-ABState 'PROFILE' $Label }
    if ($reboot) { $Global:ABNeedReboot = $true }
    $msg = "✔  $ok alterações feitas."
    if ($fail) { $msg += " $fail falharam (veja o log)." }
    if ($reboot) { $msg += ' Reinicie o PC para o efeito completo.' }
    Set-ABStatus 'Pronto'
    Show-ABToast $msg $(if ($fail) { 'warn' } else { 'ok' })
    Show-ABPage $Global:ABCurrentPage
}

# ---------------------------------------------------------------------
#  Página: Perfis
# ---------------------------------------------------------------------
function Build-ABProfilesPage {
    $cat = @($Global:ABCategories | Where-Object { $_.Id -eq 'profiles' })[0]
    Add-ABPage (New-ABIntroCard $cat)
    Add-ABSection 'Perfis prontos' 'Veja exatamente o que muda antes de aplicar. Itens incompatíveis com o seu PC são pulados.'
    $cur = [string](Get-ABState 'PROFILE')
    $grid = New-ABElement '<UniformGrid Columns="2" Margin="0,0,-12,0"/>'
    foreach ($p in $Global:ABPresets) {
        $hex = $p.Color.Substring(1)
        $active = $(if ($cur -eq $p.Id) { "<Border CornerRadius='6' Padding='8,2' Margin='8,0,0,0' Background='#22$hex' BorderBrush='#55$hex' BorderThickness='1' VerticalAlignment='Center'><TextBlock Text='EM USO' FontSize='10.5' FontWeight='SemiBold' Foreground='$($p.Color)'/></Border>" } else { '' })
        $card = New-ABElement @"
<Border Style="{DynamicResource Card}" Margin="0,0,12,12">
  <DockPanel>
    <StackPanel DockPanel.Dock="Top">
      <StackPanel Orientation="Horizontal">
        <Ellipse Width="10" Height="10" Fill="$($p.Color)" VerticalAlignment="Center" Margin="0,0,10,0"/>
        <TextBlock Text="$(X $p.Title)" Style="{DynamicResource CardTitle}" FontSize="16"/>
        $active
      </StackPanel>
      <TextBlock Text="$(X $p.Tag)" Foreground="$($p.Color)" FontSize="12" Margin="20,3,0,0"/>
      <TextBlock Text="$(X $p.Desc)" Style="{DynamicResource Body}" Margin="0,10,0,0"/>
    </StackPanel>
    <WrapPanel DockPanel.Dock="Bottom" Margin="0,14,0,0" VerticalAlignment="Bottom">
      <Button x:Name="Go" Style="{DynamicResource PrimaryButton}" Content="Ver o que muda e aplicar…"/>
    </WrapPanel>
  </DockPanel>
</Border>
"@
        $b = $card.FindName('Go'); $b.Tag = $p.Id
        $b.Add_Click({
            $p = Get-ABPreset ([string]$this.Tag)
            if (-not (Test-ABPro)) { Show-ABUpgrade "Perfil $($p.Title)"; return }
            $Global:Win.Cursor = [Windows.Input.Cursors]::Wait; Update-ABUI
            $plan = Get-ABPlan $p.On $p.Off
            $Global:Win.Cursor = $null
            $txt = Format-ABPlan $plan
            if (-not ($plan.Apply.Count + $plan.Revert.Count)) { Show-ABToast "O PC já está no perfil $($p.Title). 👌" 'ok'; Set-ABState 'PROFILE' $p.Id; return }
            if (Show-ABDialog "Perfil $($p.Title)" "$txt`n`nSerá criado um ponto de restauração antes." 'Aplicar perfil' 'Cancelar') { Invoke-ABPlan $plan $p.Id }
        })
        [void]$grid.Children.Add($card)
    }
    Add-ABPage $grid

    $def = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,20,0">
      <TextBlock Text="Padrão do Windows" Style="{DynamicResource CardTitle}"/>
      <TextBlock Text="Desfaz tudo o que o Soapy Boost aplicou, voltando cada valor exatamente ao original salvo no backup." Style="{DynamicResource Body}" Margin="0,6,0,0"/>
    </StackPanel>
    <Button x:Name="Go" Grid.Column="1" Style="{DynamicResource DangerButton}" Content="Reverter tudo" VerticalAlignment="Center"/>
  </Grid>
</Border>
"@
    $def.FindName('Go').Add_Click({ Invoke-ABRevertAll })
    Add-ABPage $def

    # Preferências
    Add-ABSection 'Suas preferências' 'Respondidas no assistente — usadas para bloquear o que não combina com você'
    $pf = Get-ABPrefs
    $goalTitle = $(if ($pf.Goal) { (Get-ABPreset $pf.Goal).Title } else { '—' })
    $prefCard = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel>
      <TextBlock Style="{DynamicResource Body}"><Run Text="Game Pass / app Xbox:  " Foreground="#7E879C"/><Run Text="$(if ($pf.GamePass) { 'sim' } else { 'não' })" Foreground="White"/></TextBlock>
      <TextBlock Style="{DynamicResource Body}" Margin="0,4,0,0"><Run Text="PC de trabalho/escola:  " Foreground="#7E879C"/><Run Text="$(if ($pf.Work) { 'sim' } else { 'não' })" Foreground="White"/></TextBlock>
      <TextBlock Style="{DynamicResource Body}" Margin="0,4,0,0"><Run Text="Objetivo:  " Foreground="#7E879C"/><Run Text="$(X $goalTitle)" Foreground="White"/></TextBlock>
    </StackPanel>
    <Button x:Name="Go" Grid.Column="1" Style="{DynamicResource GhostButton}" Content="Refazer assistente" VerticalAlignment="Center"/>
  </Grid>
</Border>
"@
    $prefCard.FindName('Go').Add_Click({ Start-ABWizard; Show-ABPage 'profiles' })
    Add-ABPage $prefCard

    # Exportar / importar
    Add-ABSection 'Exportar e importar' 'Leve sua configuração para outro PC ou guarde um backup dela'
    $io = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Text="O arquivo .json guarda: otimizações ativas, perfis de jogos e a configuração da Sessão de jogo. Na importação, o app mostra o que vai mudar e pula o que não for compatível com o outro PC." Style="{DynamicResource Body}"/>
    <WrapPanel Margin="0,14,0,0">
      <Button x:Name="Ex" Style="{DynamicResource PrimaryButton}" Content="Exportar configuração…" Margin="0,0,10,8"/>
      <Button x:Name="Im" Style="{DynamicResource GhostButton}" Content="Importar configuração…" Margin="0,0,10,8"/>
    </WrapPanel>
    <Border Height="1" Background="#14FFFFFF" Margin="0,8,0,12"/>
    <TextBlock Text="Na sua conta Soapy Boost" Style="{DynamicResource CardTitle}"/>
    <TextBlock Style="{DynamicResource Body}" Margin="0,4,0,0" Text="Guarde a configuração na nuvem e recupere em qualquer PC ativado na sua conta, ou depois de formatar. Fica só uma cópia: salvar de novo substitui a anterior."/>
    <WrapPanel Margin="0,12,0,0">
      <Button x:Name="CUp" Style="{DynamicResource PrimaryButton}" Content="Salvar na minha conta" Margin="0,0,10,8"/>
      <Button x:Name="CDn" Style="{DynamicResource GhostButton}" Content="Restaurar da minha conta" Margin="0,0,10,8"/>
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $io.FindName('Ex').Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Exportar configuração'; return }
        $d = New-Object Microsoft.Win32.SaveFileDialog
        $d.Filter = 'Configuração Soapy Boost (*.json)|*.json'
        $d.FileName = "SoapyBoost-$($env:COMPUTERNAME)-$(Get-Date -Format 'yyyy-MM-dd').json"
        if ($d.ShowDialog($Global:Win)) {
            try { Export-ABConfig $d.FileName; Show-ABToast "✔  Configuração exportada para $([IO.Path]::GetFileName($d.FileName))" 'ok' }
            catch { Show-ABToast "Falha ao exportar: $($_.Exception.Message)" 'err' }
        }
    })
    $io.FindName('Im').Add_Click({ if (-not (Test-ABPro)) { Show-ABUpgrade 'Importar configuração'; return }; Invoke-ABImport })
    $io.FindName('CUp').Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Configuração salva na sua conta'; return }
        $arg = @{ Token = $Global:ABLicense.Token; Settings = (Get-ABConfigObject) }
        Start-ABJob 'Salvando configuração na sua conta…' { param($a) Invoke-ABCloudConfig $a.Token 'settings_put' $a.Settings } $arg {
            param($res, $err, $ctx)
            if ($err) { Show-ABToast "Não foi possível salvar: $err" 'err'; return }
            Show-ABToast '✔  Configuração salva na sua conta. Em outro PC, use «Restaurar da minha conta».' 'ok'
        }
    })
    $io.FindName('CDn').Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Configuração salva na sua conta'; return }
        Start-ABJob 'Baixando configuração da sua conta…' { param($t) Invoke-ABCloudConfig $t 'settings_get' $null } $Global:ABLicense.Token {
            param($res, $err, $ctx)
            if ($err) { Show-ABToast "Não foi possível baixar: $err" 'err'; return }
            $r = Get-ABLast $res
            if (-not $r -or -not $r.found -or -not $r.settings) { Show-ABToast 'Ainda não há configuração salva na sua conta. Use «Salvar na minha conta» no PC que já está configurado.' 'info'; return }
            $when = ''; try { $when = ([datetime]$r.updated_at).ToLocalTime().ToString('dd/MM/yyyy HH:mm') } catch {}
            Invoke-ABImportObject $r.settings "sua conta ($($r.computer), $when)"
        }
    })
    Add-ABPage $io
}

function Invoke-ABImport {
    $d = New-Object Microsoft.Win32.OpenFileDialog
    $d.Filter = 'Configuração Soapy Boost (*.json)|*.json'
    if (-not $d.ShowDialog($Global:Win)) { return }
    try { $o = Read-ABConfig $d.FileName } catch { Show-ABToast "Arquivo inválido: $($_.Exception.Message)" 'err'; return }
    Invoke-ABImportObject $o $d.FileName
}

function Invoke-ABImportObject($o, [string]$Source) {
    $plan = Get-ABPlan @($o.Applied) @()
    $games = @($o.Games | Where-Object { $_.Exe -and (Test-Path -LiteralPath $_.Exe) })
    $txt = Format-ABPlan $plan
    if (-not $txt) { $txt = 'Nenhuma otimização nova para ativar.' }
    $txt += "`n`nPerfis de jogos encontrados neste PC: $($games.Count) de $(@($o.Games).Count)."
    $txt += "`nConfiguração da Sessão de jogo: será substituída."
    if (-not (Show-ABDialog "Importar de $($o.Computer) ($($o.Exported))" $txt 'Importar' 'Cancelar')) { return }
    if ($o.Session) { $cfg = Get-ABSessionCfg; foreach ($pp in $o.Session.PSObject.Properties) { if ($cfg.Contains($pp.Name)) { $cfg[$pp.Name] = $pp.Value } }; Save-ABSessionCfg $cfg }
    if ($games.Count) {
        $list = @(Get-ABGames)
        foreach ($g in $games) {
            if (-not @($list | Where-Object { $_.Exe -eq $g.Exe }).Count) { $list += New-ABGameProfile $g }
        }
        Save-ABGames $list
        foreach ($g in $games) { foreach ($opt in 'Prio', 'Gpu', 'DefEx', 'Fso', 'Session') { if ($g.$opt) { try { Set-ABGameOption $g $opt $true } catch {} } } }
    }
    Write-ABLog "Configuração importada de $Source"
    Invoke-ABPlan $plan 'import'
    if (-not ($plan.Apply.Count)) { Show-ABToast '✔  Configuração importada.' 'ok'; Show-ABPage $Global:ABCurrentPage }
}

# ---------------------------------------------------------------------
#  Página: Jogos
# ---------------------------------------------------------------------
$Global:ABIconCache = @{}
function Get-ABIconSource([string]$Path) {
    if ($Global:ABIconCache.ContainsKey($Path)) { return $Global:ABIconCache[$Path] }
    $src = $null
    try {
        $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($Path)
        $src = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($ico.Handle, [System.Windows.Int32Rect]::Empty, [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
        $src.Freeze(); $ico.Dispose()
    } catch {}
    $Global:ABIconCache[$Path] = $src
    return $src
}

$Global:ABGameOpts = [ordered]@{
    Prio = 'Prioridade alta'; Gpu = 'GPU dedicada'; DefEx = 'Excluir do Defender'; Fso = 'Sem otimização de tela cheia'; Session = 'Sessão de jogo automática'
}
$Global:ABSessionLabels = [ordered]@{
    StopServices = 'Pausar serviços de fundo (indexação, SysMain, Windows Update, impressão…)'
    PowerPlan = 'Plano de energia máximo enquanto joga'
    PurgeRam = 'Limpar a RAM (standby) ao abrir o jogo'
    SmartPurge = 'Limpeza inteligente de RAM durante o jogo (quando a RAM livre fica abaixo de 1 GB)'
    Notifications = 'Silenciar notificações do Windows'
    HighPriority = 'Prioridade alta para o processo do jogo'
    PCoresOnly = 'Usar só os núcleos de desempenho (P-cores) no jogo — Intel 12ª geração ou mais nova'
    RestartApps = 'Reabrir os apps fechados quando o jogo terminar'
}

function Build-ABGamesPage {
    $cat = @($Global:ABCategories | Where-Object { $_.Id -eq 'games' })[0]
    Add-ABPage (New-ABIntroCard $cat)
    Add-ABSessionCard

    Add-ABSection 'Seus jogos' 'Detectados na Steam, Epic, GOG, Ubisoft, Riot e Xbox. Faltou algum? Adicione o .exe manualmente.'
    $bar = New-ABElement @"
<WrapPanel Margin="0,0,0,12">
  <Button x:Name="Scan" Style="{DynamicResource PrimaryButton}" Content="Procurar jogos instalados" Margin="0,0,10,0"/>
  <Button x:Name="Add" Style="{DynamicResource GhostButton}" Content="Adicionar jogo (.exe)…" Margin="0,0,10,0"/>
  <TextBlock x:Name="Info" Style="{DynamicResource Muted}" VerticalAlignment="Center"/>
</WrapPanel>
"@
    $bar.FindName('Scan').Add_Click({ Start-ABGameScan })
    $bar.FindName('Add').Add_Click({
        $d = New-Object Microsoft.Win32.OpenFileDialog
        $d.Filter = 'Executável do jogo (*.exe)|*.exe'; $d.Title = 'Escolha o executável do jogo'
        if ($d.ShowDialog($Global:Win)) {
            $list = @(Get-ABGames)
            if (-not @($list | Where-Object { $_.Exe -eq $d.FileName }).Count) {
                $vi = (Get-Item $d.FileName).VersionInfo
                $name = $(if ($vi.ProductName) { $vi.ProductName } else { [IO.Path]::GetFileNameWithoutExtension($d.FileName) })
                $list += New-ABGameProfile ([pscustomobject]@{ Name = $name; Exe = $d.FileName; Dir = (Split-Path $d.FileName -Parent); Source = 'Manual' })
                Save-ABGames @($list | Sort-Object Name)
            }
            Show-ABPage 'games'
        }
    })
    Add-ABPage $bar

    $games = @(Get-ABGames)
    if (-not $games.Count -and -not (Test-Path $Global:AB_GamesFile)) {
        $bar.FindName('Info').Text = 'Procurando jogos pela primeira vez…'
        Start-ABGameScan
        return
    }
    $bar.FindName('Info').Text = "$($games.Count) jogo(s)"
    if (-not $games.Count) {
        Add-ABPage (New-ABElement '<Border Style="{DynamicResource Card}"><TextBlock Style="{DynamicResource Body}" Text="Nenhum jogo encontrado. Use &quot;Adicionar jogo (.exe)…&quot; para incluir manualmente."/></Border>')
        return
    }
    $defList = @(); try { $defList = @((Get-MpPreference -ErrorAction Stop).ExclusionPath) } catch {}
    foreach ($g in $games) { Add-ABPage (New-ABGameCard $g $defList); Update-ABUI }
}

function Start-ABGameScan {
    Start-ABJob 'Procurando jogos instalados…' { $f = Find-ABGames; $m = Merge-ABGames $f; "$(@($f).Count)|$(@($m).Count)" } $null {
        param($res, $err, $ctx)
        $o = [string](Get-ABLast $res)
        if ($err -and -not $o) { Show-ABToast "Erro ao procurar jogos: $err" 'err'; return }
        $n = $o.Split('|')
        Show-ABToast "✔  $($n[0]) jogo(s) detectado(s) · $($n[1]) na sua lista." 'ok'
        if ($Global:ABCurrentPage -eq 'games') { Show-ABPage 'games' }
    }
}

function New-ABGameCard($g, $defList) {
    $srcColor = @{ Steam = '#66C0F4'; Epic = '#E8ECF5'; GOG = '#B07CFF'; Ubisoft = '#4FA3FF'; Riot = '#FF5C7A'; Xbox = '#3DDC97'; Manual = '#FFB547' }[[string]$g.Source]
    if (-not $srcColor) { $srcColor = '#B2BACB' }
    $hex = $srcColor.Substring(1)
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}" Padding="18,16">
  <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="56"/>
      <ColumnDefinition Width="*"/>
      <ColumnDefinition Width="Auto"/>
    </Grid.ColumnDefinitions>
    <Border Width="46" Height="46" CornerRadius="11" Background="#16FFFFFF" VerticalAlignment="Top">
      <Image x:Name="Ic" Width="32" Height="32"/>
    </Border>
    <StackPanel Grid.Column="1" Margin="10,0,16,0">
      <WrapPanel>
        <TextBlock Text="$(X $g.Name)" Style="{DynamicResource CardTitle}" Margin="0,0,10,4" VerticalAlignment="Center"/>
        <Border CornerRadius="6" Padding="8,2" Margin="0,0,6,4" VerticalAlignment="Center" Background="#22$hex" BorderBrush="#55$hex" BorderThickness="1"><TextBlock Text="$(X ([string]$g.Source).ToUpper())" FontSize="10.5" FontWeight="SemiBold" Foreground="$srcColor"/></Border>
      </WrapPanel>
      <TextBlock Text="$(X $g.Exe)" Style="{DynamicResource Muted}" TextTrimming="CharacterEllipsis" TextWrapping="NoWrap"/>
      <WrapPanel x:Name="Opts" Margin="0,12,0,0"/>
    </StackPanel>
    <StackPanel Grid.Column="2" VerticalAlignment="Center" MinWidth="150">
      <Button x:Name="Opt" Style="{DynamicResource PrimaryButton}" Content="⚡  Otimizar jogo"/>
      <Button x:Name="Bench" Style="{DynamicResource GhostButton}" Content="Benchmark" Margin="0,8,0,0"/>
      <WrapPanel Margin="0,8,0,0" HorizontalAlignment="Center">
        <Button x:Name="Exe" Style="{DynamicResource GhostButton}" Content="Trocar .exe" Padding="10,6" FontSize="11.5" Margin="0,0,6,0"/>
        <Button x:Name="Del" Style="{DynamicResource GhostButton}" Content="Remover" Padding="10,6" FontSize="11.5"/>
      </WrapPanel>
    </StackPanel>
  </Grid>
</Border>
"@
    $ic = Get-ABIconSource $g.Exe
    if ($ic) { $card.FindName('Ic').Source = $ic }
    $opts = $card.FindName('Opts')
    foreach ($k in $Global:ABGameOpts.Keys) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Style = $Global:Win.FindResource('Check')
        $cb.Width = [double]::NaN; $cb.Margin = '0,4,18,4'
        $cb.Content = $Global:ABGameOpts[$k]
        $cb.IsChecked = (Test-ABGameOption $g $k $defList)
        $cb.Tag = @{ Exe = $g.Exe; Opt = $k }
        if ($k -eq 'Fso') { $cb.ToolTip = 'Força a tela cheia exclusiva. Com isso, o contador de FPS (nosso ou de qualquer programa externo) não aparece por cima do jogo.' }
        $cb.Add_Click({
            $want = [bool]$this.IsChecked
            if ($want -and -not (Test-ABPro) -and ($this.Tag.Opt -ne 'Session' -or (Get-ABSessionTrialsLeft) -le 0)) {
                $this.IsChecked = $false; Show-ABUpgrade $(if ($this.Tag.Opt -eq 'Session') { 'Sessão de jogo ilimitada' } else { 'Ajustes por jogo' }); return
            }
            $gg = @(Get-ABGames | Where-Object { $_.Exe -eq $this.Tag.Exe })[0]
            try {
                Set-ABGameOption $gg $this.Tag.Opt $want
                if ($want -and $this.Tag.Opt -eq 'Fso') { Show-ABToast "✔  $($gg.Name): sem otimização de tela cheia. Atenção: em tela cheia o contador de FPS não vai aparecer neste jogo." 'warn' }
                else { Show-ABToast "$(if ($want) { '✔' } else { '↩' })  $($gg.Name): $($Global:ABGameOpts[$this.Tag.Opt]) $(if ($want) { 'ativado' } else { 'desativado' })." 'ok' }
            } catch { $this.IsChecked = -not $want; Show-ABToast "Não foi possível: $($_.Exception.Message)" 'err' }
        })
        [void]$opts.Children.Add($cb)
    }
    foreach ($n in 'Opt', 'Bench', 'Exe', 'Del') { $card.FindName($n).Tag = $g.Exe }
    $card.FindName('Opt').Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Otimizar jogo com um clique'; return }
        $gg = @(Get-ABGames | Where-Object { $_.Exe -eq [string]$this.Tag })[0]
        $done = @()
        foreach ($o in 'Prio', 'Gpu', 'DefEx', 'Session') {
            try { Set-ABGameOption $gg $o $true; $done += $Global:ABGameOpts[$o] } catch { Write-ABLog "Otimizar jogo ($o): $($_.Exception.Message)" 'AVISO' }
        }
        Show-ABToast "⚡  $($gg.Name) otimizado: $($done -join ', ')." 'ok'
        Show-ABPage 'games'
    })
    $card.FindName('Bench').Add_Click({ $Global:ABBenchPreselect = [string]$this.Tag; Select-ABNav 'bench' })
    $card.FindName('Exe').Add_Click({
        $gg = @(Get-ABGames | Where-Object { $_.Exe -eq [string]$this.Tag })[0]
        $d = New-Object Microsoft.Win32.OpenFileDialog
        $d.Filter = 'Executável (*.exe)|*.exe'; $d.InitialDirectory = $gg.Dir
        if (-not $d.ShowDialog($Global:Win)) { return }
        $flags = @{}
        foreach ($o in 'Prio', 'Gpu', 'Fso') { $flags[$o] = [bool]$gg.$o; if ($gg.$o) { try { Set-ABGameOption $gg $o $false } catch {} } }
        $list = @(Get-ABGames)
        foreach ($x in $list) { if ($x.Exe -eq $gg.Exe) { $x.Exe = $d.FileName } }
        Save-ABGames $list
        $ng = @($list | Where-Object { $_.Exe -eq $d.FileName })[0]
        foreach ($o in $flags.Keys) { if ($flags[$o]) { try { Set-ABGameOption $ng $o $true } catch {} } }
        Show-ABPage 'games'
    })
    $card.FindName('Del').Add_Click({
        $gg = @(Get-ABGames | Where-Object { $_.Exe -eq [string]$this.Tag })[0]
        if (-not (Show-ABDialog "Remover $($gg.Name) da lista?" 'As opções aplicadas a este jogo (prioridade, GPU, exclusão do Defender, tela cheia) serão desfeitas. O jogo em si não é apagado.' 'Remover' 'Cancelar')) { return }
        foreach ($o in 'Prio', 'Gpu', 'DefEx', 'Fso') { if ($gg.$o) { try { Set-ABGameOption $gg $o $false } catch {} } }
        Save-ABGames @(Get-ABGames | Where-Object { $_.Exe -ne $gg.Exe })
        Show-ABPage 'games'
    })
    return $card
}

function Add-ABSessionCard {
    $cfg = Get-ABSessionCfg
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#448B5CF6">
  <StackPanel>
    <WrapPanel Margin="0,0,0,6"><TextBlock Text="Sessão de jogo automática" Style="{DynamicResource CardTitle}" Margin="0,0,12,4" VerticalAlignment="Center"/>$(Get-ABBadgeXaml 'Recomendado')</WrapPanel>
    <TextBlock Style="{DynamicResource Body}" Text="Quando um jogo com a sessão ligada abre, o Soapy aplica ajustes TEMPORÁRIOS — e desfaz tudo sozinho quando você fecha o jogo. Nada fica permanente, e se o PC travar no meio, tudo é restaurado na próxima vez."/>
    <Border Margin="0,12,0,0" Padding="12,8" CornerRadius="8" Background="#0FFFFFFF" HorizontalAlignment="Left">
      <StackPanel Orientation="Horizontal">
        <TextBlock x:Name="St" Foreground="#E8ECF5" VerticalAlignment="Center"/>
        <Button x:Name="End" Style="{DynamicResource GhostButton}" Content="Encerrar sessão agora" Padding="10,5" FontSize="11.5" Margin="14,0,0,0" Visibility="Collapsed"/>
      </StackPanel>
    </Border>
    <TextBlock Text="Durante a sessão:" Style="{DynamicResource Muted}" FontWeight="SemiBold" Margin="0,14,0,4"/>
    <WrapPanel x:Name="Opts"/>
    <TextBlock Text="Fechar durante o jogo:" Style="{DynamicResource Muted}" FontWeight="SemiBold" Margin="0,12,0,4"/>
    <WrapPanel x:Name="Apps"/>
    <TextBlock Style="{DynamicResource Muted}" Margin="0,10,0,0" Text="Serviços pausados (só os que estiverem rodando): $(X (($cfg.Services) -join ', '))"/>
    <Border Height="1" Background="#14FFFFFF" Margin="0,14,0,12"/>
    <WrapPanel>
      <TextBlock x:Name="Ws" Style="{DynamicResource Body}" VerticalAlignment="Center" Margin="0,0,14,0"/>
      <Button x:Name="Wb" Style="{DynamicResource GhostButton}" Padding="12,7"/>
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $opts = $card.FindName('Opts')
    $hybrid = $false; try { $hybrid = [ABCpuSets]::IsHybrid() } catch {}
    foreach ($k in $Global:ABSessionLabels.Keys) {
        if ($k -eq 'PCoresOnly' -and -not $hybrid) { continue }
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Style = $Global:Win.FindResource('Check'); $cb.Width = 480
        $cb.Content = $Global:ABSessionLabels[$k]; $cb.IsChecked = [bool]$cfg[$k]; $cb.Tag = $k
        $cb.Add_Click({ $c = Get-ABSessionCfg; $c[[string]$this.Tag] = [bool]$this.IsChecked; Save-ABSessionCfg $c })
        [void]$opts.Children.Add($cb)
    }
    $apps = $card.FindName('Apps')
    foreach ($a in $Global:ABCloseCandidates) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Style = $Global:Win.FindResource('Check'); $cb.Width = 300
        $cb.Content = $a.L; $cb.IsChecked = (@($cfg.CloseApps) -contains $a.N); $cb.Tag = $a.N
        $cb.Add_Click({
            $c = Get-ABSessionCfg
            $l = @($c.CloseApps | Where-Object { $_ -ne [string]$this.Tag })
            if ($this.IsChecked) { $l += [string]$this.Tag }
            $c.CloseApps = $l; Save-ABSessionCfg $c
        })
        [void]$apps.Children.Add($cb)
    }
    $Global:ABSessionUi = @{ St = $card.FindName('St'); End = $card.FindName('End'); Ws = $card.FindName('Ws'); Wb = $card.FindName('Wb') }
    $card.FindName('End').Add_Click({ Invoke-ABSessionStop })
    $card.FindName('Wb').Add_Click({
        if (Test-ABWatcherInstalled) { Uninstall-ABWatcher; Show-ABToast '↩  Monitor em segundo plano removido. A sessão funciona enquanto o Soapy estiver aberto.' 'info' }
        else {
            try { Install-ABWatcher; Show-ABToast '✔  Monitor instalado: a Sessão de jogo funciona mesmo com o Soapy fechado (inicia com o Windows).' 'ok' }
            catch { Show-ABToast "Não foi possível instalar: $($_.Exception.Message)" 'err' }
        }
        Update-ABSessionUi
    })
    Add-ABPage $card
    Update-ABSessionUi
}

function Update-ABSessionUi {
    $u = $Global:ABSessionUi
    if (-not $u) { return }
    try {
        $s = Get-ABActiveSession
        if ($s) {
            $mins = 0; try { $mins = [math]::Round(((Get-Date) - [datetime]$s.Started).TotalMinutes) } catch {}
            $u.St.Text = "🎮  Sessão ATIVA: $($s.Game) — há $mins min · $(@($s.Services).Count) serviços pausados · $($s.Purges) limpezas de RAM"
            $u.St.Foreground = B '#3DDC97'; $u.End.Visibility = 'Visible'
        } else {
            $n = @(Get-ABGames | Where-Object { $_.Session }).Count
            $u.St.Text = $(if ($n) { "Aguardando: $n jogo(s) com sessão automática. Abra um deles para começar." } else { 'Nenhum jogo com sessão automática — marque "Sessão de jogo automática" nos jogos abaixo.' })
            $u.St.Foreground = B '#B2BACB'; $u.End.Visibility = 'Collapsed'
        }
        if (Test-ABWatcherInstalled) {
            $u.Ws.Text = $(if (Test-ABWatcherRunning) { '✔ Monitor em segundo plano ativo (funciona com o Soapy fechado).' } else { 'Monitor em segundo plano instalado (inicia no próximo logon).' })
            $u.Wb.Content = 'Remover monitor em segundo plano'
        } else {
            $u.Ws.Text = 'A sessão automática funciona enquanto o Soapy Boost estiver aberto.'
            $u.Wb.Content = 'Funcionar com o Soapy fechado (iniciar com o Windows)'
        }
    } catch {}
}

# Monitor dentro do app (quando o monitor em segundo plano não está rodando)
function Invoke-ABSessionWatchTick {
    if ($Global:ABSessionBusy) { return }
    if (Test-ABWatcherRunning) { Update-ABSessionUi; return }
    $a = $null
    try { $a = Get-ABSessionAction } catch { return }
    if ($a -is [hashtable]) {
        $Global:ABSessionBusy = $true
        Start-ABJob "Iniciando Sessão de jogo: $($a.Name)…" { param($x) Start-ABGameSession $x.Proc $x.Pid $x.Name } $a {
            param($res, $err, $ctx)
            $Global:ABSessionBusy = $false
            Show-ABToast "🎮  $([string](Get-ABLast $res)). Tudo volta ao normal quando você fechar o jogo." 'ok'
            Update-ABSessionUi
        }
    } elseif ($a -eq 'stop') { Invoke-ABSessionStop }
    Update-ABSessionUi
}

function Invoke-ABSessionStop {
    if ($Global:ABSessionBusy) { return }
    $Global:ABSessionBusy = $true
    Start-ABJob 'Encerrando Sessão de jogo…' { Stop-ABGameSession } $null {
        param($res, $err, $ctx)
        $Global:ABSessionBusy = $false
        Show-ABToast "↩  $([string](Get-ABLast $res))" 'ok'
        Update-ABSessionUi
    }
}

# ---------------------------------------------------------------------
#  Página: Benchmark
# ---------------------------------------------------------------------
function New-ABComboItem([string]$Text, $Tag) {
    $i = New-Object System.Windows.Controls.ComboBoxItem
    $i.Content = $Text; $i.Tag = $Tag
    return $i
}

function Build-ABBenchPage {
    $cat = @($Global:ABCategories | Where-Object { $_.Id -eq 'bench' })[0]
    Add-ABPage (New-ABIntroCard $cat)

    # PresentMon
    $pm = Get-ABPresentMonPath
    $pmCard = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,20,0">
      <TextBlock Text="Motor de medição: Intel PresentMon" Style="{DynamicResource CardTitle}"/>
      <TextBlock Style="{DynamicResource Body}" Margin="0,6,0,0" Text="Ferramenta gratuita e open source da Intel, usada por reviewers. Mede o tempo de cada quadro direto no Windows — funciona em qualquer jogo DirectX 9–12, Vulkan e OpenGL, sem overlay e sem mexer no jogo (seguro com anti-cheat)."/>
      <TextBlock x:Name="St" Margin="0,8,0,0" FontSize="12.5"/>
    </StackPanel>
    <StackPanel Grid.Column="1" VerticalAlignment="Center">
      <Button x:Name="Dl" Style="{DynamicResource PrimaryButton}" Content="Baixar PresentMon (GitHub oficial)"/>
      <Button x:Name="Of" Style="{DynamicResource GhostButton}" Content="Abrir pasta de resultados" Margin="0,8,0,0"/>
    </StackPanel>
  </Grid>
</Border>
"@
    $st = $pmCard.FindName('St'); $dl = $pmCard.FindName('Dl')
    if ($pm) { $st.Text = "✔ Instalado: $([IO.Path]::GetFileName($pm))"; $st.Foreground = B '#3DDC97'; $dl.Content = 'Atualizar PresentMon' }
    else { $st.Text = 'Não instalado — baixe uma vez (cerca de 5 MB).'; $st.Foreground = B '#FFB547' }
    $dl.Add_Click({
        $this.IsEnabled = $false
        Start-ABJob 'Baixando PresentMon…' { Install-ABPresentMon } $null {
            param($res, $err, $ctx)
            $ctx.IsEnabled = $true
            if ($err -and -not (Get-ABLast $res)) { Show-ABToast "Falha no download: $err. Você pode baixar manualmente em github.com/GameTechDev/PresentMon/releases e colocar o .exe na pasta de resultados\..\tools." 'err' }
            else { Show-ABToast "✔  $([string](Get-ABLast $res))" 'ok'; Show-ABPage 'bench' }
        } $this
    })
    $pmCard.FindName('Of').Add_Click({ Start-Process 'explorer.exe' -ArgumentList $Global:AB_BenchDir })
    Add-ABPage $pmCard

    # Nova captura
    Add-ABSection 'Nova medição' 'Abra o jogo, escolha-o abaixo e clique em Gravar. Depois volte para o jogo e jogue normalmente.'
    $cap = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <WrapPanel>
      <StackPanel Margin="0,0,14,10"><TextBlock Text="Jogo" Style="{DynamicResource Muted}" Margin="0,0,0,5"/><ComboBox x:Name="Game" Style="{DynamicResource Combo}" Width="330"/></StackPanel>
      <StackPanel Margin="0,0,14,10"><TextBlock Text="Duração" Style="{DynamicResource Muted}" Margin="0,0,0,5"/><ComboBox x:Name="Dur" Style="{DynamicResource Combo}" Width="110"/></StackPanel>
      <StackPanel Margin="0,0,14,10"><TextBlock Text="Começar após" Style="{DynamicResource Muted}" Margin="0,0,0,5"/><ComboBox x:Name="Del" Style="{DynamicResource Combo}" Width="110"/></StackPanel>
      <StackPanel Margin="0,0,14,10"><TextBlock Text="Nome do teste" Style="{DynamicResource Muted}" Margin="0,0,0,5"/><TextBox x:Name="Lbl" Style="{DynamicResource Input}" Width="170"/></StackPanel>
    </WrapPanel>
    <WrapPanel Margin="0,4,0,0">
      <Button x:Name="Go" Style="{DynamicResource PrimaryButton}" Content="●  Gravar" Margin="0,0,10,0"/>
      <Button x:Name="Ref" Style="{DynamicResource GhostButton}" Content="Atualizar lista de processos" Margin="0,0,14,0"/>
      <TextBlock x:Name="Cd" FontSize="14" FontWeight="SemiBold" Foreground="#22D3EE" VerticalAlignment="Center"/>
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $Global:ABBenchUi = @{ Game = $cap.FindName('Game'); Dur = $cap.FindName('Dur'); Del = $cap.FindName('Del'); Lbl = $cap.FindName('Lbl'); Cd = $cap.FindName('Cd'); Go = $cap.FindName('Go') }
    Update-ABBenchGames
    foreach ($s in 30, 60, 90, 120) { [void]$Global:ABBenchUi.Dur.Items.Add((New-ABComboItem "$s s" $s)) }
    $Global:ABBenchUi.Dur.SelectedIndex = 1
    foreach ($s in 5, 10, 15) { [void]$Global:ABBenchUi.Del.Items.Add((New-ABComboItem "$s s" $s)) }
    $Global:ABBenchUi.Del.SelectedIndex = 1
    $Global:ABBenchUi.Lbl.Text = 'Antes'
    $cap.FindName('Ref').Add_Click({ Update-ABBenchGames })
    $Global:ABBenchUi.Go.Add_Click({ Start-ABBenchCapture })
    if ($Global:ABBenchRun) { $Global:ABBenchUi.Go.IsEnabled = $false }
    Add-ABPage $cap

    # Comparação
    $runs = @(Get-ABBenchResults)
    Add-ABSection 'Comparar resultados' 'Escolha dois testes do mesmo jogo — ex.: "Antes" e "Depois" das otimizações'
    if (-not $runs.Count) {
        Add-ABPage (New-ABElement '<Border Style="{DynamicResource Card}"><TextBlock Style="{DynamicResource Body}" Text="Nenhum teste ainda. Faça um teste ANTES de otimizar, aplique as otimizações, reinicie e faça um teste DEPOIS na mesma cena do jogo."/></Border>')
        return
    }
    $cmp = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <WrapPanel>
      <StackPanel Margin="0,0,14,10"><TextBlock Text="Teste A (referência)" Foreground="#A78BFA" FontSize="12" FontWeight="SemiBold" Margin="0,0,0,5"/><ComboBox x:Name="A" Style="{DynamicResource Combo}" Width="380"/></StackPanel>
      <StackPanel Margin="0,0,14,10"><TextBlock Text="Teste B (comparado)" Foreground="#22D3EE" FontSize="12" FontWeight="SemiBold" Margin="0,0,0,5"/><ComboBox x:Name="B" Style="{DynamicResource Combo}" Width="380"/></StackPanel>
    </WrapPanel>
    <StackPanel x:Name="Out" Margin="0,8,0,0"/>
  </StackPanel>
</Border>
"@
    $ca = $cmp.FindName('A'); $cb = $cmp.FindName('B')
    [void]$ca.Items.Add((New-ABComboItem '— nenhum (ver só o teste B) —' ''))
    foreach ($r in $runs) {
        $t = "$($r.Label)  ·  $($r.Game)  ·  $(([datetime]$r.Date).ToString('dd/MM HH:mm'))  ·  $($r.AvgFps) FPS"
        [void]$ca.Items.Add((New-ABComboItem $t $r.Id)); [void]$cb.Items.Add((New-ABComboItem $t $r.Id))
    }
    $latest = $runs[0]
    if ($Global:ABBenchLastId) { $latest = @($runs | Where-Object { $_.Id -eq $Global:ABBenchLastId })[0]; if (-not $latest) { $latest = $runs[0] } }
    $prev = @($runs | Where-Object { $_.Exe -eq $latest.Exe -and $_.Id -ne $latest.Id }) | Select-Object -Last 1
    $prevCandidates = @($runs | Where-Object { $_.Exe -eq $latest.Exe -and [datetime]$_.Date -lt [datetime]$latest.Date })
    if ($prevCandidates.Count) { $prev = $prevCandidates[0] }
    $cb.SelectedIndex = [array]::IndexOf(@($runs | ForEach-Object { $_.Id }), $latest.Id)
    $ca.SelectedIndex = $(if ($prev) { 1 + [array]::IndexOf(@($runs | ForEach-Object { $_.Id }), $prev.Id) } else { 0 })
    $Global:ABBenchCmp = @{ A = $ca; B = $cb; Out = $cmp.FindName('Out'); Runs = $runs }
    $ca.Add_SelectionChanged({ Update-ABBenchCompare })
    $cb.Add_SelectionChanged({ Update-ABBenchCompare })
    Add-ABPage $cmp
    Update-ABBenchCompare

    # Lista
    Add-ABSection 'Todos os testes' "$($runs.Count) teste(s) salvos"
    $rows = New-ABElement '<Border Style="{DynamicResource Card}"><StackPanel x:Name="L"/></Border>'
    $lst = $rows.FindName('L')
    foreach ($r in $runs) {
        $row = New-ABElement @"
<Grid Margin="0,4">
  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="230"/><ColumnDefinition Width="120"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
  <TextBlock VerticalAlignment="Center" TextTrimming="CharacterEllipsis"><Run Text="$(X $r.Label)" Foreground="White" FontWeight="SemiBold"/><Run Text="   $(X $r.Game)" Foreground="#7E879C"/></TextBlock>
  <TextBlock Grid.Column="1" VerticalAlignment="Center" Foreground="#E8ECF5" Text="$($r.AvgFps) FPS  ·  1% low $($r.Low1)"/>
  <TextBlock Grid.Column="2" VerticalAlignment="Center" Foreground="#7E879C" Text="$(([datetime]$r.Date).ToString('dd/MM/yy HH:mm'))"/>
  <Button x:Name="X" Grid.Column="3" Style="{DynamicResource GhostButton}" Content="Excluir" Padding="10,5" FontSize="11.5"/>
</Grid>
"@
        $row.FindName('X').Tag = $r.Id
        $row.FindName('X').Add_Click({ if (Show-ABDialog 'Excluir teste?' 'O resultado e o CSV deste teste serão apagados.' 'Excluir' 'Cancelar') { Remove-ABBenchResult ([string]$this.Tag); Show-ABPage 'bench' } })
        [void]$lst.Children.Add($row)
    }
    Add-ABPage $rows
}

function Update-ABBenchGames {
    $c = $Global:ABBenchUi.Game
    $c.Items.Clear()
    $sel = 0; $i = 0
    foreach ($g in @(Get-ABGames)) {
        $leaf = [IO.Path]::GetFileName($g.Exe)
        $run = [bool](Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($leaf)) -ErrorAction SilentlyContinue)
        [void]$c.Items.Add((New-ABComboItem "$(if ($run) { '▶ ' } else { '' })$($g.Name)  ($leaf)" @{ Exe = $leaf; Name = $g.Name }))
        if ($Global:ABBenchPreselect -and $g.Exe -eq $Global:ABBenchPreselect) { $sel = $i }
        elseif (-not $Global:ABBenchPreselect -and $run -and $sel -eq 0) { $sel = $i }
        $i++
    }
    $skip = '(?i)^(explorer|ApplicationFrameHost|TextInputHost|SystemSettings|powershell|pwsh|ShellExperienceHost|SearchHost|StartMenuExperienceHost|LockApp|Taskmgr|RadeonSoftware|NVIDIA.*|steamwebhelper|EpicWebHelper|msedgewebview2)$'
    foreach ($p in @(Get-Process | Where-Object { $_.MainWindowHandle -ne 0 -and $_.ProcessName -notmatch $skip } | Sort-Object ProcessName -Unique)) {
        $title = $p.MainWindowTitle; if ($title.Length -gt 40) { $title = $title.Substring(0, 40) + '…' }
        [void]$c.Items.Add((New-ABComboItem "▶ $($p.ProcessName).exe  — $title" @{ Exe = "$($p.ProcessName).exe"; Name = $(if ($title) { $title } else { $p.ProcessName }) }))
    }
    $Global:ABBenchPreselect = $null
    if ($c.Items.Count) { $c.SelectedIndex = $sel }
}

function Start-ABBenchCapture {
    $u = $Global:ABBenchUi
    if (-not (Get-ABPresentMonPath)) { Show-ABToast 'Baixe o PresentMon primeiro (botão acima).' 'warn'; return }
    $item = $u.Game.SelectedItem
    if (-not $item) { Show-ABToast 'Escolha o jogo.' 'warn'; return }
    $exe = [string]$item.Tag.Exe
    if (-not (Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exe)) -ErrorAction SilentlyContinue)) {
        Show-ABToast "$exe não está aberto. Abra o jogo, entre numa partida/cena e tente de novo." 'warn'; return
    }
    $sec = [int]$u.Dur.SelectedItem.Tag; $delay = [int]$u.Del.SelectedItem.Tag
    $label = $u.Lbl.Text.Trim(); if (-not $label) { $label = 'Teste' }
    $id = 'run-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
    $applied = @($Global:ABState.Keys | Where-Object { $_ -like 'APPLIED|*' } | ForEach-Object { $_.Substring(8) })
    $Global:ABBenchRun = @{ Id = $id; Exe = $exe; Game = [string]$item.Tag.Name; Label = $label; Seconds = $sec; Delay = $delay; Started = Get-Date; Samples = (New-Object System.Collections.ArrayList); Applied = $applied }
    $u.Go.IsEnabled = $false
    Start-ABSensors
    $Global:ABBenchTimer.Start()
    Start-ABJob "Benchmark: $label" { param($a) Invoke-ABCapture $a } @{ Id = $id; Exe = $exe; Seconds = $sec; Delay = $delay } {
        param($res, $err, $ctx)
        $Global:ABBenchTimer.Stop()
        $run = $Global:ABBenchRun; $Global:ABBenchRun = $null
        $r = Get-ABLast $res
        if (-not $r -or -not $r.AvgFps) {
            Show-ABToast "Benchmark falhou: $(if ($err) { $err } else { 'sem dados' })" 'err'
            if ($Global:ABCurrentPage -eq 'bench') { Show-ABPage 'bench' }
            return
        }
        Complete-ABBench $r $run
    }
}

function Invoke-ABBenchTick {
    $run = $Global:ABBenchRun
    if (-not $run) { $Global:ABBenchTimer.Stop(); return }
    $el = ((Get-Date) - $run.Started).TotalSeconds
    $txt = ''
    if ($el -lt $run.Delay) { $txt = "Começa em $([math]::Ceiling($run.Delay - $el)) s — volte para o jogo agora!" }
    else {
        try { [void]$run.Samples.Add((Read-ABSensors)) } catch {}
        $left = [math]::Max(0, [math]::Ceiling($run.Delay + $run.Seconds - $el))
        $txt = $(if ($left -gt 0) { "● Gravando… $left s restantes" } else { 'Calculando resultados…' })
    }
    if ($Global:ABBenchUi -and $Global:ABCurrentPage -eq 'bench') { try { $Global:ABBenchUi.Cd.Text = $txt } catch {} }
    Set-ABStatus "Benchmark: $txt" 'busy'
}

function Complete-ABBench($r, $run) {
    $sam = @($run.Samples)
    $sens = [ordered]@{
        CpuAvg = Get-ABAvg ($sam | ForEach-Object { $_.CpuUsage })
        CpuClockAvg = Get-ABAvg ($sam | ForEach-Object { $_.CpuClock })
        CpuLimitMax = Get-ABMax ($sam | ForEach-Object { $_.CpuLimit })
        CpuTempMax = Get-ABMax ($sam | ForEach-Object { $_.CpuTemp })
        GpuAvg = Get-ABAvg ($sam | ForEach-Object { $_.GpuUsage })
        GpuTempAvg = Get-ABAvg ($sam | ForEach-Object { $_.GpuTemp })
        GpuTempMax = Get-ABMax ($sam | ForEach-Object { $_.GpuTemp })
        VramMax = Get-ABMax ($sam | ForEach-Object { $_.VramGB })
        RamMax = Get-ABMax ($sam | ForEach-Object { $_.RamPct })
    }
    $o = [ordered]@{
        Id = $run.Id; Label = $run.Label; Game = $run.Game; Exe = $run.Exe; Date = (Get-Date).ToString('s'); Duration = $run.Seconds
        Frames = $r.Frames; AvgFps = $r.AvgFps; Low1 = $r.Low1; Low01 = $r.Low01; Median = $r.Median; P99 = $r.P99; StdDev = $r.StdDev
        Stutters = $r.Stutters; StuttersPerMin = $r.StuttersPerMin; Latency = $r.Latency; LatencySource = $r.LatencySource
        Series = @($r.Series); Applied = @($run.Applied); Sensors = $sens; Csv = $r.Csv; Verdict = @()
    }
    $hz = $null; if ($Global:ABInfo) { $hz = $Global:ABInfo.Display.Hz }
    $o.Verdict = @(Get-ABBenchVerdict ([pscustomobject]$o) $hz)
    Save-ABBenchResult $o
    $Global:ABBenchLastId = $o.Id
    Write-ABLog "Benchmark '$($o.Label)' ($($o.Game)): $($o.AvgFps) FPS, 1% low $($o.Low1), 0.1% low $($o.Low01)"
    Show-ABToast "✔  Teste '$($o.Label)' salvo: $($o.AvgFps) FPS médios · 1% low $($o.Low1) FPS" 'ok'
    Set-ABStatus 'Pronto'
    if ($Global:ABCurrentPage -eq 'bench') { Show-ABPage 'bench' }
}

function Get-ABRunById([string]$Id) { if (-not $Id) { return $null }; return @($Global:ABBenchCmp.Runs | Where-Object { $_.Id -eq $Id })[0] }

function Update-ABBenchCompare {
    $c = $Global:ABBenchCmp
    if (-not $c) { return }
    $out = $c.Out; $out.Children.Clear()
    $b = $null; $a = $null
    if ($c.B.SelectedItem) { $b = Get-ABRunById ([string]$c.B.SelectedItem.Tag) }
    if ($c.A.SelectedItem) { $a = Get-ABRunById ([string]$c.A.SelectedItem.Tag) }
    if (-not $b) { return }
    if ($a -and $a.Exe -ne $b.Exe) {
        [void]$out.Children.Add((New-ABElement '<TextBlock Style="{DynamicResource Muted}" Foreground="#FFB547" Margin="0,0,0,8" Text="⚠  Os testes são de jogos diferentes — a comparação não é justa."/>'))
    }
    # métrica: rótulo, propriedade, maior é melhor?, formato
    $rows = @(
        @('FPS médio', 'AvgFps', $true, '{0:N1}'), @('1% low (FPS)', 'Low1', $true, '{0:N1}'), @('0,1% low (FPS)', 'Low01', $true, '{0:N1}'),
        @('Frametime mediano (ms)', 'Median', $false, '{0:N2}'), @('Frametime p99 (ms)', 'P99', $false, '{0:N2}'),
        @('Engasgos por minuto', 'StuttersPerMin', $false, '{0:N1}'), @('Latência estimada (ms)', 'Latency', $false, '{0:N1}')
    )
    $srows = @(
        @('GPU — uso médio (%)', 'GpuAvg', $null, '{0:N0}'), @('GPU — temperatura máx. (°C)', 'GpuTempMax', $false, '{0:N0}'),
        @('CPU — uso médio (%)', 'CpuAvg', $null, '{0:N0}'), @('CPU — clock médio (MHz)', 'CpuClockAvg', $true, '{0:N0}'),
        @('CPU — maior redução de clock (%)', 'CpuLimitMax', $false, '{0:N0}'), @('VRAM máx. (GB)', 'VramMax', $null, '{0:N1}')
    )
    $x = "<Grid Margin='0,0,0,6'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='140'/><ColumnDefinition Width='140'/><ColumnDefinition Width='130'/></Grid.ColumnDefinitions><TextBlock Text='Métrica' Foreground='#7E879C' FontSize='12'/><TextBlock Grid.Column='1' Text='A' Foreground='#A78BFA' FontSize='12' FontWeight='SemiBold' HorizontalAlignment='Right'/><TextBlock Grid.Column='2' Text='B' Foreground='#22D3EE' FontSize='12' FontWeight='SemiBold' HorizontalAlignment='Right'/><TextBlock Grid.Column='3' Text='Diferença' Foreground='#7E879C' FontSize='12' HorizontalAlignment='Right'/></Grid>"
    $all = @(); foreach ($r in $rows) { $all += , @($r[0], $r[1], $r[2], $r[3], $false) }; foreach ($r in $srows) { $all += , @($r[0], $r[1], $r[2], $r[3], $true) }
    foreach ($r in $all) {
        $va = $null; $vb = $null
        if ($r[4]) { if ($a -and $a.Sensors) { $va = $a.Sensors.($r[1]) }; if ($b.Sensors) { $vb = $b.Sensors.($r[1]) } }
        else { if ($a) { $va = $a.($r[1]) }; $vb = $b.($r[1]) }
        if ($null -eq $va -and $null -eq $vb) { continue }
        $ta = $(if ($null -ne $va) { $r[3] -f [double]$va } else { '—' })
        $tb = $(if ($null -ne $vb) { $r[3] -f [double]$vb } else { '—' })
        $dt = ''; $col = '#7E879C'
        if ($null -ne $va -and $null -ne $vb -and [double]$va -ne 0) {
            $pct = 100 * ([double]$vb - [double]$va) / [math]::Abs([double]$va)
            $dt = '{0}{1:N1}%' -f $(if ($pct -ge 0) { '+' } else { '' }), $pct
            if ($null -ne $r[2] -and [math]::Abs($pct) -ge 1.5) {
                $good = $(if ($r[2]) { $pct -gt 0 } else { $pct -lt 0 })
                $col = $(if ($good) { '#3DDC97' } else { '#FF5C7A' })
            }
        }
        $sep = $(if ($r[4] -and $r[1] -eq 'GpuAvg') { "<Border Height='1' Background='#14FFFFFF' Margin='0,8,0,8'/>" } else { '' })
        $x += "$sep<Grid Margin='0,3'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='140'/><ColumnDefinition Width='140'/><ColumnDefinition Width='130'/></Grid.ColumnDefinitions><TextBlock Text='$(X $r[0])' Foreground='#E8ECF5'/><TextBlock Grid.Column='1' Text='$ta' Foreground='#D9CCFF' HorizontalAlignment='Right'/><TextBlock Grid.Column='2' Text='$tb' Foreground='White' FontWeight='SemiBold' HorizontalAlignment='Right'/><TextBlock Grid.Column='3' Text='$dt' Foreground='$col' FontWeight='SemiBold' HorizontalAlignment='Right'/></Grid>"
    }
    [void]$out.Children.Add((New-ABElement "<StackPanel>$x</StackPanel>"))

    # gráfico de frametime
    $runs = @(); $cols = @()
    if ($a) { $runs += $a; $cols += '#A78BFA' }
    $runs += $b; $cols += '#22D3EE'
    [void]$out.Children.Add((New-ABElement '<TextBlock Text="Frametime ao longo do teste (linhas mais baixas e retas = mais fluido; picos = engasgos)" Style="{DynamicResource Muted}" Margin="0,18,0,8"/>'))
    [void]$out.Children.Add((New-ABChart $runs $cols))

    # o que mudou entre os testes
    if ($a) {
        $added = @($b.Applied | Where-Object { @($a.Applied) -notcontains $_ })
        $removed = @($a.Applied | Where-Object { @($b.Applied) -notcontains $_ })
        $lines = @()
        foreach ($id in $added) { $t = Get-ABTweak $id; if ($t) { $lines += "+  $($t.Title)" } }
        foreach ($id in $removed) { $t = Get-ABTweak $id; if ($t) { $lines += "−  $($t.Title)" } }
        $txt = $(if ($lines.Count) { $lines -join "`n" } else { 'Nenhuma otimização do Soapy mudou entre os dois testes.' })
        [void]$out.Children.Add((New-ABElement "<StackPanel Margin='0,18,0,0'><TextBlock Text='Otimizações que mudaram entre A e B' Style='{DynamicResource CardTitle}' FontSize='14'/><TextBlock Text='$(X $txt)' Style='{DynamicResource Body}' Margin='0,6,0,0'/></StackPanel>"))
    }
    # conclusão
    $v = @($b.Verdict)
    if ($v.Count) {
        $vt = ($v | ForEach-Object { "•  $_" }) -join "`n"
        [void]$out.Children.Add((New-ABElement "<Border Margin='0,18,0,0' Padding='14,12' CornerRadius='10' Background='#0F22D3EE' BorderBrush='#3322D3EE' BorderThickness='1'><StackPanel><TextBlock Text='Diagnóstico do teste B' Foreground='#22D3EE' FontWeight='SemiBold'/><TextBlock Text='$(X $vt)' Style='{DynamicResource Body}' Margin='0,6,0,0'/></StackPanel></Border>"))
    }
    if ($a) { Add-ABShareButton $out $a $b }
}

function New-ABChart($runs, $colors) {
    $W = 1000.0; $H = 250.0; $L = 54.0; $Bt = 20.0
    $cv = New-Object System.Windows.Controls.Canvas
    $cv.Width = $W; $cv.Height = $H
    $vals = New-Object System.Collections.Generic.List[double]
    foreach ($r in $runs) { foreach ($v in @($r.Series)) { $vals.Add([double]$v) } }
    if (-not $vals.Count) { return $cv }
    $arr = $vals.ToArray(); [Array]::Sort($arr)
    $top = [math]::Max(20.0, $arr[[int][math]::Floor(($arr.Count - 1) * 0.995)] * 1.3)
    $plotH = $H - $Bt - 8
    $toY = { param($ms) $y = $H - $Bt - ($ms / $top) * $plotH; if ($y -lt 2) { 2 } else { $y } }
    foreach ($fps in 30, 60, 120, 144, 240) {
        $ms = 1000.0 / $fps
        if ($ms -ge $top) { continue }
        $y = & $toY $ms
        $ln = New-Object System.Windows.Shapes.Line
        $ln.X1 = $L; $ln.X2 = $W; $ln.Y1 = $y; $ln.Y2 = $y
        $ln.Stroke = B '#1FFFFFFF'; $ln.StrokeThickness = 1
        $dc = New-Object System.Windows.Media.DoubleCollection; $dc.Add(4); $dc.Add(4); $ln.StrokeDashArray = $dc
        [void]$cv.Children.Add($ln)
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Text = "$fps FPS"; $tb.FontSize = 10.5; $tb.Foreground = B '#7E879C'
        [System.Windows.Controls.Canvas]::SetLeft($tb, 0); [System.Windows.Controls.Canvas]::SetTop($tb, $y - 8)
        [void]$cv.Children.Add($tb)
    }
    $axis = New-Object System.Windows.Shapes.Line
    $axis.X1 = $L; $axis.X2 = $W; $axis.Y1 = $H - $Bt; $axis.Y2 = $H - $Bt; $axis.Stroke = B '#33FFFFFF'
    [void]$cv.Children.Add($axis)
    for ($k = 0; $k -lt $runs.Count; $k++) {
        $s = @($runs[$k].Series); $n = $s.Count
        if ($n -lt 2) { continue }
        $pl = New-Object System.Windows.Shapes.Polyline
        $pts = New-Object System.Windows.Media.PointCollection
        for ($j = 0; $j -lt $n; $j++) {
            $px = $L + ($W - $L) * $j / ($n - 1)
            $pts.Add((New-Object System.Windows.Point($px, (& $toY ([double]$s[$j])))))
        }
        $pl.Points = $pts; $pl.Stroke = B $colors[$k]; $pl.StrokeThickness = 1.6; $pl.StrokeLineJoin = 'Round'
        [void]$cv.Children.Add($pl)
    }
    $vb = New-Object System.Windows.Controls.Viewbox
    $vb.Stretch = 'Uniform'; $vb.StretchDirection = 'DownOnly'; $vb.HorizontalAlignment = 'Left'
    $vb.Child = $cv
    return $vb
}

# ---------------------------------------------------------------------
#  Página: Monitor ao vivo
# ---------------------------------------------------------------------
$Global:ABMonKeys = [ordered]@{
    CpuUsage = @('CPU — USO', '%', 100); CpuClock = @('CPU — CLOCK REAL', 'MHz', 0); CpuTemp = @('CPU — TEMPERATURA', '°C', 110)
    GpuUsage = @('GPU — USO', '%', 100); GpuTemp = @('GPU — TEMPERATURA', '°C', 110); RamPct = @('MEMÓRIA RAM', '%', 100)
}

function Build-ABMonitorPage {
    $cat = @($Global:ABCategories | Where-Object { $_.Id -eq 'monitor' })[0]
    Add-ABPage (New-ABIntroCard $cat)
    Add-ABOverlaySection
    Start-ABSensors
    if (-not $Global:ABMonHist) { $Global:ABMonHist = @{}; foreach ($k in $Global:ABMonKeys.Keys) { $Global:ABMonHist[$k] = New-Object System.Collections.Generic.List[double] } }
    $grid = New-ABElement '<UniformGrid Columns="3" Margin="0,0,-12,0"/>'
    $Global:ABMonUi = @{}
    foreach ($k in $Global:ABMonKeys.Keys) {
        $m = $Global:ABMonKeys[$k]
        $tile = New-ABElement @"
<Border Style="{DynamicResource Card}" Margin="0,0,12,12">
  <StackPanel>
    <TextBlock Text="$($m[0])" Style="{DynamicResource Muted}" FontWeight="SemiBold"/>
    <TextBlock x:Name="V" Text="—" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="30" FontWeight="SemiBold" Foreground="White" Margin="0,4,0,0"/>
    <TextBlock x:Name="S" Text=" " Style="{DynamicResource Muted}"/>
    <Canvas x:Name="C" Height="50" Margin="0,10,0,0" ClipToBounds="True">
      <Polyline x:Name="P" Stroke="#22D3EE" StrokeThickness="1.6"/>
    </Canvas>
  </StackPanel>
</Border>
"@
        $Global:ABMonUi[$k] = @{ V = $tile.FindName('V'); S = $tile.FindName('S'); C = $tile.FindName('C'); P = $tile.FindName('P') }
        [void]$grid.Children.Add($tile)
    }
    Add-ABPage $grid
    $al = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Text="Alertas em tempo real" Style="{DynamicResource CardTitle}"/>
    <TextBlock x:Name="A" Style="{DynamicResource Body}" Margin="0,6,0,0" Text="Coletando dados…"/>
  </StackPanel>
</Border>
"@
    $Global:ABMonUi.Alerts = $al.FindName('A')
    Add-ABPage $al
    Add-ABStressSection
    Add-ABPage (New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#386AA8FF">
  <StackPanel>
    <WrapPanel Margin="0,0,0,8"><TextBlock Text="De onde vêm os números" Style="{DynamicResource CardTitle}" Margin="0,0,12,4"/>$(Get-ABBadgeXaml 'Guia')</WrapPanel>
    <TextBlock Style="{DynamicResource Body}" LineHeight="21" Text="•  CPU uso e clock real: contadores do Windows (os mesmos do Gerenciador de Tarefas). O clock real considera turbo e reduções por temperatura/energia.&#10;•  Temperatura da CPU: o Windows só expõe a zona térmica ACPI, que é aproximada e não existe em muitos desktops. Para leitura exata por núcleo use HWiNFO64.&#10;•  GPU: temperatura e ventoinha vêm da mesma fonte do Gerenciador de Tarefas (funciona em NVIDIA, AMD e Intel com driver WDDM 2.4+). Em NVIDIA usamos também o nvidia-smi para clock e consumo.&#10;•  Tudo é amostrado a cada 1 segundo e só enquanto esta página (ou um benchmark ou teste de estresse) está aberta."/>
  </StackPanel>
</Border>
"@)
    Update-ABMonitor
    $Global:ABMonTimer.Start()
}

# ---------------------------------------------------------------------
#  Monitor: teste de estresse
# ---------------------------------------------------------------------
function Add-ABStressSection {
    Add-ABSection 'Teste de estresse' 'Carga máxima no processador, memória, SSD e placa de vídeo enquanto os cartões acima mostram clock e temperatura'
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Style="{DynamicResource Body}" LineHeight="21" Text="Use para conferir se o PC segura o clock sem esquentar demais e se a memória está estável (por exemplo, depois de ativar o XMP). As ventoinhas vão acelerar: é normal. O teste para sozinho se a placa de vídeo passar de $($Global:ABStressLimits.GpuTemp) °C, o processador de $($Global:ABStressLimits.CpuTemp) °C ou o SSD de $($Global:ABStressLimits.SsdTemp) °C."/>
    <WrapPanel Margin="0,14,0,0">
      <CheckBox x:Name="Cpu" Style="{DynamicResource Check}" Content="Processador" IsChecked="True" Margin="0,0,22,8"/>
      <CheckBox x:Name="Ram" Style="{DynamicResource Check}" Content="Memória RAM" IsChecked="True" Margin="0,0,22,8"/>
      <CheckBox x:Name="Ssd" Style="{DynamicResource Check}" Content="SSD / disco" IsChecked="False" Margin="0,0,22,8"/>
      <CheckBox x:Name="Gpu" Style="{DynamicResource Check}" Content="Placa de vídeo" IsChecked="True" Margin="0,0,22,8"/>
    </WrapPanel>
    <TextBlock Style="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,0,0,10" Text="SSD: grava um arquivo temporário de 1 GB uma única vez e depois só lê (não gasta a vida útil). O arquivo some sozinho ao terminar."/>
    <WrapPanel>
      <StackPanel Margin="0,0,14,0"><TextBlock Text="Duração" Style="{DynamicResource Muted}" Margin="0,0,0,5"/><ComboBox x:Name="Dur" Style="{DynamicResource Combo}" Width="130"/></StackPanel>
      <Button x:Name="Go" Style="{DynamicResource PrimaryButton}" Content="▶  Iniciar teste" VerticalAlignment="Bottom"/>
    </WrapPanel>
    <TextBlock x:Name="St" Style="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,12,0,0" Visibility="Collapsed"/>
    <StackPanel x:Name="Live" Margin="0,6,0,0" Visibility="Collapsed">
      <TextBlock x:Name="LCpu" Style="{DynamicResource Body}" Margin="0,3"/>
      <TextBlock x:Name="LRam" Style="{DynamicResource Body}" Margin="0,3"/>
      <TextBlock x:Name="LSsd" Style="{DynamicResource Body}" Margin="0,3"/>
      <TextBlock x:Name="LGpu" Style="{DynamicResource Body}" Margin="0,3"/>
    </StackPanel>
    <StackPanel x:Name="Res" Margin="0,8,0,0"/>
  </StackPanel>
</Border>
"@
    $u = @{ Shown = $null }
    foreach ($n in 'Cpu', 'Ram', 'Ssd', 'Gpu', 'Dur', 'Go', 'St', 'Live', 'LCpu', 'LRam', 'LSsd', 'LGpu', 'Res') { $u[$n] = $card.FindName($n) }
    foreach ($m in 5, 10, 15, 30) { [void]$u.Dur.Items.Add((New-ABComboItem "$m minutos" $m)) }
    $u.Dur.SelectedIndex = 1
    $u.Go.Add_Click({
        if ($Global:ABStressRun) { Stop-ABStress $null 'user'; return }
        $x = $Global:ABStressUi
        $err = Start-ABStress -Cpu ([bool]$x.Cpu.IsChecked) -Ram ([bool]$x.Ram.IsChecked) -Ssd ([bool]$x.Ssd.IsChecked) -Gpu ([bool]$x.Gpu.IsChecked) -Minutes ([int]$x.Dur.SelectedItem.Tag)
        if ($err) { Show-ABToast "⚠  $err" 'warn'; return }
        Update-ABStressUi
    })
    $Global:ABStressUi = $u
    Add-ABPage $card
    Update-ABStressUi
}

function Update-ABStressUi {
    $u = $Global:ABStressUi
    if (-not $u) { return }
    $r = $Global:ABStressRun
    foreach ($n in 'Cpu', 'Ram', 'Ssd', 'Gpu', 'Dur') { $u[$n].IsEnabled = -not $r }
    if ($r) {
        $u.Go.Content = '■  Parar teste'
        $el = [int]((Get-Date) - $r.Start).TotalSeconds
        $u.St.Text = "Rodando: $([int][math]::Floor($el / 60)):$('{0:D2}' -f ($el % 60)) de $($r.Minutes):00. Pode navegar pelo app: o teste continua e os limites de segurança seguem valendo."
        $u.St.Visibility = 'Visible'; $u.Live.Visibility = 'Visible'
        $s = $Global:ABSensLast
        $u.LCpu.Visibility = $(if ($r.Cpu) { 'Visible' } else { 'Collapsed' })
        if ($r.Cpu -and $s) {
            $lim = $(if ([double]::IsNaN($s.CpuLimit)) { '' } elseif ($s.CpuLimit -lt 1) { '  ·  sem redução de clock' } else { "  ·  clock reduzido em $([math]::Round($s.CpuLimit))%" })
            $u.LCpu.Text = "Processador: $([ABStress]::CpuThreads) threads  ·  $(Format-ABNum $r.Rate.Cpu '{0:N1}') GFLOPS  ·  $(Format-ABNum $s.CpuClock '{0:N0} MHz')  ·  $(Format-ABNum $s.CpuTemp '{0:N0} °C')$lim"
        }
        $u.LRam.Visibility = $(if ($r.Ram) { 'Visible' } else { 'Collapsed' })
        if ($r.Ram) {
            $al = [ABStress]::RamAllocMB; $tg = [ABStress]::RamTargetMB
            $u.LRam.Text = $(if ([ABStress]::RamError) { "Memória RAM: $([ABStress]::RamError)" }
                elseif ($al -lt $tg -and [ABStress]::RamPasses -eq 0 -and [ABStress]::RamBytes -eq 0) { "Memória RAM: reservando $(Format-ABNum ($al / 1024) '{0:N1}') de $(Format-ABNum ($tg / 1024) '{0:N1}') GB…" }
                else { "Memória RAM: $(Format-ABNum ($al / 1024) '{0:N1}') GB em teste  ·  passadas completas: $([ABStress]::RamPasses)  ·  erros: $([ABStress]::RamErrors)" })
            $u.LRam.Foreground = B $(if ([ABStress]::RamErrors -gt 0) { '#FF5C7A' } else { '#B2BACB' })
        }
        $u.LSsd.Visibility = $(if ($r.Ssd) { 'Visible' } else { 'Collapsed' })
        if ($r.Ssd) {
            $ph = [ABStress]::SsdPhase
            $u.LSsd.Text = $(if ([ABStress]::SsdError) { "SSD: $([ABStress]::SsdError)" }
                elseif ($ph -eq 'gravando') { "SSD (disco $($r.Drive):): gravando o arquivo de teste  ·  $(Format-ABNum ([ABStress]::SsdBytes / 1MB) '{0:N0}') de 1.024 MB" }
                elseif ($ph -eq 'lendo') { "SSD (disco $($r.Drive):): leitura de $(Format-ABNum $r.Rate.Ssd '{0:N0}') MB/s  ·  temperatura $(Format-ABNum $r.SsdTemp '{0:N0} °C')" }
                else { 'SSD: iniciando…' })
        }
        $u.LGpu.Visibility = $(if ($r.Gpu) { 'Visible' } else { 'Collapsed' })
        if ($r.Gpu -and $s) {
            $u.LGpu.Text = $(if ([ABStress]::GpuError) { "Placa de vídeo: $([ABStress]::GpuError)" }
                elseif (-not [ABStress]::GpuActive) { 'Placa de vídeo: iniciando o Direct3D…' }
                else { "Placa de vídeo: $([ABStress]::GpuName)  ·  $(Format-ABNum $r.Rate.Gpu '{0:N0}') GFLOPS  ·  $(Format-ABNum $s.GpuTemp '{0:N0} °C')$(if (-not [double]::IsNaN($s.GpuClock)) { "  ·  $([math]::Round($s.GpuClock)) MHz" })$(if (-not [double]::IsNaN($s.GpuWatts)) { "  ·  $([math]::Round($s.GpuWatts)) W" })" })
        }
        return
    }
    $u.Go.Content = '▶  Iniciar teste'
    $u.St.Visibility = 'Collapsed'; $u.Live.Visibility = 'Collapsed'
    $last = $Global:ABStressLast
    if (-not $last -or [object]::ReferenceEquals($u.Shown, $last)) { return }
    $u.Shown = $last
    $u.Res.Children.Clear()
    $dur = "$([int][math]::Floor($last.Seconds / 60)) min $($last.Seconds % 60) s"
    [void]$u.Res.Children.Add((New-ABElement "<TextBlock Text='$(X "Resultado do teste de $($last.Date.ToString('dd/MM HH:mm')) ($dur)")' Foreground='White' FontWeight='SemiBold' FontSize='14' Margin='0,8,0,4'/>"))
    $sevMap = @{ bad = @('#FF5C7A', 'PROBLEMA'); warn = @('#FFB547', 'ATENÇÃO'); info = @('#6AA8FF', 'INFO'); ok = @('#3DDC97', 'OK') }
    $v = @($last.Verdict)
    for ($j = 0; $j + 1 -lt $v.Count; $j += 2) {
        $c = $sevMap[[string]$v[$j]]; if (-not $c) { $c = $sevMap.info }
        $hex = $c[0].Substring(1)
        [void]$u.Res.Children.Add((New-ABElement "<Grid Margin='0,6'><Grid.ColumnDefinitions><ColumnDefinition Width='100'/><ColumnDefinition Width='*'/></Grid.ColumnDefinitions><Border CornerRadius='6' Padding='0,3' Width='88' HorizontalAlignment='Left' VerticalAlignment='Top' Background='#22$hex' BorderBrush='#55$hex' BorderThickness='1'><TextBlock Text='$($c[1])' FontSize='10.5' FontWeight='SemiBold' Foreground='$($c[0])' HorizontalAlignment='Center'/></Border><TextBlock Grid.Column='1' Text='$(X ([string]$v[$j + 1]))' Style='{DynamicResource Body}'/></Grid>"))
    }
}

function Update-ABSpark($ui, $hist, [double]$max) {
    $w = $ui.C.ActualWidth; if ($w -le 0) { $w = 300 }
    $h = 50.0
    $vals = @($hist | Where-Object { -not [double]::IsNaN($_) })
    if ($vals.Count -lt 2) { return }
    if ($max -le 0) { $max = [math]::Max(1, ($vals | Measure-Object -Maximum).Maximum * 1.15) }
    $pts = New-Object System.Windows.Media.PointCollection
    $n = $hist.Count
    for ($j = 0; $j -lt $n; $j++) {
        $v = $hist[$j]; if ([double]::IsNaN($v)) { continue }
        $pts.Add((New-Object System.Windows.Point(($w * $j / 89), ($h - 2 - ($h - 4) * [math]::Min(1, $v / $max)))))
    }
    $ui.P.Points = $pts
}

function Update-ABMonitor {
    if ($Global:ABCurrentPage -ne 'monitor' -or -not $Global:ABMonUi) { $Global:ABMonTimer.Stop(); return }
    try { $s = Read-ABSensors } catch { return }
    foreach ($k in $Global:ABMonKeys.Keys) {
        $h = $Global:ABMonHist[$k]; $h.Add([double]$s.$k); while ($h.Count -gt 90) { $h.RemoveAt(0) }
        $u = $Global:ABMonUi[$k]; $m = $Global:ABMonKeys[$k]
        $u.V.Text = $(if ($k -eq 'CpuClock') { Format-ABNum $s.$k '{0:N0} MHz' } else { Format-ABNum $s.$k ('{0:N0} ' + $m[1]) })
        Update-ABSpark $u $h ([double]$m[2])
    }
    $Global:ABMonUi.CpuUsage.S.Text = $(if ([double]::IsNaN($s.CpuLimit)) { 'limite de clock: —' } elseif ($s.CpuLimit -lt 1) { 'clock livre (sem limite)' } else { "clock reduzido em $([math]::Round($s.CpuLimit))%" })
    $Global:ABMonUi.CpuClock.S.Text = $(if ($Global:ABSens.Base) { "base $([math]::Round($Global:ABSens.Base)) MHz" } else { ' ' })
    $Global:ABMonUi.CpuTemp.S.Text = $(if ([double]::IsNaN($s.CpuTemp)) { 'sensor ACPI indisponível neste PC' } else { 'zona térmica ACPI (aproximada)' })
    $Global:ABMonUi.GpuUsage.S.Text = "VRAM em uso: $(Format-ABNum $s.VramGB '{0:N1} GB')$(if (-not [double]::IsNaN($s.GpuClock)) { "  ·  $([math]::Round($s.GpuClock)) MHz" })"
    $Global:ABMonUi.GpuTemp.S.Text = "ventoinha: $(Format-ABNum $s.GpuFan '{0:N0} RPM')$(if (-not [double]::IsNaN($s.GpuWatts)) { "  ·  $([math]::Round($s.GpuWatts)) W" })"
    $Global:ABMonUi.RamPct.S.Text = "$(Format-ABNum $s.RamUsedGB '{0:N1} GB') em uso"
    foreach ($k in 'CpuTemp', 'GpuTemp') {
        $v = $s.$k
        $Global:ABMonUi[$k].V.Foreground = B $(if ([double]::IsNaN($v)) { '#FFFFFF' } elseif ($v -ge 90) { '#FF5C7A' } elseif ($v -ge 80) { '#FFB547' } else { '#FFFFFF' })
    }
    $al = @()
    if (-not [double]::IsNaN($s.CpuLimit) -and $s.CpuLimit -ge 10) { $al += "⚠  A CPU está com o clock reduzido em $([math]::Round($s.CpuLimit))% (temperatura, limite de energia ou plano de energia)." }
    if (-not [double]::IsNaN($s.GpuTemp) -and $s.GpuTemp -ge 85) { $al += "⚠  GPU a $([math]::Round($s.GpuTemp)) °C — perto do limite em que ela reduz o clock." }
    if (-not [double]::IsNaN($s.CpuTemp) -and $s.CpuTemp -ge 90) { $al += "⚠  CPU a $([math]::Round($s.CpuTemp)) °C — risco de thermal throttling." }
    if ($s.RamPct -ge 88) { $al += "⚠  RAM em $([math]::Round($s.RamPct))%: feche programas ou use a limpeza de RAM. Acima de ~90% surgem travadas." }
    if (-not [double]::IsNaN($s.GpuUsage) -and $s.GpuUsage -lt 70 -and -not [double]::IsNaN($s.CpuUsage) -and $s.CpuUsage -gt 85) { $al += '⚠  CPU no limite com GPU ociosa: gargalo de CPU neste momento.' }
    $Global:ABMonUi.Alerts.Text = $(if ($al.Count) { $al -join "`n" } else { '✔  Tudo normal: sem limitação de clock, temperaturas e memória em níveis seguros.' })
    $Global:ABMonUi.Alerts.Foreground = B $(if ($al.Count) { '#FFC36B' } else { '#3DDC97' })
}

# ---------------------------------------------------------------------
#  Central AMD: cartão de saúde do driver
# ---------------------------------------------------------------------
function Add-ABGpuHealthSection {
    Add-ABSection 'Saúde do driver de vídeo' 'Análise dos últimos 30 dias: travamentos do driver, versões, origem do driver e proteções'
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <StackPanel x:Name="Ad"><TextBlock Text="Analisando drivers e o log de eventos do Windows…" Style="{DynamicResource Muted}"/></StackPanel>
    <StackPanel x:Name="F" Margin="0,8,0,0"/>
    <WrapPanel Margin="0,10,0,0"><Button x:Name="Re" Style="{DynamicResource GhostButton}" Content="Analisar de novo"/></WrapPanel>
  </StackPanel>
</Border>
"@
    $card.FindName('Re').Add_Click({ Show-ABPage 'amd' })
    Add-ABPage $card
    Start-ABJob 'Analisando o driver de vídeo…' { Get-ABGpuHealth } $null {
        param($res, $err, $ctx)
        $h = Get-ABLast $res
        $ad = $ctx.FindName('Ad'); $fp = $ctx.FindName('F')
        $ad.Children.Clear()
        if (-not $h) { [void]$ad.Children.Add((New-ABElement "<TextBlock Style='{DynamicResource Body}' Foreground='#FF5C7A' Text='Falha na análise: $(X $err)'/>")); return }
        foreach ($a in @($h.Adapters)) {
            $dt = ''; try { $dt = ([datetime]::ParseExact($a.Date, 'M-d-yyyy', [Globalization.CultureInfo]::InvariantCulture)).ToString('dd/MM/yyyy') } catch {}
            $rv = $(if ($a.Radeon) { "  ·  Adrenalin $($a.Radeon)" } else { '' })
            [void]$ad.Children.Add((New-ABElement "<Grid Margin='0,4'><Grid.ColumnDefinitions><ColumnDefinition Width='300'/><ColumnDefinition Width='*'/></Grid.ColumnDefinitions><TextBlock Text='$(X $a.Desc)' Foreground='White' FontWeight='SemiBold' TextTrimming='CharacterEllipsis'/><TextBlock Grid.Column='1' Text='$(X "driver $($a.Version) ($dt)  ·  $($a.Provider)$rv")' Foreground='#B2BACB' TextWrapping='Wrap'/></Grid>"))
        }
        if ($h.AmdCount) {
            $an = $(if ($h.Adrenalin) { "AMD Software: Adrenalin Edition instalado$(if ($h.AdrenalinVersion) { " ($($h.AdrenalinVersion))" })" } else { 'AMD Software: Adrenalin Edition NÃO encontrado' })
            [void]$ad.Children.Add((New-ABElement "<TextBlock Text='$(X $an)' Style='{DynamicResource Muted}' Margin='0,6,0,0'/>"))
        }
        $sevMap = @{ bad = @('#FF5C7A', 'PROBLEMA'); warn = @('#FFB547', 'ATENÇÃO'); info = @('#6AA8FF', 'DICA'); ok = @('#3DDC97', 'OK') }
        foreach ($f in @($h.Findings)) {
            $c = $sevMap[$f.Sev]; $hex = $c[0].Substring(1)
            $row = New-ABElement "<Grid Margin='0,8'><Grid.ColumnDefinitions><ColumnDefinition Width='100'/><ColumnDefinition Width='*'/><ColumnDefinition Width='Auto'/></Grid.ColumnDefinitions><Border CornerRadius='6' Padding='0,3' Width='88' HorizontalAlignment='Left' VerticalAlignment='Top' Background='#22$hex' BorderBrush='#55$hex' BorderThickness='1'><TextBlock Text='$($c[1])' FontSize='10.5' FontWeight='SemiBold' Foreground='$($c[0])' HorizontalAlignment='Center'/></Border><StackPanel Grid.Column='1' Margin='0,0,14,0'><TextBlock Text='$(X $f.Title)' FontWeight='SemiBold' Foreground='White' TextWrapping='Wrap'/><TextBlock Text='$(X $f.Text)' Style='{DynamicResource Body}' Margin='0,2,0,0'/></StackPanel><Button x:Name='Fx' Grid.Column='2' Style='{DynamicResource PrimaryButton}' Padding='12,7' VerticalAlignment='Top' Visibility='Collapsed'/></Grid>"
            $fx = $row.FindName('Fx')
            if ($f.Fix) {
                $t = Get-ABTweak ([string]$f.Fix)
                if ($t) { if (-not (Test-ABTweak $t)) { $fx.Content = 'Corrigir'; $fx.Visibility = 'Visible' } }
                elseif ($f.Fix -in 'reinstall', 'tdr', 'chipset') { $fx.Content = $(switch ($f.Fix) { 'reinstall' { 'Como corrigir' } 'tdr' { 'Passo a passo' } 'chipset' { 'Baixar driver' } }); $fx.Visibility = 'Visible' }
                $fx.Tag = [string]$f.Fix
                $fx.Add_Click({ Invoke-ABHealthFix ([string]$this.Tag) })
            }
            [void]$fp.Children.Add($row)
        }
    } $card
}

function Invoke-ABHealthFix([string]$Fix) {
    $t = Get-ABTweak $Fix
    if ($t) {
        if (-not (Test-ABItemAllowed $t)) { Show-ABUpgrade $t.Title; return }
        $r = Invoke-ABTweak $t
        if ($r.Ok) { if ($t.Reboot) { $Global:ABNeedReboot = $true }; Show-ABToast "✔  $($t.Title): aplicado.$(if ($t.Reboot) { ' Reinicie o PC.' })" 'ok'; Show-ABPage 'amd' }
        else { Show-ABToast "Não foi possível: $($r.Error)" 'err' }
        return
    }
    switch ($Fix) {
        'chipset' { Start-Process 'https://www.amd.com/en/support/download/drivers.html' }
        'reinstall' { [void](Show-ABDialog 'Como corrigir o driver AMD' "Use o card ""Reinstalação limpa do driver AMD (guiada)"" mais abaixo nesta página. Resumo:`n`n1.  Baixe o driver mais recente no site da AMD.`n2.  Ative ""Impedir o Windows de trocar o driver AMD"".`n3.  Crie um ponto de restauração.`n4.  Rode o AMD Cleanup Utility (reinicia em modo seguro e remove tudo).`n5.  Instale o driver baixado e reinicie." 'Entendi' '') }
        'tdr' { [void](Show-ABDialog 'Driver timeout: passo a passo' "Teste um passo de cada vez e jogue um pouco entre eles:`n`n1.  Adrenalin › Desempenho › Ajuste: clique em ""Redefinir"" (overclock/undervolt instável é a causa nº 1).`n2.  Desative o MPO (nesta página).`n3.  Desligue a economia de energia do PCI Express (ASPM).`n4.  Desligue a Sincronização Aprimorada (Enhanced Sync) no Adrenalin.`n5.  Faça a reinstalação limpa do driver.`n6.  Se continuar: teste a RAM sem XMP/EXPO e confira a fonte e os cabos PCIe.`n`nComo paliativo, ""Dar mais tempo ao driver (TDR Delay)"" reduz os resets durante cargas longas." 'Entendi' '') }
    }
}

# ---------------------------------------------------------------------
#  Busca
# ---------------------------------------------------------------------
function ConvertTo-ABPlain([string]$s) {
    if (-not $s) { return '' }
    return ([regex]::Replace($s.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '')).ToLowerInvariant()
}

function Show-ABSearch([string]$Query) {
    $q = ConvertTo-ABPlain $Query.Trim()
    $Global:ABCurrentPage = 'search'
    $Global:ABMeters = $null
    $Global:UI.PageTitle.Text = 'Busca'
    $Global:UI.PageSubtitle.Text = "Resultados para «$($Query.Trim())»"
    $Global:UI.PageHost.Children.Clear()
    $words = @($q -split '\s+' | Where-Object { $_.Length -ge 2 })
    $match = {
        param($o)
        $hay = ConvertTo-ABPlain ("$($o.Title) $($o.Desc) $($o.Gain) $($o.Warn) $($o.Body) $($o.Id)")
        foreach ($w in $words) { if ($hay -notlike "*$w*") { return $false } }
        return $true
    }
    $n = 0
    foreach ($cat in $Global:ABCategories) {
        $ts = @($Global:ABTweaks | Where-Object { $_.Cat -eq $cat.Id -and (& $match $_) })
        $cs = @($Global:ABCleaners | Where-Object { $_.Cat -eq $cat.Id -and (& $match $_) })
        if (-not ($ts.Count + $cs.Count)) { continue }
        Add-ABSection $cat.Title "$($ts.Count + $cs.Count) resultado(s)"
        foreach ($t in $ts) {
            $el = $(switch ($t.Kind) { 'Tool' { New-ABToolCard $t } 'Info' { New-ABGuideCard $t } default { New-ABTweakCard $t } })
            Add-ABPage $el; $n++
        }
        foreach ($c in $cs) { Add-ABPage (New-ABActionCard $c); $n++ }
    }
    $games = @(Get-ABGames | Where-Object { (ConvertTo-ABPlain $_.Name) -like "*$q*" })
    if ($games.Count) {
        Add-ABSection 'Jogos' "$($games.Count) resultado(s)"
        $defList = @(); try { $defList = @((Get-MpPreference -ErrorAction Stop).ExclusionPath) } catch {}
        foreach ($g in $games) { Add-ABPage (New-ABGameCard $g $defList); $n++ }
    }
    if (-not $n) { Add-ABPage (New-ABElement "<Border Style='{DynamicResource Card}'><TextBlock Style='{DynamicResource Body}' Text='Nada encontrado para «$(X $Query)». Tente palavras como: mouse, ping, AMD, RAM, telemetria, Defender, tela cheia.'/></Border>") }
    Start-ABPageAnim
}

# ---------------------------------------------------------------------
#  Histórico (na página de Backup)
# ---------------------------------------------------------------------
function Add-ABHistorySection {
    Add-ABSection 'Histórico de alterações' 'Cada ação fica registrada — desfaça qualquer uma com um clique'
    $h = @(Get-ABHistory | Select-Object -First 40)
    if (-not $h.Count) { Add-ABPage (New-ABElement "<Border Style='{DynamicResource Card}'><TextBlock Text='Nenhuma alteração registrada ainda.' Style='{DynamicResource Muted}'/></Border>"); return }
    $card = New-ABElement '<Border Style="{DynamicResource Card}"><StackPanel x:Name="L"/></Border>'
    $lst = $card.FindName('L')
    foreach ($e in $h) {
        $when = ''; try { $when = ([datetime]$e.When).ToString('dd/MM HH:mm') } catch {}
        $isApply = ($e.Action -eq 'apply')
        $row = New-ABElement @"
<Grid Margin="0,3">
  <Grid.ColumnDefinitions><ColumnDefinition Width="90"/><ColumnDefinition Width="80"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
  <TextBlock Text="$when" Foreground="#7E879C" VerticalAlignment="Center"/>
  <TextBlock Grid.Column="1" Text="$(if ($isApply) { 'ativou' } else { 'desfez' })" Foreground="$(if ($isApply) { '#3DDC97' } else { '#FFB547' })" VerticalAlignment="Center"/>
  <TextBlock Grid.Column="2" Text="$(X $e.Title)" Foreground="#E8ECF5" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
  <Button x:Name="U" Grid.Column="3" Style="{DynamicResource GhostButton}" Content="Desfazer" Padding="10,4" FontSize="11.5"/>
</Grid>
"@
        $b = $row.FindName('U'); $b.Tag = "$($e.Id)|$($e.Action)"
        $b.Add_Click({
            $p = ([string]$this.Tag).Split('|'); $t = Get-ABTweak $p[0]
            if (-not $t) { return }
            $active = Test-ABTweak $t
            if ($p[1] -eq 'apply') {
                if (-not $active) { Show-ABToast 'Isso já está desfeito.' 'info'; return }
                $r = Invoke-ABTweak $t -Revert
            } else {
                if ($active) { Show-ABToast 'Isso já está ativo.' 'info'; return }
                if ($t.Level -eq 'Risco' -and -not (Show-ABDialog "Reaplicar: $($t.Title)?" "⚠  $($t.Warn)" 'Reaplicar' 'Cancelar' -Danger)) { return }
                $r = Invoke-ABTweak $t
            }
            if ($r.Ok) { if ($t.Reboot) { $Global:ABNeedReboot = $true }; Show-ABToast "✔  Desfeito: $($t.Title)" 'ok'; Show-ABPage 'backup' }
            else { Show-ABToast "Não foi possível: $($r.Error)" 'err' }
        })
        [void]$lst.Children.Add($row)
    }
    Add-ABPage $card
}


# ---------------------------------------------------------------------
#  Janela: redimensionar pelas bordas, escala, layout responsivo e memória
# ---------------------------------------------------------------------
function Initialize-ABWindow {
    $w = $Global:Win
    foreach ($n in 'ContentRoot', 'SideCol', 'LogoText', 'FooterCard', 'ZoomOut', 'ZoomIn', 'ZoomText', 'SearchArea', 'TitleArea', 'ResizeGrips', 'GripMark') {
        $Global:UI[$n] = $w.FindName($n)
    }

    # Bordas e cantos: arrastar redimensiona como uma janela normal do Windows
    foreach ($r in $Global:UI.ResizeGrips.Children) {
        if ($r -isnot [System.Windows.Shapes.Rectangle]) { continue }
        $r.Add_MouseLeftButtonDown({
            param($s, $e)
            if ($Global:Win.WindowState -ne 'Normal') { return }
            $h = (New-Object System.Windows.Interop.WindowInteropHelper($Global:Win)).Handle
            [ABNative]::StartResize($h, [int]$this.Tag)
            $e.Handled = $true
        })
    }

    # Tamanho e posição: restaura o último, sempre dentro da tela
    $wa = [System.Windows.SystemParameters]::WorkArea
    $ws = Get-ABState 'WINDOW'
    $fitW = [math]::Min($w.Width, $wa.Width * 0.94); $fitH = [math]::Min($w.Height, $wa.Height * 0.94)
    if ($ws -and [double]$ws.W -ge $w.MinWidth -and [double]$ws.H -ge $w.MinHeight) {
        $vl = [System.Windows.SystemParameters]::VirtualScreenLeft; $vt = [System.Windows.SystemParameters]::VirtualScreenTop
        $vw = [System.Windows.SystemParameters]::VirtualScreenWidth; $vh = [System.Windows.SystemParameters]::VirtualScreenHeight
        $newW = [math]::Min([double]$ws.W, $vw); $newH = [math]::Min([double]$ws.H, $vh)
        $newL = [double]$ws.L; $newT = [double]$ws.T
        if ($newL -ge $vl - 50 -and $newT -ge $vt - 10 -and ($newL + 120) -le ($vl + $vw) -and ($newT + 60) -le ($vt + $vh)) {
            $w.WindowStartupLocation = 'Manual'; $w.Left = $newL; $w.Top = $newT
        }
        $w.Width = $newW; $w.Height = $newH
    } else { $w.Width = $fitW; $w.Height = $fitH }

    $Global:ABZoom = 1.0
    if ($ws -and $ws.Z) { $Global:ABZoom = [double]$ws.Z }
    Set-ABZoom $Global:ABZoom
    if ($ws -and $ws.Max) { $w.Add_Loaded({ Switch-ABMax }) }

    $w.Add_SizeChanged({ Update-ABLayoutMode })
    $Global:UI.PageHost.Add_SizeChanged({ param($s, $e) if ($e.WidthChanged) { Update-ABResponsive } })
    $w.Add_StateChanged({
        $max = ($Global:Win.WindowState -eq 'Maximized')
        if ($max) {
            # maximizada pelo Windows (Win+↑, arrastar para o topo, outro monitor): confere o tamanho do monitor certo
            $wa = Get-ABMonitorWorkArea
            if ([math]::Abs($Global:Win.MaxWidth - ($wa.Width + 2)) -gt 1 -or [math]::Abs($Global:Win.MaxHeight - ($wa.Height + 2)) -gt 1) {
                $Global:Win.Dispatcher.BeginInvoke([action]{ $Global:Win.WindowState = 'Normal'; Set-ABMaxBounds; $Global:Win.WindowState = 'Maximized' }) | Out-Null
            }
        } elseif ($Global:Win.WindowState -eq 'Normal') {
            # sem limite ao voltar ao normal: dá para arrastar para um monitor maior e redimensionar
            $Global:Win.MaxWidth = [double]::PositiveInfinity; $Global:Win.MaxHeight = [double]::PositiveInfinity
        }
        $Global:UI.BtnMax.Content = [string][char]$(if ($max) { 0xE923 } else { 0xE922 })
        $Global:UI.ResizeGrips.Visibility = $(if ($max) { 'Collapsed' } else { 'Visible' })
    })
    $w.Add_Closing({ Save-ABWindowState })

    # Escala da interface: botões, Ctrl + / Ctrl − / Ctrl 0 e Ctrl + roda do mouse
    $Global:UI.ZoomIn.Add_Click({ Set-ABZoom ($Global:ABZoom + 0.05) })
    $Global:UI.ZoomOut.Add_Click({ Set-ABZoom ($Global:ABZoom - 0.05) })
    $w.Add_PreviewKeyDown({
        param($s, $e)
        if (([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -eq 0) { return }
        switch ([string]$e.Key) {
            { $_ -in 'OemPlus', 'Add' } { Set-ABZoom ($Global:ABZoom + 0.05); $e.Handled = $true }
            { $_ -in 'OemMinus', 'Subtract' } { Set-ABZoom ($Global:ABZoom - 0.05); $e.Handled = $true }
            { $_ -in 'D0', 'NumPad0' } { Set-ABZoom 1.0; $e.Handled = $true }
            'F' { $Global:UI.SearchBox.Focus() | Out-Null; $e.Handled = $true }
        }
    })
    $w.Add_PreviewMouseWheel({
        param($s, $e)
        if (([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -eq 0) { return }
        Set-ABZoom ($Global:ABZoom + $(if ($e.Delta -gt 0) { 0.05 } else { -0.05 }))
        $e.Handled = $true
    })
}

function Set-ABZoom([double]$Z) {
    $Z = [math]::Round([math]::Max(0.8, [math]::Min(1.4, $Z)), 2)
    $Global:ABZoom = $Z
    $Global:UI.ContentRoot.LayoutTransform = New-Object System.Windows.Media.ScaleTransform($Z, $Z)
    $Global:UI.ZoomText.Text = "$([math]::Round($Z * 100))%"
    Update-ABLayoutMode
}

# Barra lateral compacta (só ícones) e busca menor em janelas estreitas
function Update-ABLayoutMode {
    $u = $Global:UI
    if (-not $u.SideCol) { return }
    $eff = $Global:Win.ActualWidth / [math]::Max(0.1, $Global:ABZoom)
    if ($eff -le 0) { return }
    $compact = ($eff -lt 1080)
    if ($compact -eq $Global:ABCompact) { Update-ABResponsive; return }
    $Global:ABCompact = $compact
    $u.SideCol.Width = New-Object System.Windows.GridLength($(if ($compact) { 80 } else { 252 }))
    $u.LogoText.Visibility = $(if ($compact) { 'Collapsed' } else { 'Visible' })
    $u.FooterCard.Visibility = $(if ($compact) { 'Collapsed' } else { 'Visible' })
    $u.SearchArea.Width = $(if ($compact) { 210 } else { 290 })
    $u.TitleArea.Margin = $(if ($compact) { '38,24,260,0' } else { '38,24,340,0' })
    foreach ($rb in $u.NavPanel.Children) {
        $cat = @($Global:ABCategories | Where-Object { $_.Id -eq [string]$rb.CommandParameter })[0]
        $rb.ToolTip = $cat.Title
        $rb.Content = $(if ($compact) { $null } else { $cat.Title })
    }
    Update-ABResponsive
}

# Grades de cards: menos colunas quando a área de conteúdo fica estreita
function Update-ABResponsive {
    $ph = $Global:UI.PageHost
    if (-not $ph) { return }
    $wd = $ph.ActualWidth
    if ($wd -le 0) { return }
    foreach ($c in $ph.Children) {
        if ($c -isnot [System.Windows.Controls.Primitives.UniformGrid]) { continue }
        if ($null -eq $c.Tag) { $c.Tag = $c.Columns }
        $orig = [int]$c.Tag
        $cols = $(if ($wd -lt 620) { 1 } elseif ($wd -lt 880) { [math]::Min(2, $orig) } else { $orig })
        if ($c.Columns -ne $cols) { $c.Columns = $cols }
    }
}

function Save-ABWindowState {
    try {
        $w = $Global:Win
        $max = ($w.WindowState -eq 'Maximized')
        $b = $(if ($max) { $w.RestoreBounds } else { New-Object System.Windows.Rect($w.Left, $w.Top, $w.ActualWidth, $w.ActualHeight) })
        if ($b.Width -gt 0 -and $b.Height -gt 0) {
            Set-ABState 'WINDOW' @{ W = [math]::Round($b.Width); H = [math]::Round($b.Height); L = [math]::Round($b.Left); T = [math]::Round($b.Top); Max = $max; Z = $Global:ABZoom }
        }
    } catch {}
}


# ---------------------------------------------------------------------
#  Migração da versão antiga (Aurora Boost → Soapy Boost)
# ---------------------------------------------------------------------
function Invoke-ABMigration {
    # Plano de energia criado pela versão antiga: só renomeia
    try {
        $g = Get-ABState 'PWR_AURORA'
        if ($g -and -not (Get-ABState 'PWR_RENAMED')) {
            powercfg -changename $g 'Soapy Boost' 'Desempenho maximo (Soapy Boost)' 2>$null | Out-Null
            Set-ABState 'PWR_RENAMED' 1
        }
    } catch {}
    # Monitor da Sessão instalado pela versão antiga: troca pelo novo
    try {
        $old = 'Aurora' + 'Boost - Monitor de Sessao'
        if (Get-ScheduledTask -TaskName $old -ErrorAction SilentlyContinue) {
            Stop-ScheduledTask -TaskName $old -ErrorAction SilentlyContinue
            Unregister-ScheduledTask -TaskName $old -Confirm:$false -ErrorAction SilentlyContinue
            Install-ABWatcher
            Write-ABLog 'Monitor da Sessão migrado da versão antiga.'
        }
    } catch {}
}
