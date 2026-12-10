# =====================================================================
#  Soapy Boost — Interface: perfis por jogo, antes da partida, saúde,
#  teste de rede e imagem do benchmark para compartilhar
# =====================================================================

function New-ABStatusCard([string]$Status, [string]$Title, [string]$Text) {
    $col = $(switch ($Status) { 'ok' { '#3DDC97' } 'warn' { '#FFB547' } 'bad' { '#FF5C7A' } default { '#6AA8FF' } })
    $ico = $(switch ($Status) { 'ok' { '✔' } 'warn' { '⚠' } 'bad' { '✖' } default { 'ℹ' } })
    return New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#44$($col.Substring(1))">
  <StackPanel>
    <WrapPanel>
      <TextBlock Text="$ico" Foreground="$col" FontSize="16" Margin="0,0,10,0" VerticalAlignment="Center"/>
      <TextBlock Text="$(X $Title)" Style="{DynamicResource CardTitle}" VerticalAlignment="Center" TextWrapping="Wrap"/>
    </WrapPanel>
    <TextBlock Text="$(X $Text)" Style="{DynamicResource Body}" TextWrapping="Wrap" Margin="0,8,0,0"/>
    <WrapPanel x:Name="Act" Margin="0,10,0,0"/>
  </StackPanel>
</Border>
"@
}

function Add-ABButton($panel, [string]$Text, [scriptblock]$OnClick, $Tag = $null, [switch]$Primary) {
    $b = New-Object System.Windows.Controls.Button
    $b.Style = $Global:Win.FindResource($(if ($Primary) { 'PrimaryButton' } else { 'GhostButton' }))
    $b.Content = $Text; $b.Margin = '0,0,10,6'; $b.Tag = $Tag
    $b.Add_Click($OnClick)
    [void]$panel.Children.Add($b)
    return $b
}

