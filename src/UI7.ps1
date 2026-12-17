# =====================================================================
#  Soapy Boost — Interface: CS2 (histórico Premier e clipes)
# =====================================================================

function Get-ABCs2ResultInfo([string]$R) {
    switch ($R) {
        'W' { return @{ Text = 'Vitória'; Color = '#3DDC97'; Short = 'V' } }
        'L' { return @{ Text = 'Derrota'; Color = '#FF5C7A'; Short = 'D' } }
        'D' { return @{ Text = 'Empate'; Color = '#FFB547'; Short = 'E' } }
        default { return @{ Text = 'Incompleta'; Color = '#7E879C'; Short = '–' } }
    }
}

function New-ABCs2Tile([string]$Label, [string]$Value, [string]$Sub, [string]$Color = '#E8ECF5') {
    return New-ABElement @"
<Border Style="{DynamicResource Card}" Margin="0,0,12,12">
  <StackPanel>
    <TextBlock Text="$(X $Label)" Style="{DynamicResource Muted}"/>
    <TextBlock Text="$(X $Value)" FontSize="26" FontWeight="Bold" Foreground="$Color" Margin="0,4,0,0"/>
    <TextBlock Text="$(X $Sub)" Style="{DynamicResource Muted}" Margin="0,2,0,0"/>
  </StackPanel>
</Border>
"@
}

