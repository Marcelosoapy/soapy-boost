# =====================================================================
#  Soapy Boost — Teste de rede para jogos e DNS mais rápido
#  Mede por conexão TCP (porta 443), que funciona mesmo onde o "ping" (ICMP) é bloqueado.
# =====================================================================

$Global:ABNetTargets = @(
    @{ Name = 'Data center São Paulo (AWS)'; Host = 'dynamodb.sa-east-1.amazonaws.com'; Note = 'Mesma região dos servidores brasileiros de Fortnite, Valorant, LoL e da maioria dos jogos online.' }
    @{ Name = 'Cloudflare (mais próximo)'; Host = '1.1.1.1'; Note = 'Mede a qualidade da sua conexão até a internet "de fora" da operadora.' }
    @{ Name = 'Google (mais próximo)'; Host = '8.8.8.8'; Note = 'Segunda referência independente.' }
    @{ Name = 'Steam / Valve'; Host = 'store.steampowered.com'; Note = 'Rede de distribuição da Steam (downloads e serviços).' }
)

$Global:ABDnsServers = @(
    @{ Name = 'Cloudflare'; Ip = '1.1.1.1'; Ip2 = '1.0.0.1' }
    @{ Name = 'Google'; Ip = '8.8.8.8'; Ip2 = '8.8.4.4' }
    @{ Name = 'Quad9'; Ip = '9.9.9.9'; Ip2 = '149.112.112.112' }
    @{ Name = 'OpenDNS'; Ip = '208.67.222.222'; Ip2 = '208.67.220.220' }
)

function Measure-ABTcp([string]$HostName, [int]$Port = 443, [int]$Count = 12, [int]$TimeoutMs = 1500) {
    $times = New-Object System.Collections.ArrayList
    $fail = 0
    $ip = $null
    try { $ip = @([System.Net.Dns]::GetHostAddresses($HostName) | Where-Object { $_.AddressFamily -eq 'InterNetwork' })[0] } catch {}
    if (-not $ip) { return [pscustomobject]@{ Ok = $false; Avg = $null; Min = $null; Jitter = $null; Loss = 100 } }
    for ($i = 0; $i -lt $Count; $i++) {
        $c = New-Object System.Net.Sockets.TcpClient
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $t = $c.ConnectAsync($ip, $Port)
            if ($t.Wait($TimeoutMs) -and $c.Connected) { $sw.Stop(); [void]$times.Add($sw.Elapsed.TotalMilliseconds) } else { $fail++ }
        } catch { $fail++ } finally { $c.Close() }
        Start-Sleep -Milliseconds 120
    }
    if (-not $times.Count) { return [pscustomobject]@{ Ok = $false; Avg = $null; Min = $null; Jitter = $null; Loss = 100 } }
    # descarta a primeira (inclui aquecimento) quando há amostras suficientes
    $arr = @($times); if ($arr.Count -gt 4) { $arr = $arr[1..($arr.Count - 1)] }
    $jit = 0; for ($j = 1; $j -lt $arr.Count; $j++) { $jit += [math]::Abs($arr[$j] - $arr[$j - 1]) }
    if ($arr.Count -gt 1) { $jit = $jit / ($arr.Count - 1) }
    return [pscustomobject]@{
        Ok = $true; Avg = [math]::Round(($arr | Measure-Object -Average).Average, 1); Min = [math]::Round(($arr | Measure-Object -Minimum).Minimum, 1)
        Jitter = [math]::Round($jit, 1); Loss = [math]::Round(100 * $fail / $Count)
    }
}

function Get-ABActiveDns {
    $a = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })[0]
    if (-not $a) { return @() }
    return @((Get-DnsClientServerAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)
}

function Measure-ABDns([string]$Server) {
    $names = @('www.google.com', 'store.steampowered.com', 'www.epicgames.com', 'auth.riotgames.com', 'discord.com', 'www.youtube.com')
    $t = New-Object System.Collections.ArrayList; $fail = 0
    foreach ($n in $names) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try { [void](Resolve-DnsName -Name $n -Server $Server -Type A -DnsOnly -NoHostsFile -QuickTimeout -ErrorAction Stop); $sw.Stop(); [void]$t.Add($sw.Elapsed.TotalMilliseconds) } catch { $fail++ }
    }
    if (-not $t.Count) { return $null }
    $s = @($t | Sort-Object); return [math]::Round($s[[int][math]::Floor($s.Count / 2)], 1)   # mediana
}