# ---------------------------------------------------------------------
#  Página: Perfis por jogo
# ---------------------------------------------------------------------
function Build-ABGameProfilesPage {
    Add-ABPage (New-ABStatusCard 'info' 'Ajustes DENTRO do jogo' 'As otimizações do Windows reduzem input lag e engasgos, mas o FPS médio depende principalmente das configurações gráficas do jogo, do processador e da memória. Aqui o Soapy Boost aplica (ou mostra) os ajustes competitivos de cada jogo. Nos jogos que guardam as configurações na nuvem, o guia mostra exatamente o que mudar.')
    $hz = 0; if ($Global:ABInfo) { $hz = [int]$Global:ABInfo.Display.Hz }
    foreach ($g in $Global:ABGameGuides) {
        $st = Get-ABGameGuideStatus $g.Id
        $badge = $(if ($g.Auto -and $st.Applied) { "<Border CornerRadius='6' Padding='8,2' Margin='10,0,0,0' Background='#223DDC97' BorderBrush='#553DDC97' BorderThickness='1'><TextBlock Text='PERFIL APLICADO' FontSize='10.5' FontWeight='SemiBold' Foreground='#3DDC97'/></Border>" } elseif ($g.Auto -and -not $st.Found) { "<Border CornerRadius='6' Padding='8,2' Margin='10,0,0,0' Background='#22FFFFFF' BorderThickness='0'><TextBlock Text='NÃO ENCONTRADO' FontSize='10.5' Foreground='#7E879C'/></Border>" } elseif ($g.Auto) { "<Border CornerRadius='6' Padding='8,2' Margin='10,0,0,0' Background='#2222D3EE' BorderBrush='#5522D3EE' BorderThickness='1'><TextBlock Text='AUTOMÁTICO' FontSize='10.5' FontWeight='SemiBold' Foreground='#22D3EE'/></Border>" } else { "<Border CornerRadius='6' Padding='8,2' Margin='10,0,0,0' Background='#226AA8FF' BorderBrush='#556AA8FF' BorderThickness='1'><TextBlock Text='GUIA' FontSize='10.5' FontWeight='SemiBold' Foreground='#6AA8FF'/></Border>" })
        $steps = ''; $n = 1
        foreach ($s in $g.Steps) { $steps += "<TextBlock Text='$(X "$n.  $s")' Style='{DynamicResource Body}' TextWrapping='Wrap' Margin='0,3,0,3'/>"; $n++ }
        $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="#44$($g.Color.Substring(1))">
  <StackPanel>
    <WrapPanel>
      <Border Width="6" Height="22" CornerRadius="3" Background="$($g.Color)" Margin="0,0,10,0" VerticalAlignment="Center"/>
      <TextBlock Text="$(X $g.Name)" Style="{DynamicResource CardTitle}" FontSize="17" VerticalAlignment="Center"/>
      $badge
    </WrapPanel>
    <TextBlock Text="$(X $g.Why)" Style="{DynamicResource Body}" TextWrapping="Wrap" Margin="0,10,0,6"/>
    <Expander Header="Ver o passo a passo" Foreground="#C9D1E3" Margin="0,4,0,0"><StackPanel Margin="0,8,0,0">$steps</StackPanel></Expander>
    <WrapPanel x:Name="Act" Margin="0,12,0,0"/>
  </StackPanel>
</Border>
"@
        $act = $card.FindName('Act')
        if ($g.Auto -and $st.Found) {
            [void](Add-ABButton $act '⚡  Aplicar perfil competitivo' {
                $id = [string]$this.Tag
                if (-not (Test-ABPro)) { Show-ABUpgrade 'Perfis competitivos por jogo'; return }
                $txt = $(if ($id -eq 'cs2') { "Ajusta o arquivo de vídeo do CS2 (V-Sync desligado, Reflex ligado, tela cheia, FSR/oclusão/partículas/shader no mínimo — sombras e texturas ficam como estão) e coloca «fps_max 0» no autoexec.`n`nFeche o CS2 antes. O arquivo original é salvo e pode ser restaurado." } else { "Ativa o Modo Desempenho, desliga V-Sync e desfoque, limita o FPS ao Hz do monitor e baixa sombras, efeitos, pós-processamento e vegetação.`n`nFeche o Fortnite antes. O arquivo original é salvo e pode ser restaurado." })
                if (-not (Show-ABDialog 'Aplicar perfil competitivo?' $txt 'Aplicar' 'Cancelar')) { return }
                try {
                    $hz = 0; if ($Global:ABInfo) { $hz = [int]$Global:ABInfo.Display.Hz }
                    $ch = $(if ($id -eq 'cs2') { Set-ABCs2Profile } else { Set-ABFortniteProfile $hz })
                    if (@($ch).Count) { Show-ABDialog 'Perfil aplicado ✔' ("Alterações:`n`n" + ((@($ch) | ForEach-Object { '•  ' + $_ }) -join "`n") + "`n`nAbra o jogo e confira. Para voltar, use «Restaurar original».") 'OK' $null | Out-Null }
                    else { Show-ABToast 'O jogo já estava com esses valores — nada para mudar.' 'ok' }
                } catch { Show-ABToast $_.Exception.Message 'err' }
                Show-ABPage 'gameprofiles'
            } $g.Id -Primary)
            if ($st.Applied) {
                [void](Add-ABButton $act '↩  Restaurar original' {
                    $id = [string]$this.Tag
                    $n = Restore-ABGameFiles $id
                    Show-ABToast "↩  $n arquivo(s) do jogo restaurado(s)." 'ok'
                    Show-ABPage 'gameprofiles'
                } $g.Id)
            }
        }
        if ($g.Id -eq 'cs2') {
            [void](Add-ABButton $act 'Copiar opção de inicialização' { [System.Windows.Clipboard]::SetText('+fps_max 0'); Show-ABToast 'Copiado: +fps_max 0 — cole em Steam › CS2 › Propriedades › Opções de inicialização.' 'ok' })
            [void](Add-ABButton $act 'Conferir a BIOS (XMP)' { Select-ABNav 'bios' })
        }
        Add-ABPage $card
    }
}