function New-ABCs2MatchRow($m) {
    $ri = Get-ABCs2ResultInfo ([string]$m.Result)
    $when = ''; try { $when = ([datetime]$m.Date).ToString('dd/MM HH:mm') } catch {}
    $kd = $(if ([int]$m.D) { '{0:N2}' -f ([int]$m.K / [int]$m.D) } else { [string]$m.K })
    $multi = @()
    if ([int]$m.K5) { $multi += "$($m.K5) ace" }
    if ([int]$m.K4) { $multi += "$($m.K4)× 4K" }
    if ([int]$m.K3) { $multi += "$($m.K3)× 3K" }
    $multiTxt = $(if ($multi.Count) { $multi -join ' · ' } else { '' })
    $fpsTxt = $(if ($m.Fps) { "$($m.Fps) FPS" } else { 'FPS —' })
    $lowTxt = $(if ($m.Low) { "1% low $($m.Low)" } else { 'sem medição' })
    $score = $(if ($m.Team) { "$($m.My) : $($m.Their)" } else { '—' })
    $clips = @($m.Clips | Where-Object { $_ -and (Test-Path -LiteralPath $_) })
    $row = New-ABElement @"
<Border Style="{DynamicResource Card}" Padding="0" Margin="0,0,0,8">
  <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="6"/><ColumnDefinition Width="150"/><ColumnDefinition Width="110"/><ColumnDefinition Width="*"/><ColumnDefinition Width="150"/><ColumnDefinition Width="Auto"/>
    </Grid.ColumnDefinitions>
    <Border Background="$($ri.Color)" CornerRadius="6,0,0,6"/>
    <StackPanel Grid.Column="1" Margin="16,12,8,12" VerticalAlignment="Center">
      <TextBlock Text="$(X (Get-ABCs2MapName ([string]$m.Map)))" Style="{DynamicResource CardTitle}"/>
      <TextBlock Text="$(X "$($ri.Text) · $when")" Foreground="$($ri.Color)" FontSize="12" Margin="0,2,0,0"/>
    </StackPanel>
    <TextBlock Grid.Column="2" Text="$(X $score)" FontSize="22" FontWeight="Bold" Foreground="#E8ECF5" VerticalAlignment="Center"/>
    <StackPanel Grid.Column="3" VerticalAlignment="Center" Margin="0,0,8,0">
      <TextBlock Text="$(X "$($m.K) / $($m.A) / $($m.D)   ·   K/D $kd   ·   $($m.Mvp) MVP")" Foreground="#E8ECF5" FontSize="13.5"/>
      <TextBlock Text="$(X $multiTxt)" Style="{DynamicResource Muted}" Margin="0,2,0,0"/>
    </StackPanel>
    <StackPanel Grid.Column="4" VerticalAlignment="Center">
      <TextBlock Text="$(X $fpsTxt)" Foreground="#22D3EE" FontWeight="SemiBold" FontSize="13.5"/>
      <TextBlock Text="$(X $lowTxt)" Style="{DynamicResource Muted}" Margin="0,2,0,0"/>
    </StackPanel>
    <WrapPanel x:Name="Act" Grid.Column="5" VerticalAlignment="Center" Margin="0,8,8,0"/>
  </Grid>
</Border>
"@
    $act = $row.FindName('Act')
    if ($clips.Count) {
        [void](Add-ABButton $act "▶  $($clips.Count) clipe$(if ($clips.Count -gt 1) { 's' })" { Start-Process explorer.exe "/select,`"$([string]$this.Tag)`"" } $clips[0])
    }
    return $row
}

function Build-ABCs2Page {
    $cfgDir = Get-ABCs2CfgDir
    $installed = $false; try { $installed = Test-ABCs2GsiInstalled } catch {}
    $live = $Global:ABCs2Live
    if (-not $cfgDir) {
        $head = New-ABStatusCard 'warn' 'Não encontrei o CS2 neste PC' 'O Soapy Boost procura o Counter-Strike 2 nas bibliotecas da Steam. Instale o jogo (ou abra a Steam uma vez) e clique em «Procurar de novo».'
        [void](Add-ABButton $head.FindName('Act') 'Procurar de novo' { Show-ABPage 'cs2' } $null -Primary)
    } elseif (-not $installed) {
        $head = New-ABStatusCard 'info' 'Ligue a integração com o CS2' 'O CS2 tem um recurso oficial da Valve (Game State Integration) que envia o placar e as suas estatísticas para programas no seu próprio PC. Nada é injetado no jogo: é seguro com o VAC. O Soapy Boost só cria um arquivo de configuração na pasta do CS2.'
        [void](Add-ABButton $head.FindName('Act') 'Ligar integração' {
            try { [void](Install-ABCs2Gsi); Show-ABToast '✔  Integração ligada. Se o CS2 estiver aberto, feche e abra de novo.' 'ok' } catch { Show-ABToast "Não foi possível: $($_.Exception.Message)" 'err' }
            Show-ABPage 'cs2'
        } $null -Primary)
    } else {
        $txt = 'Toda partida PREMIER que você jogar aparece aqui sozinha, com placar, K/A/D, MVPs, 3K/4K/ace e o FPS médio e 1% low da partida. Competitivo, Wingman, FACEIT, Gamers Club e servidores da comunidade não entram. Se o CS2 já estava aberto quando você ligou a integração, feche e abra o jogo uma vez.'
        if ($live -and $live.Match) {
            $mm = $live.Match
            $txt = "Partida em andamento: $(Get-ABCs2MapName $mm.Map)" + $(if ($mm.Team) { "  ·  $($mm.My) : $($mm.Their)" } else { '' }) + "  ·  $($mm.K)/$($mm.A)/$($mm.D)`n`n" + $txt
        } elseif ($live -and $live.LastAt) {
            $txt = "Último sinal do CS2: $($live.LastAt.ToString('HH:mm'))" + $(if ($live.LastMode -and $live.LastMode -ne 'premier') { " (modo «$($live.LastMode)», que não entra no histórico)" } else { '' }) + "`n`n" + $txt
        }
        $head = New-ABStatusCard 'ok' 'Histórico do Premier ligado' $txt
        $act = $head.FindName('Act')
        [void](Add-ABButton $act 'Atualizar' { Show-ABPage 'cs2' } $null -Primary)
        [void](Add-ABButton $act 'Pasta dos clipes' {
            $f = (Get-ABCs2Cfg).Folder
            if (-not (Test-Path $f)) { New-Item -ItemType Directory -Path $f -Force | Out-Null }
            Start-Process explorer.exe "`"$f`""
        })
    }
    Add-ABPage $head
    if (-not $Global:ABCs2Server) {
        Add-ABPage (New-ABStatusCard 'bad' 'O Soapy Boost não está recebendo dados do CS2' "A porta $($Global:AB_Cs2Port) está ocupada por outro programa. Reinicie o PC; se continuar, fale com o suporte.")
    }

    $all = @(Get-ABCs2Matches)
    $sum = Get-ABCs2Summary $all 20
    if ($sum) {
        Add-ABSection 'Últimas partidas' "Resumo das $($sum.Count) partidas Premier mais recentes"
        $g = New-ABElement "<UniformGrid Columns='4' Margin='0,0,-12,0'/>"
        [void]$g.Children.Add((New-ABCs2Tile 'Vitórias' "$($sum.WinRate)%" "$($sum.Wins) de $($sum.Count) partidas" $(if ($sum.WinRate -ge 50) { '#3DDC97' } else { '#FF5C7A' })))
        [void]$g.Children.Add((New-ABCs2Tile 'K/D médio' ('{0:N2}' -f $sum.KD) 'abates por morte'))
        [void]$g.Children.Add((New-ABCs2Tile 'FPS médio' $(if ($sum.Fps) { [string]$sum.Fps } else { '—' }) 'nas partidas' '#22D3EE'))
        [void]$g.Children.Add((New-ABCs2Tile '1% low médio' $(if ($sum.Low) { [string]$sum.Low } else { '—' }) 'quanto maior, mais liso' '#22D3EE'))
        Add-ABPage $g
    }

    Add-ABSection 'Partidas Premier' 'Gravadas pelo Soapy Boost a partir de quando a integração foi ligada'
    if (-not $all.Count) {
        Add-ABPage (New-ABStatusCard 'info' 'Nenhuma partida Premier ainda' 'Jogue uma partida Premier com o Soapy Boost aberto (pode ser minimizado perto do relógio). Ela aparece aqui quando terminar.')
    } else {
        foreach ($m in @($all | Select-Object -First 60)) { Add-ABPage (New-ABCs2MatchRow $m) }
    }

    Add-ABCs2ClipSection
}