# Roda o teste completo (em segundo plano)
function Invoke-ABNetTest {
    $res = [ordered]@{ Targets = @(); Dns = @(); Current = @(Get-ABActiveDns); When = (Get-Date).ToString('s') }
    foreach ($t in $Global:ABNetTargets) {
        $m = Measure-ABTcp $t.Host
        $res.Targets += [pscustomobject]@{ Name = $t.Name; Note = $t.Note; Ok = $m.Ok; Avg = $m.Avg; Min = $m.Min; Jitter = $m.Jitter; Loss = $m.Loss }
    }
    $list = @()
    foreach ($ip in $res.Current) { if ($ip) { $list += @{ Name = 'Atual (sua rede)'; Ip = $ip; Ip2 = ''; Current = $true }; break } }
    $list += $Global:ABDnsServers
    foreach ($d in $list) {
        $ms = Measure-ABDns $d.Ip
        $res.Dns += [pscustomobject]@{ Name = $d.Name; Ip = $d.Ip; Ip2 = $d.Ip2; Ms = $ms; Current = [bool]$d.Current }
    }
    return [pscustomobject]$res
}

# Diagnóstico em linguagem simples
function Get-ABNetVerdict($r) {
    $v = @()
    $sp = @($r.Targets)[0]
    if (-not $sp.Ok) { $v += 'Não foi possível medir a conexão até São Paulo (sem internet ou bloqueado por firewall).'; return $v }
    $bestJit = (@($r.Targets | Where-Object { $_.Ok }) | Measure-Object -Property Jitter -Minimum).Minimum
    if ($sp.Avg -le 15) { $v += "Latência até São Paulo: $($sp.Avg) ms — excelente." }
    elseif ($sp.Avg -le 40) { $v += "Latência até São Paulo: $($sp.Avg) ms — boa. A distância física até SP explica a maior parte." }
    else { $v += "Latência até São Paulo: $($sp.Avg) ms — alta. Se você mora perto de SP, verifique Wi-Fi, roteador e operadora." }
    if ($bestJit -ge 8) { $v += "Variação (jitter) de $bestJit ms: a conexão oscila. Causas comuns: Wi-Fi, alguém baixando/assistindo vídeo na rede ou roteador sobrecarregado. Cabo de rede resolve na maioria dos casos." }
    if (@($r.Targets | Where-Object { $_.Ok -and $_.Loss -gt 0 }).Count) { $v += 'Houve perda de conexões no teste: em jogos isso aparece como "teleporte" e tiros que não registram. Teste com cabo e reinicie o roteador.' }
    $wifi = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and ($_.MediaType -match '802\.11' -or $_.InterfaceDescription -match 'Wi-?Fi|Wireless') }).Count
    if ($wifi) { $v += 'Você está no Wi-Fi. Para jogos competitivos, o cabo de rede reduz jitter e perda mais do que qualquer ajuste de software.' }
    $cur = @($r.Dns | Where-Object { $_.Current })[0]
    $best = @($r.Dns | Where-Object { $null -ne $_.Ms -and -not $_.Current } | Sort-Object Ms)[0]
    if ($best -and $cur -and $null -ne $cur.Ms -and $best.Ms -lt ($cur.Ms * 0.7) -and ($cur.Ms - $best.Ms) -ge 5) {
        $v += "O DNS $($best.Name) respondeu em $($best.Ms) ms contra $($cur.Ms) ms do atual. Trocar acelera login, matchmaking e downloads (não muda o ping dentro da partida)."
    } elseif ($cur -and $null -ne $cur.Ms) { $v += "Seu DNS atual já está rápido ($($cur.Ms) ms): não precisa trocar." }
    return $v
}

# Troca o DNS (mesmo backup usado pela otimização "DNS rápido", então desfazer funciona igual)
function Set-ABDnsServers([string]$Ip1, [string]$Ip2) {
    $ads = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' })
    if (-not $ads.Count) { throw 'Nenhum adaptador de rede conectado.' }
    foreach ($a in $ads) {
        $key = "DNS|$($a.InterfaceAlias)"
        if (-not $Global:ABState.ContainsKey($key)) {
            $ns = Get-ABReg "HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($a.InterfaceGuid)" 'NameServer'
            Set-ABState $key @{ Static = $(if ($ns) { [string]$ns.Value } else { '' }) }
        }
        Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses @($Ip1, $Ip2 | Where-Object { $_ }) -ErrorAction Stop
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    Add-ABHistory 'net_dns_pick' 'apply' "DNS trocado para $Ip1"
    Write-ABLog "DNS trocado para $Ip1 / $Ip2"
}

function Restore-ABDnsServers {
    $t = Get-ABTweak 'net_dns'
    if ($t -and $t.Revert) { & $t.Revert }
    Add-ABHistory 'net_dns_pick' 'revert' 'DNS original restaurado'
}
