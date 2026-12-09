# =====================================================================
#  Soapy Boost — Sensores ao vivo
#  • Contadores PDH em INGLÊS (PdhAddEnglishCounter): funcionam em qualquer idioma do Windows
#  • Temperatura/ventoinha da GPU via D3DKMT (mesma fonte do Gerenciador de Tarefas) — NVIDIA, AMD e Intel
#  • NVIDIA: clock e consumo extras via nvidia-smi (vem com o driver)
# =====================================================================

if (-not ('ABPdh' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;

public class ABPdh : IDisposable
{
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] static extern int PdhOpenQuery(string src, IntPtr user, out IntPtr q);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] static extern int PdhAddEnglishCounter(IntPtr q, string path, IntPtr user, out IntPtr c);
    [DllImport("pdh.dll")] static extern int PdhCollectQueryData(IntPtr q);
    [DllImport("pdh.dll")] static extern int PdhCloseQuery(IntPtr q);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] static extern int PdhGetFormattedCounterArray(IntPtr c, uint fmt, ref uint size, out uint count, IntPtr buf);

    const uint FMT = 0x00000200 | 0x00008000; // PDH_FMT_DOUBLE | PDH_FMT_NOCAP100
    IntPtr query = IntPtr.Zero;
    List<IntPtr> counters = new List<IntPtr>();

    public ABPdh() { PdhOpenQuery(null, IntPtr.Zero, out query); }

    public int Add(string path)
    {
        IntPtr c = IntPtr.Zero;
        if (query == IntPtr.Zero || PdhAddEnglishCounter(query, path, IntPtr.Zero, out c) != 0) c = IntPtr.Zero;
        counters.Add(c);
        return counters.Count - 1;
    }

    public void Collect() { if (query != IntPtr.Zero) PdhCollectQueryData(query); }

    // mode 0 = soma das instâncias, 1 = maior instância. NaN = indisponível
    public double Get(int idx, int mode)
    {
        if (idx < 0 || idx >= counters.Count) return double.NaN;
        IntPtr c = counters[idx];
        if (c == IntPtr.Zero) return double.NaN;
        uint size = 0, count = 0;
        PdhGetFormattedCounterArray(c, FMT, ref size, out count, IntPtr.Zero);
        if (size == 0) return double.NaN;
        IntPtr buf = Marshal.AllocHGlobal((int)size);
        try
        {
            if (PdhGetFormattedCounterArray(c, FMT, ref size, out count, buf) != 0) return double.NaN;
            int stride = IntPtr.Size + 16;
            double sum = 0, max = double.NaN; int ok = 0;
            for (int i = 0; i < count; i++)
            {
                IntPtr item = new IntPtr(buf.ToInt64() + (long)i * stride);
                int st = Marshal.ReadInt32(item, IntPtr.Size);
                if (st != 0 && st != 1) continue;
                double v = BitConverter.Int64BitsToDouble(Marshal.ReadInt64(item, IntPtr.Size + 8));
                sum += v;
                if (double.IsNaN(max) || v > max) max = v;
                ok++;
            }
            if (ok == 0) return double.NaN;
            return mode == 1 ? max : sum;
        }
        finally { Marshal.FreeHGlobal(buf); }
    }

    public void Dispose() { if (query != IntPtr.Zero) PdhCloseQuery(query); query = IntPtr.Zero; }
}

public static class ABGpuKmt
{
    [StructLayout(LayoutKind.Sequential)] struct ENUM2 { public uint NumAdapters; public IntPtr pAdapters; }
    [StructLayout(LayoutKind.Sequential)] struct QAI { public uint hAdapter; public int Type; public IntPtr pData; public uint DataSize; }
    [StructLayout(LayoutKind.Sequential)] struct CLOSE { public uint hAdapter; }
    [DllImport("gdi32.dll")] static extern int D3DKMTEnumAdapters2(ref ENUM2 e);
    [DllImport("gdi32.dll")] static extern int D3DKMTQueryAdapterInfo(ref QAI q);
    [DllImport("gdi32.dll")] static extern int D3DKMTCloseAdapter(ref CLOSE c);

