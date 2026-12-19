# =====================================================================
#  Soapy Boost — Catálogo de otimizações
#
#  Level : Recomendado | Situacional | Risco
#  Kind  : Toggle (liga/desliga) | Tool (ferramenta) | Info (guia)
#  Reg   : P = caminho · N = nome · T = tipo · V = valor · D = padrão do Windows (sem D = apagar)
#  Svc   : N = serviço · S = Automatic/Manual/Disabled · D = padrão
#  Pwr   : Sub/S = alias do powercfg · Ac/Dc = valores (na tomada / bateria)
#  Check : scriptblock que recebe o hardware e devolve um aviso para ESTE PC
#          (começando com ⛔ = não recomendado aqui · ✔ = bom aqui)
# =====================================================================

$Global:ABCategories = @(
    @{ Id = 'dash'; Title = 'Painel'; Glyph = [string][char]0xE80F
       Sub = 'Seu hardware, uso em tempo real e gargalos detectados neste PC' }
    @{ Id = 'verify'; Title = 'Verificação'; Glyph = [string][char]0xE73E
       Sub = 'Prova, lida do Windows, de que cada otimização está ativa'
       Intro = '' }
    @{ Id = 'profiles'; Title = 'Perfis'; Glyph = [string][char]0xE734
       Sub = 'Perfis prontos, preferências e exportar/importar configuração'
       Intro = 'Perfis aplicam de uma vez um conjunto de otimizações pensado para um objetivo. Antes de aplicar você vê exatamente o que liga, o que desliga e o que é pulado no seu PC (e por quê). Tudo continua reversível item por item.' }
    @{ Id = 'games'; Title = 'Jogos'; Glyph = [string][char]0xE7FC
       Sub = 'Otimização por jogo e Sessão de jogo automática'
       Intro = 'O Soapy encontra os jogos instalados na Steam, Epic, GOG, Ubisoft, Riot e Xbox. Para cada um você liga, com um clique: prioridade alta de CPU, GPU dedicada, exclusão da pasta no Defender e a Sessão de jogo — ajustes temporários que só valem enquanto o jogo está aberto.' }
    @{ Id = 'bench'; Title = 'Benchmark'; Glyph = [string][char]0xE916
       Sub = 'Meça FPS, 1% low e engasgos antes e depois de otimizar'
       Intro = 'Otimização sem medição é chute. Como testar do jeito certo: 1) entre no jogo na mesma cena/mapa e faça um teste "Antes"; 2) aplique as otimizações e reinicie; 3) repita a MESMA cena e faça o teste "Depois". O 1% low (os quadros mais lentos) e os engasgos mostram a fluidez real — muitas otimizações melhoram mais isso do que o FPS médio. Faça 2 ou 3 testes de cada para descartar variação.' }
    @{ Id = 'monitor'; Title = 'Monitor'; Glyph = [string][char]0xE9D9
       Sub = 'Uso, clock real, temperaturas ao vivo e contador de FPS no jogo'
       Intro = 'Deixe esta página aberta numa segunda tela (ou dê Alt+Tab rápido) enquanto joga: ela mostra se a CPU está reduzindo o clock, se a GPU está quente ou ociosa e se a RAM está no limite — os três gargalos que mais derrubam FPS sem que você perceba.' }
    @{ Id = 'cpu'; Title = 'Processador'; Glyph = [string][char]0xEC4A
       Sub = 'Energia, boost, núcleos e prioridade de CPU'
       Intro = 'O processador decide quantos quadros por segundo o jogo consegue PREPARAR. Aqui ajustamos o plano de energia (para a CPU não "cochilar" entre quadros), o turbo e a forma como o Windows divide o tempo de CPU entre o jogo e o resto. Não fazemos overclock por software: GHz extras de verdade e com segurança se conseguem na BIOS — veja o guia no fim da página.' }
    @{ Id = 'gpu'; Title = 'Placa de vídeo'; Glyph = [string][char]0xE7F4
       Sub = 'Agendamento, apresentação de quadros, captura e driver'
       Intro = 'A GPU desenha os quadros. O Windows controla como ela agenda o trabalho, como a imagem chega à tela (tela cheia × janela) e se há gravação de vídeo em segundo plano. O equilíbrio entre qualidade e FPS se resolve principalmente no painel do driver e nas opções do jogo — explicamos tudo nos guias abaixo.' }
    @{ Id = 'amd'; Title = 'AMD Radeon'; Glyph = [string][char]0xE90F
       Sub = 'Saúde do driver, correções de travamentos e reinstalação limpa'
       Extra = @('gpu_wu_drivers', 'gpu_mpo', 'gpu_hags')
       Intro = 'Boa parte dos problemas com placas Radeon não é a placa: é o driver. Os campeões são o Windows trocando o driver do Adrenalin por um genérico, versões incompatíveis entre Adrenalin e driver, "driver timeout" (tela preta) por overclock/undervolt instável, MPO e economia de energia do PCIe. Esta central analisa o seu PC, mostra o que encontrou e corrige com um clique.' }
    @{ Id = 'gameprofiles'; Title = 'Perfis por jogo'; Glyph = [string][char]0xE7FC
       Sub = 'CS2, Fortnite, Valorant, LoL, Warzone e Apex no modo competitivo'
       Intro = '' }
    @{ Id = 'focus'; Title = 'Antes da partida'; Glyph = [string][char]0xE7E8
       Sub = 'Fecha o que pesa com um clique ou Ctrl+Alt+G'
       Intro = '' }
    @{ Id = 'health'; Title = 'Saúde do PC'; Glyph = [string][char]0xE95E
       Sub = 'Drivers, discos, temperatura e manutenção automática'
       Intro = '' }
    @{ Id = 'driver'; Title = 'Painel do driver'; Glyph = [string][char]0xE7F4
       Sub = 'NVIDIA e AMD Adrenalin direto no Soapy Boost'
       Intro = '' }
    @{ Id = 'bios'; Title = 'BIOS'; Glyph = [string][char]0xE770
       Sub = 'XMP/EXPO, Resizable BAR e passo a passo para a sua placa-mãe'
       Intro = '' }
    @{ Id = 'input'; Title = 'Input lag'; Glyph = [string][char]0xE962
       Sub = 'Mouse, teclado e timers do sistema'
       Intro = 'Input lag é o tempo entre o seu clique e a reação na tela. O maior fator é o FPS e a fila de quadros da GPU (use NVIDIA Reflex ou AMD Anti-Lag dentro do jogo). Aqui removemos a aceleração do mouse, atalhos que interrompem o jogo e ajustes de timer do Windows.' }
    @{ Id = 'memory'; Title = 'Memória e limpeza'; Glyph = [string][char]0xE950
       Sub = 'RAM, cache e arquivos inúteis'
       Intro = 'O Windows usa RAM "sobrando" como cache — RAM ocupada não é RAM desperdiçada. Limpar a RAM só ajuda quando ela realmente está no limite. Aqui você limpa arquivos inúteis e ajusta compressão e pré-carregamento de memória. Não limpamos a pasta Prefetch de propósito: isso só faz os programas abrirem mais devagar (mito comum de otimizadores).' }
    @{ Id = 'storage'; Title = 'Armazenamento'; Glyph = [string][char]0xEDA2
       Sub = 'SSD, HD, indexação e hibernação'
       Intro = 'SSD precisa de TRIM (nunca de desfragmentação); HD mecânico precisa de desfragmentação. Instale os jogos sempre no SSD — é o maior ganho em tempo de carregamento e em travadas por streaming de texturas.' }
    @{ Id = 'windows'; Title = 'Windows e debloat'; Glyph = [string][char]0xE713
       Sub = 'Telemetria, propaganda, serviços, apps pré-instalados e inicialização'
       Intro = 'Remove propaganda, telemetria e apps pré-instalados que rodam em segundo plano. O ganho em FPS médio é pequeno, mas diminui picos de uso de CPU e disco durante o jogo — que são justamente o que vira travada (1% low ruim).' }
    @{ Id = 'network'; Title = 'Rede'; Glyph = [string][char]0xE839
       Sub = 'Latência, DNS e tráfego em segundo plano'
       Intro = 'O ping depende principalmente da sua conexão e da distância até o servidor do jogo. Cabo de rede em vez de Wi-Fi é, de longe, o maior ganho real. Os ajustes abaixo reduzem atrasos e tráfego desnecessário do lado do Windows.' }
    @{ Id = 'security'; Title = 'Segurança e updates'; Glyph = [string][char]0xEA18
       Sub = 'Defender, Windows Update e mitigações — leia os avisos'
       Intro = 'Aqui estão os ajustes que trocam segurança por desempenho. Leia cada aviso com atenção. Prefira as opções verdes: a exclusão de pasta no Defender entrega quase todo o ganho sem deixar o PC desprotegido, e controlar o Windows Update é mais seguro do que desligá-lo.' }
    @{ Id = 'account'; Title = 'Minha conta'; Glyph = [string][char]0xE77B
       Sub = 'Plano, ativação do Pro e atualizações'
       Intro = '' }
    @{ Id = 'backup'; Title = 'Backup e restauração'; Glyph = [string][char]0xE777
       Sub = 'Desfaça qualquer alteração, a qualquer momento'
       Intro = 'Tudo que o Soapy Boost altera tem o valor original salvo antes em backup. Você pode desfazer item por item (desligando o botão no card) ou tudo de uma vez aqui. Recomendamos criar um ponto de restauração antes de aplicar ajustes de risco.' }
)