# ---------------------------------------------------------------------
#  Página: Antes da partida
# ---------------------------------------------------------------------
function Build-ABFocusPage {
    $active = Test-ABFocusActive
    $head = New-ABStatusCard $(if ($active) { 'ok' } else { 'info' }) $(if ($active) { 'Modo partida ATIVO' } else { 'Feche tudo o que pesa antes de jogar' }) $(if ($active) { 'Os programas escolhidos foram fechados. Quando terminar de jogar, clique em «Encerrar» (ou Ctrl+Alt+G) e eles reabrem.' } else { 'Navegadores, apps de nuvem e programas de fundo usam CPU, RAM e disco no meio da partida e causam engasgos. Escolha abaixo o que fechar e use o botão ou o atalho Ctrl+Alt+G — funciona até com o jogo aberto. Também fica no ícone do Soapy Boost perto do relógio.' })
    $act = $head.FindName('Act')
    [void](Add-ABButton $act $(if ($active) { '↩  Encerrar e reabrir programas' } else { '🎮  Ativar modo partida agora' }) { Invoke-ABFocusToggle } $null -Primary)
    Add-ABPage $head

    try { Add-ABAntiCheatSection } catch { Write-ABLog "Verificador de anti-cheat: $($_.Exception.Message)" 'WARN' }

    Add-ABSection 'O que fechar' 'Marcados = fecham no modo partida (sua escolha fica salva)'
    $sel = Get-ABFocusSelection
    $run = @{}; foreach ($r in @(Get-ABFocusRunning)) { $run[$r.P] = $r }
    $wrap = New-ABElement "<Border Style='{DynamicResource Card}'><UniformGrid Columns='2' x:Name='G'/></Border>"
    $grid = $wrap.FindName('G')
    foreach ($a in $Global:ABFocusApps) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Style = $Global:Win.FindResource('Check')
        $extra = $(if ($run.ContainsKey($a.P)) { "  —  aberto, $($run[$a.P].MB) MB" } else { '' })
        $cb.Content = "$($a.N)$extra"; $cb.Tag = $a.P; $cb.Margin = '0,5,12,5'
        $cb.IsChecked = ($sel -contains $a.P)
        if ($run.ContainsKey($a.P)) { $cb.FontWeight = 'SemiBold' }
        $cb.Add_Click({
            $cur = [System.Collections.ArrayList]@(Get-ABFocusSelection)
            if ($this.IsChecked) { if (-not $cur.Contains([string]$this.Tag)) { [void]$cur.Add([string]$this.Tag) } } else { $cur.Remove([string]$this.Tag) }
            Set-ABFocusSelection @($cur)
        })
        [void]$grid.Children.Add($cb)
    }
    Add-ABPage $wrap
    Add-ABPage (New-ABStatusCard 'info' 'Dica' 'Discord, Spotify e launchers vêm desmarcados porque muita gente usa durante o jogo. No plano Pro, o modo partida também libera a memória RAM em espera.')
}

