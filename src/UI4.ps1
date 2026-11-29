# =====================================================================
#  Soapy Boost — Interface: Painel do driver (NVIDIA / AMD) e BIOS
# =====================================================================

function New-ABNoteCard([string]$Title, [string]$Text, [string]$Color = '#22D3EE') {
    return New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#44$($Color.Substring(1))">
  <StackPanel>
    <TextBlock Text="$(X $Title)" Style="{DynamicResource CardTitle}" Margin="0,0,0,6"/>
    <TextBlock Text="$(X $Text)" Style="{DynamicResource Body}" TextWrapping="Wrap"/>
  </StackPanel>
</Border>
"@
}

# Cartão com uma configuração do driver: título, explicação, selo e seletor
function New-ABDriverRow([string]$Title, [string]$Desc, [bool]$IsRec) {
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Margin="0,0,16,0">
      <WrapPanel>
        <TextBlock Text="$(X $Title)" Style="{DynamicResource CardTitle}" Margin="0,0,10,4" VerticalAlignment="Center"/>
        <ContentControl x:Name="Badge"/>
      </WrapPanel>
      <TextBlock Text="$(X $Desc)" Style="{DynamicResource Body}" TextWrapping="Wrap" Margin="0,2,0,0"/>
      <TextBlock x:Name="Hint" Style="{DynamicResource Muted}" Margin="0,6,0,0" Visibility="Collapsed"/>
    </StackPanel>
    <StackPanel Grid.Column="1" VerticalAlignment="Center" x:Name="Ctl"/>
  </Grid>
</Border>
"@
    return $card
}

function Set-ABRowBadge($card, [bool]$atRec) {
    $b = $card.FindName('Badge')
    $x = $(if ($atRec) { (Get-ABBadgeXaml 'Recomendado') -replace 'RECOMENDADO', 'RECOMENDADO ✔' } else { (Get-ABBadgeXaml 'Situacional') -replace 'SITUACIONAL', 'PODE MELHORAR' })
    $b.Content = New-ABElement $x
}

function Build-ABDriverPage {
    if (-not $Global:ABInfo) { $Global:ABInfo = Get-ABSystemInfo }
    $i = $Global:ABInfo
    $gpus = @($i.GPUs | Where-Object { -not $_.Integrated })
    if (-not $gpus.Count) { $gpus = @($i.GPUs) }
    $hasNv = @($gpus | Where-Object { $_.Vendor -eq 'NVIDIA' }).Count -gt 0
    $hasAmd = @($gpus | Where-Object { $_.Vendor -eq 'AMD' }).Count -gt 0

    Add-ABPage (New-ABNoteCard 'Configure a placa de vídeo sem abrir o painel do fabricante' "O Soapy Boost lê e altera as configurações GLOBAIS do driver pelas APIs oficiais (NVIDIA: NVAPI; AMD: ADLX). O que você muda aqui aparece igual no Painel de Controle NVIDIA ou no AMD Software. Configurações por jogo continuam valendo por cima das globais. Os valores originais ficam salvos e podem ser restaurados com um clique." '#8B5CF6')
    if (-not (Test-ABPro)) {
        $up = New-ABElement "<Border Style='{DynamicResource Card}' BorderBrush='#66FACC15'><WrapPanel><TextBlock Style='{DynamicResource Body}' VerticalAlignment='Center' Margin='0,0,14,6' Text='No plano Grátis você vê como o driver está configurado. Alterar pelo Soapy Boost é do plano Pro.'/><Button x:Name='U' Style='{DynamicResource PrimaryButton}' Content='✨  Desbloquear no Pro' Margin='0,0,0,6'/></WrapPanel></Border>"
        $up.FindName('U').Add_Click({ Show-ABUpgrade 'Painel do driver de vídeo' })
        Add-ABPage $up
    }
    if ($hasNv) { Add-ABNvidiaSection }
    if ($hasAmd) { Add-ABAmdSection }
    if (-not $hasNv -and -not $hasAmd) {
        Add-ABPage (New-ABNoteCard 'Nenhuma placa NVIDIA ou AMD encontrada' "Placa detectada: $((@($i.GPUs) | ForEach-Object { $_.Name }) -join ', '). Para gráficos Intel, use o app Intel Graphics Software; as otimizações do Windows nas outras abas continuam valendo." '#FFB547')
    }
}