$Global:AB_IFEO = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
$Global:AB_MM   = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'

# =====================================================================
#  PROCESSADOR
# =====================================================================
# A compressão de memória é controlada pelo serviço SysMain: se ele estiver desligado
# (por exemplo pela otimização "Desativar SysMain"), liga por um instante, ajusta e devolve.
function Invoke-ABWithSysMain([scriptblock]$Do) {
    $svc = Get-Service -Name SysMain -ErrorAction SilentlyContinue
    if (-not $svc) { & $Do; return }
    $p = 'HKLM\SYSTEM\CurrentControlSet\Services\SysMain'
    $start = Get-ABReg $p 'Start'
    $wasDisabled = ($start -and [int]$start.Value -eq 4)
    $wasRunning = ($svc.Status -eq 'Running')
    try {
        if ($wasDisabled) { Write-ABRegRaw $p 'Start' 'DWord' 3 }
        if (-not $wasRunning) {
            try { Start-Service -Name SysMain -ErrorAction Stop }
            catch { throw 'Não se aplica a este PC: o serviço SysMain, que controla a compressão de memória, não inicia nesta edição do Windows.' }
        }
        & $Do
    } finally {
        if (-not $wasRunning) { Stop-Service -Name SysMain -Force -ErrorAction SilentlyContinue }
        if ($wasDisabled) { Write-ABRegRaw $p 'Start' 'DWord' 4 }
    }
}

Add-ABTweak @{
    Id = 'cpu_power_plan'; Cat = 'cpu'; Level = 'Recomendado'
    Title = 'Plano de energia "Desempenho Máximo"'
    Desc = 'Cria e ativa uma cópia do plano oculto "Desempenho Máximo" (Ultimate Performance). A CPU deixa de entrar em estados de economia profundos entre um quadro e outro.'
    Gain = 'Clocks estáveis e menos micro-stutter causado por troca de estados de energia.'
    Warn = 'Mais consumo e temperatura em repouso.'
    Laptop = 'Use apenas na tomada. Em notebooks com Modern Standby, ativamos o modo "Melhor desempenho" do Windows.'
    Apply = {
        if (-not (Get-ABState 'PWR_PREV')) {
            $cur = (powercfg /getactivescheme) | Out-String
            Set-ABState 'PWR_PREV' ([regex]::Match($cur, $Global:AB_GuidRx).Value)
        }
        $g = Get-ABState 'PWR_AURORA'
        if (-not $g -or -not (((powercfg /list) | Out-String) -match $g)) {
            $g = $null
            foreach ($src in 'e9a42b02-d5df-448d-aa00-03f14749eb61', '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') {
                $out = (powercfg -duplicatescheme $src 2>&1) | Out-String
                $m = [regex]::Match($out, $Global:AB_GuidRx)
                if ($m.Success -and $m.Value -ne $src) { $g = $m.Value; break }
            }
            if ($g) {
                powercfg -changename $g 'Soapy Boost' 'Desempenho maximo (Soapy Boost)' | Out-Null
                Set-ABState 'PWR_AURORA' $g
            }
        }
        if ($g) { powercfg -setactive $g | Out-Null }
        else { powercfg /overlaysetactive OVERLAY_SCHEME_MAX 2>$null | Out-Null; Set-ABState 'PWR_OVERLAY' 1 }
    }
    Revert = {
        if (Get-ABState 'PWR_OVERLAY') { powercfg /overlaysetactive OVERLAY_SCHEME_NONE 2>$null | Out-Null; Remove-ABState 'PWR_OVERLAY' }
        $prev = Get-ABState 'PWR_PREV'; $g = Get-ABState 'PWR_AURORA'
        if (-not $prev -or $prev -eq $g -or $prev -match 'e9a42b02-d5df-448d-aa00-03f14749eb61|8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') { $prev = '381b4222-f694-41f0-9685-ff5bb260df2e' }
        powercfg -setactive $prev | Out-Null
        if ($g) { powercfg -delete $g 2>$null | Out-Null; Remove-ABState 'PWR_AURORA' }
        Remove-ABState 'PWR_PREV'
    }
    Test = {
        if (Get-ABState 'PWR_OVERLAY') { return $true }
        $cur = (powercfg /getactivescheme) | Out-String
        $g = Get-ABState 'PWR_AURORA'
        if ($g -and $cur -match $g) { return $true }
        return ($cur -match 'e9a42b02-d5df-448d-aa00-03f14749eb61|8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c')
    }
}

Add-ABTweak @{
    Id = 'cpu_boost'; Cat = 'cpu'; Level = 'Recomendado'
    Title = 'Turbo Boost agressivo + preferência por desempenho (EPP)'
    Desc = 'Coloca o boost do processador em "Agressivo" e a preferência de energia (EPP) em 0 = desempenho máximo, quando na tomada. A CPU sobe mais rápido para o clock de turbo e se mantém nele sob carga.'
    Gain = 'Resposta mais rápida em picos de carga (melhora o 1% low).'
    Warn = 'Mais calor e ventoinha mais alta. Com cooler fraco a CPU atinge o limite térmico e baixa o clock sozinha — gargalo térmico.'
    Laptop = 'Só afeta o modo na tomada; na bateria nada muda.'
    Pwr = @(
        @{ Sub = 'SUB_PROCESSOR'; S = 'PERFBOOSTMODE'; Ac = 2; Dc = $null }
        @{ Sub = 'SUB_PROCESSOR'; S = 'PERFEPP'; Ac = 0; Dc = $null }
    )
}