# ---------------------------------------------------------------------
#  Página: Saúde do PC
# ---------------------------------------------------------------------
function Build-ABHealthPage {
    Add-ABSection 'Drivers' 'Drivers antigos são causa comum de engasgos e travamentos em jogos novos'
    foreach ($d in @(Get-ABDriverReport)) {
        $c = New-ABStatusCard $d.Status $d.Title $d.Text
        if ($d.Link) { [void](Add-ABButton $c.FindName('Act') 'Baixar driver oficial' { Start-Process ([string]$this.Tag) } $d.Link) }
        Add-ABPage $c
    }

    Add-ABSection 'Discos' 'Saúde informada pelo próprio SSD/HD (SMART)'
    $disks = @(Get-ABDiskHealth)
    if (-not $disks.Count) { Add-ABPage (New-ABStatusCard 'info' 'Não foi possível ler os discos' 'O Windows não informou dados de saúde dos discos neste PC.') }
    foreach ($d in $disks) {
        $parts = @("$($d.Type) · $($d.SizeGB) GB")
        if ($null -ne $d.Wear) { $parts += "desgaste $($d.Wear)%" }
        if ($null -ne $d.Temp -and $d.Temp -gt 0) { $parts += "$($d.Temp) °C agora" + $(if ($d.TempMax) { " (máx. $($d.TempMax) °C)" } else { '' }) }
        if ($null -ne $d.Hours -and $d.Hours -gt 0) { $parts += "$([math]::Round($d.Hours / 24)) dias ligado" }
        Add-ABPage (New-ABStatusCard $d.Status $d.Name (($parts -join '  ·  ') + "`n" + $d.Text))
    }

    Add-ABSection 'Temperatura nos últimos dias' 'Gravada enquanto o Soapy Boost está aberto (máximas do dia)'
    $h = Get-ABTempHistory
    $days = @($h.Keys | Sort-Object | Select-Object -Last 14)
    if (-not $days.Count) {
        Add-ABPage (New-ABStatusCard 'info' 'Ainda sem histórico' 'O Soapy Boost grava a temperatura a cada 2 minutos enquanto está aberto. Volte aqui depois de jogar com o app aberto (ou minimizado).')
    } else {
        $rows = ''
        foreach ($k in $days) {
            $d = $h[$k]
            $cpu = $(if ($null -ne $d.CpuMax) { "$($d.CpuMax) °C" } else { '—' })
            $gpu = $(if ($null -ne $d.GpuMax) { "$($d.GpuMax) °C" } else { '—' })
            $cc = $(if ($null -ne $d.CpuMax -and [double]$d.CpuMax -ge 90) { '#FF5C7A' } elseif ($null -ne $d.CpuMax -and [double]$d.CpuMax -ge 80) { '#FFB547' } else { '#E8ECF5' })
            $gc = $(if ($null -ne $d.GpuMax -and [double]$d.GpuMax -ge 85) { '#FF5C7A' } elseif ($null -ne $d.GpuMax -and [double]$d.GpuMax -ge 78) { '#FFB547' } else { '#E8ECF5' })
            $rows += "<Grid Margin='0,3'><Grid.ColumnDefinitions><ColumnDefinition Width='130'/><ColumnDefinition Width='130'/><ColumnDefinition Width='130'/></Grid.ColumnDefinitions><TextBlock Text='$(([datetime]$k).ToString('ddd dd/MM'))' Foreground='#C9D1E3'/><TextBlock Grid.Column='1' Text='$cpu' Foreground='$cc' FontWeight='SemiBold'/><TextBlock Grid.Column='2' Text='$gpu' Foreground='$gc' FontWeight='SemiBold'/></Grid>"
        }
        Add-ABPage (New-ABElement "<Border Style='{DynamicResource Card}'><StackPanel><Grid Margin='0,0,0,6'><Grid.ColumnDefinitions><ColumnDefinition Width='130'/><ColumnDefinition Width='130'/><ColumnDefinition Width='130'/></Grid.ColumnDefinitions><TextBlock Text='Dia' Foreground='#7E879C'/><TextBlock Grid.Column='1' Text='CPU (máx.)' Foreground='#7E879C'/><TextBlock Grid.Column='2' Text='GPU (máx.)' Foreground='#7E879C'/></Grid>$rows<TextBlock Style='{DynamicResource Muted}' TextWrapping='Wrap' Margin='0,10,0,0' Text='Referência: CPU até 85 °C e GPU até 80 °C em jogo é normal. Se as máximas subirem semana após semana, é sinal de poeira ou pasta térmica ressecada.'/></StackPanel></Border>")
    }

    Add-ABSection 'Manutenção automática' 'Uma vez por semana, sem você precisar lembrar'
    $on = Test-ABMaintInstalled
    $last = Get-ABState 'MAINT_LAST'
    $c = New-ABStatusCard $(if ($on) { 'ok' } else { 'info' }) $(if ($on) { 'Manutenção semanal ativa' } else { 'Manutenção semanal desligada' }) ("Todo domingo ao meio-dia (ou na próxima vez que o PC ligar) o Soapy Boost limpa temporários, relatórios de erro e cache de entrega do Windows, e faz TRIM nos SSDs. Sem janelas e sem apagar nada pessoal." + $(if ($last) { "`nÚltima execução: $(([datetime]$last).ToString('dd/MM/yyyy HH:mm'))." } else { '' }))
    [void](Add-ABButton $c.FindName('Act') $(if ($on) { 'Desligar' } else { 'Ativar manutenção semanal' }) {
        if (Test-ABMaintInstalled) { Uninstall-ABMaintenance; Show-ABToast 'Manutenção semanal desligada.' 'ok' }
        else {
            if (-not (Test-ABPro)) { Show-ABUpgrade 'Manutenção automática semanal'; return }
            try { Install-ABMaintenance; Show-ABToast '✔  Manutenção semanal ativada (domingo, 12h).' 'ok' } catch { Show-ABToast "Falha: $($_.Exception.Message)" 'err' }
        }
        Show-ABPage 'health'
    } $null -Primary:(-not $on))
    Add-ABPage $c
}

