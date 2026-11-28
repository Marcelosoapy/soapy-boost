# =====================================================================
#  Soapy Boost — Benchmark antes/depois (Intel PresentMon, open source)
#  O PresentMon mede o tempo de cada quadro direto no Windows (ETW), em qualquer jogo
#  DirectX 9–12, Vulkan e OpenGL — sem overlay e sem injetar nada no jogo.
# =====================================================================

$Global:AB_Tools = Join-Path $Global:AB_Data 'tools'
$Global:AB_BenchDir = Join-Path $Global:AB_Data 'bench'
foreach ($d in $Global:AB_Tools, $Global:AB_BenchDir) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null } }

function Get-ABPresentMonPath {
    $f = Get-ChildItem -Path $Global:AB_Tools -Filter 'PresentMon*.exe' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($f) { return $f.FullName }
    return $null
}

# Baixa o PresentMon console (x64) da página oficial de releases no GitHub
function Install-ABPresentMon {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $hdr = @{ 'User-Agent' = 'SoapyBoost'; 'Accept' = 'application/vnd.github+json' }
    $rels = Invoke-RestMethod -Uri 'https://api.github.com/repos/GameTechDev/PresentMon/releases?per_page=15' -Headers $hdr -UseBasicParsing -ErrorAction Stop
    $asset = $null
    foreach ($r in @($rels)) {
        if ($r.prerelease) { continue }
        $asset = @($r.assets | Where-Object { $_.name -match '^PresentMon-[\d\.]+-x64\.exe$' }) | Select-Object -First 1
        if ($asset) { break }
    }
    if (-not $asset) { throw 'Não encontrei o PresentMon console (x64) nas releases oficiais.' }
    $dest = Join-Path $Global:AB_Tools $asset.name
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $dest -UseBasicParsing -ErrorAction Stop
    $sig = Get-AuthenticodeSignature -FilePath $dest
    Write-ABLog "PresentMon baixado: $($asset.name) (assinatura: $($sig.Status) — $($sig.SignerCertificate.Subject))"
    return "PresentMon instalado: $($asset.name)"
}

# ---------------------------------------------------------------------
#  Estatísticas de frametime
# ---------------------------------------------------------------------
function Get-ABFrameStats {
    param([double[]]$Ft)
    $n = $Ft.Count
    if ($n -lt 30) { return $null }
    $total = 0.0; foreach ($v in $Ft) { $total += $v }
    $sorted = [double[]]$Ft.Clone(); [Array]::Sort($sorted)   # crescente
    $median = $sorted[[int][math]::Floor($n / 2)]
    $p99 = $sorted[[math]::Min($n - 1, [int][math]::Floor($n * 0.99))]
    $k1 = [math]::Max(1, [int][math]::Floor($n * 0.01)); $k01 = [math]::Max(1, [int][math]::Floor($n * 0.001))
    $w1 = 0.0; for ($j = $n - $k1; $j -lt $n; $j++) { $w1 += $sorted[$j] }
    $w01 = 0.0; for ($j = $n - $k01; $j -lt $n; $j++) { $w01 += $sorted[$j] }
    $mean = $total / $n
    $var = 0.0; foreach ($v in $Ft) { $var += ($v - $mean) * ($v - $mean) }
    $limit = [math]::Max(2.5 * $median, $median + 8)
    $stutters = 0; foreach ($v in $Ft) { if ($v -gt $limit) { $stutters++ } }
    $minutes = $total / 60000

    # série reduzida para o gráfico (mantém picos: pega o maior valor de cada bloco)
    $pts = 600; $series = New-Object System.Collections.Generic.List[double]
    if ($n -le $pts) { foreach ($v in $Ft) { $series.Add([math]::Round($v, 2)) } }
    else {
        $step = $n / $pts
        for ($b = 0; $b -lt $pts; $b++) {
            $s = [int][math]::Floor($b * $step); $e = [int][math]::Min($n, [math]::Floor(($b + 1) * $step))
            $mx = 0.0; for ($j = $s; $j -lt $e; $j++) { if ($Ft[$j] -gt $mx) { $mx = $Ft[$j] } }
            $series.Add([math]::Round($mx, 2))
        }
    }
    return [ordered]@{
        Frames = $n
        Seconds = [math]::Round($total / 1000, 1)
        AvgFps = [math]::Round(1000 * $n / $total, 1)
        Low1 = [math]::Round(1000 / ($w1 / $k1), 1)
        Low01 = [math]::Round(1000 / ($w01 / $k01), 1)
        Median = [math]::Round($median, 2)
        P99 = [math]::Round($p99, 2)
        StdDev = [math]::Round([math]::Sqrt($var / $n), 2)
        Stutters = $stutters
        StuttersPerMin = $(if ($minutes -gt 0) { [math]::Round($stutters / $minutes, 1) } else { 0 })
        Series = $series.ToArray()
    }
}