Add-ABTweak @{
    Id = 'cpu_priority'; Cat = 'cpu'; Level = 'Recomendado'
    Title = 'Prioridade de CPU para o programa em primeiro plano'
    Desc = 'Ajusta o Win32PrioritySeparation para 0x26 (38): fatias de tempo curtas e variáveis, com reforço de 3x para a janela ativa — o seu jogo.'
    Gain = 'O jogo ganha a CPU mais vezes que os processos de fundo; frametime mais regular.'
    Warn = 'Programas em segundo plano (render, compilação) ficam um pouco mais lentos enquanto você joga.'
    Reg = @( @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl'; N = 'Win32PrioritySeparation'; V = 0x26; D = 2 } )
}

Add-ABTweak @{
    Id = 'cpu_mmcss'; Cat = 'cpu'; Level = 'Recomendado'; Reboot = $true
    Title = 'Agendador multimídia (MMCSS) priorizando jogos'
    Desc = 'Reduz a reserva de CPU para tarefas de fundo de 20% para 10% e eleva as prioridades de CPU, GPU e disco do perfil "Games" do MMCSS, usado por jogos e pela Game Bar.'
    Gain = 'Menos interrupções de tarefas de fundo durante o jogo.'
    Warn = 'Efeito só em jogos que se registram no MMCSS; nos demais é neutro.'
    Reg = @(
        @{ P = $Global:AB_MM; N = 'SystemResponsiveness'; V = 10; D = 20 }
        @{ P = "$($Global:AB_MM)\Tasks\Games"; N = 'GPU Priority'; V = 8; D = 8 }
        @{ P = "$($Global:AB_MM)\Tasks\Games"; N = 'Priority'; V = 6; D = 2 }
        @{ P = "$($Global:AB_MM)\Tasks\Games"; N = 'Scheduling Category'; T = 'String'; V = 'High'; D = 'Medium' }
        @{ P = "$($Global:AB_MM)\Tasks\Games"; N = 'SFIO Priority'; T = 'String'; V = 'High'; D = 'Normal' }
    )
}

Add-ABTweak @{
    Id = 'cpu_parking'; Cat = 'cpu'; Level = 'Situacional'
    Title = 'Desativar Core Parking'
    Desc = 'Mantém todos os núcleos acordados (mínimo de núcleos ativos = 100%).'
    Gain = 'Elimina a demora de "acordar" núcleos em picos de carga — ajuda em CPUs mais antigas.'
    Warn = 'Em CPUs Intel híbridas (12ª geração+ / Core Ultra) e Ryzen X3D, o Windows e o driver de chipset usam o parking para mandar o jogo aos núcleos certos. Desativar pode PIORAR o FPS nesses processadores. Mais consumo em repouso.'
    Laptop = 'Aumenta o consumo da bateria em repouso.'
    Pwr = @( @{ Sub = 'SUB_PROCESSOR'; S = 'CPMINCORES'; Ac = 100; Dc = $null } )
    Check = { param($i) if ($i.CPU.Hybrid -or $i.CPU.X3D) { "⛔ Seu processador ($($i.CPU.Name)) depende do parking para direcionar os jogos. Não recomendado aqui." } }
}

Add-ABTweak @{
    Id = 'cpu_minstate'; Cat = 'cpu'; Level = 'Situacional'
    Title = 'Estado mínimo do processador em 100%'
    Desc = 'Impede a CPU de baixar o clock em qualquer momento quando na tomada.'
    Gain = 'Zero tempo de subida de clock — útil em jogos competitivos com carga muito variável.'
    Warn = 'A CPU fica sempre no máximo: muito mais calor e ruído. Em sistemas com refrigeração fraca o resultado é thermal throttling e MENOS FPS (gargalo térmico).'
    Pwr = @( @{ Sub = 'SUB_PROCESSOR'; S = 'PROCTHROTTLEMIN'; Ac = 100; Dc = $null } )
    Check = { param($i) if ($i.Power.Laptop) { '⛔ Notebook: alto risco de superaquecimento e queda de FPS. Não recomendado aqui.' } }
}

Add-ABTweak @{
    Id = 'cpu_throttling'; Cat = 'cpu'; Level = 'Situacional'; Reboot = $true
    Title = 'Desativar Power Throttling (EcoQoS)'
    Desc = 'O Windows coloca processos de fundo em modo econômico. Desativar impede que launchers, Discord e OBS sejam rebaixados enquanto você joga ou faz stream.'
    Gain = 'Gravação/stream e apps de fundo estáveis enquanto o jogo roda.'
    Warn = 'Processos de fundo passam a consumir mais energia.'
    Laptop = 'Reduz a autonomia da bateria.'
    Reg = @( @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling'; N = 'PowerThrottlingOff'; V = 1 } )
}

Add-ABTweak @{
    Id = 'cpu_tool_prio'; Cat = 'cpu'; Kind = 'Tool'; Level = 'Situacional'
    Title = 'Prioridade alta automática para um jogo'
    Desc = 'Sempre que o executável abrir, o Windows já define a prioridade de CPU como "Alta" (via Image File Execution Options). Digite o nome do .exe do jogo — ex.: cs2.exe, FortniteClient-Win64-Shipping.exe.'
    Gain = 'O jogo vence a disputa de CPU contra programas de fundo.'
    Warn = 'Nunca usamos "Tempo real" (trava o PC). Alguns anti-cheats redefinem a prioridade — nesse caso simplesmente não tem efeito.'
}

Add-ABTweak @{
    Id = 'cpu_info_oc'; Cat = 'cpu'; Kind = 'Info'
    Title = 'Quer mais GHz de verdade? Faça pela BIOS'
    Body = @'
Overclock por software dentro do Windows é instável e alguns anti-cheats bloqueiam. O caminho seguro:

•  AMD Ryzen: ative PBO (Precision Boost Overdrive) e ajuste o Curve Optimizer negativo (−10 a −20 por núcleo, testando estabilidade). Ganha clock e reduz temperatura ao mesmo tempo.
•  Intel K/KF: aumente os limites de potência (PL1/PL2) até onde o cooler aguenta. Em 13ª/14ª geração mantenha a BIOS atualizada e o perfil "Intel Default Settings" para evitar degradação.
•  Notebooks: undervolt (quando o fabricante permite) costuma dar MAIS FPS sustentado, porque o chip esquenta menos e não reduz o clock.
•  Sempre: XMP/EXPO ligado, pasta térmica em dia, filtros sem poeira. Temperatura alta = clock baixo.
•  Monitore com HWiNFO64 ou o overlay do driver: CPU acima de ~95 °C ou GPU acima de ~85 °C durante o jogo indica gargalo térmico.
'@
}

# =====================================================================
#  PLACA DE VÍDEO
# =====================================================================
Add-ABTweak @{
    Id = 'gpu_hags'; Cat = 'gpu'; Level = 'Recomendado'; Reboot = $true
    Title = 'Agendamento de GPU acelerado por hardware (HAGS)'
    Desc = 'A própria GPU passa a gerenciar sua fila de trabalho, em vez da CPU.'
    Gain = 'Menos uso de CPU e latência um pouco menor. Obrigatório para o DLSS Frame Generation (RTX 40/50).'
    Warn = 'Em GPUs antigas (GTX 900 ou anterior) ou drivers antigos pode causar stutter — se notar, desligue.'
    Reg = @( @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; N = 'HwSchMode'; V = 2; Off = 1 } )
    Check = {
        param($i)
        $g = @($i.GPUs | Where-Object { -not $_.Integrated }) | Select-Object -First 1
        if ($g -and $g.Name -match 'RTX (40|50)\d\d') { '✔ Sua GPU usa Frame Generation: HAGS é necessário.' }
        elseif ($g -and $g.Name -match 'GTX ([5-9]\d\d)\b') { '⛔ GPU antiga: HAGS pode causar stutter. Teste com cuidado.' }
    }
}

Add-ABTweak @{
    Id = 'gpu_gamemode'; Cat = 'gpu'; Level = 'Recomendado'
    Title = 'Modo de Jogo do Windows'
    Desc = 'Prioriza o jogo em execução e impede que o Windows Update instale drivers ou mostre avisos de reinício durante a partida.'
    Gain = 'Menos travadas causadas por tarefas de fundo; ajuda o Windows a usar os núcleos certos em CPUs híbridas/X3D.'
    Warn = 'Nenhum relevante.'
    Reg = @(
        @{ P = 'HKCU\Software\Microsoft\GameBar'; N = 'AutoGameModeEnabled'; V = 1 }
        @{ P = 'HKCU\Software\Microsoft\GameBar'; N = 'AllowAutoGameMode'; V = 1 }
    )
}

Add-ABTweak @{
    Id = 'gpu_gamedvr'; Cat = 'gpu'; Level = 'Recomendado'
    Title = 'Desativar gravação em segundo plano (Game DVR)'
    Desc = 'Desliga a captura contínua da Xbox Game Bar ("gravar o que aconteceu"), que fica codificando vídeo o tempo todo.'
    Gain = 'Libera encoder e um pouco de GPU/CPU; elimina queda de FPS em PCs mais fracos.'
    Warn = 'Você perde o "gravar os últimos 30 s" da Game Bar. Use o ShadowPlay (NVIDIA) ou o ReLive (AMD) se quiser esse recurso.'
    Reg = @(
        @{ P = 'HKCU\System\GameConfigStore'; N = 'GameDVR_Enabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR'; N = 'AppCaptureEnabled'; V = 0; D = 1 }
        @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR'; N = 'AllowGameDVR'; V = 0 }
    )
}

function Set-ABDxGlobal {
    param([string]$Key, [string]$Val, [switch]$NoBackup)
    $p = 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences'; $n = 'DirectXUserGlobalSettings'
    $cur = Get-ABReg $p $n
    $s = $(if ($cur) { [string]$cur.Value } else { '' })
    $parts = [ordered]@{}
    foreach ($kv in ($s -split ';')) { if ($kv -match '^\s*([^=]+)=(.*)$') { $parts[$matches[1]] = $matches[2] } }
    $parts[$Key] = $Val
    $new = (($parts.Keys | ForEach-Object { "$_=$($parts[$_])" }) -join ';') + ';'
    if ($NoBackup) { Write-ABRegRaw $p $n 'String' $new } else { Set-ABReg $p $n 'String' $new }
}

Add-ABTweak @{
    Id = 'gpu_windowed'; Cat = 'gpu'; Level = 'Recomendado'; MinBuild = 22000
    Title = 'Otimizações para jogos em janela (Windows 11)'
    Desc = 'Faz jogos DirectX 10/11 em janela ou "tela cheia sem bordas" usarem o modelo de apresentação flip moderno.'
    Gain = 'Latência equivalente à tela cheia exclusiva, Alt+Tab instantâneo e suporte a G-Sync/FreeSync em janela.'
    Warn = 'Raros jogos antigos com overlays muito velhos podem apresentar problemas — basta desligar.'
    Apply = { Set-ABDxGlobal 'SwapEffectUpgradeEnable' '1' }
    Revert = {
        Restore-ABReg 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' 'DirectXUserGlobalSettings' $null
        # se já vinha ligado no Windows, desliga de verdade (sem criar novo backup)
        Set-ABDxGlobal 'SwapEffectUpgradeEnable' '0' -NoBackup
    }
    Test = { $c = Get-ABReg 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' 'DirectXUserGlobalSettings'; [bool]($c -and ([string]$c.Value -match 'SwapEffectUpgradeEnable=1')) }
}

Add-ABTweak @{
    Id = 'gpu_fso'; Cat = 'gpu'; Level = 'Situacional'
    Title = 'Desativar otimizações de tela cheia (FSO) — global'
    Desc = 'Força a tela cheia exclusiva "clássica" nos jogos que a pedem, em vez da tela cheia otimizada do Windows.'
    Gain = 'Pode reduzir input lag e stutter em jogos DirectX 9/11 mais antigos.'
    Warn = 'No Windows 10/11 atual a tela cheia otimizada costuma ter a mesma latência e um Alt+Tab muito mais rápido. Teste com e sem — o resultado varia por jogo. Com este ajuste ligado, o contador de FPS do Soapy Boost (e de qualquer programa externo) não aparece nos jogos em tela cheia.'
    Reg = @(
        @{ P = 'HKCU\System\GameConfigStore'; N = 'GameDVR_FSEBehaviorMode'; V = 2; Off = 0 }
        @{ P = 'HKCU\System\GameConfigStore'; N = 'GameDVR_HonorUserFSEBehaviorMode'; V = 1 }
        @{ P = 'HKCU\System\GameConfigStore'; N = 'GameDVR_FSEBehavior'; V = 2; Off = 0 }
        @{ P = 'HKCU\System\GameConfigStore'; N = 'GameDVR_DXGIHonorFSEWindowsCompatible'; V = 1 }
    )
}

Add-ABTweak @{
    Id = 'gpu_mpo'; Cat = 'gpu'; Level = 'Situacional'; Reboot = $true
    Title = 'Desativar MPO (Multiplane Overlay)'
    Desc = 'Desliga as camadas de sobreposição do compositor (OverlayTestMode = 5). É o ajuste que a própria NVIDIA indica para problemas de MPO no Windows 11.'
    Gain = 'Corrige flicker, tela preta, travadas no Alt+Tab e stutter em alguns setups (principalmente multi-monitor).'
    Warn = 'Aplique só se você tem esses sintomas: com o MPO funcionando bem, ele reduz a latência em janela.'
    Reg = @( @{ P = 'HKLM\SOFTWARE\Microsoft\Windows\Dwm'; N = 'OverlayTestMode'; V = 5 } )
}

Add-ABTweak @{
    Id = 'gpu_wu_drivers'; Cat = 'gpu'; Level = 'Situacional'
    Title = 'Não instalar drivers pelo Windows Update'
    Desc = 'Impede o Windows Update de trocar seus drivers (inclusive o de vídeo) por versões genéricas ou mais antigas.'
    Gain = 'Você mantém o driver de vídeo que escolheu, sem trocas surpresa que derrubam FPS.'
    Warn = 'Você passa a ser responsável por atualizar drivers (vídeo, chipset, rede) pelos sites dos fabricantes.'
    Reg = @( @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'; N = 'ExcludeWUDriversInQualityUpdate'; V = 1 } )
}

function Set-ABGpuPreference([string]$Path) {
    Write-ABRegRaw 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $Path 'String' 'GpuPreference=2;'
    $l = @(Get-ABList 'GPUPREF'); if ($l -notcontains $Path) { $l += $Path }
    Set-ABState 'GPUPREF' $l
    Write-ABLog "GPU de alto desempenho definida para $Path"
}
function Clear-ABGpuPreference {
    foreach ($p in (Get-ABList 'GPUPREF')) { Remove-ABRegRaw 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $p }
    Remove-ABState 'GPUPREF'
}

Add-ABTweak @{
    Id = 'gpu_tool_pref'; Cat = 'gpu'; Kind = 'Tool'; Level = 'Recomendado'
    Title = 'Forçar GPU dedicada em um jogo (notebooks e PCs com 2 GPUs)'
    Desc = 'Escolha o .exe do jogo e o Windows sempre vai rodá-lo na GPU de alto desempenho (Configurações › Tela › Gráficos).'
    Gain = 'Evita o erro mais comum em notebooks: o jogo rodando na GPU integrada com FPS muito baixo.'
    Warn = 'Em desktops com uma só GPU não faz diferença.'
    Check = { param($i) if (@($i.GPUs).Count -gt 1) { '✔ Seu PC tem mais de uma GPU: use esta ferramenta para cada jogo.' } }
}

Add-ABTweak @{
    Id = 'gpu_info_driver'; Cat = 'gpu'; Kind = 'Info'
    Title = 'Painel do driver: as configurações que mais importam'
    Body = @'
NVIDIA — Painel de Controle NVIDIA › Gerenciar as configurações em 3D:
•  Modo de baixa latência: Ligado (Ultra só em jogos SEM Reflex; com Reflex, ative o Reflex no jogo).
•  Modo de gerenciamento de energia: Preferir desempenho máximo.
•  Tamanho do cache de sombreador: 10 GB ou Ilimitado (menos stutter de compilação).
•  Filtragem de textura – Qualidade: Alto desempenho (ganho pequeno, perda visual mínima).
•  G-SYNC ligado + V-Sync ligado no painel + limite de FPS 3 abaixo da taxa do monitor (ex.: 141 em 144 Hz) = sem tearing e com o menor input lag possível.

AMD — Adrenalin › Jogos › Gráficos:
•  Radeon Anti-Lag ligado (Anti-Lag 2 nos jogos compatíveis).
•  Radeon Chill desligado; Radeon Boost opcional (baixa a resolução em movimento rápido).
•  FreeSync ligado + limite de FPS 3 abaixo da taxa do monitor.

Intel Arc — Intel Graphics Software: Low Latency ligado e driver sempre atualizado (ganhos grandes a cada versão).
'@
}

Add-ABTweak @{
    Id = 'gpu_info_quality'; Cat = 'gpu'; Kind = 'Info'
    Title = 'FPS e qualidade ao mesmo tempo: como configurar o jogo'
    Body = @'
•  Upscaling (DLSS / FSR / XeSS) no modo "Qualidade": costuma dar de 30% a 60% mais FPS com perda visual mínima — é o melhor ajuste de qualquer jogo moderno.
•  Frame Generation dobra a fluidez visual, mas adiciona latência: use apenas com base de 60+ FPS e sempre com Reflex/Anti-Lag.
•  Custam MUITO FPS e mudam pouco a imagem: sombras no Ultra, oclusão de ambiente no máximo, nuvens/volumétricos, reflexos em tela, ray tracing.
•  Custam POUCO FPS e mudam muito a imagem: texturas altas (se houver VRAM sobrando), filtro anisotrópico 16x, qualidade de modelos.
•  Fique de olho na VRAM: se o jogo passar da memória da placa, aparecem travadas fortes. Baixe texturas um nível.
•  Limite o FPS um pouco abaixo do que o PC sustenta: frametime estável é mais fluido do que FPS alto oscilando.
'@
}

# =====================================================================
#  INPUT LAG
# =====================================================================
Add-ABTweak @{
    Id = 'in_mouse_accel'; Cat = 'input'; Level = 'Recomendado'
    Title = 'Desativar aceleração do mouse'
    Desc = 'Desliga "Aumentar precisão do ponteiro": o cursor passa a se mover exatamente na proporção do movimento da sua mão (1:1).'
    Gain = 'Mira consistente e memória muscular confiável — essencial em jogos de tiro.'
    Warn = 'Nenhum. Jogos com raw input já ignoram a aceleração; o desktop e os menus passam a ficar consistentes com o jogo.'
    Reg = @(
        @{ P = 'HKCU\Control Panel\Mouse'; N = 'MouseSpeed'; T = 'String'; V = '0'; D = '1' }
        @{ P = 'HKCU\Control Panel\Mouse'; N = 'MouseThreshold1'; T = 'String'; V = '0'; D = '6' }
        @{ P = 'HKCU\Control Panel\Mouse'; N = 'MouseThreshold2'; T = 'String'; V = '0'; D = '10' }
    )
    Apply = { [void][ABNative]::SetMouseAccel(0, 0, 0) }
    Revert = { [void][ABNative]::SetMouseAccel(6, 10, 1) }
}

Add-ABTweak @{
    Id = 'in_sticky'; Cat = 'input'; Level = 'Recomendado'
    Title = 'Desativar atalhos de Teclas de Aderência / Filtro / Mouse'
    Desc = 'Remove o pop-up que aparece ao apertar Shift 5 vezes ou segurar Shift — e que tira você do jogo. Também desliga o atalho das Teclas para Mouse (Alt esquerdo + Shift esquerdo + Num Lock).'
    Gain = 'Fim das interrupções no meio da partida.'
    Warn = 'Os recursos de acessibilidade continuam disponíveis em Configurações, só o atalho é desligado.'
    Reg = @(
        @{ P = 'HKCU\Control Panel\Accessibility\StickyKeys'; N = 'Flags'; T = 'String'; V = '506'; D = '510' }
        @{ P = 'HKCU\Control Panel\Accessibility\ToggleKeys'; N = 'Flags'; T = 'String'; V = '58'; D = '62' }
        @{ P = 'HKCU\Control Panel\Accessibility\Keyboard Response'; N = 'Flags'; T = 'String'; V = '122'; D = '126' }
        @{ P = 'HKCU\Control Panel\Accessibility\MouseKeys'; N = 'Flags'; T = 'String'; V = '58'; D = '62' }
    )
}

Add-ABTweak @{
    Id = 'in_hpet'; Cat = 'input'; Level = 'Recomendado'; Reboot = $true
    Title = 'Não forçar o HPET como relógio do sistema'
    Desc = 'Otimizadores antigos forçam o HPET (bcdedit useplatformclock), o que torna a leitura do timer mais lenta e pode derrubar o FPS. Garantimos que o Windows use o relógio mais rápido (TSC), como é o padrão.'
    Gain = 'Remove um ajuste ruim se ele tiver sido aplicado no seu PC.'
    Warn = 'Nenhum — este é o comportamento padrão do Windows.'
    Test = { -not ((Get-ABBcd) -match 'useplatformclock') }
    Apply = {
        if ((Get-ABBcd) -match 'useplatformclock') { Set-ABState 'BCD_PLATFORMCLOCK' 1 }
        bcdedit /deletevalue useplatformclock 2>$null | Out-Null
    }
    Revert = { if (Get-ABState 'BCD_PLATFORMCLOCK') { bcdedit /set useplatformclock true | Out-Null; Remove-ABState 'BCD_PLATFORMCLOCK' } }
}

Add-ABTweak @{
    Id = 'in_dyntick'; Cat = 'input'; Level = 'Situacional'; Reboot = $true
    Title = 'Desativar Dynamic Tick'
    Desc = 'Desliga o modo "tickless" do kernel: o timer do sistema dispara em intervalo fixo em vez de ser adiado para economizar energia.'
    Gain = 'Pode deixar o frametime mais consistente em alguns PCs.'
    Warn = 'Ganho variável (às vezes nenhum) e mais consumo em repouso. Teste com um medidor de frametime.'
    Laptop = 'Aumenta o consumo da bateria em repouso.'
    Test = { $m = [regex]::Match((Get-ABBcd), 'disabledynamictick\s+(\S+)'); [bool]($m.Success -and $m.Groups[1].Value -notmatch '^(No|N[aã]o|Off|False)$') }
    Apply = { bcdedit /set disabledynamictick yes | Out-Null }
    Revert = { bcdedit /deletevalue disabledynamictick 2>$null | Out-Null }
}

Add-ABTweak @{
    Id = 'in_platformtick'; Cat = 'input'; Level = 'Situacional'; Reboot = $true
    Title = 'Usar o relógio da placa-mãe para o tick do sistema (useplatformtick)'
    Desc = 'Faz o Windows gerar o tick do timer a partir do relógio da plataforma, em vez do relógio do processador. Costuma aparecer em guias junto com o «Desativar Dynamic Tick».'
    Gain = 'Em alguns PCs o timer fica mais estável (0,5 ms exatos) e o frametime mais uniforme.'
    Warn = 'Resultado varia muito: em Windows recentes há relatos de latência de DPC maior e FPS menor. A Microsoft documenta esse parâmetro como de depuração. Meça com o benchmark antes e depois e desfaça se piorar.'
    Test = { [regex]::IsMatch((Get-ABBcd), 'useplatformtick\s+(Yes|Sim|On|True)', 'IgnoreCase') }
    Apply = { bcdedit /set useplatformtick yes | Out-Null }
    Revert = { bcdedit /deletevalue useplatformtick 2>$null | Out-Null }
}

Add-ABTweak @{
    Id = 'in_timer_global'; Cat = 'input'; Level = 'Situacional'; Reboot = $true; MinBuild = 22000
    Title = 'Resolução de timer global (Windows 11)'
    Desc = 'No Windows 11, pedidos de timer de alta resolução feitos por um programa deixaram de valer para o sistema todo. Isso restaura o comportamento antigo.'
    Gain = 'Limitadores de FPS externos e jogos que dependem de timers de 0,5–1 ms ficam mais precisos.'
    Warn = 'Mais consumo de energia quando algum app pede alta resolução. Ganho só em cenários específicos.'
    Reg = @( @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'; N = 'GlobalTimerResolutionRequests'; V = 1 } )
}

Add-ABTweak @{
    Id = 'in_queue'; Cat = 'input'; Level = 'Situacional'; Reboot = $true
    Title = 'Reduzir fila de dados do mouse e teclado'
    Desc = 'Diminui o buffer dos drivers de mouse e teclado de 100 para 50 eventos.'
    Gain = 'Teórico e pequeno — popular em guias competitivos, mas com pouca medição confiável.'
    Warn = 'Valores muito baixos (abaixo de 20) fazem perder cliques e teclas. Usamos 50 por segurança.'
    Reg = @(
        @{ P = 'HKLM\SYSTEM\CurrentControlSet\Services\mouclass\Parameters'; N = 'MouseDataQueueSize'; V = 50; D = 100 }
        @{ P = 'HKLM\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters'; N = 'KeyboardDataQueueSize'; V = 50; D = 100 }
    )
}

Add-ABTweak @{
    Id = 'in_info'; Cat = 'input'; Kind = 'Info'
    Title = 'O que realmente reduz input lag (em ordem de impacto)'
    Body = @'
1.  NVIDIA Reflex (On + Boost) ou AMD Anti-Lag 2 ligados DENTRO do jogo — corta a fila de quadros da GPU.
2.  FPS alto e estável. Se a GPU está a 99% de uso, limite o FPS um pouco abaixo: GPU no limite acumula fila e aumenta a latência.
3.  G-Sync/FreeSync + limite de FPS 3 abaixo do refresh do monitor (sem V-Sync do jogo).
4.  Mouse com polling rate de 1000 Hz ou mais, conectado direto no PC (não em hub).
5.  Monitor no modo de jogo e com overdrive no nível "normal" (níveis extremos causam fantasmas).
6.  Os ajustes desta página: tiram atrasos e interrupções do próprio Windows.
'@
}

# =====================================================================
#  MEMÓRIA
# =====================================================================
Add-ABTweak @{
    Id = 'mem_compression'; Cat = 'memory'; Level = 'Situacional'; Reboot = $true
    Title = 'Desativar compressão de memória'
    Desc = 'O Windows comprime páginas de RAM pouco usadas para caber mais coisa. Isso custa um pouco de CPU.'
    Gain = 'Menos trabalho de CPU em segundo plano quando há RAM de sobra.'
    Warn = 'Com 8 GB ou menos, desativar faz o Windows usar MAIS o disco como memória e causa mais travadas (gargalo de RAM). Só para 16 GB+.'
    Test = { try { -not (Get-MMAgent -ErrorAction Stop).MemoryCompression } catch { $false } }
    Apply = { Invoke-ABWithSysMain { Disable-MMAgent -MemoryCompression -ErrorAction Stop } }
    Revert = { Invoke-ABWithSysMain { Enable-MMAgent -MemoryCompression -ErrorAction Stop } }
    Check = { param($i) if ($i.RAM.TotalGB -lt 15) { "⛔ Seu PC tem $($i.RAM.TotalGB) GB de RAM: mantenha a compressão ligada." } else { "✔ Seu PC tem $($i.RAM.TotalGB) GB: pode testar." } }
}

Add-ABTweak @{
    Id = 'mem_sysmain'; Cat = 'memory'; Level = 'Situacional'
    Title = 'Desativar SysMain (Superfetch)'
    Desc = 'O SysMain pré-carrega na RAM os programas que você mais usa.'
    Gain = 'Em PCs com HD e "disco a 100%", reduz o uso de disco em segundo plano.'
    Warn = 'Programas e jogos podem abrir um pouco mais devagar. Em SSD o efeito é mínimo em qualquer direção.'
    Svc = @( @{ N = 'SysMain'; S = 'Disabled'; D = 'Automatic' } )
    Check = {
        param($i)
        $s = @($i.Volumes | Where-Object { $_.Letter -eq $env:SystemDrive.Substring(0, 1) }) | Select-Object -First 1
        if ($s -and $s.Media -eq 'SSD') { 'Windows em SSD: impacto pequeno — pode deixar como está.' }
        elseif ($s -and $s.Media -eq 'HDD') { '✔ Windows em HD: pode ajudar se o disco vive em 100%.' }
    }
}

# =====================================================================
#  ARMAZENAMENTO
# =====================================================================
Add-ABTweak @{
    Id = 'sto_lastaccess'; Cat = 'storage'; Level = 'Recomendado'; Reboot = $true
    Title = 'Desativar registro de "último acesso" em arquivos'
    Desc = 'O NTFS grava a data de último acesso a cada arquivo lido. Desligamos essa gravação extra.'
    Gain = 'Menos escritas no disco ao carregar jogos com milhares de arquivos.'
    Warn = 'Raros programas de backup usam essa data.'
    Reg = @( @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\FileSystem'; N = 'NtfsDisableLastAccessUpdate'; V = 0x80000001 } )
}

Add-ABTweak @{
    Id = 'sto_index'; Cat = 'storage'; Level = 'Situacional'
    Title = 'Desativar indexação da Pesquisa do Windows'
    Desc = 'Para o serviço que fica lendo seus arquivos para acelerar a busca.'
    Gain = 'Elimina picos de disco/CPU em segundo plano — útil em HD e PCs fracos.'
    Warn = 'A busca por arquivos no Menu Iniciar e no Explorer fica bem mais lenta (apps continuam aparecendo).'
    Svc = @( @{ N = 'WSearch'; S = 'Disabled'; D = 'Automatic' } )
}

Add-ABTweak @{
    Id = 'sto_hiber'; Cat = 'storage'; Level = 'Situacional'; Needs = 'Hibernate'
    Title = 'Desativar hibernação e Inicialização Rápida'
    Desc = 'Apaga o arquivo hiberfil.sys (do tamanho de ~40% da sua RAM) e desliga a Inicialização Rápida, que às vezes mantém drivers em estado ruim entre um uso e outro.'
    Gain = 'Libera vários GB no disco do sistema; o desligar passa a ser um desligamento completo.'
    Warn = 'O PC pode levar alguns segundos a mais para ligar.'
    Laptop = 'Notebooks usam a hibernação quando a bateria acaba — sem ela, você pode perder o que estava aberto.'
    Test = { $c = Get-ABReg 'HKLM\SYSTEM\CurrentControlSet\Control\Power' 'HibernateEnabled'; [bool]($c -and [int]$c.Value -eq 0) }
    Apply = { powercfg -h off | Out-Null }
    Revert = { powercfg -h on | Out-Null }
}

# =====================================================================
#  WINDOWS E DEBLOAT
# =====================================================================
Add-ABTweak @{
    Id = 'win_telemetry'; Cat = 'windows'; Level = 'Recomendado'
    Title = 'Reduzir telemetria'
    Desc = 'Configura a coleta de dados de diagnóstico no mínimo e desativa os serviços de telemetria (DiagTrack e dmwappushservice).'
    Gain = 'Menos processos e escrita em disco em segundo plano; mais privacidade.'
    Warn = 'Nas edições Home/Pro o mínimo efetivo é "Dados obrigatórios". Diagnósticos para o suporte da Microsoft ficam limitados.'
    Reg = @(
        @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; N = 'AllowTelemetry'; V = 0 }
        @{ P = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection'; N = 'AllowTelemetry'; V = 0 }
    )
    Svc = @(
        @{ N = 'DiagTrack'; S = 'Disabled'; D = 'Automatic' }
        @{ N = 'dmwappushservice'; S = 'Disabled'; D = 'Manual' }
    )
}

Add-ABTweak @{
    Id = 'win_ads'; Cat = 'windows'; Level = 'Recomendado'
    Title = 'Desativar propaganda, sugestões e apps instalados sozinhos'
    Desc = 'Desliga dicas, sugestões no Menu Iniciar, tela de bloqueio patrocinada e a instalação silenciosa de apps "recomendados" (Candy Crush & cia).'
    Gain = 'Menos downloads e processos em segundo plano.'
    Warn = 'Nenhum relevante.'
    Reg = @(
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'SilentInstalledAppsEnabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'SystemPaneSuggestionsEnabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'SoftLandingEnabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'PreInstalledAppsEnabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'OemPreInstalledAppsEnabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'SubscribedContent-338388Enabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'SubscribedContent-338389Enabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'SubscribedContent-353694Enabled'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; N = 'SubscribedContent-353696Enabled'; V = 0; D = 1 }
        @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; N = 'DisableWindowsConsumerFeatures'; V = 1 }
    )
}

Add-ABTweak @{
    Id = 'win_search_web'; Cat = 'windows'; Level = 'Recomendado'
    Title = 'Tirar a web/Bing da pesquisa do Menu Iniciar'
    Desc = 'A busca do Menu Iniciar passa a procurar só no seu PC, sem enviar cada letra para o Bing.'
    Gain = 'Busca mais rápida e um processo a menos consultando a internet.'
    Warn = 'Você não verá mais resultados da web no Menu Iniciar. Requer reiniciar o Explorer ou o PC.'
    Reg = @(
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Search'; N = 'BingSearchEnabled'; V = 0 }
        @{ P = 'HKCU\Software\Policies\Microsoft\Windows\Explorer'; N = 'DisableSearchBoxSuggestions'; V = 1 }
    )
}

Add-ABTweak @{
    Id = 'win_ai'; Cat = 'windows'; Level = 'Recomendado'
    Title = 'Desativar Widgets, Copilot e Recall'
    Desc = 'Desliga o painel de Widgets/Notícias, o Copilot integrado e o Recall (capturas periódicas da tela para a IA local).'
    Gain = 'Menos processos residentes (o Widgets usa um WebView o tempo todo) e mais privacidade.'
    Warn = 'Esses recursos deixam de aparecer. O app do Copilot pode ser removido também no Debloat abaixo.'
    Reg = @(
        @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Dsh'; N = 'AllowNewsAndInterests'; V = 0 }
        @{ P = 'HKCU\Software\Policies\Microsoft\Windows\WindowsCopilot'; N = 'TurnOffWindowsCopilot'; V = 1 }
        @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; N = 'DisableAIDataAnalysis'; V = 1 }
    )
}

Add-ABTweak @{
    Id = 'win_services'; Cat = 'windows'; Level = 'Recomendado'
    Title = 'Desativar serviços inúteis (lista conservadora)'
    Desc = 'Fax, Mapas offline, Modo de demonstração de loja, Registro remoto, Insider e Controle dos pais. Nada que um PC de jogos use.'
    Gain = 'Pequeno: alguns serviços a menos acordando em segundo plano.'
    Warn = 'Se você usa fax ou Controle dos Pais (Microsoft Family), não aplique.'
    Svc = @(
        @{ N = 'Fax'; S = 'Disabled'; D = 'Manual' }
        @{ N = 'MapsBroker'; S = 'Disabled'; D = 'Automatic' }
        @{ N = 'RetailDemo'; S = 'Disabled'; D = 'Manual' }
        @{ N = 'RemoteRegistry'; S = 'Disabled'; D = 'Disabled' }
        @{ N = 'wisvc'; S = 'Disabled'; D = 'Manual' }
        @{ N = 'WpcMonSvc'; S = 'Disabled'; D = 'Manual' }
    )
}

Add-ABTweak @{
    Id = 'win_bgapps'; Cat = 'windows'; Level = 'Situacional'
    Title = 'Bloquear apps da Store em segundo plano'
    Desc = 'Impede que apps da Microsoft Store continuem rodando depois de fechados.'
    Gain = 'Menos RAM e CPU usadas por apps que você nem abriu.'
    Warn = 'WhatsApp, Teams novo, Vincular ao Celular e outros apps da Store podem parar de mostrar notificações com a janela fechada.'
    Reg = @(
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'; N = 'GlobalUserDisabled'; V = 1; D = 0 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Search'; N = 'BackgroundAppGlobalToggle'; V = 0; D = 1 }
    )
}

Add-ABTweak @{
    Id = 'win_visual'; Cat = 'windows'; Level = 'Situacional'
    Title = 'Reduzir animações e transparência do Windows'
    Desc = 'Desliga animações de janelas e barra de tarefas, transparência, Aero Peek e o atraso de abertura de menus.'
    Gain = 'Interface mais ágil. Ganho real só em GPUs integradas e PCs fracos.'
    Warn = 'Visual mais "seco". A transparência do próprio Soapy Boost também diminui. Requer sair e entrar na conta.'
    Reg = @(
        @{ P = 'HKCU\Control Panel\Desktop\WindowMetrics'; N = 'MinAnimate'; T = 'String'; V = '0'; D = '1' }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; N = 'TaskbarAnimations'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; N = 'EnableTransparency'; V = 0; D = 1 }
        @{ P = 'HKCU\Software\Microsoft\Windows\DWM'; N = 'EnableAeroPeek'; V = 0; D = 1 }
        @{ P = 'HKCU\Control Panel\Desktop'; N = 'MenuShowDelay'; T = 'String'; V = '0'; D = '400' }
    )
}

Add-ABTweak @{
    Id = 'win_xbox'; Cat = 'windows'; Level = 'Situacional'
    Title = 'Desativar serviços Xbox Live'
    Desc = 'Desliga autenticação, salvamento na nuvem e rede do Xbox Live.'
    Gain = 'Três serviços a menos em segundo plano.'
    Warn = 'NÃO aplique se você joga pelo app Xbox / Game Pass / Microsoft Store (Forza, Halo, Minecraft Bedrock, Sea of Thieves…): login e saves na nuvem param. Controles Xbox continuam funcionando.'
    Svc = @(
        @{ N = 'XblAuthManager'; S = 'Disabled'; D = 'Manual' }
        @{ N = 'XblGameSave'; S = 'Disabled'; D = 'Manual' }
        @{ N = 'XboxNetApiSvc'; S = 'Disabled'; D = 'Manual' }
    )
}

# =====================================================================
#  REDE
# =====================================================================
Add-ABTweak @{
    Id = 'net_do'; Cat = 'network'; Level = 'Recomendado'
    Title = 'Não usar sua internet para distribuir updates (P2P)'
    Desc = 'A Otimização de Entrega envia pedaços de atualizações para outros PCs pela internet usando o seu upload. Deixamos só o download direto da Microsoft.'
    Gain = 'Evita upload em segundo plano — que aumenta o ping e causa perda de pacotes.'
    Warn = 'Nenhum relevante.'
    Reg = @( @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'; N = 'DODownloadMode'; V = 0 } )
}

Add-ABTweak @{
    Id = 'net_ndu'; Cat = 'network'; Level = 'Situacional'; Reboot = $true
    Title = 'Desativar o monitor de uso de dados da rede (NDU)'
    Desc = 'O NDU é o driver que conta quanto cada programa usa de internet. Com alguns drivers de placa de rede (principalmente Killer e MSI) ele vaza memória do sistema (non-paged pool) até a RAM acabar.'
    Gain = 'Fim do vazamento de memória, se o seu PC tiver esse problema. Sem o problema, o ganho é mínimo.'
    Warn = 'O «Uso de dados» em Configurações › Rede para de contar. O Killer Control Center (Intel Killer) usa o NDU para mostrar a banda e pode não funcionar direito.'
    Reg = @( @{ P = 'HKLM\SYSTEM\CurrentControlSet\Services\Ndu'; N = 'Start'; V = 4; D = 2 } )
}

Add-ABTweak @{
    Id = 'net_throttling'; Cat = 'network'; Level = 'Situacional'
    Title = 'Desativar limitação de rede durante mídia'
    Desc = 'Por padrão o Windows limita o processamento de pacotes de rede enquanto toca áudio/vídeo, para priorizar a mídia (NetworkThrottlingIndex).'
    Gain = 'Perceptível em conexões muito rápidas ou ao jogar com música/stream aberto.'
    Warn = 'Pode aumentar o uso de CPU durante downloads muito pesados.'
    Reg = @( @{ P = $Global:AB_MM; N = 'NetworkThrottlingIndex'; V = 0xFFFFFFFF; D = 10 } )
}

function Get-ABTcpInterfaces {
    $base = 'HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
    $k = Open-ABRegKey $base
    if (-not $k) { return @() }
    $names = $k.GetSubKeyNames(); $k.Close()
    $out = @()
    foreach ($n in $names) {
        $dh = Get-ABReg "$base\$n" 'DhcpIPAddress'; $ip = Get-ABReg "$base\$n" 'IPAddress'
        $has = ($dh -and [string]$dh.Value -match '^\d+\.\d+\.\d+\.\d+$' -and [string]$dh.Value -ne '0.0.0.0') -or ($ip -and ((@($ip.Value) -join ' ') -match '[1-9]\d*\.\d+\.\d+\.\d+'))
        if ($has) { $out += "$base\$n" }
    }
    return $out
}

Add-ABTweak @{
    Id = 'net_nagle'; Cat = 'network'; Level = 'Situacional'
    Title = 'Desativar algoritmo de Nagle (TCP)'
    Desc = 'Faz o Windows enviar pacotes TCP pequenos imediatamente, sem agrupar, e responder (ACK) na hora.'
    Gain = 'Menor latência em jogos e launchers que usam TCP (alguns MMOs e jogos mais antigos).'
    Warn = 'A maioria dos jogos competitivos usa UDP, que não é afetado. Aumenta levemente o número de pacotes enviados.'
    Apply = {
        $ifs = Get-ABTcpInterfaces
        if (-not $ifs) { throw 'Nenhuma interface de rede com IP encontrada.' }
        foreach ($p in $ifs) { Set-ABReg $p 'TcpAckFrequency' 'DWord' 1; Set-ABReg $p 'TCPNoDelay' 'DWord' 1; Set-ABReg $p 'TcpDelAckTicks' 'DWord' 0 }
    }
    Revert = {
        $keys = @($Global:ABState.Keys | Where-Object { $_ -like 'REG|HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\*' })
        foreach ($k in $keys) { $parts = $k.Split('|'); Restore-ABReg $parts[1] $parts[2] $null }
    }
    Test = { foreach ($p in (Get-ABTcpInterfaces)) { if (Test-ABRegValue $p 'TcpAckFrequency' 1) { return $true } }; return $false }
}

Add-ABTweak @{
    Id = 'net_dns'; Cat = 'network'; Level = 'Situacional'
    Title = 'DNS rápido (Cloudflare 1.1.1.1)'
    Desc = 'Troca o DNS dos adaptadores conectados para 1.1.1.1 / 1.0.0.1. O DNS original é salvo e volta ao desligar.'
    Gain = 'Resolve nomes mais rápido: login, matchmaking, downloads e páginas abrem um pouco mais depressa.'
    Warn = 'NÃO reduz o ping dentro da partida. Em redes de empresa/escola pode quebrar o acesso a recursos internos.'
    Apply = {
        $ads = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' })
        if (-not $ads.Count) { throw 'Nenhum adaptador de rede conectado.' }
        foreach ($a in $ads) {
            $key = "DNS|$($a.InterfaceAlias)"
            if (-not $Global:ABState.ContainsKey($key)) {
                $ns = Get-ABReg "HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($a.InterfaceGuid)" 'NameServer'
                Set-ABState $key @{ Static = $(if ($ns) { [string]$ns.Value } else { '' }) }
            }
            Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses ('1.1.1.1', '1.0.0.1') -ErrorAction Stop
        }
        Clear-DnsClientCache -ErrorAction SilentlyContinue
    }
    Revert = {
        foreach ($k in @($Global:ABState.Keys | Where-Object { $_ -like 'DNS|*' })) {
            $alias = $k.Substring(4); $b = Get-ABState $k
            $a = Get-NetAdapter -Name $alias -ErrorAction SilentlyContinue
            if ($a) {
                if ($b.Static) { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses @($b.Static -split '[,\s]+' | Where-Object { $_ }) }
                else { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ResetServerAddresses }
            }
            Remove-ABState $k
        }
        Clear-DnsClientCache -ErrorAction SilentlyContinue
    }
    Test = {
        foreach ($a in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })) {
            $s = (Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses
            if ($s -contains '1.1.1.1') { return $true }
        }
        return $false
    }
}

Add-ABTweak @{
    Id = 'net_info'; Cat = 'network'; Kind = 'Info'
    Title = 'O que mais reduz ping e perda de pacotes'
    Body = @'
•  Cabo de rede em vez de Wi-Fi: elimina variação de ping (jitter) e perda de pacotes. É o maior ganho possível.
•  No Wi-Fi: use 5 GHz ou 6 GHz, fique perto do roteador e evite repetidores.
•  Feche downloads em segundo plano (Steam, Epic, OneDrive, Google Drive, torrents) — upload saturado aumenta o ping de todo mundo na casa.
•  Se o seu roteador tiver QoS / SQM, ative e dê prioridade ao PC: resolve "bufferbloat".
•  Escolha sempre o servidor/região mais próximo dentro do jogo.
'@
}

# =====================================================================
#  SEGURANÇA E ATUALIZAÇÕES
# =====================================================================
Add-ABTweak @{
    Id = 'sec_tool_excl'; Cat = 'security'; Kind = 'Tool'; Level = 'Recomendado'
    Title = 'Excluir a pasta de jogos do Microsoft Defender'
    Desc = 'O Defender deixa de escanear os arquivos que o jogo carrega, mas continua protegendo todo o resto do PC. Escolha a pasta da sua biblioteca (ex.: SteamLibrary, Epic Games, XboxGames).'
    Gain = 'Menos stutter em carregamentos e na compilação de shaders — quase todo o ganho de desligar o antivírus, sem desligá-lo.'
    Warn = 'Não exclua pastas de Downloads ou a raiz do disco: só a pasta de jogos instalados.'
}

Add-ABTweak @{
    Id = 'sec_update_control'; Cat = 'security'; Level = 'Recomendado'
    Title = 'Windows Update sem reinícios surpresa'
    Desc = 'Impede reinício automático com você logado e define o horário ativo das 08h às 02h.'
    Gain = 'O Windows não reinicia sozinho no meio da partida nem da madrugada de jogo.'
    Warn = 'Você continua recebendo atualizações de segurança — só precisa reiniciar quando for conveniente.'
    Reg = @(
        @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'; N = 'NoAutoRebootWithLoggedOnUsers'; V = 1 }
        @{ P = 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'; N = 'ActiveHoursStart'; V = 8 }
        @{ P = 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'; N = 'ActiveHoursEnd'; V = 2 }
    )
}

Add-ABTweak @{
    Id = 'sec_update_pause'; Cat = 'security'; Level = 'Situacional'
    Title = 'Pausar atualizações por 5 semanas'
    Desc = 'Usa a pausa oficial do Windows (a mesma do botão "Pausar atualizações"), no prazo máximo de 35 dias.'
    Gain = 'Nenhum download/instalação de update atrapalhando durante um campeonato, viagem ou temporada de jogo.'
    Warn = 'Durante a pausa você não recebe correções de segurança. Ao fim do prazo o Windows exige instalar antes de pausar de novo.'
    Apply = {
        $p = 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
        $f = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        $now = (Get-Date).ToUniversalTime()
        $s = $now.ToString($f); $e = $now.AddDays(35).ToString($f)
        foreach ($n in 'PauseFeatureUpdatesStartTime', 'PauseQualityUpdatesStartTime', 'PauseUpdatesStartTime') { Set-ABReg $p $n 'String' $s }
        foreach ($n in 'PauseFeatureUpdatesEndTime', 'PauseQualityUpdatesEndTime', 'PauseUpdatesExpiryTime') { Set-ABReg $p $n 'String' $e }
    }
    Revert = {
        $p = 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
        foreach ($n in 'PauseFeatureUpdatesStartTime', 'PauseQualityUpdatesStartTime', 'PauseUpdatesStartTime', 'PauseFeatureUpdatesEndTime', 'PauseQualityUpdatesEndTime', 'PauseUpdatesExpiryTime') { Restore-ABReg $p $n $null }
    }
    Test = {
        $c = Get-ABReg 'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'PauseUpdatesExpiryTime'
        if (-not $c) { return $false }
        try { return ([datetime]::Parse([string]$c.Value) -gt (Get-Date)) } catch { return $false }
    }
}

Add-ABTweak @{
    Id = 'sec_update_off'; Cat = 'security'; Level = 'Risco'; Reboot = $true
    Title = 'Desativar o Windows Update completamente'
    Desc = 'Bloqueia as atualizações automáticas por política e desativa os serviços Windows Update e Orquestrador de Atualizações.'
    Gain = 'Zero atividade de atualização em segundo plano (disco, rede e CPU).'
    Warn = 'SEM correções de segurança. Jogos com anti-cheat de kernel (Valorant/Vanguard, FACEIT, etc.) e jogos novos podem exigir versões recentes do Windows e parar de abrir. Microsoft Store e Game Pass também dependem desse serviço. O Windows pode reativar partes sozinho.'
    Reg = @( @{ P = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'; N = 'NoAutoUpdate'; V = 1 } )
    Svc = @(
        @{ N = 'wuauserv'; S = 'Disabled'; D = 'Manual' }
        @{ N = 'UsoSvc'; S = 'Disabled'; D = 'Automatic' }
        @{ N = 'WaaSMedicSvc'; S = 'Disabled'; D = 'Manual' }
    )
    Test = { (Test-ABRegValue 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'NoAutoUpdate' 1) -and (Test-ABService 'wuauserv' 'Disabled') }
}

Add-ABTweak @{
    Id = 'sec_defender_rt'; Cat = 'security'; Level = 'Risco'
    Title = 'Desativar proteção em tempo real do Defender'
    Desc = 'Desliga a verificação em tempo real do Microsoft Defender. A "Proteção contra adulteração" precisa ser desligada por você antes — o app abre a tela certa e explica.'
    Gain = 'Menos uso de CPU e disco ao abrir jogos, instalar e atualizar. O ganho de FPS dentro do jogo costuma ser pequeno.'
    Warn = 'Seu PC fica SEM antivírus em tempo real: malware, cracks e mods infectados passam direto. Prefira a exclusão de pasta acima. Se você já usa outro antivírus, o Defender já fica desligado automaticamente.'
    Apply = {
        $st = $null
        try { $st = Get-MpComputerStatus -ErrorAction Stop } catch { throw 'O Microsoft Defender não está ativo neste PC (outro antivírus pode estar no controle).' }
        if ($st.IsTamperProtected) {
            Start-Process 'windowsdefender://threatsettings'
            throw 'A "Proteção contra adulteração" está ligada e bloqueia esta mudança. Desligue-a na janela da Segurança do Windows que acabou de abrir e tente de novo.'
        }
        Set-ABReg 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection' 'DisableRealtimeMonitoring' 'DWord' 1
        Set-MpPreference -DisableRealtimeMonitoring $true -ErrorAction Stop
    }
    Revert = {
        Restore-ABReg 'HKLM\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection' 'DisableRealtimeMonitoring' $null
        try { Set-MpPreference -DisableRealtimeMonitoring $false -ErrorAction Stop } catch {}
    }
    Test = { try { [bool](Get-MpPreference -ErrorAction Stop).DisableRealtimeMonitoring } catch { $false } }
}

Add-ABTweak @{
    Id = 'sec_vbs'; Cat = 'security'; Level = 'Risco'; Reboot = $true
    Title = 'Desativar VBS e Integridade de Memória (HVCI)'
    Desc = 'A segurança baseada em virtualização isola partes do kernel em um hipervisor. A própria Microsoft reconhece que pode reduzir o desempenho em jogos e orienta gamers que priorizam FPS a desligá-la, religando depois.'
    Gain = 'Recupera alguns % de FPS em vários jogos — mais em CPUs antigas (sem MBEC/GMET).'
    Warn = 'Remove uma camada importante contra malware de kernel e drivers maliciosos. Alguns anti-cheats (ex.: Vanguard, FACEIT) e PCs corporativos podem exigir VBS/HVCI ligado.'
    Reg = @(
        @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'; N = 'Enabled'; V = 0 }
        @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard'; N = 'EnableVirtualizationBasedSecurity'; V = 0 }
    )
    Check = { param($i) if ($i.Features.VBS -and $i.Features.VBS.Running) { 'VBS está ATIVO no seu PC agora.' } elseif ($i.Features.VBS) { '✔ VBS já está desligado no seu PC — nada a ganhar aqui.' } }
}

Add-ABTweak @{
    Id = 'sec_spectre'; Cat = 'security'; Level = 'Risco'; Reboot = $true
    Title = 'Desativar mitigações Spectre/Meltdown'
    Desc = 'Desliga no kernel as proteções contra as falhas de CPU Spectre e Meltdown.'
    Gain = 'Relevante quase só em CPUs Intel antigas (até a 8ª/9ª geração): melhora I/O e alguns jogos. Em CPUs modernas o ganho é praticamente zero.'
    Warn = 'Expõe o PC a ataques que leem memória de outros processos (inclusive via navegador). Não recomendado para PC de uso geral.'
    Reg = @(
        @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; N = 'FeatureSettingsOverride'; V = 3 }
        @{ P = 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; N = 'FeatureSettingsOverrideMask'; V = 3 }
    )
    Check = { param($i) if ($i.CPU.Name -match 'i[3579]-[2-7]\d{3}') { 'CPU Intel antiga: é aqui que esse ajuste tem efeito.' } else { '⛔ Sua CPU é recente: ganho praticamente nulo. Não recomendado.' } }
}

# ---------------------------------------------------------------------
#  Ferramentas auxiliares (prioridade por jogo e exclusões do Defender)
# ---------------------------------------------------------------------
function Get-ABGamePriority {
    $k = Open-ABRegKey $Global:AB_IFEO
    if (-not $k) { return @() }
    $res = @()
    foreach ($n in $k.GetSubKeyNames()) {
        if ($n -notlike '*.exe') { continue }
        $v = Get-ABReg "$($Global:AB_IFEO)\$n\PerfOptions" 'CpuPriorityClass'
        if ($v -and [int]$v.Value -eq 3) { $res += $n }
    }
    $k.Close()
    return $res
}
function Set-ABGamePriority([string]$Exe) {
    Write-ABRegRaw "$($Global:AB_IFEO)\$Exe\PerfOptions" 'CpuPriorityClass' 'DWord' 3
    Write-ABLog "Prioridade alta definida para $Exe"
}
function Remove-ABGamePriority([string]$Exe) {
    $k = Open-ABRegKey "$($Global:AB_IFEO)\$Exe" -Write
    if ($k) { try { $k.DeleteSubKeyTree('PerfOptions', $false) } finally { $k.Close() } }
    Write-ABLog "Prioridade removida de $Exe"
}
function Get-ABExeName([string]$s) {
    if (-not $s) { return $null }
    $n = [IO.Path]::GetFileName($s.Trim().Trim('"'))
    if ($n -notmatch '^[\w\.\-\(\) ]+\.exe$') { return $null }
    return $n
}