function Add-ABNvidiaSection {
    Add-ABSection 'NVIDIA — Configurações 3D globais' 'Equivalente a Painel de Controle NVIDIA > Gerenciar as configurações 3D > Configurações globais'
    if (-not (Test-ABNvidiaPresent)) {
        Add-ABPage (New-ABNoteCard 'Driver NVIDIA não respondeu' 'Não foi possível conversar com o driver (nvapi64.dll). Instale ou atualize o driver em nvidia.com.br/drivers e abra esta página de novo.' '#FFB547')
        return
    }
    try { $state = Get-ABNvState } catch {
        Add-ABPage (New-ABNoteCard 'Não foi possível ler as configurações NVIDIA' $_.Exception.Message '#FF5C7A'); Write-ABLog "NVAPI: $($_.Exception.Message)" 'ERRO'; return
    }
    $hz = [int]$Global:ABInfo.Display.Hz
    foreach ($s in $Global:ABNvSettings) {
        $card = New-ABDriverRow $s.Title $s.Desc $true
        $cb = New-Object System.Windows.Controls.ComboBox
        $cb.Style = $Global:Win.FindResource('Combo'); $cb.Width = 260
        $cur = [uint32]$state[$s.Key]; $sel = -1
        foreach ($o in $s.Options) {
            [void]$cb.Items.Add((New-ABComboItem $o[0] ([uint32]$o[1])))
            if ([uint32]$o[1] -eq $cur) { $sel = $cb.Items.Count - 1 }
        }
        if ($sel -lt 0) { [void]$cb.Items.Add((New-ABComboItem "Personalizado ($cur)" $cur)); $sel = $cb.Items.Count - 1 }
        $cb.SelectedIndex = $sel
        $rec = $s.Rec
        if ($s.Key -eq 'fps' -and $hz -ge 60) { $rec = $null; $card.FindName('Hint').Text = "Seu monitor está a $hz Hz: com G-SYNC, um bom limite é $($hz - 3)."; $card.FindName('Hint').Visibility = 'Visible' }
        if ($null -ne $rec) { Set-ABRowBadge $card ([uint32]$rec -eq $cur) }
        $cb.DataContext = @{ Key = $s.Key; Card = $card; Rec = $rec; Last = $sel }
        $cb.Add_SelectionChanged({
            $c = $this.DataContext
            if ($this.SelectedIndex -eq $c.Last) { return }
            if (-not (Test-ABPro)) { $this.SelectedIndex = $c.Last; Show-ABUpgrade 'Alterar o driver NVIDIA pelo Soapy Boost'; return }
            $val = [uint32]$this.SelectedItem.Tag
            try {
                Set-ABNvValue $c.Key $val
                $c.Last = $this.SelectedIndex
                if ($null -ne $c.Rec) { Set-ABRowBadge $c.Card ([uint32]$c.Rec -eq $val) }
                Show-ABToast "✔  NVIDIA: $([string]$this.SelectedItem.Content)" 'ok'
            } catch {
                $this.SelectedIndex = $c.Last
                Show-ABToast "Não foi possível: $($_.Exception.Message)" 'err'
            }
        })
        [void]$card.FindName('Ctl').Children.Add($cb)
        Add-ABPage $card
    }
    $act = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <WrapPanel>
    <Button x:Name="Rec" Style="{DynamicResource PrimaryButton}" Content="⚡  Aplicar o recomendado (NVIDIA)" Margin="0,0,10,8"/>
    <Button x:Name="Undo" Style="{DynamicResource GhostButton}" Content="↩  Restaurar valores originais" Margin="0,0,10,8"/>
  </WrapPanel>
</Border>
"@
    $act.FindName('Rec').Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Aplicar o recomendado no driver NVIDIA'; return }
        $list = @($Global:ABNvSettings | Where-Object { $null -ne $_.Rec })
        $txt = ($list | ForEach-Object { '•  ' + $_.Title }) -join "`n"
        if (-not (Show-ABDialog 'Aplicar configuração recomendada NVIDIA?' "Serão ajustados:`n`n$txt`n`nOs valores atuais ficam salvos para restaurar depois." 'Aplicar' 'Cancelar')) { return }
        $err = 0
        foreach ($s in $list) { try { Set-ABNvValue $s.Key ([uint32]$s.Rec) } catch { $err++; Write-ABLog "NVIDIA $($s.Key): $($_.Exception.Message)" 'ERRO' } }
        Show-ABToast $(if ($err) { "Aplicado com $err falha(s) — detalhes no log." } else { '✔  Configuração NVIDIA recomendada aplicada.' }) $(if ($err) { 'warn' } else { 'ok' })
        Show-ABPage 'driver'
    })
    $act.FindName('Undo').Add_Click({
        if (-not (Show-ABDialog 'Restaurar NVIDIA?' 'Volta cada configuração alterada pelo Soapy Boost ao valor que estava antes.' 'Restaurar' 'Cancelar')) { return }
        try { Restore-ABNvAll; Show-ABToast '↩  Configurações NVIDIA restauradas.' 'ok' } catch { Show-ABToast "Falha: $($_.Exception.Message)" 'err' }
        Show-ABPage 'driver'
    })
    Add-ABPage $act
}