# ---------------------------------------------------------------------
#  Seção na aba Rede: teste de conexão e DNS
# ---------------------------------------------------------------------
function Add-ABNetTestSection {
    Add-ABSection 'Teste de conexão para jogos' 'Latência, variação (jitter), perda e DNS mais rápido para a sua rede'
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Style="{DynamicResource Body}" TextWrapping="Wrap" Text="Mede a sua conexão até São Paulo e até redes de referência, e compara o seu DNS com Cloudflare, Google, Quad9 e OpenDNS. Leva uns 30 segundos."/>
    <WrapPanel Margin="0,12,0,0"><Button x:Name="Go" Style="{DynamicResource PrimaryButton}" Content="📶  Testar minha conexão" Margin="0,0,10,6"/></WrapPanel>
    <StackPanel x:Name="Out" Margin="0,8,0,0"/>
  </StackPanel>
</Border>
"@
    $Global:ABNetOut = $card.FindName('Out')
    $card.FindName('Go').Add_Click({
        $this.IsEnabled = $false; $Global:ABNetBtn = $this
        $Global:ABNetOut.Children.Clear()
        [void]$Global:ABNetOut.Children.Add((New-ABElement "<TextBlock Style='{DynamicResource Muted}' Text='Testando… pode continuar usando o app.'/>"))
        Start-ABJob 'Testando a conexão…' { Invoke-ABNetTest } $null {
            param($res, $err, $ctx)
            try { $Global:ABNetBtn.IsEnabled = $true } catch {}
            $r = Get-ABLast $res
            if (-not $r) { Show-ABToast "O teste falhou: $err" 'err'; return }
            $Global:ABNetLast = $r
            Show-ABNetResult $r
        }
    })
    Add-ABPage $card
    if ($Global:ABNetLast) { Show-ABNetResult $Global:ABNetLast }
}