    // Para cada GPU que informa sensores: { temperatura °C, ventoinha RPM, energia % }
    public static double[] Read()
    {
        List<double> res = new List<double>();
        ENUM2 e = new ENUM2();
        try { if (D3DKMTEnumAdapters2(ref e) != 0 || e.NumAdapters == 0 || e.NumAdapters > 32) return res.ToArray(); }
        catch { return res.ToArray(); }
        const int stride = 20; // D3DKMT_ADAPTERINFO
        uint cap = e.NumAdapters + 4;
        IntPtr arr = Marshal.AllocHGlobal((int)(cap * stride));
        try
        {
            e.NumAdapters = cap; e.pAdapters = arr;
            if (D3DKMTEnumAdapters2(ref e) != 0) return res.ToArray();
            for (int i = 0; i < e.NumAdapters && i < cap; i++)
            {
                uint h = (uint)Marshal.ReadInt32(arr, i * stride);
                IntPtr perf = Marshal.AllocHGlobal(128);
                try
                {
                    for (int b = 0; b < 128; b++) Marshal.WriteByte(perf, b, 0);
                    QAI q = new QAI(); q.hAdapter = h; q.Type = 62; q.pData = perf; q.DataSize = 64; // KMTQAITYPE_ADAPTERPERFDATA
                    if (D3DKMTQueryAdapterInfo(ref q) == 0)
                    {
                        uint fan = (uint)Marshal.ReadInt32(perf, 48);
                        uint pow = (uint)Marshal.ReadInt32(perf, 52);
                        uint temp = (uint)Marshal.ReadInt32(perf, 56);
                        if (temp > 0 && temp < 1500) { res.Add(temp / 10.0); res.Add(fan); res.Add(pow / 10.0); }
                    }
                }
                finally { Marshal.FreeHGlobal(perf); }
                CLOSE c = new CLOSE(); c.hAdapter = h;
                try { D3DKMTCloseAdapter(ref c); } catch { }
            }
        }
        finally { Marshal.FreeHGlobal(arr); }
        return res.ToArray();
    }
}

public class ABProcTail
{
    Process p;
    public volatile string Last = null;
    public bool Start(string file, string args)
    {
        try
        {
            ProcessStartInfo si = new ProcessStartInfo(file, args);
            si.UseShellExecute = false; si.RedirectStandardOutput = true; si.CreateNoWindow = true;
            p = new Process(); p.StartInfo = si;
            p.OutputDataReceived += (s, ev) => { if (ev.Data != null && ev.Data.Trim().Length > 0) Last = ev.Data; };
            p.Start(); p.BeginOutputReadLine();
            return true;
        }
        catch { return false; }
    }
    public void Stop() { try { if (p != null && !p.HasExited) p.Kill(); } catch { } }
}
'@
}

function Start-ABSensors {
    if ($Global:ABSens) { return }
    $p = New-Object ABPdh
    $idx = @{
        Util  = $p.Add('\Processor Information(_Total)\% Processor Utility')
        Perf  = $p.Add('\Processor Information(_Total)\% Processor Performance')
        Limit = $p.Add('\Processor Information(_Total)\% Performance Limit')
        Gpu3D = $p.Add('\GPU Engine(*engtype_3D)\Utilization Percentage')
        Vram  = $p.Add('\GPU Adapter Memory(*)\Dedicated Usage')
        Therm = $p.Add('\Thermal Zone Information(*)\Temperature')
    }
    $p.Collect()
    $base = 0
    if ($Global:ABInfo) { $base = [double]$Global:ABInfo.CPU.MaxClock }
    if (-not $base) { try { $base = [double](@(Get-CimInstance Win32_Processor)[0].MaxClockSpeed) } catch {} }
    $nv = $null
    $hasNv = $true
    if ($Global:ABInfo) { $hasNv = [bool](@($Global:ABInfo.GPUs | Where-Object { $_.Vendor -eq 'NVIDIA' }).Count) }
    $smi = @("$env:windir\System32\nvidia-smi.exe", "$env:ProgramFiles\NVIDIA Corporation\NVSMI\nvidia-smi.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($hasNv -and $smi) {
        $nv = New-Object ABProcTail
        [void]$nv.Start($smi, '--query-gpu=temperature.gpu,clocks.gr,utilization.gpu,power.draw,memory.used,memory.total --format=csv,noheader,nounits -lms 1000')
    }
    $Global:ABSens = @{ Pdh = $p; Idx = $idx; Nv = $nv; Base = $base }
}