function Add-ABAmdSection {
    Add-ABSection 'AMD Radeon — Gráficos globais' 'Equivalente a AMD Software: Adrenalin > Jogos > Gráficos > Global'
    if (-not (Test-Path (Get-ABAmdToolPath))) {
        Add-ABPage (New-ABNoteCard 'Componente AMD ausente' 'Esta instalação não tem o bin\SoapyAmd.exe. Atualize o Soapy Boost em «Minha conta».' '#FFB547'); return
    }
    try { $st = Get-ABAmdState } catch { Add-ABPage (New-ABNoteCard 'Não foi possível ler o driver AMD' $_.Exception.Message '#FF5C7A'); return }
    if (-not $st.ok) { Add-ABPage (New-ABNoteCard 'Driver AMD não respondeu' "$($st.err). Instale ou atualize o AMD Software: Adrenalin Edition em amd.com/pt/support." '#FFB547'); return }
    $Global:ABAmdLast = $st
    Add-ABPage (New-ABNoteCard "Placa: $($st.gpu)" $(if ($st.sam.sup) { "Smart Access Memory: $(if ($st.sam.on) { 'ATIVO ✔' } else { 'desligado — veja a aba BIOS para ativar o Resizable BAR' })" } else { 'Smart Access Memory: não suportado nesta combinação de placa/CPU.' }) '#FF4D4D')

    foreach ($s in $Global:ABAmdSettings) {
        $node = $st.($s.Key)
        if (-not $node -or -not $node.sup) { continue }
        $card = New-ABDriverRow $s.Title $s.Desc $true
        $ctl = $card.FindName('Ctl')
        if ($s.Kind -eq 'bool') {
            $sw = New-Object System.Windows.Controls.CheckBox
            $sw.Style = $Global:Win.FindResource('Switch'); $sw.IsChecked = [bool]$node.on
            $sw.DataContext = @{ Key = $s.Key; Card = $card; Rec = $s.Rec }
            if ($null -ne $s.Rec) { Set-ABRowBadge $card ([int][bool]$node.on -eq $s.Rec) }
            $sw.Add_Click({
                $c = $this.DataContext; $want = [bool]$this.IsChecked
                if (-not (Test-ABPro)) { $this.IsChecked = -not $want; Show-ABUpgrade 'Alterar o driver AMD pelo Soapy Boost'; return }
                try {
                    Set-ABAmdValue $c.Key ([int]$want) $Global:ABAmdLast
                    if ($null -ne $c.Rec) { Set-ABRowBadge $c.Card ([int]$want -eq $c.Rec) }
                    Show-ABToast "✔  AMD: $(if ($want) { 'ligado' } else { 'desligado' })." 'ok'
                    if ($c.Key -in 'antilag', 'chill') { Show-ABPage 'driver' }   # um desliga o outro
                } catch { $this.IsChecked = -not $want; Show-ABToast "Não foi possível: $($_.Exception.Message)" 'err' }
            })
            [void]$ctl.Children.Add($sw)
            if ($s.Key -eq 'ris' -and $node.on) { [void]$ctl.Children.Add((New-ABAmdSlider 'sharp' 'Nitidez' $node.sharp $node.min $node.max)) }
            if ($s.Key -eq 'frtc' -and $node.on) { [void]$ctl.Children.Add((New-ABAmdSlider 'fps' 'FPS máximo' $node.fps $node.min $node.max)) }
        } else {
            $cb = New-Object System.Windows.Controls.ComboBox
            $cb.Style = $Global:Win.FindResource('Combo'); $cb.Width = 280
            foreach ($o in $s.Options) { [void]$cb.Items.Add((New-ABComboItem $o[0] ([int]$o[1]))) }
            $cb.SelectedIndex = [int]$node.mode
            if ($null -ne $s.Rec) { Set-ABRowBadge $card ([int]$node.mode -eq $s.Rec) }
            $cb.DataContext = @{ Key = $s.Key; Card = $card; Rec = $s.Rec; Last = [int]$node.mode }
            $cb.Add_SelectionChanged({
                $c = $this.DataContext
                if ($this.SelectedIndex -eq $c.Last) { return }
                if (-not (Test-ABPro)) { $this.SelectedIndex = $c.Last; Show-ABUpgrade 'Alterar o driver AMD pelo Soapy Boost'; return }
                try {
                    Set-ABAmdValue $c.Key ([int]$this.SelectedItem.Tag) $Global:ABAmdLast
                    $c.Last = $this.SelectedIndex
                    if ($null -ne $c.Rec) { Set-ABRowBadge $c.Card ($this.SelectedIndex -eq $c.Rec) }
                    Show-ABToast "✔  AMD: $([string]$this.SelectedItem.Content)" 'ok'
                } catch { $this.SelectedIndex = $c.Last; Show-ABToast "Não foi possível: $($_.Exception.Message)" 'err' }
            })
            [void]$ctl.Children.Add($cb)
        }
        Add-ABPage $card
    }

    $act = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <WrapPanel>
    <Button x:Name="Rec" Style="{DynamicResource PrimaryButton}" Content="⚡  Aplicar o recomendado (AMD)" Margin="0,0,10,8"/>
    <Button x:Name="Sh" Style="{DynamicResource GhostButton}" Content="Limpar cache de shaders do driver" Margin="0,0,10,8"/>
    <Button x:Name="Undo" Style="{DynamicResource GhostButton}" Content="↩  Restaurar valores originais" Margin="0,0,10,8"/>
  </WrapPanel>
</Border>
"@
    $act.FindName('Rec').Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Aplicar o recomendado no driver AMD'; return }
        $st = $Global:ABAmdLast
        $list = @($Global:ABAmdSettings | Where-Object { $null -ne $_.Rec -and $st.($_.Key).sup })
        if (-not (Show-ABDialog 'Aplicar configuração recomendada AMD?' ("Serão ajustados:`n`n" + (($list | ForEach-Object { '•  ' + $_.Title }) -join "`n") + "`n`nOs valores atuais ficam salvos para restaurar depois.") 'Aplicar' 'Cancelar')) { return }
        $err = 0
        foreach ($s in $list) { try { Set-ABAmdValue $s.Key ([int]$s.Rec) $st } catch { $err++ } }
        Show-ABToast $(if ($err) { "Aplicado com $err falha(s)." } else { '✔  Configuração AMD recomendada aplicada.' }) $(if ($err) { 'warn' } else { 'ok' })
        Show-ABPage 'driver'
    })
    $act.FindName('Sh').Add_Click({
        if (-not (Test-ABPro)) { Show-ABUpgrade 'Limpar cache de shaders AMD'; return }
        if (-not (Show-ABDialog 'Limpar cache de shaders?' 'Resolve travadas e gráficos estranhos depois de atualizar o driver. Na primeira partida de cada jogo os shaders serão recompilados (pode travar um pouco no começo).' 'Limpar' 'Cancelar')) { return }
        $r = Invoke-ABAmdTool @('resetshader')
        Show-ABToast $(if ($r.Code -eq 0) { '✔  Cache de shaders AMD limpo.' } else { "Não foi possível: $($r.Out)" }) $(if ($r.Code -eq 0) { 'ok' } else { 'err' })
    })
    $act.FindName('Undo').Add_Click({
        if (-not (Show-ABDialog 'Restaurar AMD?' 'Volta cada configuração alterada pelo Soapy Boost ao valor que estava antes.' 'Restaurar' 'Cancelar')) { return }
        try { Restore-ABAmdAll; Show-ABToast '↩  Configurações AMD restauradas.' 'ok' } catch { Show-ABToast "Falha: $($_.Exception.Message)" 'err' }
        Show-ABPage 'driver'
    })
    Add-ABPage $act
}