function Show-ABNetResult($r) {
    $o = $Global:ABNetOut
    if (-not $o) { return }
    $o.Children.Clear()
    $x = "<Grid Margin='0,0,0,6'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='90'/><ColumnDefinition Width='90'/><ColumnDefinition Width='70'/></Grid.ColumnDefinitions><TextBlock Text='Destino' Foreground='#7E879C'/><TextBlock Grid.Column='1' Text='Latência' Foreground='#7E879C' HorizontalAlignment='Right'/><TextBlock Grid.Column='2' Text='Jitter' Foreground='#7E879C' HorizontalAlignment='Right'/><TextBlock Grid.Column='3' Text='Perda' Foreground='#7E879C' HorizontalAlignment='Right'/></Grid>"
    foreach ($t in @($r.Targets)) {
        $lat = $(if ($t.Ok) { "$($t.Avg) ms" } else { 'falhou' })
        $jc = $(if ($t.Ok -and $t.Jitter -ge 8) { '#FFB547' } else { '#E8ECF5' })
        $lc = $(if ($t.Loss -gt 0) { '#FF5C7A' } else { '#3DDC97' })
        $x += "<Grid Margin='0,3' ToolTip='$(X $t.Note)'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='90'/><ColumnDefinition Width='90'/><ColumnDefinition Width='70'/></Grid.ColumnDefinitions><TextBlock Text='$(X $t.Name)' Foreground='#E8ECF5'/><TextBlock Grid.Column='1' Text='$lat' Foreground='White' FontWeight='SemiBold' HorizontalAlignment='Right'/><TextBlock Grid.Column='2' Text='$(if ($t.Ok) { "$($t.Jitter) ms" } else { '—' })' Foreground='$jc' HorizontalAlignment='Right'/><TextBlock Grid.Column='3' Text='$($t.Loss)%' Foreground='$lc' HorizontalAlignment='Right'/></Grid>"
    }
    [void]$o.Children.Add((New-ABElement "<StackPanel>$x</StackPanel>"))

    $d = "<TextBlock Text='DNS — tempo de resposta (menor é melhor)' Style='{DynamicResource CardTitle}' FontSize='14' Margin='0,16,0,6'/>"
    [void]$o.Children.Add((New-ABElement $d))
    $best = @($r.Dns | Where-Object { $null -ne $_.Ms } | Sort-Object Ms)[0]
    foreach ($s in @($r.Dns)) {
        $ms = $(if ($null -ne $s.Ms) { "$($s.Ms) ms" } else { 'sem resposta' })
        $isBest = ($best -and $s.Ip -eq $best.Ip)
        $row = New-ABElement "<Grid Margin='0,3'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='110'/><ColumnDefinition Width='Auto'/></Grid.ColumnDefinitions><TextBlock Text='$(X "$($s.Name)  ($($s.Ip))")' Foreground='$(if ($s.Current) { '#22D3EE' } else { '#E8ECF5' })' VerticalAlignment='Center'/><TextBlock Grid.Column='1' Text='$ms' Foreground='$(if ($isBest) { '#3DDC97' } else { 'White' })' FontWeight='SemiBold' HorizontalAlignment='Right' VerticalAlignment='Center' Margin='0,0,12,0'/><Button x:Name='U' Grid.Column='2' Style='{DynamicResource GhostButton}' Content='Usar este' Padding='10,4' Visibility='Collapsed'/></Grid>"
        if (-not $s.Current -and $null -ne $s.Ms) {
            $u = $row.FindName('U'); $u.Visibility = 'Visible'; $u.Tag = $s
            $u.Add_Click({
                $s = $this.Tag
                if (-not (Show-ABDialog "Usar o DNS $($s.Name)?" "O DNS da sua rede será trocado para $($s.Ip) / $($s.Ip2). O original fica salvo: para voltar, use «Restaurar DNS original» aqui ou desligue «DNS rápido» na lista de otimizações.`n`nObs.: DNS acelera login, matchmaking e downloads; não muda o ping dentro da partida." 'Trocar' 'Cancelar')) { return }
                try { Set-ABDnsServers $s.Ip $s.Ip2; Show-ABToast "✔  DNS trocado para $($s.Name)." 'ok' } catch { Show-ABToast "Falha: $($_.Exception.Message)" 'err' }
            })
        }
        [void]$o.Children.Add($row)
    }
    if (@($Global:ABState.Keys | Where-Object { $_ -like 'DNS|*' }).Count) {
        $rb = New-ABElement "<WrapPanel Margin='0,10,0,0'><Button x:Name='R' Style='{DynamicResource GhostButton}' Content='↩  Restaurar DNS original'/></WrapPanel>"
        $rb.FindName('R').Add_Click({ try { Restore-ABDnsServers; Show-ABToast '↩  DNS original restaurado.' 'ok' } catch { Show-ABToast "Falha: $($_.Exception.Message)" 'err' } })
        [void]$o.Children.Add($rb)
    }
    $v = @(Get-ABNetVerdict $r)
    if ($v.Count) {
        $vt = ($v | ForEach-Object { "•  $_" }) -join "`n"
        [void]$o.Children.Add((New-ABElement "<Border Margin='0,14,0,0' Padding='14,12' CornerRadius='10' Background='#0F22D3EE' BorderBrush='#3322D3EE' BorderThickness='1'><StackPanel><TextBlock Text='Diagnóstico' Foreground='#22D3EE' FontWeight='SemiBold'/><TextBlock Text='$(X $vt)' Style='{DynamicResource Body}' TextWrapping='Wrap' Margin='0,6,0,0'/></StackPanel></Border>"))
    }
}

