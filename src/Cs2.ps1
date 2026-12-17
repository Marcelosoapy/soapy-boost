# =====================================================================
#  Soapy Boost — CS2: histórico de partidas Premier e clipes
#  • Dados da partida pelo Game State Integration (GSI), recurso oficial da
#    Valve: o próprio CS2 envia o placar e as suas estatísticas para o app
#    (127.0.0.1). Nada é injetado no jogo nem lido da memória.
#  • Só partidas PREMIER entram no histórico (map.mode = "premier").
#    Competitivo, FACEIT, Gamers Club e servidores da comunidade ficam de fora.
#  • FPS médio e 1% low de cada partida pelo Intel PresentMon.
#  • Clipes: guarda os últimos segundos da tela (encoder da placa de vídeo,
#    pelo ffmpeg) e salva no atalho Ctrl+Alt+C ou sozinho em 3K/4K/ace.
# =====================================================================

if (-not ('ABGsiServer' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.IO;
using System.IO.Pipes;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

// Recebe os POST do CS2 (Game State Integration) em 127.0.0.1 e guarda numa fila
public class ABGsiServer {
    HttpListener l;
    public readonly ConcurrentQueue<string> Queue = new ConcurrentQueue<string>();
    public volatile string Error = null;
    public long Count = 0;
    public bool Start(int port) {
        try {
            l = new HttpListener();
            l.Prefixes.Add("http://127.0.0.1:" + port + "/");
            l.Start();
            var t = new Thread(Loop); t.IsBackground = true; t.Start();
            return true;
        } catch (Exception ex) { Error = ex.Message; return false; }
    }
    void Loop() {
        while (l != null && l.IsListening) {
            try {
                var ctx = l.GetContext();
                string body;
                using (var sr = new StreamReader(ctx.Request.InputStream, Encoding.UTF8)) body = sr.ReadToEnd();
                ctx.Response.StatusCode = 200; ctx.Response.Close();
                if (Queue.Count < 400) Queue.Enqueue(body);
                Interlocked.Increment(ref Count);
            } catch { if (l == null || !l.IsListening) break; }
        }
    }
    public string Next() { string s; return Queue.TryDequeue(out s) ? s : null; }
    public void Stop() { try { if (l != null) { l.Stop(); l.Close(); } } catch { } l = null; }
}

// Som do PC (o que sai nos fones/caixas) por WASAPI loopback, entregue ao ffmpeg por um pipe.
// Quando nada toca o Windows não manda pacotes: preenche com silêncio para o áudio não
// sair do sincronismo com o vídeo.
public class ABLoopback {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumeratorCo { }
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator {
        int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
        int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice endpoint);
    }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice {
        int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    }
    [ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioClient {
        int Initialize(int shareMode, int streamFlags, long bufferDuration, long periodicity, IntPtr format, IntPtr sessionGuid);
        int GetBufferSize(out uint frames);
        int GetStreamLatency(out long latency);
        int GetCurrentPadding(out uint padding);
        int IsFormatSupported(int shareMode, IntPtr format, out IntPtr closest);
        int GetMixFormat(out IntPtr format);
        int GetDevicePeriod(out long def, out long min);
        int Start();
        int Stop();
        int Reset();
        int SetEventHandle(IntPtr h);
        int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object service);
    }
    [ComImport, Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioCaptureClient {
        int GetBuffer(out IntPtr data, out uint frames, out uint flags, out long devicePosition, out long qpcPosition);
        int ReleaseBuffer(uint frames);
        int GetNextPacketSize(out uint frames);
    }

    IAudioClient client; IAudioCaptureClient cap; IntPtr fmt = IntPtr.Zero;
    int channels = 2, bits = 32; bool isFloat = true;
    public int Rate = 48000;
    public volatile string Error = null;
    public volatile bool Silent = false;     // sem dispositivo: manda só silêncio
    volatile bool running;
    NamedPipeServerStream pipe; Thread th;
    public string PipeName;

    // Lê o formato do dispositivo padrão antes de abrir o ffmpeg (ele precisa saber a taxa)
    public bool Prepare(string pipeName) {
        PipeName = pipeName;
        try {
            var en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCo();
            IMMDevice dev; Check(en.GetDefaultAudioEndpoint(0, 0, out dev));
            Guid iid = typeof(IAudioClient).GUID; object o;
            Check(dev.Activate(ref iid, 23, IntPtr.Zero, out o));
            client = (IAudioClient)o;
            Check(client.GetMixFormat(out fmt));
            ushort tag = (ushort)Marshal.ReadInt16(fmt, 0);
            channels = Marshal.ReadInt16(fmt, 2);
            Rate = Marshal.ReadInt32(fmt, 4);
            bits = Marshal.ReadInt16(fmt, 14);
            isFloat = tag == 3;
            if (tag == 0xFFFE) {
                byte[] g = new byte[16]; Marshal.Copy(new IntPtr(fmt.ToInt64() + 24), g, 0, 16);
                isFloat = new Guid(g) == new Guid("00000003-0000-0010-8000-00aa00389b71");
            }
            if (!(isFloat && bits == 32) && !(!isFloat && (bits == 16 || bits == 32))) throw new Exception("formato de áudio não suportado (" + bits + " bits)");
            Check(client.Initialize(0, 0x00020000, 10000000, 0, fmt, IntPtr.Zero));
            Guid ic = typeof(IAudioCaptureClient).GUID; object c;
            Check(client.GetService(ref ic, out c));
            cap = (IAudioCaptureClient)c;
        } catch (Exception ex) { Error = ex.Message; Silent = true; Rate = 48000; }
        pipe = new NamedPipeServerStream(pipeName, PipeDirection.Out, 1, PipeTransmissionMode.Byte, PipeOptions.None, 0, 1 << 20);
        running = true;
        th = new Thread(Run); th.IsBackground = true; th.Start();
        return !Silent;
    }

    static void Check(int hr) { if (hr < 0) Marshal.ThrowExceptionForHR(hr); }

    void Run() {
        try {
            pipe.WaitForConnection();
            if (!Silent) Check(client.Start());
            var sw = System.Diagnostics.Stopwatch.StartNew();
            long written = 0;
            byte[] outBuf = new byte[8 * 48000];
            while (running) {
                Thread.Sleep(10);
                if (!Silent) {
                    uint next; Check(cap.GetNextPacketSize(out next));
                    while (next > 0 && running) {
                        IntPtr data; uint n, flags; long dp, qp;
                        Check(cap.GetBuffer(out data, out n, out flags, out dp, out qp));
                        int need = (int)n * 8;
                        if (outBuf.Length < need) outBuf = new byte[need];
                        if ((flags & 2) != 0) Array.Clear(outBuf, 0, need);
                        else Convert(data, (int)n, outBuf);
                        pipe.Write(outBuf, 0, need);
                        written += n;
                        Check(cap.ReleaseBuffer(n));
                        Check(cap.GetNextPacketSize(out next));
                    }
                }
                long expected = (long)(sw.Elapsed.TotalSeconds * Rate);
                long gap = expected - written - Rate / 50;   // folga de 20 ms
                if (gap > 0) {
                    int g = (int)Math.Min(gap, Rate);
                    int bytes = g * 8;
                    if (outBuf.Length < bytes) outBuf = new byte[bytes];
                    Array.Clear(outBuf, 0, bytes);
                    pipe.Write(outBuf, 0, bytes);
                    written += g;
                }
            }
        } catch (Exception ex) { if (running) Error = ex.Message; }
        finally { try { if (!Silent && client != null) client.Stop(); } catch { } try { pipe.Dispose(); } catch { } }
    }

    // Converte para estéreo float32 (pega os 2 primeiros canais)
    void Convert(IntPtr data, int n, byte[] dst) {
        int step = channels * (bits / 8);
        byte[] src = new byte[n * step];
        Marshal.Copy(data, src, 0, src.Length);
        for (int i = 0; i < n; i++) {
            for (int ch = 0; ch < 2; ch++) {
                int c = channels == 1 ? 0 : ch;
                float v;
                int off = i * step + c * (bits / 8);
                if (isFloat) v = BitConverter.ToSingle(src, off);
                else if (bits == 16) v = BitConverter.ToInt16(src, off) / 32768f;
                else v = BitConverter.ToInt32(src, off) / 2147483648f;
                Buffer.BlockCopy(BitConverter.GetBytes(v), 0, dst, (i * 2 + ch) * 4, 4);
            }
        }
    }

    public void Stop() {
        running = false;
        try { if (pipe != null && !pipe.IsConnected) { using (var c = new NamedPipeClientStream(".", PipeName, PipeDirection.In)) c.Connect(200); } } catch { }
    }
}
'@ -ReferencedAssemblies System.Core
}

# ---------------------------------------------------------------------
#  Constantes e preferências
# ---------------------------------------------------------------------
$Global:AB_Cs2Dir = Join-Path $Global:AB_Data 'cs2'
if (-not (Test-Path $Global:AB_Cs2Dir)) { New-Item -ItemType Directory -Path $Global:AB_Cs2Dir -Force | Out-Null }
$Global:AB_Cs2Matches = Join-Path $Global:AB_Cs2Dir 'premier.json'
$Global:AB_Cs2Port = 21477
$Global:AB_Cs2CfgName = 'gamestate_integration_soapyboost.cfg'
$Global:AB_Cs2Keep = 300

$Global:ABCs2MapNames = @{
    de_ancient = 'Ancient'; de_anubis = 'Anubis'; de_dust2 = 'Dust II'; de_inferno = 'Inferno'; de_mirage = 'Mirage'
    de_nuke = 'Nuke'; de_overpass = 'Overpass'; de_train = 'Train'; de_vertigo = 'Vertigo'; cs_office = 'Office'; cs_italy = 'Italy'
}
function Get-ABCs2MapName([string]$Map) {
    if ($Global:ABCs2MapNames.ContainsKey($Map)) { return $Global:ABCs2MapNames[$Map] }
    $s = $Map -replace '^(de|cs|ar)_', ''
    if (-not $s) { return '?' }
    return $s.Substring(0, 1).ToUpper() + $s.Substring(1)
}

function Get-ABCs2Cfg {
    return [ordered]@{
        Clips    = [bool](Get-ABPref 'Cs2Clips' $false)
        Seconds  = [int](Get-ABPref 'Cs2ClipSeconds' 30)
        Auto     = [string](Get-ABPref 'Cs2ClipAuto' '3')    # 0 = desligado · 3 = 3K+ · 4 = 4K+ · 5 = só ace
        Encoder  = [string](Get-ABPref 'Cs2ClipEncoder' '')
        Folder   = [string](Get-ABPref 'Cs2ClipFolder' (Join-Path ([Environment]::GetFolderPath('MyVideos')) 'Soapy Boost\Clipes CS2'))
    }
}

# ---------------------------------------------------------------------
#  Onde o CS2 está instalado
# ---------------------------------------------------------------------
function Get-ABSteamLibraries {
    $sp = Get-ABReg 'HKCU\Software\Valve\Steam' 'SteamPath'
    if (-not $sp) { $sp = Get-ABReg 'HKLM\SOFTWARE\WOW6432Node\Valve\Steam' 'InstallPath' }
    if (-not $sp) { return @() }
    $root = ([string]$sp.Value) -replace '/', '\'
    $libs = @($root)
    $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) {
        foreach ($m in [regex]::Matches((Get-Content -Path $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') }
    }
    return @($libs | Select-Object -Unique)
}

function Get-ABCs2CfgDir {
    foreach ($lib in @(Get-ABSteamLibraries)) {
        $d = Join-Path $lib 'steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg'
        if (Test-Path -LiteralPath $d) { return $d }
    }
    return $null
}

# ---------------------------------------------------------------------
#  Arquivo de integração (o CS2 lê ao abrir)
# ---------------------------------------------------------------------
function Get-ABCs2Token {
    $t = [string](Get-ABState 'CS2_GSI_TOKEN')
    if (-not $t) { $t = [guid]::NewGuid().ToString('N'); Set-ABState 'CS2_GSI_TOKEN' $t }
    return $t
}

function Get-ABCs2GsiText([string]$Token, [int]$Port) {
    return @"
"Soapy Boost"
{
    "uri"       "http://127.0.0.1:$Port/"
    "timeout"   "1.1"
    "buffer"    "0.1"
    "throttle"  "0.25"
    "heartbeat" "15.0"
    "auth"
    {
        "token" "$Token"
    }
    "data"
    {
        "provider"           "1"
        "map"                "1"
        "round"              "1"
        "player_id"          "1"
        "player_state"       "1"
        "player_match_stats" "1"
    }
}
"@
}

function Test-ABCs2GsiInstalled {
    $d = Get-ABCs2CfgDir
    if (-not $d) { return $false }
    $f = Join-Path $d $Global:AB_Cs2CfgName
    if (-not (Test-Path -LiteralPath $f)) { return $false }
    return ((Get-Content -LiteralPath $f -Raw) -match [regex]::Escape((Get-ABCs2Token)))
}

function Install-ABCs2Gsi {
    $d = Get-ABCs2CfgDir
    if (-not $d) { throw 'Não encontrei o CS2 em nenhuma biblioteca da Steam.' }
    $f = Join-Path $d $Global:AB_Cs2CfgName
    [IO.File]::WriteAllText($f, (Get-ABCs2GsiText (Get-ABCs2Token) $Global:AB_Cs2Port), (New-Object Text.UTF8Encoding($false)))
    Write-ABLog "CS2: integração GSI instalada em $f"
    return $f
}

function Uninstall-ABCs2Gsi {
    $d = Get-ABCs2CfgDir
    if ($d) { Remove-Item -LiteralPath (Join-Path $d $Global:AB_Cs2CfgName) -Force -ErrorAction SilentlyContinue }
}

# ---------------------------------------------------------------------
#  Histórico salvo
# ---------------------------------------------------------------------
function Get-ABCs2Matches {
    $a = Read-ABJsonFile $Global:AB_Cs2Matches
    if (-not $a) { return @() }
    return @($a | Where-Object { $_ -and $_.Id } | Sort-Object { [datetime]$_.Date } -Descending)
}

function Save-ABCs2Match($m) {
    $o = [pscustomobject]$m
    $list = @(Get-ABCs2Matches | Where-Object { $_.Id -ne $o.Id })
    $list = @($o) + $list
    if ($list.Count -gt $Global:AB_Cs2Keep) { $list = $list[0..($Global:AB_Cs2Keep - 1)] }
    Write-ABJsonFile $Global:AB_Cs2Matches @($list)
}

function Remove-ABCs2Match([string]$Id) {
    Write-ABJsonFile $Global:AB_Cs2Matches @(Get-ABCs2Matches | Where-Object { $_.Id -ne $Id })
}

# Resumo das últimas N partidas terminadas
function Get-ABCs2Summary($List, [int]$Last = 20) {
    $done = @($List | Where-Object { $_.Result -in 'W', 'L', 'D' } | Select-Object -First $Last)
    if (-not $done.Count) { return $null }
    $w = @($done | Where-Object { $_.Result -eq 'W' }).Count
    $k = 0; $d = 0; $fps = @(); $low = @()
    foreach ($m in $done) { $k += [int]$m.K; $d += [int]$m.D; if ($m.Fps) { $fps += [double]$m.Fps }; if ($m.Low) { $low += [double]$m.Low } }
    return [pscustomobject]@{
        Count = $done.Count; Wins = $w; WinRate = [math]::Round(100 * $w / $done.Count)
        KD = $(if ($d) { [math]::Round($k / $d, 2) } else { [double]$k })
        Fps = $(if ($fps.Count) { [math]::Round(($fps | Measure-Object -Average).Average) } else { $null })
        Low = $(if ($low.Count) { [math]::Round(($low | Measure-Object -Average).Average) } else { $null })
    }
}

# ---------------------------------------------------------------------
#  Leitura do GSI: máquina de estados da partida
#  Recebe o JSON já convertido e devolve eventos:
#    @{ Type = 'start' }  @{ Type = 'live' }  @{ Type = 'pause' }
#    @{ Type = 'clip'; Kills = n }  @{ Type = 'end'; Match = ... }  @{ Type = 'other'; Mode = ... }
# ---------------------------------------------------------------------
function New-ABCs2Live { return @{ Match = $null; LastMode = ''; LastAt = $null; Phase = ''; RoundPhase = ''; RoundKills = 0; Pending = $null; MapSeen = $null } }

function New-ABCs2MatchRecord([string]$Map, [datetime]$Now) {
    return [ordered]@{
        Id = [guid]::NewGuid().ToString('N').Substring(0, 12); Date = $Now.ToString('o'); Map = $Map; Mode = 'premier'
        Result = ''; Team = ''; My = 0; Their = 0; Rounds = 0
        K = 0; A = 0; D = 0; Mvp = 0; Score = 0; K3 = 0; K4 = 0; K5 = 0
        Fps = $null; Low = $null; Minutes = 0; Clips = @(); Ended = ''
    }
}

function Complete-ABCs2Match($live, [string]$Result, [datetime]$Now) {
    $m = $live.Match
    if (-not $m) { return $null }
    $m.Result = $Result
    $m.Ended = $Now.ToString('o')
    try { $m.Minutes = [math]::Round(($Now - [datetime]$m.Date).TotalMinutes) } catch {}
    $live.Match = $null; $live.Pending = $null; $live.RoundKills = 0
    return $m
}

function Update-ABCs2Gsi($live, $g, [datetime]$Now, [string]$Token, [int]$AutoKills = 3) {
    $ev = New-Object System.Collections.Generic.List[object]
    if ($Token -and (-not $g.auth -or [string]$g.auth.token -ne $Token)) { return $ev }
    $live.LastAt = $Now
    $me = [string]$g.provider.steamid
    $map = $g.map

    # Clipe automático pendente: salva 6 s depois da última eliminação, no fim da rodada ou quando você morre
    if ($live.Pending) {
        $isMe = ($g.player -and [string]$g.player.steamid -eq $me)
        $roundOver = ($g.round -and [string]$g.round.phase -eq 'over')
        if ($roundOver -or -not $isMe -or ($Now - $live.Pending.At).TotalSeconds -ge 6) {
            $ev.Add(@{ Type = 'clip'; Kills = $live.Pending.Kills })
            $live.Pending = $null
        }
    }

    if (-not $map) {
        # no menu: se saiu da partida, ela fica aberta (dá para reconectar); fecha depois de 20 min fora
        if ($live.Match -and $live.MapSeen -and ($Now - $live.MapSeen).TotalMinutes -ge 20) {
            $done = Complete-ABCs2Match $live 'X' $Now
            if ($done) { $ev.Add(@{ Type = 'end'; Match = $done }) }
        }
        if ($live.Phase -eq 'live') { $ev.Add(@{ Type = 'pause' }) }
        $live.Phase = ''
        return $ev
    }

    $mode = [string]$map.mode
    $live.LastMode = $mode
    if ($mode -ne 'premier') {
        if ($live.Match) {
            $done = Complete-ABCs2Match $live 'X' $Now
            if ($done) { $ev.Add(@{ Type = 'end'; Match = $done }) }
        }
        $ev.Add(@{ Type = 'other'; Mode = $mode })
        $live.Phase = [string]$map.phase
        return $ev
    }
    $live.MapSeen = $Now
    $phase = [string]$map.phase
    $mapName = [string]$map.name

    # nova partida: primeira vez, outro mapa ou voltou ao aquecimento depois de rodadas jogadas
    $m = $live.Match
    if ($m -and ($m.Map -ne $mapName -or ($phase -eq 'warmup' -and $m.Rounds -gt 0) -or $m.Result)) {
        $done = Complete-ABCs2Match $live 'X' $Now
        if ($done) { $ev.Add(@{ Type = 'end'; Match = $done }) }
        $m = $null
    }
    if (-not $m) {
        if ($phase -eq 'gameover') { $live.Phase = $phase; return $ev }   # já acabou quando o app viu
        $m = New-ABCs2MatchRecord $mapName $Now
        $live.Match = $m
        $ev.Add(@{ Type = 'start' })
    }

    $ct = [int]$map.team_ct.score; $tt = [int]$map.team_t.score
    $m.Rounds = [int]$map.round

    # suas estatísticas (quando o "player" é você; morto, o GSI mostra quem você está assistindo)
    $isMe = ($g.player -and [string]$g.player.steamid -eq $me)
    if ($isMe) {
        $p = $g.player
        if ($p.team) { $m.Team = [string]$p.team }
        if ($p.match_stats) {
            $m.K = [int]$p.match_stats.kills; $m.A = [int]$p.match_stats.assists; $m.D = [int]$p.match_stats.deaths
            $m.Mvp = [int]$p.match_stats.mvps; $m.Score = [int]$p.match_stats.score
        }
        if ($p.state -and $null -ne $p.state.round_kills) {
            $rk = [int]$p.state.round_kills
            if ($rk -gt $live.RoundKills) {
                $live.RoundKills = $rk
                if ($AutoKills -gt 0 -and $rk -ge $AutoKills -and $phase -eq 'live') { $live.Pending = @{ Kills = $rk; At = $Now } }
            }
        }
    }
    if ($m.Team -eq 'CT') { $m.My = $ct; $m.Their = $tt } elseif ($m.Team -eq 'T') { $m.My = $tt; $m.Their = $ct }

    # fim de rodada: conta 3K/4K/ace
    $rp = $(if ($g.round) { [string]$g.round.phase } else { '' })
    if ($rp -eq 'over' -and $live.RoundPhase -ne 'over') {
        if ($live.RoundKills -ge 5) { $m.K5++ } elseif ($live.RoundKills -eq 4) { $m.K4++ } elseif ($live.RoundKills -eq 3) { $m.K3++ }
    }
    if ($rp -eq 'freezetime' -and $live.RoundPhase -ne 'freezetime') { $live.RoundKills = 0 }
    $live.RoundPhase = $rp

    if ($phase -eq 'live' -and $live.Phase -ne 'live') { $ev.Add(@{ Type = 'live' }) }
    if ($phase -ne 'live' -and $live.Phase -eq 'live') { $ev.Add(@{ Type = 'pause' }) }
    $live.Phase = $phase

    if ($phase -eq 'gameover') {
        if ($live.Pending) { $ev.Add(@{ Type = 'clip'; Kills = $live.Pending.Kills }); $live.Pending = $null }
        $res = $(if (-not $m.Team) { 'X' } elseif ($m.My -gt $m.Their) { 'W' } elseif ($m.My -lt $m.Their) { 'L' } else { 'D' })
        $done = Complete-ABCs2Match $live $res $Now
        if ($done) { $ev.Add(@{ Type = 'end'; Match = $done }) }
    }
    return $ev
}

# Pendente que venceu sem novo envio do jogo (o GSI manda a cada 15 s quando nada muda)
function Test-ABCs2PendingDue($live, [datetime]$Now) {
    if ($live.Pending -and ($Now - $live.Pending.At).TotalSeconds -ge 6) {
        $k = $live.Pending.Kills; $live.Pending = $null
        return $k
    }
    return 0
}

# ---------------------------------------------------------------------
#  ffmpeg (gravação dos clipes)
# ---------------------------------------------------------------------
function Get-ABFfmpegPath {
    $f = Join-Path $Global:AB_Tools 'ffmpeg\bin\ffmpeg.exe'
    if (Test-Path -LiteralPath $f) { return $f }
    return $null
}

# Baixa a versão LGPL do ffmpeg (builds oficiais BtbN, GitHub): ~80 MB, uma vez só
function Install-ABFfmpeg {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $hdr = @{ 'User-Agent' = 'SoapyBoost'; 'Accept' = 'application/vnd.github+json' }
    $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/BtbN/FFmpeg-Builds/releases/latest' -Headers $hdr -UseBasicParsing -ErrorAction Stop
    $assets = @($rel.assets | Where-Object { $_.name -match '^ffmpeg-n(\d+)\.(\d+)-latest-win64-lgpl-shared-[\d\.]+\.zip$' } |
        Sort-Object { [int]([regex]::Match($_.name, '^ffmpeg-n(\d+)').Groups[1].Value) * 100 + [int]([regex]::Match($_.name, '^ffmpeg-n\d+\.(\d+)').Groups[1].Value) } -Descending)
    if (-not $assets.Count) { throw 'Não encontrei o ffmpeg para Windows nas versões oficiais.' }
    $a = $assets[0]
    $zip = Join-Path $env:TEMP $a.name
    Invoke-WebRequest -Uri $a.browser_download_url -OutFile $zip -UseBasicParsing -ErrorAction Stop
    $tmp = Join-Path $env:TEMP ('sb-ffmpeg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $tmp)
    $bin = Get-ChildItem -Path $tmp -Recurse -Directory -Filter 'bin' | Select-Object -First 1
    if (-not $bin -or -not (Test-Path (Join-Path $bin.FullName 'ffmpeg.exe'))) { throw 'O pacote do ffmpeg veio sem o ffmpeg.exe.' }
    $dest = Join-Path $Global:AB_Tools 'ffmpeg\bin'
    if (Test-Path $dest) { Remove-Item -Path $dest -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    Copy-Item -Path (Join-Path $bin.FullName '*') -Destination $dest -Recurse -Force
    Remove-Item -Path $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -Path $zip -Force -ErrorAction SilentlyContinue
    Write-ABLog "ffmpeg instalado: $($a.name)"
    return $a.name
}

# Parâmetros de cada encoder de vídeo da placa (nenhum usa a CPU)
$Global:ABClipEncoders = [ordered]@{
    nvenc = @{ Name = 'NVIDIA NVENC'; Args = '-c:v h264_nvenc -preset p4 -tune ll -rc vbr -b:v 25M -maxrate 40M -bufsize 50M -g 60 -bf 0' }
    amf   = @{ Name = 'AMD AMF'; Args = '-c:v h264_amf -usage lowlatency -quality speed -rc vbr_peak -b:v 25M -maxrate 40M -g 60 -bf 0' }
    qsv   = @{ Name = 'Intel Quick Sync'; Args = '-vf hwdownload,format=bgra -c:v h264_qsv -preset veryfast -b:v 25M -maxrate 40M -g 60' }
}

# Testa os encoders com 1 segundo de captura de tela e devolve o primeiro que funciona
function Find-ABClipEncoder([string]$Ffmpeg) {
    foreach ($k in $Global:ABClipEncoders.Keys) {
        $out = Join-Path $env:TEMP "sb-enc-$k.txt"
        $arg = "-hide_banner -loglevel error -nostdin -f lavfi -i ddagrab=output_idx=0:framerate=30:draw_mouse=0 -frames:v 30 $($Global:ABClipEncoders[$k].Args) -f null -"
        try {
            $p = Start-Process -FilePath $Ffmpeg -ArgumentList $arg -WindowStyle Hidden -PassThru -RedirectStandardError $out
            if (-not $p.WaitForExit(15000)) { try { $p.Kill() } catch {}; continue }
            if ($p.ExitCode -eq 0) { return $k }
            Write-ABLog "Clipes: encoder $k indisponível: $((Get-Content $out -Raw -ErrorAction SilentlyContinue) -replace '\s+', ' ')" 'AVISO'
        } catch { Write-ABLog "Clipes: teste do encoder $k falhou: $($_.Exception.Message)" 'AVISO' }
    }
    return ''
}

# Escolhe os segmentos que cobrem os últimos $Seconds a partir da lista CSV do ffmpeg
function Select-ABClipSegments([string[]]$CsvLines, [int]$Seconds) {
    $segs = @()
    foreach ($l in $CsvLines) {
        $p = $l.Split(',')
        if ($p.Count -lt 3) { continue }
        $s = 0.0; $e = 0.0
        if (-not [double]::TryParse($p[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$s)) { continue }
        if (-not [double]::TryParse($p[2], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$e)) { continue }
        $segs += [pscustomobject]@{ File = $p[0].Trim('"'); Start = $s; End = $e }
    }
    if (-not $segs.Count) { return @() }
    $segs = @($segs | Sort-Object End)
    $last = $segs[$segs.Count - 1].End
    return @($segs | Where-Object { $_.End -gt ($last - $Seconds) })
}

function Get-ABClipBufDir { return (Join-Path $env:TEMP 'SoapyBoostClip\buf') }

function Test-ABClipRing { return [bool]($Global:ABClipProc -and -not $Global:ABClipProc.HasExited) }

function Start-ABClipRing {
    if (Test-ABClipRing) { return $true }
    $ff = Get-ABFfmpegPath
    $cfg = Get-ABCs2Cfg
    if (-not $ff -or -not $cfg.Encoder -or -not $Global:ABClipEncoders.Contains($cfg.Encoder)) { return $false }
    $dir = Get-ABClipBufDir
    if (Test-Path $dir) { Remove-Item -Path $dir -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $wrap = [int]([math]::Ceiling($cfg.Seconds / 2) + 6)
    $pipeName = "SoapyBoostClipAudio_$PID"
    $lb = New-Object ABLoopback
    $hasAudio = $true
    try { [void]$lb.Prepare($pipeName) } catch { $hasAudio = $false; Write-ABLog "Clipes: áudio indisponível: $($_.Exception.Message)" 'AVISO' }
    if ($lb.Error) { Write-ABLog "Clipes: sem áudio do PC ($($lb.Error)); gravando com silêncio." 'AVISO' }
    $vin = '-f lavfi -i ddagrab=output_idx=0:framerate=60:draw_mouse=0'
    $ain = $(if ($hasAudio) { "-thread_queue_size 4096 -f f32le -ar $($lb.Rate) -ac 2 -i \\.\pipe\$pipeName" } else { '' })
    $map = $(if ($hasAudio) { '-map 0:v -map 1:a -c:a aac -b:a 160k' } else { '-map 0:v' })
    $seg = "-f segment -segment_time 2 -segment_wrap $wrap -segment_list buf.csv -segment_list_type csv -segment_list_size $wrap -reset_timestamps 1 -segment_format mpegts seg%03d.ts"
    # cabeçalho do vídeo em todo quadro-chave: cada segmento abre sozinho (qualquer encoder)
    $arg = "-hide_banner -loglevel error -nostdin $vin $ain $map $($Global:ABClipEncoders[$cfg.Encoder].Args) -bsf:v dump_extra=freq=keyframe $seg"
    try {
        $p = Start-Process -FilePath $ff -ArgumentList $arg -WorkingDirectory $dir -WindowStyle Hidden -PassThru -RedirectStandardError (Join-Path $dir 'ffmpeg.log')
        try { $p.PriorityClass = 'BelowNormal' } catch {}
        $Global:ABClipProc = $p; $Global:ABClipAudio = $lb
        Write-ABLog "Clipes: gravação contínua ligada ($($Global:ABClipEncoders[$cfg.Encoder].Name), $($cfg.Seconds) s, áudio $(if ($hasAudio -and -not $lb.Silent) { "$($lb.Rate) Hz" } else { 'silencioso' }))."
        return $true
    } catch {
        try { $lb.Stop() } catch {}
        Write-ABLog "Clipes: não foi possível iniciar o ffmpeg: $($_.Exception.Message)" 'ERRO'
        return $false
    }
}

function Stop-ABClipRing {
    try { if ($Global:ABClipProc -and -not $Global:ABClipProc.HasExited) { $Global:ABClipProc.Kill() } } catch {}
    try { if ($Global:ABClipAudio) { $Global:ABClipAudio.Stop() } } catch {}
    $Global:ABClipProc = $null; $Global:ABClipAudio = $null
}

function Get-ABClipName([string]$Label) {
    $map = ''
    if ($Global:ABCs2Live -and $Global:ABCs2Live.Match) { $map = ' ' + (Get-ABCs2MapName $Global:ABCs2Live.Match.Map) }
    $lbl = $(if ($Label) { " $Label" } else { '' })
    return ('CS2 {0:yyyy-MM-dd HH-mm-ss}{1}{2}.mp4' -f (Get-Date), $map, $lbl)
}

# Junta os segmentos dos últimos segundos num .mp4 (sem recodificar)
function Save-ABClipNow([string]$Label) {
    $ff = Get-ABFfmpegPath
    $dir = Get-ABClipBufDir
    $csv = Join-Path $dir 'buf.csv'
    if (-not $ff -or -not (Test-ABClipRing) -or -not (Test-Path $csv)) { return $null }
    $cfg = Get-ABCs2Cfg
    $lines = @(Get-Content -Path $csv -ErrorAction SilentlyContinue)
    $segs = @(Select-ABClipSegments $lines $cfg.Seconds)
    if (-not $segs.Count) { return $null }
    $job = Join-Path $env:TEMP ('SoapyBoostClip\job-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $job -Force | Out-Null
    $list = @()
    foreach ($s in $segs) {
        $src = Join-Path $dir $s.File
        if (-not (Test-Path $src)) { continue }
        Copy-Item -Path $src -Destination (Join-Path $job $s.File) -Force
        $list += "file '$($s.File)'"
    }
    if (-not $list.Count) { return $null }
    Set-Content -Path (Join-Path $job 'list.txt') -Value $list -Encoding ASCII
    if (-not (Test-Path $cfg.Folder)) { New-Item -ItemType Directory -Path $cfg.Folder -Force | Out-Null }
    $out = Join-Path $cfg.Folder (Get-ABClipName $Label)
    $arg = "-hide_banner -loglevel error -nostdin -y -f concat -safe 0 -i list.txt -c copy -movflags +faststart `"$out`""
    $p = Start-Process -FilePath $ff -ArgumentList $arg -WorkingDirectory $job -WindowStyle Hidden -PassThru
    $item = @{ Proc = $p; Job = $job; Out = $out; MatchId = $(if ($Global:ABCs2Live.Match) { $Global:ABCs2Live.Match.Id } else { '' }) }
    [void]$Global:ABClipSaves.Add($item)
    return $out
}

# Pede um clipe: espera o segmento atual fechar (~2,5 s) para incluir o lance
function Request-ABClip([string]$Label) {
    if (-not (Test-ABClipRing)) {
        try { [System.Media.SystemSounds]::Hand.Play() } catch {}
        Write-ABLog 'Clipes: pedido de clipe sem gravação ativa (ligue os clipes e abra o CS2).' 'AVISO'
        return
    }
    $Global:ABClipQueue.Add(@{ Label = $Label; At = (Get-Date).AddSeconds(2.5) })
}

function Invoke-ABClipQueue {
    $now = Get-Date
    foreach ($q in @($Global:ABClipQueue)) {
        if ($q.At -gt $now) { continue }
        [void]$Global:ABClipQueue.Remove($q)
        $out = $null
        try { $out = Save-ABClipNow $q.Label } catch { Write-ABLog "Clipes: falha ao salvar: $($_.Exception.Message)" 'ERRO' }
        if ($out) { try { [System.Media.SystemSounds]::Asterisk.Play() } catch {} }
    }
    foreach ($s in @($Global:ABClipSaves)) {
        if (-not $s.Proc.HasExited) { continue }
        [void]$Global:ABClipSaves.Remove($s)
        Remove-Item -Path $s.Job -Recurse -Force -ErrorAction SilentlyContinue
        if ($s.Proc.ExitCode -eq 0 -and (Test-Path -LiteralPath $s.Out)) {
            Write-ABLog "Clipes: salvo $($s.Out)"
            Add-ABCs2ClipToMatch $s.MatchId $s.Out
        } else { Write-ABLog "Clipes: o ffmpeg não conseguiu juntar o clipe ($($s.Out))." 'ERRO' }
    }
}

function Add-ABCs2ClipToMatch([string]$MatchId, [string]$Path) {
    if (-not $MatchId) { return }
    $live = $Global:ABCs2Live
    if ($live.Match -and $live.Match.Id -eq $MatchId) { $live.Match.Clips = @($live.Match.Clips) + $Path; return }
    $m = @(Get-ABCs2Matches | Where-Object { $_.Id -eq $MatchId })[0]
    if ($m) { $m.Clips = @(@($m.Clips) + $Path | Where-Object { $_ }); Save-ABCs2Match $m }
}

# ---------------------------------------------------------------------
#  FPS da partida (sessão própria do PresentMon, só durante a partida Premier)
# ---------------------------------------------------------------------
function Get-ABCs2Pid {
    $p = Get-Process -Name 'cs2' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p) { return $p.Id }
    return 0
}

function Start-ABCs2Fps {
    if ($Global:ABCs2Fc) { return }
    $pm = Get-ABPresentMonPath
    if (-not $pm) {
        if (-not $Global:ABCs2PmAsked -and (Get-Command Start-ABJob -ErrorAction SilentlyContinue)) {
            $Global:ABCs2PmAsked = $true
            Start-ABJob 'Baixando o medidor de FPS…' { Install-ABPresentMon } $null { param($r, $e, $c) if ($e) { Write-ABLog "CS2: PresentMon indisponível: $e" 'AVISO' } }
        }
        return
    }
    $fc = New-Object ABFrameCounter
    $fc.SessionName = 'SoapyBoostCS2'
    if (-not $fc.Start($pm)) { Write-ABLog "CS2: medidor de FPS não iniciou: $($fc.Error)" 'AVISO'; return }
    $Global:ABCs2Fc = $fc
}

function Stop-ABCs2Fps {
    try { if ($Global:ABCs2Fc) { $Global:ABCs2Fc.Stop() } } catch {}
    $Global:ABCs2Fc = $null
}

# ---------------------------------------------------------------------
#  Ciclo (1x por segundo, na janela principal)
# ---------------------------------------------------------------------
function Invoke-ABCs2Event($e) {
    $live = $Global:ABCs2Live
    switch ($e.Type) {
        'start' { Write-ABLog "CS2: partida Premier começou ($($live.Match.Map))." ; Start-ABCs2Fps }
        'live' {
            Start-ABCs2Fps
            $cp = Get-ABCs2Pid
            if ($Global:ABCs2Fc -and $cp) {
                if ($Global:ABCs2Fc.AccumPid -ne $cp) { $Global:ABCs2Fc.AccumStart($cp) } else { $Global:ABCs2Fc.AccumOn = $true }
            }
        }
        'pause' { if ($Global:ABCs2Fc) { $Global:ABCs2Fc.AccumOn = $false } }
        'clip' {
            $lbl = $(switch ([int]$e.Kills) { 3 { '3K' } 4 { '4K' } default { if ([int]$e.Kills -ge 5) { 'ACE' } else { "$($e.Kills)K" } } })
            Request-ABClip $lbl
        }
        'end' {
            $m = $e.Match
            if ($Global:ABCs2Fc) {
                $r = $Global:ABCs2Fc.AccumResult()
                if (-not [double]::IsNaN($r[0])) { $m.Fps = [math]::Round($r[0]); $m.Low = [math]::Round($r[1]) }
                Stop-ABCs2Fps
            }
            if ($m.Rounds -gt 0 -or $m.Result -in 'W', 'L', 'D') {
                Save-ABCs2Match $m
                Write-ABLog "CS2: partida salva — $($m.Map) $($m.My)x$($m.Their) ($($m.Result)), $($m.K)/$($m.A)/$($m.D), FPS $($m.Fps) / 1% $($m.Low)."
                if ($Global:ABCurrentPage -eq 'cs2') { try { Show-ABPage 'cs2' } catch {} }
            }
            Remove-ABState 'CS2_OPEN'
        }
        'other' { }
    }
}

function Invoke-ABCs2Tick {
    if (-not $Global:ABCs2Server) { return }
    $now = Get-Date
    $cfg = Get-ABCs2Cfg
    $auto = $(if ($cfg.Clips) { [int]$cfg.Auto } else { 0 })
    $tok = Get-ABCs2Token
    $n = 0
    while ($n -lt 40) {
        $s = $Global:ABCs2Server.Next()
        if ($null -eq $s) { break }
        $n++
        $g = $null
        try { $g = $s | ConvertFrom-Json } catch { continue }
        $evs = Update-ABCs2Gsi $Global:ABCs2Live $g $now $tok $auto
        foreach ($e in $evs) { try { Invoke-ABCs2Event $e } catch { Write-ABLog "CS2: $($_.Exception.Message)" 'AVISO' } }
    }
    $k = Test-ABCs2PendingDue $Global:ABCs2Live $now
    if ($k) { Invoke-ABCs2Event @{ Type = 'clip'; Kills = $k } }
    if ($n -and $Global:ABCs2Live.Match) {
        if (-not $Global:ABCs2SavedAt -or ($now - $Global:ABCs2SavedAt).TotalSeconds -ge 20) {
            $Global:ABCs2SavedAt = $now
            try { Set-ABState 'CS2_OPEN' ($Global:ABCs2Live.Match | ConvertTo-Json -Depth 4 -Compress) } catch {}
        }
    }

    # a cada 3 s: CS2 aberto? liga/desliga a gravação dos clipes
    if (-not $Global:ABCs2ProcAt -or ($now - $Global:ABCs2ProcAt).TotalSeconds -ge 3) {
        $Global:ABCs2ProcAt = $now
        $running = [bool](Get-ABCs2Pid)
        if ($running -and $cfg.Clips -and -not (Test-ABClipRing)) {
            if (-not $Global:ABClipRetryAt -or $now -ge $Global:ABClipRetryAt) {
                if (-not (Start-ABClipRing)) { $Global:ABClipRetryAt = $now.AddMinutes(2) }
            }
        }
        if ((-not $running -or -not $cfg.Clips) -and (Test-ABClipRing) -and -not $Global:ABClipQueue.Count -and -not $Global:ABClipSaves.Count) { Stop-ABClipRing }
        if (-not $running -and $Global:ABCs2Live.Match) {
            # o jogo fechou no meio da partida
            $done = Complete-ABCs2Match $Global:ABCs2Live 'X' $now
            if ($done) { Invoke-ABCs2Event @{ Type = 'end'; Match = $done } }
        }
        if (-not $running -and $Global:ABCs2Fc) { Stop-ABCs2Fps }
    }
    Invoke-ABClipQueue
}

function Initialize-ABCs2 {
    $Global:ABCs2Live = New-ABCs2Live
    $Global:ABClipQueue = New-Object System.Collections.ArrayList
    $Global:ABClipSaves = New-Object System.Collections.ArrayList
    # partida que estava aberta quando o app fechou
    $open = [string](Get-ABState 'CS2_OPEN')
    if ($open) {
        try {
            $o = $open | ConvertFrom-Json
            $h = [ordered]@{}; foreach ($p in $o.PSObject.Properties) { $h[$p.Name] = $p.Value }
            $h.Clips = @($h.Clips | Where-Object { $_ })
            $Global:ABCs2Live.Match = $h; $Global:ABCs2Live.MapSeen = Get-Date
        } catch {}
    }
    $srv = New-Object ABGsiServer
    if ($srv.Start($Global:AB_Cs2Port)) { $Global:ABCs2Server = $srv }
    else { Write-ABLog "CS2: não foi possível escutar a porta $($Global:AB_Cs2Port): $($srv.Error)" 'AVISO' }
    # mantém o arquivo de integração em dia (ex.: CS2 reinstalado em outra biblioteca)
    try { if ((Get-ABCs2CfgDir) -and -not (Test-ABCs2GsiInstalled)) { [void](Install-ABCs2Gsi) } } catch { Write-ABLog "CS2: $($_.Exception.Message)" 'AVISO' }

    $Global:ABCs2Timer = New-Object System.Windows.Threading.DispatcherTimer
    $Global:ABCs2Timer.Interval = [TimeSpan]::FromMilliseconds(500)
    $Global:ABCs2Timer.Add_Tick({ try { Invoke-ABCs2Tick } catch { Write-ABLog "CS2: $($_.Exception.Message)" 'AVISO' } })
    $Global:ABCs2Timer.Start()
    try {
        # Ctrl (2) + Alt (1) + C (0x43): salvar clipe
        $Global:ABClipKey = New-Object ABHotkeyId(0x5B03, 3, 0x43)
        if (-not $Global:ABClipKey.Ok) { Write-ABLog 'Atalho Ctrl+Alt+C já está em uso por outro programa.' 'AVISO' }
        $Global:ABClipKeyTimer = New-Object System.Windows.Threading.DispatcherTimer
        $Global:ABClipKeyTimer.Interval = [TimeSpan]::FromMilliseconds(200)
        $Global:ABClipKeyTimer.Add_Tick({ if ($Global:ABClipKey -and $Global:ABClipKey.Pressed) { $Global:ABClipKey.Pressed = $false; if ((Get-ABCs2Cfg).Clips) { Request-ABClip '' } } })
        $Global:ABClipKeyTimer.Start()
    } catch { Write-ABLog "Atalho de clipe indisponível: $($_.Exception.Message)" 'AVISO' }
}

function Exit-ABCs2 {
    try { $Global:ABCs2Timer.Stop() } catch {}
    try { $Global:ABClipKeyTimer.Stop() } catch {}
    try { if ($Global:ABClipKey) { $Global:ABClipKey.Dispose(); $Global:ABClipKey = $null } } catch {}
    try { if ($Global:ABCs2Live -and $Global:ABCs2Live.Match) { Set-ABState 'CS2_OPEN' ($Global:ABCs2Live.Match | ConvertTo-Json -Depth 4 -Compress) } } catch {}
    Stop-ABClipRing
    Stop-ABCs2Fps
    try { if ($Global:ABCs2Server) { $Global:ABCs2Server.Stop() } } catch {}
}