function Stop-ABSensors {
    $s = $Global:ABSens
    if (-not $s) { return }
    try { if ($s.Nv) { $s.Nv.Stop() } } catch {}
    try { $s.Pdh.Dispose() } catch {}
    $Global:ABSens = $null
}

function ConvertTo-ABNum($v) {
    $d = 0.0
    if ([double]::TryParse(([string]$v).Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { return $d }
    return [double]::NaN
}

# Leitura instantânea de todos os sensores (NaN = indisponível)
function Read-ABSensors {
    # Uma leitura vale para todos (Monitor, contador no jogo, Painel): duas coletas a poucos ms
    # de distância fazem o Windows medir num intervalo minúsculo e a CPU "salta" para 100%.
    if ($Global:ABSensLast -and ((Get-Date) - $Global:ABSensLast.Time).TotalMilliseconds -lt 900) { return $Global:ABSensLast }
    Start-ABSensors
    $s = $Global:ABSens; $p = $s.Pdh; $i = $s.Idx
    $p.Collect()
    $nan = [double]::NaN
    $util = $p.Get($i.Util, 0); if (-not [double]::IsNaN($util)) { $util = [math]::Min(100, $util) }
    $perf = $p.Get($i.Perf, 0)
    $therm = $p.Get($i.Therm, 1)
    $cpuTemp = $nan
    if (-not [double]::IsNaN($therm) -and $therm -gt 200) {
        $cpuTemp = $therm - 273.15
        if ([math]::Abs($cpuTemp - 26.85) -lt 0.2 -or [math]::Abs($cpuTemp - 27.85) -lt 0.2) { $cpuTemp = $nan }   # zona ACPI "fixa"
    }
    $gpu = $p.Get($i.Gpu3D, 0); if (-not [double]::IsNaN($gpu)) { $gpu = [math]::Min(100, $gpu) }
    $vram = $p.Get($i.Vram, 1)
    $mem = [ABNative]::Memory()

    $o = [ordered]@{
        Time = Get-Date
        CpuUsage = $util
        CpuClock = $(if ($s.Base -and -not [double]::IsNaN($perf)) { $s.Base * $perf / 100 } else { $nan })
        # "% Performance Limit" = quanto da performance nominal a CPU pode entregar (100 = sem limite).
        # Guardamos quanto ela está REDUZIDA: 0 = livre, 30 = clock 30% abaixo do normal.
        CpuLimit = $(if ([double]::IsNaN(($lim = $p.Get($i.Limit, 0)))) { [double]::NaN } else { [math]::Max(0, 100 - $lim) })
        CpuTemp = $cpuTemp
        GpuUsage = $gpu
        VramGB = $(if ([double]::IsNaN($vram)) { $nan } else { $vram / 1GB })
        GpuTemp = $nan; GpuFan = $nan; GpuPower = $nan; GpuClock = $nan; GpuWatts = $nan
        RamPct = [double]$mem[2]
        RamUsedGB = ($mem[0] - $mem[1]) / 1GB
    }
    try {
        $k = [ABGpuKmt]::Read()
        if ($k.Count -ge 3) {
            $best = 0
            for ($j = 0; $j -lt $k.Count; $j += 3) { if ($k[$j] -gt $k[$best]) { $best = $j } }
            $o.GpuTemp = $k[$best]; $o.GpuFan = $k[$best + 1]; $o.GpuPower = $k[$best + 2]
        }
    } catch {}
    if ($s.Nv -and $s.Nv.Last) {
        $f = $s.Nv.Last -split ','
        if ($f.Count -ge 6) {
            $t = ConvertTo-ABNum $f[0]; if (-not [double]::IsNaN($t)) { $o.GpuTemp = $t }
            $o.GpuClock = ConvertTo-ABNum $f[1]
            $u = ConvertTo-ABNum $f[2]; if (-not [double]::IsNaN($u)) { $o.GpuUsage = $u }
            $o.GpuWatts = ConvertTo-ABNum $f[3]
            $mu = ConvertTo-ABNum $f[4]; if (-not [double]::IsNaN($mu)) { $o.VramGB = $mu / 1024 }
        }
    }
    $Global:ABSensLast = [pscustomobject]$o
    return $Global:ABSensLast
}

function Format-ABNum($v, [string]$fmt = '{0:N0}', [string]$na = '—') {
    if ($null -eq $v -or [double]::IsNaN([double]$v)) { return $na }
    return ($fmt -f [double]$v)
}