# ---------------------------------------------------------------------
#  Imagem do benchmark para compartilhar (1200×630, formato de post)
# ---------------------------------------------------------------------
function Export-ABBenchCard($A, $B) {
    $fmt = { param($v, $f) if ($null -eq $v) { '—' } else { $f -f [double]$v } }
    $pct = { param($a, $b, $hi) if ($null -eq $a -or $null -eq $b -or [double]$a -eq 0) { return @('', '#9AA3B8') }; $p = 100 * ([double]$b - [double]$a) / [math]::Abs([double]$a); $good = $(if ($hi) { $p -gt 0 } else { $p -lt 0 }); @(('{0}{1:N0}%' -f $(if ($p -ge 0) { '+' } else { '' }), $p), $(if ([math]::Abs($p) -lt 1.5) { '#9AA3B8' } elseif ($good) { '#3DDC97' } else { '#FF5C7A' })) }
    $rows = @(@('FPS médio', 'AvgFps', $true, '{0:N0}'), @('1% low', 'Low1', $true, '{0:N0}'), @('Engasgos / min', 'StuttersPerMin', $false, '{0:N1}'), @('Latência estimada', 'Latency', $false, '{0:N1} ms'))
    $rx = ''
    foreach ($r in $rows) {
        $va = $A.($r[1]); $vb = $B.($r[1]); $d = & $pct $va $vb $r[2]
        $rx += "<Grid Margin='0,10'><Grid.ColumnDefinitions><ColumnDefinition Width='300'/><ColumnDefinition Width='200'/><ColumnDefinition Width='200'/><ColumnDefinition Width='*'/></Grid.ColumnDefinitions><TextBlock Text='$(X $r[0])' FontSize='30' Foreground='#C9D1E3'/><TextBlock Grid.Column='1' Text='$(& $fmt $va $r[3])' FontSize='30' Foreground='#B9A7F5' HorizontalAlignment='Right'/><TextBlock Grid.Column='2' Text='$(& $fmt $vb $r[3])' FontSize='30' FontWeight='Bold' Foreground='White' HorizontalAlignment='Right'/><TextBlock Grid.Column='3' Text='$($d[0])' FontSize='30' FontWeight='Bold' Foreground='$($d[1])' HorizontalAlignment='Right'/></Grid>"
    }
    $hd = & $pct $A.Low1 $B.Low1 $true
    $hf = & $pct $A.AvgFps $B.AvgFps $true
    $hero = $(if ($hd[0] -and $hd[1] -eq '#3DDC97') { "$($hd[0]) no 1% low" } elseif ($hf[0] -and $hf[1] -eq '#3DDC97') { "$($hf[0]) de FPS" } else { 'Meu PC medido de verdade' })
    $logo = Join-Path $Global:AB_Root 'assets\logo.png'
    $xaml = @"
<Border Width="1200" Height="630" Padding="64,52">
  <Border.Background>
    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
      <GradientStop Color="#1B0F3D" Offset="0"/><GradientStop Color="#0B0A1A" Offset="0.55"/><GradientStop Color="#062A36" Offset="1"/>
    </LinearGradientBrush>
  </Border.Background>
  <Grid>
    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
    <StackPanel Orientation="Horizontal">
      <Image x:Name="Logo" Width="56" Height="56" Margin="0,0,16,0"/>
      <StackPanel VerticalAlignment="Center">
        <TextBlock Text="SOAPY BOOST" FontSize="26" FontWeight="Black" Foreground="White"/>
        <TextBlock Text="$(X $B.Game)" FontSize="20" Foreground="#9AA3B8"/>
      </StackPanel>
    </StackPanel>
    <TextBlock Grid.Row="1" Text="$(X $hero)" FontSize="64" FontWeight="Black" Foreground="#3DDC97" Margin="0,26,0,10"/>
    <StackPanel Grid.Row="2" VerticalAlignment="Center">
      <Grid Margin="0,0,0,4"><Grid.ColumnDefinitions><ColumnDefinition Width="300"/><ColumnDefinition Width="200"/><ColumnDefinition Width="200"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <TextBlock Grid.Column="1" Text="ANTES" FontSize="20" FontWeight="Bold" Foreground="#A78BFA" HorizontalAlignment="Right"/>
        <TextBlock Grid.Column="2" Text="DEPOIS" FontSize="20" FontWeight="Bold" Foreground="#22D3EE" HorizontalAlignment="Right"/>
      </Grid>
      $rx
    </StackPanel>
    <TextBlock Grid.Row="3" Text="Medido com o benchmark do Soapy Boost  ·  $(([uri]$Global:AB_Config.SiteUrl).Host)" FontSize="18" Foreground="#7E879C"/>
  </Grid>
</Border>
"@
    $el = New-ABElement $xaml
    if (Test-Path $logo) {
        $bi = New-Object System.Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.UriSource = New-Object Uri($logo); $bi.CacheOption = 'OnLoad'; $bi.EndInit()
        $el.FindName('Logo').Source = $bi
    }
    $el.Measure((New-Object System.Windows.Size(1200, 630)))
    $el.Arrange((New-Object System.Windows.Rect(0, 0, 1200, 630)))
    $el.UpdateLayout()
    $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(1200, 630, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($el)
    $dir = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Soapy Boost'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $safe = ([string]$B.Game -replace '[\\/:*?"<>|]', '').Trim()
    $file = Join-Path $dir ("benchmark-{0}-{1:yyyyMMdd-HHmm}.png" -f $safe, (Get-Date))
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $fs = [IO.File]::Create($file); try { $enc.Save($fs) } finally { $fs.Close() }
    try { [System.Windows.Clipboard]::SetImage($rtb) } catch {}
    return $file
}

function Add-ABShareButton($out, $A, $B) {
    $w = New-ABElement "<WrapPanel Margin='0,16,0,0'><Button x:Name='S' Style='{DynamicResource PrimaryButton}' Content='📸  Gerar imagem para compartilhar'/></WrapPanel>"
    $btn = $w.FindName('S'); $btn.Tag = @($A, $B)
    $btn.Add_Click({
        try {
            $f = Export-ABBenchCard $this.Tag[0] $this.Tag[1]
            Show-ABToast '✔  Imagem salva em Imagens › Soapy Boost e copiada — é só colar (Ctrl+V) no Discord, WhatsApp ou redes.' 'ok'
            Start-Process explorer.exe "/select,`"$f`""
        } catch { Show-ABToast "Não foi possível gerar a imagem: $($_.Exception.Message)" 'err' }
    })
    [void]$out.Children.Add($w)
}