function Add-ABCs2ClipSection {
    Add-ABSection 'Clipes' 'Salve os últimos segundos da partida com Ctrl+Alt+C, ou sozinho nos seus 3K, 4K e ace'
    $cfg = Get-ABCs2Cfg
    $ff = Get-ABFfmpegPath
    $encName = $(if ($cfg.Encoder -and $Global:ABClipEncoders.Contains($cfg.Encoder)) { $Global:ABClipEncoders[$cfg.Encoder].Name } else { '' })
    $state = $(if (Test-ABClipRing) { '●  Gravando agora (CS2 aberto)' } elseif ($cfg.Clips -and $encName) { "Pronto · encoder $encName · começa a gravar quando o CS2 abrir" } elseif ($cfg.Clips) { 'Preparando…' } else { 'Desligado' })
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#448B5CF6">
  <StackPanel>
    <CheckBox x:Name="On" Style="{DynamicResource Check}" Content="Gravar clipes durante o CS2"/>
    <TextBlock x:Name="St" Style="{DynamicResource Muted}" Margin="28,2,0,0"/>
    <WrapPanel Margin="0,14,0,0">
      <TextBlock Text="Duração" Style="{DynamicResource Muted}" VerticalAlignment="Center" Margin="0,0,8,0"/>
      <ComboBox x:Name="Sec" Style="{DynamicResource Combo}" Width="130" Margin="0,0,18,0"/>
      <TextBlock Text="Clipe automático" Style="{DynamicResource Muted}" VerticalAlignment="Center" Margin="0,0,8,0"/>
      <ComboBox x:Name="Auto" Style="{DynamicResource Combo}" Width="210"/>
    </WrapPanel>
    <Border Background="#1AFFB547" BorderBrush="#66FFB547" BorderThickness="1" CornerRadius="10" Padding="14,10" Margin="0,14,0,0">
      <TextBlock Style="{DynamicResource Body}" TextWrapping="Wrap"><Run Text="Custo: " Foreground="#FFB547" FontWeight="SemiBold"/><Run Text="para ter os últimos segundos prontos, o Soapy Boost grava a tela sem parar enquanto o CS2 está aberto, usando o chip de vídeo da placa (NVENC, AMF ou Quick Sync), não a CPU. Isso custa em média 2 a 5% de FPS. Se preferir FPS máximo, deixe desligado. Grava a tela principal e o som do PC; o microfone não entra."/></TextBlock>
    </Border>
    <TextBlock Style="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,10,0,0" Text="Na primeira vez o Soapy Boost baixa o gravador (ffmpeg, programa livre, cerca de 80 MB). Os clipes ficam na pasta Vídeos › Soapy Boost › Clipes CS2 e aparecem na partida em que foram feitos. Ouviu um «plim»? O clipe foi salvo."/>
    <WrapPanel x:Name="Act" Margin="0,12,0,0"/>
  </StackPanel>
</Border>
"@
    $on = $card.FindName('On'); $on.IsChecked = $cfg.Clips
    $card.FindName('St').Text = $state
    $sec = $card.FindName('Sec')
    foreach ($s in 15, 30, 45, 60) { $i = New-ABComboItem "$s segundos" $s; [void]$sec.Items.Add($i); if ($s -eq $cfg.Seconds) { $sec.SelectedItem = $i } }
    $sec.Add_SelectionChanged({ Set-ABPref 'Cs2ClipSeconds' ([int]$this.SelectedItem.Tag); if (Test-ABClipRing) { Stop-ABClipRing } })
    $au = $card.FindName('Auto')
    foreach ($o in @(@('0', 'Desligado'), @('3', '3 abates ou mais na rodada'), @('4', '4 abates ou mais na rodada'), @('5', 'Só ace'))) {
        $i = New-ABComboItem $o[1] $o[0]; [void]$au.Items.Add($i); if ($o[0] -eq $cfg.Auto) { $au.SelectedItem = $i }
    }
    $au.Add_SelectionChanged({ Set-ABPref 'Cs2ClipAuto' ([string]$this.SelectedItem.Tag) })
    $on.Add_Click({
        if (-not $this.IsChecked) { Set-ABPref 'Cs2Clips' $false; Stop-ABClipRing; Show-ABToast 'Clipes desligados.' 'info'; Show-ABPage 'cs2'; return }
        Set-ABPref 'Cs2Clips' $true
        $c = Get-ABCs2Cfg
        if ((Get-ABFfmpegPath) -and $c.Encoder) { Show-ABToast '✔  Clipes ligados. Ctrl+Alt+C salva os últimos segundos.' 'ok'; Show-ABPage 'cs2'; return }
        Show-ABToast 'Preparando o gravador de clipes (download de ~80 MB na primeira vez)…' 'info'
        Start-ABJob 'Preparando o gravador de clipes…' {
            $ff = Get-ABFfmpegPath
            if (-not $ff) { [void](Install-ABFfmpeg); $ff = Get-ABFfmpegPath }
            if (-not $ff) { throw 'O ffmpeg não foi instalado.' }
            return (Find-ABClipEncoder $ff)
        } $null {
            param($res, $err, $ctx)
            if ($err) { Set-ABPref 'Cs2Clips' $false; Show-ABToast "Não foi possível preparar os clipes: $err" 'err'; if ($Global:ABCurrentPage -eq 'cs2') { Show-ABPage 'cs2' }; return }
            $enc = [string](Get-ABLast $res)
            if (-not $enc) {
                Set-ABPref 'Cs2Clips' $false
                Show-ABToast 'Sua placa de vídeo não tem um encoder compatível (NVENC, AMF ou Quick Sync) ou o driver está desatualizado. Os clipes ficaram desligados.' 'err'
            } else {
                Set-ABPref 'Cs2ClipEncoder' $enc
                Show-ABToast "✔  Clipes ligados ($($Global:ABClipEncoders[$enc].Name)). Ctrl+Alt+C salva os últimos segundos." 'ok'
            }
            if ($Global:ABCurrentPage -eq 'cs2') { Show-ABPage 'cs2' }
        }
    })
    $act = $card.FindName('Act')
    [void](Add-ABButton $act 'Abrir pasta dos clipes' {
        $f = (Get-ABCs2Cfg).Folder
        if (-not (Test-Path $f)) { New-Item -ItemType Directory -Path $f -Force | Out-Null }
        Start-Process explorer.exe "`"$f`""
    })
    if ($cfg.Clips -and $ff) {
        [void](Add-ABButton $act 'Testar o encoder de novo' {
            Start-ABJob 'Testando o encoder de vídeo…' { return (Find-ABClipEncoder (Get-ABFfmpegPath)) } $null {
                param($res, $err, $ctx)
                $enc = [string](Get-ABLast $res)
                if ($enc) { Set-ABPref 'Cs2ClipEncoder' $enc; Stop-ABClipRing; Show-ABToast "✔  Encoder: $($Global:ABClipEncoders[$enc].Name)" 'ok' } else { Show-ABToast 'Nenhum encoder de vídeo da placa funcionou.' 'err' }
                if ($Global:ABCurrentPage -eq 'cs2') { Show-ABPage 'cs2' }
            }
        })
    }
    Add-ABPage $card
}