function Read-ABPresentMonCsv {
    param([string]$Path)
    $rows = Import-Csv -Path $Path
    if (-not $rows) { return $null }
    $cols = $rows[0].PSObject.Properties.Name
    $ftCol = @('MsBetweenPresents', 'msBetweenPresents', 'FrameTime') | Where-Object { $cols -contains $_ } | Select-Object -First 1
    if (-not $ftCol) { throw "Formato de CSV do PresentMon não reconhecido. Colunas: $($cols -join ', ')" }
    $latCol = @('MsPCLatency', 'DisplayLatency', 'MsUntilDisplayed') | Where-Object { $cols -contains $_ } | Select-Object -First 1
    $ft = New-Object System.Collections.Generic.List[double]
    $lat = New-Object System.Collections.Generic.List[double]
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $app = ''
    foreach ($r in $rows) {
        $d = 0.0
        if ([double]::TryParse([string]$r.$ftCol, [Globalization.NumberStyles]::Float, $inv, [ref]$d) -and $d -gt 0 -and $d -lt 5000) { $ft.Add($d) }
        if ($latCol) { $l = 0.0; if ([double]::TryParse([string]$r.$latCol, [Globalization.NumberStyles]::Float, $inv, [ref]$l) -and $l -gt 0 -and $l -lt 1000) { $lat.Add($l) } }
        if (-not $app) { $app = [string]$r.Application }
    }
    if ($ft.Count) { $ft.RemoveAt(0) }   # o primeiro intervalo não é confiável
    $st = Get-ABFrameStats -Ft $ft.ToArray()
    if (-not $st) { return $null }
    if ($lat.Count -gt 10) {
        $sum = 0.0; foreach ($v in $lat) { $sum += $v }
        $st.Latency = [math]::Round($sum / $lat.Count, 1); $st.LatencySource = $latCol
    } else { $st.Latency = $null; $st.LatencySource = '' }
    $st.Application = $app
    return $st
}

# Roda a captura (bloqueante — chamada em segundo plano pela interface)
function Invoke-ABCapture {
    param($A)
    $pm = Get-ABPresentMonPath
    if (-not $pm) { throw 'PresentMon não está instalado.' }
    $csv = Join-Path $Global:AB_BenchDir "$($A.Id).csv"
    $argList = @('--process_name', "`"$($A.Exe)`"", '--output_file', "`"$csv`"", '--timed', [string]$A.Seconds, '--delay', [string]$A.Delay,
                 '--terminate_after_timed', '--stop_existing_session', '--session_name', 'SoapyBoostBench', '--no_console_stats')
    $p = Start-Process -FilePath $pm -ArgumentList $argList -WindowStyle Hidden -PassThru
    $limit = (Get-Date).AddSeconds([int]$A.Seconds + [int]$A.Delay + 45)
    while (-not $p.HasExited) {
        if ((Get-Date) -gt $limit) { try { $p.Kill() } catch {}; break }
        Start-Sleep -Milliseconds 500
    }
    if (-not (Test-Path $csv)) { throw 'O PresentMon não gerou dados. O jogo estava aberto e renderizando durante a captura?' }
    $st = Read-ABPresentMonCsv -Path $csv
    if (-not $st) { throw 'Poucos quadros capturados. Fique dentro do jogo (não no menu/minimizado) durante a gravação.' }
    $st.Csv = $csv
    return [pscustomobject]$st
}