function New-ABAmdSlider([string]$Key, [string]$Label, $Val, $Min, $Max) {
    $sp = New-ABElement @"
<StackPanel Margin="0,10,0,0" Width="220">
  <TextBlock x:Name="L" Style="{DynamicResource Muted}"/>
  <Slider x:Name="S" IsSnapToTickEnabled="True" TickFrequency="1"/>
</StackPanel>
"@
    $sl = $sp.FindName('S'); $lb = $sp.FindName('L')
    $sl.Minimum = [double]$Min; $sl.Maximum = [double]$Max; $sl.Value = [double]$Val
    $lb.Text = "${Label}: $Val"
    $sl.DataContext = @{ Key = $Key; Label = $lb; Name = $Label; Orig = [int]$Val }
    $sl.Add_ValueChanged({ $this.DataContext.Label.Text = "$($this.DataContext.Name): $([int]$this.Value)" })
    $sl.Add_PreviewMouseLeftButtonUp({
        $c = $this.DataContext; $v = [int]$this.Value
        if ($v -eq $c.Orig) { return }
        if (-not (Test-ABPro)) { $this.Value = $c.Orig; Show-ABUpgrade 'Alterar o driver AMD pelo Soapy Boost'; return }
        try { Set-ABAmdValue $c.Key $v $Global:ABAmdLast; $c.Orig = $v; Show-ABToast "✔  $($c.Name): $v" 'ok' }
        catch { $this.Value = $c.Orig; Show-ABToast "Não foi possível: $($_.Exception.Message)" 'err' }
    })
    return $sp
}

