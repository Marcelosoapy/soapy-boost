# 🫧 Soapy Boost — Otimizador de PC para jogos

App nativo para **Windows 10 (1809+) e Windows 11**, com interface em vidro (acrylic no Win11, blur no Win10), feito em **PowerShell 5.1 + WPF**.
Não precisa instalar, compilar nem baixar dependências: tudo usa o que já vem no Windows.

---

## Como instalar (cliente)

1. Baixe **[SoapyBoost.zip](https://github.com/Marcelosoapy/soapy-boost/releases/latest/download/SoapyBoost.zip)** (sempre a versão mais recente).
2. Extraia a pasta **Soapy Boost** num lugar fixo, por exemplo `C:\Soapy Boost`. Não rode de dentro do .zip.
3. Dê dois cliques em **`Soapy Boost.exe`** e aceite o pedido de administrador. Na primeira abertura o app cria atalhos na Área de Trabalho e no Menu Iniciar.
   - O Windows pode mostrar "O Windows protegeu o computador" (SmartScreen) porque o executável ainda não tem assinatura digital: clique em **Mais informações › Executar assim mesmo**.
4. Comece pelo **Painel** e pelo assistente de 3 perguntas.

**Atualizações:** o app confere sozinho ao abrir (e a cada 3 horas). Quando sai versão nova, ele avisa, baixa, confere o SHA-256, atualiza e reabre — sem reinstalar. Backup, licença, jogos e benchmarks ficam em `%ProgramData%\SoapyBoost` e não são tocados.

## Planos

| | Grátis | Pro |
|---|---|---|
| Otimizações | 10 essenciais (mouse, plano de energia, Game DVR, Modo de Jogo, HAGS, jogos em janela, prioridade, teclas de aderência, Otimização de Entrega, recursos de IA) | Todas |
| Limpeza | Temporários, lixeira e DNS | Tudo (RAM, shaders, Windows Update, DISM, TRIM…) |
| Sessão de jogo | 3 testes | Ilimitada |
| Benchmark | Últimos 3 resultados | Histórico completo |
| Perfis, ajustes por jogo, debloat, central AMD, exportar/importar | — | ✔ |

A ativação é por **código assinado** (RSA-2048): o cliente copia o **ID do PC** em *Minha conta*, recebe o código `SB1.…` e cola no app. O app só tem a chave pública — não dá para gerar códigos a partir dele.

## Para o desenvolvedor: como publicar uma versão

Cada `git push` na branch `main` dispara o GitHub Actions (`.github/workflows/release.yml`):

1. Testa em Windows real (parser do PowerShell 5.1, compilação do C#, XAML, catálogo, verificação de licença) — `build\Test-Build.ps1`.
2. Gera `version.txt` (`VERSION` + número da execução, ex.: `2.3.14`), compila o `Soapy Boost.exe` e empacota — `build\Package.ps1`.
3. Publica a release `v2.3.14` com `SoapyBoost.zip` e `latest.json`. Os apps instalados avisam o cliente.

A mensagem do commit vira a nota da atualização que o cliente vê. Para mudar a versão "grande", edite o arquivo `VERSION`.

Rodar localmente (sem empacotar): `Iniciar Soapy Boost.bat` gera o exe na pasta e abre o app.

> ⚠️ A chave privada de licenças **nunca** entra neste repositório (o `.gitignore` bloqueia `*.pem` e `*private-key*`).

## Novidades da versão 2.2 — Soapy Boost

- **Novo nome e ícone** (bolha de sabão com raio), na janela, na barra de tarefas, no executável e nos atalhos.
- **Executável próprio** (`Soapy Boost.exe`) gerado no seu PC: sem janela de console, com o ícone e o pedido de administrador do Windows. Não usa ferramentas de terceiros (PS2EXE e similares costumam ser marcados como falso positivo por antivírus).
- **Migração automática** da versão anterior: backup, perfis de jogos, benchmarks, plano de energia e monitor da Sessão são mantidos.

## Novidades da versão 2.1 — janela redimensionável

- **Redimensione pelas bordas e cantos**, como qualquer janela do Windows (o cursor muda ao passar na borda). Duplo clique na barra de título maximiza/restaura.
- **Layout responsivo:** em janelas estreitas a barra lateral vira só ícones (nome aparece ao passar o mouse) e as grades de cards passam para 2 ou 1 coluna.
- **Escala da interface** de 80% a 140%: botões − / + no rodapé da barra lateral, **Ctrl + / Ctrl − / Ctrl 0** ou **Ctrl + roda do mouse**. Útil em telas 4K ou notebooks pequenos.
- **Memória de janela:** tamanho, posição, escala e estado maximizado são lembrados (e corrigidos se o monitor mudar).
- Tamanho mínimo reduzido para 860 × 580 (cabe em notebooks 1366 × 768). **Ctrl + F** foca a busca.

## Novidades da versão 2.0

| Recurso | O que faz |
|---|---|
| **Perfis** | Equilibrado, Competitivo, Streamer e Notebook (silencioso). Antes de aplicar, mostra o que liga, o que desliga e o que é pulado no seu PC — e por quê. |
| **Assistente de primeiro uso** | 3 perguntas (Game Pass? PC de trabalho? objetivo?). As respostas bloqueiam automaticamente o que quebraria o seu uso (ex.: serviços Xbox para quem joga Game Pass). |
| **Jogos** | Detecta jogos da Steam, Epic, GOG, Ubisoft, Riot e Xbox (ou adicione o .exe). Por jogo: prioridade alta, GPU dedicada, exclusão no Defender, sem otimização de tela cheia e Sessão de jogo. |
| **Sessão de jogo** | Ajustes **temporários** enquanto o jogo está aberto: pausa serviços de fundo, plano de energia máximo, limpa RAM, limpeza inteligente de RAM (estilo ISLC), silencia notificações, prioridade alta, fecha apps escolhidos. Ao fechar o jogo, tudo volta. Pode rodar com o app fechado (monitor no Agendador de Tarefas). Se o PC travar no meio, tudo é restaurado depois. |
| **Benchmark** | Usa o Intel PresentMon (open source, baixado do GitHub oficial) para medir FPS médio, 1% low, 0,1% low, frametime, engasgos/min e latência. Compara "Antes × Depois" com tabela de diferenças, gráfico de frametime, lista do que mudou entre os testes e diagnóstico do gargalo (GPU, CPU, temperatura, FPS travado). |
| **Monitor** | CPU (uso, clock real, limitação), GPU (uso, temperatura, ventoinha, VRAM), RAM — com gráficos ao vivo e alertas de gargalo. Temperatura de GPU funciona em NVIDIA, AMD e Intel (mesma fonte do Gerenciador de Tarefas). |
| **Central AMD Radeon** | Analisa: driver de terceiros/Windows Update no lugar do Adrenalin, versões incompatíveis, driver antigo, timeouts do driver (evento 4101) e relatórios de travamento nos últimos 30 dias, desligamentos inesperados, proteção contra troca de driver, MPO e driver de chipset Ryzen. Corrige com um clique: bloquear troca de driver, ULPS, ASPM do PCIe, TDR Delay, MPO, reset de cache de shaders, reinício do driver sem reboot e reinstalação limpa guiada (AMD Cleanup Utility). |
| **Busca** | Encontre qualquer otimização, ação ou jogo digitando (ignora acentos). |
| **Histórico com desfazer** | Cada ação fica registrada em Backup e restauração, com botão "Desfazer". |
| **Exportar / importar** | Leva otimizações, perfis de jogos e a configuração da Sessão para outro PC (o que não for compatível é pulado). |
| **Animações** | Transição de páginas, toggles e notificações animados. |

## Estrutura do projeto

```
SoapyBoost/
├─ Soapy Boost.exe           ← gerado na primeira execução (inicializador com ícone)
├─ Iniciar Soapy Boost.bat   ← primeira execução: gera o .exe e os atalhos
├─ SoapyBoost.ps1            ← ponto de entrada (eleva, carrega módulos, abre a janela)
├─ assets/                   ← SoapyBoost.ico e logo.png
├─ build/                    ← Launcher.cs, app.manifest, Build-Exe.ps1
├─ ui/
│  └─ MainWindow.xaml         ← layout e estilos (vidro, cards, toggles, botões, medidores)
└─ src/
   ├─ Core.ps1                ← registro com backup, serviços, powercfg, log, funções Win32 (C#)
   ├─ Hardware.ps1            ← leitura do hardware + diagnóstico de gargalos
   ├─ Tweaks.ps1              ← catálogo de otimizações (todas documentadas)
   ├─ Cleaner.ps1             ← limpezas, TRIM/desfrag, rede, debloat, inicialização
   ├─ Amd.ps1                 ← Central AMD: diagnóstico do driver + correções
   ├─ Games.ps1               ← detecção de jogos, opções por jogo, Sessão de jogo
   ├─ Watcher.ps1             ← monitor da Sessão em segundo plano (Agendador de Tarefas)
   ├─ Bench.ps1               ← PresentMon, estatísticas de frametime, resultados
   ├─ Sensors.ps1             ← sensores ao vivo (PDH, D3DKMT, nvidia-smi)
   ├─ Profiles.ps1            ← perfis, preferências, exportar/importar
   ├─ UI.ps1                  ← páginas principais, cards, tarefas em segundo plano
   └─ UI2.ps1                 ← Perfis, Jogos, Benchmark, Monitor, AMD, busca, assistente
```

Dados gravados em `%ProgramData%\SoapyBoost\`:
- `backup.json` — valor **original** de tudo que foi alterado (registro, serviços, energia, DNS…)
- `aurora.log` — log de cada ação
- `history.json` — histórico com desfazer
- `games.json`, `gamecfg.json`, `session.json` — perfis de jogos, configuração e sessão ativa
- `bench\` — resultados dos benchmarks (.json + CSV do PresentMon) · `tools\` — PresentMon

> Se mudar a pasta do Soapy de lugar com o monitor da Sessão instalado, remova e instale o monitor de novo (página Jogos).

---

## Como funciona o status de cada otimização

| Selo | Significado |
|---|---|
| 🟢 **RECOMENDADO** | Seguro, ganho comprovado. Entra no botão "Otimização recomendada". |
| 🟡 **SITUACIONAL** | Depende do seu hardware/uso. Pode ajudar ou piorar — teste. |
| 🔴 **RISCO** | Troca segurança ou estabilidade por desempenho. Pede confirmação e cria ponto de restauração antes. |
| 🔵 **REQUER REINÍCIO** | Só faz efeito completo depois de reiniciar. |

Cada card mostra também:
- **▲ Ganho** — o que você ganha de verdade.
- **⚠ Atenção / gargalo** — efeito colateral, quando pode piorar o FPS ou gerar gargalo (térmico, de RAM, etc.).
- **◆ Notebook** — aviso extra quando o app detecta que é um notebook.
- **No seu PC** — análise automática do SEU hardware (ex.: "⛔ Seu Ryzen X3D depende do core parking — não recomendado aqui").

Itens marcados ⛔ para o seu PC **nunca** são aplicados pelo botão de recomendados.

---

## O que tem em cada tópico

**Painel** — CPU, GPU (VRAM real), RAM (tipo, velocidade, pentes/slots, dual channel), discos (SSD/HD, saúde), tela (Hz atual × máximo suportado), placa-mãe/BIOS, Windows, energia; CPU/RAM ao vivo; pontuação de otimização; diagnóstico de gargalos (single channel, XMP desligado, Windows em HD, monitor abaixo do Hz máximo, notebook na bateria, driver de vídeo antigo, VBS ativo…).

**Processador** — plano Desempenho Máximo · Turbo agressivo + EPP · Win32PrioritySeparation · MMCSS para jogos · core parking · estado mínimo 100% · Power Throttling · prioridade alta automática por jogo · guia de overclock seguro pela BIOS.

**Placa de vídeo** — HAGS · Modo de Jogo · Game DVR · otimizações para jogos em janela (Win11) · FSO · MPO · bloquear drivers via Windows Update · forçar GPU dedicada por jogo · guias do painel NVIDIA/AMD/Intel e de qualidade × FPS.

**Input lag** — aceleração do mouse · teclas de aderência · HPET não forçado · dynamic tick · resolução de timer global · fila do mouse/teclado · guia do que realmente reduz input lag.

**Memória e limpeza** — compressão de memória · SysMain · temporários · cache do Windows Update · Otimização de Entrega · relatórios de erro · Lixeira · RAM (standby) · cache de shaders · DISM.

**Armazenamento** — visão das unidades · último acesso NTFS · indexação · hibernação · TRIM em SSDs · desfragmentação só em HDs.

**Windows e debloat** — telemetria · propaganda/apps silenciosos · Bing no Menu Iniciar · Widgets/Copilot/Recall · serviços inúteis · apps em segundo plano · animações · Xbox Live · remoção de apps pré-instalados (lista com caixas) · programas na inicialização.

**Rede** — P2P de updates · NetworkThrottlingIndex · Nagle · DNS Cloudflare (o original é salvo) · limpar DNS · redefinir Winsock · guia de ping.

**Segurança e updates** — exclusão de pasta no Defender (recomendado) · Windows Update sem reinício surpresa · pausar 5 semanas · desativar Update (risco) · desativar proteção em tempo real do Defender (risco) · VBS/HVCI (risco) · Spectre/Meltdown (risco).

**Backup e restauração** — ponto de restauração · reverter tudo · lista do que foi aplicado · log.

---

## Honestidade técnica (o que o app NÃO faz, de propósito)

- **Não faz overclock por software.** GHz extras com segurança se conseguem na BIOS (PBO/Curve Optimizer, limites de potência, XMP/EXPO) — o app explica como.
- **Não limpa a pasta Prefetch** nem "desliga o arquivo de paginação": são mitos que deixam o PC mais lento.
- **Limpar RAM não é FPS grátis**: o Windows usa RAM livre como cache. A limpeza só ajuda quando a RAM está no limite — o card explica isso.
- **Defender e Windows Update** podem ser desligados, mas ficam como RISCO e o app sempre oferece a alternativa segura. Desde o Windows 10 1903, a *Proteção contra adulteração* bloqueia mudanças por script: o app detecta, abre a tela certa e pede que você a desligue manualmente.
- Nenhum tweak "milagroso" de registro substitui: driver de vídeo atualizado, XMP ligado, jogo no SSD, monitor no Hz certo e NVIDIA Reflex/AMD Anti-Lag no jogo.

---

## Como adicionar uma nova otimização

Em `src/Tweaks.ps1`:

```powershell
Add-ABTweak @{
    Id = 'meu_tweak'; Cat = 'gpu'; Level = 'Situacional'; Reboot = $true
    Title = 'Nome que aparece no card'
    Desc  = 'O que faz, em linguagem simples.'
    Gain  = 'O que se ganha.'
    Warn  = 'Efeitos colaterais / gargalos.'
    Reg   = @( @{ P = 'HKLM\SOFTWARE\...'; N = 'NomeDoValor'; V = 1; D = 0 } )   # D = padrão do Windows
    Check = { param($i) if ($i.RAM.TotalGB -lt 16) { '⛔ Não recomendado com pouca RAM.' } }
}
```

O motor cuida sozinho de: backup do valor original, detecção de estado (ligado/desligado), reversão e log.
Para lógica própria use `Apply`, `Revert` e `Test` (scriptblocks).

---

## Limitações conhecidas (honestas)

- **Temperatura da CPU:** o Windows só expõe a zona térmica ACPI (aproximada e ausente em muitos desktops). Para leitura por núcleo, use HWiNFO64.
- **Configurações internas do Adrenalin** (Enhanced Sync, Anti-Lag etc.) não são alteradas pelo app: a AMD guarda isso em formato interno que muda entre versões. O app explica exatamente o que mudar.
- **Benchmark:** precisa de internet uma vez para baixar o PresentMon. Sem internet, baixe `PresentMon-x.y.z-x64.exe` em github.com/GameTechDev/PresentMon/releases e coloque em `%ProgramData%\SoapyBoost\tools`.
- **Idiomas:** a interface está em português. Inglês/espanhol ficam para uma próxima versão (os textos estão concentrados nos catálogos para facilitar a tradução).

## Requisitos

- Windows 10 1809+ ou Windows 11 (64 bits), conta de administrador.
- Windows PowerShell 5.1 (já vem no Windows).
- O efeito de vidro usa Acrylic no Windows 11 e Blur no Windows 10. Se "Efeitos de transparência" estiver desligado no Windows, a janela fica com fundo escuro sólido.

## Aviso

Use por sua conta e risco. O app cria backup e ponto de restauração, mas ajustes marcados como RISCO reduzem a segurança do sistema. Anti-cheats e políticas corporativas podem exigir recursos que o app permite desligar.