# ---------------------------------------------------------------------
#  Resultados salvos
# ---------------------------------------------------------------------
function Save-ABBenchResult($r) {
    $path = Join-Path $Global:AB_BenchDir "$($r.Id).json"
    ConvertTo-Json -InputObject $r -Depth 6 -Compress | Set-Content -Path $path -Encoding UTF8
    # plano Grátis: guarda só os últimos resultados
    if ((Get-Command Test-ABPro -ErrorAction SilentlyContinue) -and -not (Test-ABPro)) {
        $all = @(Get-ABBenchResults)
        if ($all.Count -gt $Global:ABFreeBenchKeep) { foreach ($o in $all[$Global:ABFreeBenchKeep..($all.Count - 1)]) { Remove-ABBenchResult ([string]$o.Id) } }
    }
}

function Get-ABBenchResults {
    $out = @()
    foreach ($f in @(Get-ChildItem -Path $Global:AB_BenchDir -Filter '*.json' -ErrorAction SilentlyContinue)) {
        try { $o = Get-Content -Path $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json; if ($o.Id) { $out += $o } } catch {}
    }
    return @($out | Sort-Object { [datetime]$_.Date } -Descending)
}

function Remove-ABBenchResult([string]$Id) {
    foreach ($ext in 'json', 'csv') { Remove-Item -Path (Join-Path $Global:AB_BenchDir "$Id.$ext") -Force -ErrorAction SilentlyContinue }
}

function Get-ABAvg($vals) {
    $v = @($vals | Where-Object { $null -ne $_ -and -not [double]::IsNaN([double]$_) })
    if (-not $v.Count) { return $null }
    return [math]::Round((($v | Measure-Object -Average).Average), 1)
}
function Get-ABMax($vals) {
    $v = @($vals | Where-Object { $null -ne $_ -and -not [double]::IsNaN([double]$_) })
    if (-not $v.Count) { return $null }
    return [math]::Round((($v | Measure-Object -Maximum).Maximum), 1)
}

# Conclusão automática: onde está o gargalo neste teste
function Get-ABBenchVerdict($r, $hz) {
    $v = @()
    $s = $r.Sensors
    if ($s -and $null -ne $s.GpuAvg) {
        if ($s.GpuAvg -ge 90) { $v += "GPU em $($s.GpuAvg)% de uso médio: o limite é a placa de vídeo (é o normal em jogos pesados). Para mais FPS, use DLSS/FSR/XeSS ou reduza sombras, volumétricos e ray tracing." }
        elseif ($s.GpuAvg -lt 75) { $v += "GPU ociosa (só $($s.GpuAvg)% de uso médio): provável gargalo de CPU, RAM ou limitador de FPS. Ative a Sessão de jogo, confira XMP/EXPO, feche apps em segundo plano. Observação: o uso total de CPU pode parecer baixo mesmo com 1 núcleo no limite." }
    }
    if ($s -and $null -ne $s.CpuLimitMax -and $s.CpuLimitMax -ge 10) { $v += "A CPU reduziu o clock durante o teste (limite térmico ou de energia de até $($s.CpuLimitMax)%). Verifique refrigeração, poeira, pasta térmica e plano de energia." }
    if ($s -and $null -ne $s.GpuTempMax -and $s.GpuTempMax -ge 85) { $v += "GPU chegou a $($s.GpuTempMax) °C: a placa pode reduzir o clock. Melhore o fluxo de ar ou ajuste a curva da ventoinha." }
    if ($r.StuttersPerMin -ge 10) { $v += "Muitos engasgos ($($r.StuttersPerMin)/min). Causas comuns: compilação de shaders, VRAM cheia (baixe texturas), jogo em HD mecânico ou apps de fundo." }
    if ($hz -and [math]::Abs($r.AvgFps - $hz) -le 3 -and $r.StdDev -lt 1.5) { $v += "O FPS parece travado em ~$hz (V-Sync ou limitador). Ao comparar otimizações, olhe o 1% low e os engasgos — o FPS médio vai ficar igual." }
    if (-not $v.Count) { $v += 'Sem gargalos evidentes: desempenho equilibrado neste teste.' }
    return $v
}
