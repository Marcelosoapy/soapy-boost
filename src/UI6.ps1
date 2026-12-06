# =====================================================================
#  Soapy Boost — Interface: Verificação (prova no Windows) e opções de segundo plano
# =====================================================================

# Abre o Editor do Registro direto na chave
function Open-ABRegedit([string]$Path) {
    $full = $Path -replace '^HKLM\\', 'HKEY_LOCAL_MACHINE\' -replace '^HKCU\\', 'HKEY_CURRENT_USER\' -replace '^HKCR\\', 'HKEY_CLASSES_ROOT\' -replace '^HKU\\', 'HKEY_USERS\'
    $rootName = $(switch -Wildcard ((Get-UICulture).Name) { 'pt*' { 'Computador' } 'es*' { 'Equipo' } default { 'Computer' } })
    Write-ABRegRaw 'HKCU\Software\Microsoft\Windows\CurrentVersion\Applets\Regedit' 'LastKey' 'String' ("$rootName\" + $full)
    Get-Process regedit -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Process regedit.exe
}

function Get-ABVerifyReport {
    $rows = @()
    foreach ($k in @($Global:ABState.Keys | Where-Object { $_ -like 'APPLIED|*' } | Sort-Object)) {
        $t = Get-ABTweak $k.Substring(8)
        if (-not $t -or $t.Kind -ne 'Toggle') { continue }
        $ev = @(Get-ABTweakEvidence $t)
        $rows += [pscustomobject]@{ Tweak = $t; Active = (Test-ABTweak $t); Evidence = $ev; Since = [string](Get-ABState $k) }
    }
    return $rows
}

function Build-ABVerifyPage {
    $rep = @(Get-ABVerifyReport)
    $okN = @($rep | Where-Object { $_.Active }).Count
    $bad = @($rep | Where-Object { -not $_.Active })
    $head = New-ABStatusCard $(if (-not $rep.Count) { 'info' } elseif ($bad.Count) { 'warn' } else { 'ok' }) $(if (-not $rep.Count) { 'Nenhuma otimização aplicada ainda' } elseif ($bad.Count) { "$($bad.Count) otimização(ões) foram desfeitas pelo Windows" } else { "$okN otimização(ões) confirmadas no Windows agora" }) 'Esta página lê o Windows de verdade — registro, serviços e plano de energia — e mostra o valor que está gravado AGORA ao lado do valor que o Soapy Boost aplicou. Nada aqui vem da interface. Clique em «Abrir no Editor do Registro» para conferir com os próprios olhos.'
    $act = $head.FindName('Act')
    [void](Add-ABButton $act '🔍  Verificar de novo' { Show-ABPage 'verify' } $null -Primary)
    if ($bad.Count) {
        [void](Add-ABButton $act "↻  Reaplicar as $($bad.Count) desfeitas" {
            $n = 0; foreach ($t in @(Get-ABDriftedTweaks)) { if ((Invoke-ABTweak $t).Ok) { $n++ } }
            Show-ABToast "✔  $n otimização(ões) reaplicada(s) e confirmada(s)." 'ok'; Show-ABPage 'verify'
        })
    }
    [void](Add-ABButton $act 'Exportar relatório (.txt)' {
        $lines = @("Soapy Boost $(Get-ABAppVersion) — verificação no Windows — $(Get-Date -Format 'dd/MM/yyyy HH:mm')", "PC: $env:COMPUTERNAME", '')
        foreach ($r in @(Get-ABVerifyReport)) {
            $lines += "[$(if ($r.Active) { 'CONFIRMADO' } else { 'DESFEITO PELO WINDOWS' })] $($r.Tweak.Title)"
            foreach ($e in $r.Evidence) { $lines += "    $($e.Where): esperado $($e.Expected) | no Windows: $($e.Actual)" }
            $lines += ''
        }
        $f = Join-Path ([Environment]::GetFolderPath('Desktop')) ("Soapy Boost - verificação {0:yyyy-MM-dd HHmm}.txt" -f (Get-Date))
        Set-Content -Path $f -Value $lines -Encoding UTF8
        Show-ABToast '✔  Relatório salvo na Área de Trabalho.' 'ok'
        Start-Process notepad.exe "`"$f`""
    })
    [void](Add-ABButton $act 'Teste desta versão no GitHub' { Start-Process ("https://github.com/{0}/releases/download/v{1}/validation-report.md" -f $Global:AB_Config.Repo, (Get-ABAppVersion)) })
    Add-ABPage $head

    foreach ($r in ($rep | Sort-Object Active)) {
        $t = $r.Tweak
        $lines = ''
        foreach ($e in $r.Evidence) {
            $c = $(if ($e.Ok -eq $true) { '#3DDC97' } elseif ($e.Ok -eq $false) { '#FF5C7A' } else { '#9AA3B8' })
            $lines += "<Grid Margin='0,3'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='150'/><ColumnDefinition Width='150'/></Grid.ColumnDefinitions><TextBlock Text='$(X $e.Where)' Foreground='#C9D1E3' FontFamily='Consolas' FontSize='11.5' TextWrapping='Wrap' Margin='0,0,10,0'/><TextBlock Grid.Column='1' Text='$(X "aplicado: $($e.Expected)")' Foreground='#9AA3B8' FontSize='12'/><TextBlock Grid.Column='2' Text='$(X "no Windows: $($e.Actual)")' Foreground='$c' FontWeight='SemiBold' FontSize='12'/></Grid>"
        }
        $since = ''; try { $since = ([datetime]$r.Since).ToString('dd/MM HH:mm') } catch {}
        $card = New-ABElement @"
<Border Style="{DynamicResource Card}" BorderBrush="$(if ($r.Active) { '#443DDC97' } else { '#66FF5C7A' })">
  <StackPanel>
    <WrapPanel>
      <TextBlock Text="$(if ($r.Active) { '✔' } else { '✖' })" Foreground="$(if ($r.Active) { '#3DDC97' } else { '#FF5C7A' })" FontSize="16" Margin="0,0,10,0" VerticalAlignment="Center"/>
      <TextBlock Text="$(X $t.Title)" Style="{DynamicResource CardTitle}" VerticalAlignment="Center"/>
      <TextBlock Text="$(X $(if ($r.Active) { "  ·  confirmado no Windows (aplicado em $since)" } else { '  ·  o Windows voltou ao padrão' }))" Style="{DynamicResource Muted}" VerticalAlignment="Center"/>
    </WrapPanel>
    <StackPanel Margin="0,10,0,0">$lines</StackPanel>
    <WrapPanel x:Name="Act" Margin="0,10,0,0"/>
  </StackPanel>
</Border>
"@
        $a = $card.FindName('Act')
        $reg = @($r.Evidence | Where-Object { $_.Path })[0]
        if ($reg) { [void](Add-ABButton $a 'Abrir no Editor do Registro' { Open-ABRegedit ([string]$this.Tag) } $reg.Path) }
        if (-not $r.Active) { [void](Add-ABButton $a '↻  Reaplicar' { $res = Invoke-ABTweak (Get-ABTweak ([string]$this.Tag)); Show-ABToast $(if ($res.Ok) { '✔  Reaplicado e confirmado.' } else { $res.Error }) $(if ($res.Ok) { 'ok' } else { 'err' }); Show-ABPage 'verify' } $t.Id -Primary) }
        Add-ABPage $card
    }

    Add-ABPage (New-ABStatusCard 'info' 'Como saber se fez diferença no jogo?' 'Confirmar que o Windows mudou é o primeiro passo; o segundo é medir. Use a aba Benchmark: rode o mesmo trecho do jogo antes e depois (2 a 3 vezes cada) e compare. Espere ganhos principalmente no 1% low, nos engasgos e na latência — o FPS médio muda pouco quando o PC já estava bem configurado, e muda mais com XMP/EXPO, driver e gráficos do jogo (abas BIOS, Painel do driver e Perfis por jogo).')
}

# Cartão de opções em «Minha conta»
function Add-ABBackgroundSettings {
    $card = New-ABElement @"
<Border Style="{DynamicResource Card}">
  <StackPanel>
    <TextBlock Text="Segundo plano" Style="{DynamicResource CardTitle}" Margin="0,0,0,8"/>
    <CheckBox x:Name="A" Style="{DynamicResource Check}" Content="Iniciar com o Windows (abre escondido perto do relógio, sem pedir permissão)" Margin="0,4"/>
    <CheckBox x:Name="T" Style="{DynamicResource Check}" Content="Ao fechar a janela, continuar rodando perto do relógio" Margin="0,4"/>
    <CheckBox x:Name="R" Style="{DynamicResource Check}" Content="Reaplicar sozinho quando o Windows desfizer uma otimização (Pro)" Margin="0,4"/>
    <TextBlock Style="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,8,0,0" Text="Em segundo plano o Soapy Boost confere suas otimizações a cada 30 minutos, procura atualizações, grava a temperatura e deixa o atalho Ctrl+Alt+G (modo partida) funcionando. Usa pouca CPU e cerca de 150 a 250 MB de RAM."/>
  </StackPanel>
</Border>
"@
    $a = $card.FindName('A'); $t = $card.FindName('T'); $r = $card.FindName('R')
    $a.IsChecked = (Test-ABAutostart); $t.IsChecked = [bool](Get-ABPref 'MinToTray' $true); $r.IsChecked = [bool](Get-ABPref 'AutoReapply' $true)
    $a.Add_Click({
        try { if ($this.IsChecked) { Install-ABAutostart; Show-ABToast '✔  O Soapy Boost vai abrir junto com o Windows.' 'ok' } else { Uninstall-ABAutostart; Show-ABToast 'Início com o Windows desligado.' 'ok' } }
        catch { $this.IsChecked = -not $this.IsChecked; Show-ABToast "Falha: $($_.Exception.Message)" 'err' }
    })
    $t.Add_Click({ Set-ABPref 'MinToTray' ([bool]$this.IsChecked) })
    $r.Add_Click({
        if ($this.IsChecked -and -not (Test-ABPro)) { $this.IsChecked = $false; Show-ABUpgrade 'Reaplicar otimizações automaticamente'; return }
        Set-ABPref 'AutoReapply' ([bool]$this.IsChecked)
    })
    Add-ABPage $card
}