# ---------------------------------------------------------------------
#  Página: BIOS
# ---------------------------------------------------------------------
function Build-ABBiosPage {
    if (-not $Global:ABBiosReport) { $Global:ABBiosReport = Get-ABBiosReport }
    $r = $Global:ABBiosReport
    $v = $r.Vendor

    $head = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#448B5CF6" Padding="24,20">
  <StackPanel>
    <TextBlock Text="SUA PLACA-MÃE" Style="{DynamicResource Muted}" FontWeight="SemiBold"/>
    <TextBlock Text="$(X $(if ($r.Board) { $r.Board } else { $r.System }))" FontSize="22" FontWeight="Bold" Foreground="#E8ECF5" Margin="0,4,0,2" TextWrapping="Wrap"/>
    <TextBlock Text="$(X ("BIOS $($r.BIOS)" + $(if ($r.BIOSDate) { ' · ' + ([datetime]$r.BIOSDate).ToString('dd/MM/yyyy') } else { '' }) + ' · ' + $(if ($r.Firmware -eq 2) { 'UEFI' } elseif ($r.Firmware -eq 1) { 'Legado (CSM)' } else { 'modo desconhecido' })))" Style="{DynamicResource Body}"/>
    <TextBlock Text="$(X "Guia: $($v.Name)  ·  Tecla para entrar na BIOS: $($v.Key)")" Style="{DynamicResource Body}" Foreground="#22D3EE" Margin="0,10,0,0" TextWrapping="Wrap"/>
    <TextBlock Text="$(X $v.Advanced)" Style="{DynamicResource Muted}" Margin="0,4,0,0" TextWrapping="Wrap"/>
    <WrapPanel Margin="0,16,0,0">
      <Button x:Name="Go" Style="{DynamicResource PrimaryButton}" Content="⏻  Reiniciar direto na BIOS" Margin="0,0,10,8"/>
      <Button x:Name="Re" Style="{DynamicResource GhostButton}" Content="Analisar de novo" Margin="0,0,10,8"/>
      $(if ($v.Support) { '<Button x:Name="Sup" Style="{DynamicResource GhostButton}" Content="Suporte / BIOS mais nova" Margin="0,0,10,8"/>' })
    </WrapPanel>
  </StackPanel>
</Border>
"@
    $head.FindName('Go').IsEnabled = ($r.Firmware -eq 2)
    if ($r.Firmware -ne 2) { $head.FindName('Go').ToolTip = 'Disponível apenas com Windows em modo UEFI. Use a tecla indicada ao ligar o PC.' }
    $head.FindName('Go').Add_Click({
        $k = $Global:ABBiosReport.Vendor.Save
        if (-not (Show-ABDialog 'Reiniciar na BIOS agora?' "Salve o que estiver aberto. O PC reinicia em 5 segundos e abre direto a tela da BIOS/UEFI.`n`nPara salvar as mudanças na BIOS: $k`nSe algo der errado (o PC não ligar ou reiniciar em loop), entre de novo na BIOS e use «Load Optimized Defaults» / «Load Defaults» (geralmente F5 ou F9)." 'Reiniciar agora' 'Cancelar')) { return }
        if (-not (Restart-ABToBios)) { Show-ABToast 'O Windows não aceitou reiniciar na BIOS. Use a tecla indicada ao ligar o PC.' 'err' }
    })
    $head.FindName('Re').Add_Click({ $Global:ABBiosReport = $null; Show-ABPage 'bios' })
    $sup = $head.FindName('Sup')
    if ($sup) { $sup.Add_Click({ Start-Process $Global:ABBiosReport.Vendor.Support }) }
    Add-ABPage $head

    if ($r.Oem) {
        Add-ABPage (New-ABNoteCard 'PC de marca ou notebook' 'Nesses equipamentos a BIOS costuma ser simplificada: XMP, Resizable BAR e ajustes de CPU normalmente não aparecem. Os ganhos reais vêm de: manter a BIOS atualizada pelo app do fabricante, usar o modo Desempenho/Turbo do app do fabricante (Armoury Crate, Lenovo Vantage, OMEN Gaming Hub, Alienware Command Center, NitroSense/PredatorSense) e, se houver, ativar o "MUX / GPU dedicada apenas" — que tira a GPU integrada do caminho e dá de 5% a 15% de FPS.' '#FFB547')
    }

    Add-ABSection 'Diagnóstico da BIOS' 'O que o Soapy Boost encontrou neste PC e como corrigir'
    $order = @{ warn = 0; info = 1; ok = 2 }
    foreach ($c in @($r.Checks | Sort-Object { $order[$_.Status] })) {
        $col = $(switch ($c.Status) { 'ok' { '#3DDC97' } 'warn' { '#FFB547' } default { '#6AA8FF' } })
        $ico = $(switch ($c.Status) { 'ok' { '✔' } 'warn' { '⚠' } default { 'ℹ' } })
        $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#44$($col.Substring(1))">
  <StackPanel>
    <WrapPanel>
      <TextBlock Text="$ico" Foreground="$col" FontSize="16" Margin="0,0,10,0" VerticalAlignment="Center"/>
      <TextBlock Text="$(X $c.Title)" Style="{DynamicResource CardTitle}" VerticalAlignment="Center"/>
    </WrapPanel>
    <TextBlock Text="$(X $c.Detail)" Style="{DynamicResource Body}" TextWrapping="Wrap" Margin="0,8,0,0"/>
    <StackPanel x:Name="Steps" Margin="0,8,0,0"/>
  </StackPanel>
</Border>
"@
        $steps = @($c.Steps | Where-Object { $_ })
        if ($steps.Count) {
            $sp = $card.FindName('Steps')
            $all = @("Ao ligar o PC, aperte $($v.Key) repetidamente (ou use o botão «Reiniciar direto na BIOS»).") + $steps + @("Salve e saia: $($v.Save)")
            $n = 1
            foreach ($t in $all) {
                $tb = New-Object System.Windows.Controls.TextBlock
                $tb.Text = "$n.  $t"; $tb.TextWrapping = 'Wrap'; $tb.Margin = '0,3,0,3'; $tb.FontSize = 13
                $tb.Foreground = B '#C9D1E3'
                [void]$sp.Children.Add($tb); $n++
            }
        }
        Add-ABPage $card
    }

    Add-ABPage (New-ABNoteCard 'Por que não mudamos a BIOS automaticamente?' 'As opções da BIOS ficam num chip da placa-mãe e cada fabricante usa menus e códigos próprios. Programas que "mexem na BIOS pelo Windows" usam ferramentas restritas dos fabricantes e podem deixar o PC sem ligar. Por segurança, o Soapy Boost detecta o que falta, mostra o caminho exato para a sua placa e reinicia direto na BIOS para você.' '#6AA8FF')
}
