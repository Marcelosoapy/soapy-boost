# =====================================================================
#  Soapy Boost — Teste de estresse (CPU, RAM, SSD e GPU)
#  • CPU: um thread por núcleo lógico fazendo conta em ponto flutuante sem parar
#  • RAM: grava padrões em boa parte da memória livre e confere (acha erro de XMP/overclock)
#  • SSD: grava 1 arquivo temporário e lê em pontos aleatórios sem cache do Windows
#    (só leitura depois da gravação inicial: não gasta a vida útil do SSD)
#  • GPU: shader de computação via Direct3D 11 (mesma API dos jogos), sem driver extra
#  Tudo em modo usuário: nada instalado, nada que anti-cheat bloqueie.
# =====================================================================

if (-not ('ABStress' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class ABStress
{
    static volatile bool run;
    static List<Thread> threads = new List<Thread>();
    static double sink;

    public static long CpuMflop;
    public static int CpuThreads;
    public static long RamBytes, RamErrors, RamAllocMB, RamTargetMB;   // RamBytes = gravados + conferidos
    public static int RamPasses;
    public static string RamError;
    public static long SsdBytes;
    public static string SsdPhase = "", SsdError;
    public static long GpuMflop;
    public static string GpuName = "", GpuError;
    public static bool GpuActive;
    public static bool Running { get { return run; } }

    public static void Start(bool cpu, bool ram, bool ssd, bool gpu, long ramMB, string ssdPath, int ssdMB, bool softwareGpu)
    {
        if (run) return;
        CpuMflop = 0; CpuThreads = 0; RamBytes = 0; RamErrors = 0; RamAllocMB = 0; RamTargetMB = ramMB; RamPasses = 0; RamError = null;
        SsdBytes = 0; SsdPhase = ""; SsdError = null; GpuMflop = 0; GpuName = ""; GpuError = null; GpuActive = false;
        threads.Clear();
        run = true;
        if (cpu)
        {
            int n = Environment.ProcessorCount;
            CpuThreads = n;
            for (int i = 0; i < n; i++) Spawn(CpuWork, i, ThreadPriority.BelowNormal);
        }
        if (ram && ramMB > 0) Spawn(RamWork, ramMB, ThreadPriority.Normal);
        if (ssd) Spawn(SsdWork, new object[] { ssdPath, ssdMB }, ThreadPriority.Normal);
        if (gpu) Spawn(GpuWork, softwareGpu, ThreadPriority.Normal);
    }

    static void Spawn(ParameterizedThreadStart fn, object arg, ThreadPriority pr)
    {
        Thread t = new Thread(fn);
        t.IsBackground = true;
        t.Priority = pr;
        threads.Add(t);
        t.Start(arg);
    }

    public static void Stop()
    {
        run = false;
        foreach (Thread t in threads) { try { t.Join(3000); } catch { } }
        threads.Clear();
        GC.Collect();
        GC.WaitForPendingFinalizers();
        GC.Collect();
    }

    // ---------- CPU: 8 cadeias independentes de multiplicação+soma ----------
    static void CpuWork(object o)
    {
        int s = (int)o;
        double x0 = 1.0 + s * 1e-6, x1 = x0 + 0.1, x2 = x0 + 0.2, x3 = x0 + 0.3, x4 = x0 + 0.4, x5 = x0 + 0.5, x6 = x0 + 0.6, x7 = x0 + 0.7;
        const double m = 0.99999999, k = 1e-8;
        while (run)
        {
            for (int i = 0; i < 250000; i++)
            {
                x0 = x0 * m + k; x1 = x1 * m + k; x2 = x2 * m + k; x3 = x3 * m + k;
                x4 = x4 * m + k; x5 = x5 * m + k; x6 = x6 * m + k; x7 = x7 * m + k;
            }
            Interlocked.Add(ref CpuMflop, 4);
        }
        sink += x0 + x1 + x2 + x3 + x4 + x5 + x6 + x7;
    }

    // ---------- RAM: grava tudo, depois confere tudo (padrão muda a cada passada) ----------
    static void RamWork(object o)
    {
        long target = (long)o;
        const int CH = 8 * 1024 * 1024; // 8M longs = 64 MB
        List<long[]> chunks = new List<long[]>();
        try
        {
            while (run && RamAllocMB + 64 <= target)
            {
                long[] a;
                try { a = new long[CH]; } catch (OutOfMemoryException) { break; }
                chunks.Add(a);
                RamAllocMB += 64;
            }
            if (chunks.Count == 0) { RamError = "sem memória livre para testar"; return; }
            ulong pass = 0;
            while (run)
            {
                ulong pat = 0x9E3779B97F4A7C15UL * (pass + 1) ^ ((pass & 1) == 0 ? 0UL : 0xFFFFFFFFFFFFFFFFUL);
                for (int c = 0; c < chunks.Count && run; c++)
                {
                    long[] a = chunks[c];
                    ulong b = pat + (ulong)c * 0x632BE59BD9B4E019UL;
                    for (int i = 0; i < a.Length; i++) a[i] = (long)(b ^ ((ulong)i * 0xD6E8FEB86659FD93UL));
                    Interlocked.Add(ref RamBytes, (long)a.Length * 8);
                }
                for (int c = 0; c < chunks.Count && run; c++)
                {
                    long[] a = chunks[c];
                    ulong b = pat + (ulong)c * 0x632BE59BD9B4E019UL;
                    long bad = 0;
                    for (int i = 0; i < a.Length; i++) if (a[i] != (long)(b ^ ((ulong)i * 0xD6E8FEB86659FD93UL))) bad++;
                    if (bad > 0) Interlocked.Add(ref RamErrors, bad);
                    Interlocked.Add(ref RamBytes, (long)a.Length * 8);
                }
                if (run) { RamPasses++; pass++; }
            }
        }
        catch (Exception e) { RamError = e.Message; }
        finally { chunks.Clear(); }
    }

    // ---------- SSD ----------
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr sec, uint disp, uint flags, IntPtr tmpl);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool WriteFile(SafeFileHandle h, IntPtr buf, uint n, out uint done, IntPtr ov);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool ReadFile(SafeFileHandle h, IntPtr buf, uint n, out uint done, IntPtr ov);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetFilePointerEx(SafeFileHandle h, long dist, out long pos, uint method);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr VirtualAlloc(IntPtr addr, UIntPtr size, uint type, uint protect);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool VirtualFree(IntPtr addr, UIntPtr size, uint type);

    static void SsdWork(object o)
    {
        object[] a = (object[])o;
        string path = (string)a[0];
        int mb = (int)a[1];
        const int BS = 4 * 1024 * 1024;
        int blocks = Math.Max(1, mb / 4);
        IntPtr buf = IntPtr.Zero;
        SafeFileHandle h = null;
        try
        {
            buf = VirtualAlloc(IntPtr.Zero, (UIntPtr)BS, 0x3000, 0x04);
            if (buf == IntPtr.Zero) throw new Exception("VirtualAlloc falhou");
            byte[] rnd = new byte[BS];
            new Random().NextBytes(rnd);
            Marshal.Copy(rnd, 0, buf, BS);
            // sem cache do Windows + grava direto + apaga sozinho ao fechar (mesmo se o app cair)
            h = CreateFileW(path, 0xC0000000, 0, IntPtr.Zero, 2, 0x20000000 | 0x80000000 | 0x04000000, IntPtr.Zero);
            if (h.IsInvalid) throw new Exception("não foi possível criar o arquivo de teste (erro " + Marshal.GetLastWin32Error() + ")");
            SsdPhase = "gravando";
            uint done;
            for (int i = 0; i < blocks && run; i++)
            {
                if (!WriteFile(h, buf, BS, out done, IntPtr.Zero)) throw new Exception("falha ao gravar (erro " + Marshal.GetLastWin32Error() + ")");
                Interlocked.Add(ref SsdBytes, done);
            }
            SsdPhase = "lendo";
            Random r = new Random();
            long pos;
            while (run)
            {
                long off = (long)r.Next(blocks) * BS;
                if (!SetFilePointerEx(h, off, out pos, 0)) throw new Exception("falha ao posicionar (erro " + Marshal.GetLastWin32Error() + ")");
                if (!ReadFile(h, buf, BS, out done, IntPtr.Zero)) throw new Exception("falha ao ler (erro " + Marshal.GetLastWin32Error() + ")");
                Interlocked.Add(ref SsdBytes, done);
            }
        }
        catch (Exception e) { SsdError = e.Message; }
        finally
        {
            if (h != null) h.Dispose();
            if (buf != IntPtr.Zero) VirtualFree(buf, UIntPtr.Zero, 0x8000);
            SsdPhase = "";
        }
    }

    // ---------- GPU: Direct3D 11 compute ----------
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct ADESC
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Desc;
        public uint Vendor, Device, SubSys, Rev;
        public UIntPtr DedVid, DedSys, Shared;
        public uint LuidLow; public int LuidHigh;
    }
    [StructLayout(LayoutKind.Sequential)] struct BUFDESC { public uint ByteWidth; public int Usage; public uint Bind, Cpu, Misc, Stride; }
    [StructLayout(LayoutKind.Sequential)] struct UAVDESC { public uint Format, Dim, First, Num, Flags; }
    [StructLayout(LayoutKind.Sequential)] struct QDESC { public int Query; public uint Misc; }

    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate uint ReleaseD(IntPtr self);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int EnumAdaptersD(IntPtr self, uint i, out IntPtr ad);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int GetDescD(IntPtr self, out ADESC d);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate IntPtr BlobPtrD(IntPtr self);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate UIntPtr BlobSizeD(IntPtr self);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int CreateBufferD(IntPtr self, ref BUFDESC d, IntPtr init, out IntPtr buf);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int CreateUavD(IntPtr self, IntPtr res, ref UAVDESC d, out IntPtr uav);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int CreateCsD(IntPtr self, IntPtr code, UIntPtr len, IntPtr link, out IntPtr cs);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int CreateQueryD(IntPtr self, ref QDESC d, out IntPtr q);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void CsSetShaderD(IntPtr self, IntPtr cs, IntPtr inst, uint n);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void CsSetUavD(IntPtr self, uint start, uint n, ref IntPtr uav, IntPtr counts);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void DispatchD(IntPtr self, uint x, uint y, uint z);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void EndD(IntPtr self, IntPtr q);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int GetDataD(IntPtr self, IntPtr q, IntPtr data, uint size, uint flags);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void FlushD(IntPtr self);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate void ClearStateD(IntPtr self);

    [DllImport("dxgi.dll")] static extern int CreateDXGIFactory(ref Guid riid, out IntPtr f);
    [DllImport("d3d11.dll")] static extern int D3D11CreateDevice(IntPtr ad, int type, IntPtr sw, uint flags, IntPtr levels, uint nlev, uint sdk, out IntPtr dev, out int lvl, out IntPtr ctx);
    [DllImport("d3dcompiler_47.dll", CharSet = CharSet.Ansi)]
    static extern int D3DCompile(byte[] src, UIntPtr len, string name, IntPtr defs, IntPtr inc, string entry, string target, uint f1, uint f2, out IntPtr code, out IntPtr err);

    static T Fn<T>(IntPtr obj, int idx) where T : class
    {
        IntPtr vt = Marshal.ReadIntPtr(obj);
        return (T)(object)Marshal.GetDelegateForFunctionPointer(Marshal.ReadIntPtr(vt, idx * IntPtr.Size), typeof(T));
    }
    static void Rel(IntPtr p) { if (p != IntPtr.Zero) { try { Fn<ReleaseD>(p, 2)(p); } catch { } } }
    static void Chk(int hr, string what) { if (hr < 0) throw new Exception(what + " falhou (0x" + hr.ToString("X8") + ")"); }

    const string HLSL =
        "RWStructuredBuffer<float> o : register(u0);\n" +
        "[numthreads(256,1,1)]\n" +
        "void main(uint3 id : SV_DispatchThreadID)\n" +
        "{\n" +
        "  float a = id.x * 1e-6f, b = a + 0.1f, c = a + 0.2f, d = a + 0.3f, e = a + 0.4f, f = a + 0.5f, g = a + 0.6f, h = a + 0.7f;\n" +
        "  [loop] for (uint i = 0; i < 2048; i++) {\n" +
        "    a = mad(a, 0.9999f, 0.0001f); b = mad(b, 0.9999f, 0.0001f); c = mad(c, 0.9999f, 0.0001f); d = mad(d, 0.9999f, 0.0001f);\n" +
        "    e = mad(e, 0.9999f, 0.0001f); f = mad(f, 0.9999f, 0.0001f); g = mad(g, 0.9999f, 0.0001f); h = mad(h, 0.9999f, 0.0001f);\n" +
        "  }\n" +
        "  o[id.x & 1048575] = a + b + c + d + e + f + g + h;\n" +
        "}\n";
    const uint GROUPS = 1024;                                   // 1024 x 256 threads por Dispatch
    const long MFLOP_PER_DISPATCH = 1024L * 256 * 2048 * 8 * 2 / 1000000;

    // Escolhe a placa com mais VRAM dedicada (em notebook com 2 GPUs, a dedicada)
    public static string PickAdapter(out IntPtr adapter)
    {
        adapter = IntPtr.Zero;
        Guid iid = new Guid("7b7166ec-21c7-44ae-b21a-c9ae321ae369");
        IntPtr fac;
        if (CreateDXGIFactory(ref iid, out fac) < 0) return "";
        string best = ""; ulong bestMem = 0;
        try
        {
            for (uint i = 0; i < 16; i++)
            {
                IntPtr ad;
                if (Fn<EnumAdaptersD>(fac, 7)(fac, i, out ad) < 0) break;
                ADESC d;
                bool keep = false;
                if (Fn<GetDescD>(ad, 8)(ad, out d) >= 0 && d.Vendor != 0x1414)
                {
                    ulong mem = d.DedVid.ToUInt64();
                    if (adapter == IntPtr.Zero || mem > bestMem) { Rel(adapter); adapter = ad; bestMem = mem; best = d.Desc; keep = true; }
                }
                if (!keep) Rel(ad);
            }
        }
        finally { Rel(fac); }
        return best;
    }

    static void GpuWork(object o)
    {
        bool software = (bool)o;
        IntPtr ad = IntPtr.Zero, dev = IntPtr.Zero, ctx = IntPtr.Zero, code = IntPtr.Zero, err = IntPtr.Zero, cs = IntPtr.Zero, buf = IntPtr.Zero, uav = IntPtr.Zero;
        IntPtr[] q = new IntPtr[2];
        IntPtr res = Marshal.AllocHGlobal(8);
        try
        {
            int lvl;
            if (software)
            {
                GpuName = "WARP (software)";
                Chk(D3D11CreateDevice(IntPtr.Zero, 5, IntPtr.Zero, 0, IntPtr.Zero, 0, 7, out dev, out lvl, out ctx), "D3D11CreateDevice");
            }
            else
            {
                GpuName = PickAdapter(out ad);
                if (ad == IntPtr.Zero) throw new Exception("nenhuma placa de vídeo compatível encontrada");
                Chk(D3D11CreateDevice(ad, 0, IntPtr.Zero, 0, IntPtr.Zero, 0, 7, out dev, out lvl, out ctx), "D3D11CreateDevice");
            }
            if (lvl < 0xb000) throw new Exception("a placa não suporta DirectX 11");

            byte[] src = Encoding.ASCII.GetBytes(HLSL);
            int hr = D3DCompile(src, (UIntPtr)src.Length, "soapy", IntPtr.Zero, IntPtr.Zero, "main", "cs_5_0", 0, 0, out code, out err);
            if (hr < 0)
            {
                string m = err != IntPtr.Zero ? Marshal.PtrToStringAnsi(Fn<BlobPtrD>(err, 3)(err)) : "";
                throw new Exception("shader: " + m);
            }
            Chk(Fn<CreateCsD>(dev, 18)(dev, Fn<BlobPtrD>(code, 3)(code), Fn<BlobSizeD>(code, 4)(code), IntPtr.Zero, out cs), "CreateComputeShader");

            BUFDESC bd = new BUFDESC();
            bd.ByteWidth = 1048576 * 4; bd.Usage = 0; bd.Bind = 0x80; bd.Misc = 0x40; bd.Stride = 4;
            Chk(Fn<CreateBufferD>(dev, 3)(dev, ref bd, IntPtr.Zero, out buf), "CreateBuffer");
            UAVDESC ud = new UAVDESC();
            ud.Format = 0; ud.Dim = 1; ud.First = 0; ud.Num = 1048576; ud.Flags = 0;
            Chk(Fn<CreateUavD>(dev, 8)(dev, buf, ref ud, out uav), "CreateUnorderedAccessView");
            QDESC qd = new QDESC();
            for (int i = 0; i < 2; i++) Chk(Fn<CreateQueryD>(dev, 24)(dev, ref qd, out q[i]), "CreateQuery");

            CsSetShaderD setCs = Fn<CsSetShaderD>(ctx, 69);
            CsSetUavD setUav = Fn<CsSetUavD>(ctx, 68);
            DispatchD dispatch = Fn<DispatchD>(ctx, 41);
            EndD end = Fn<EndD>(ctx, 28);
            GetDataD getData = Fn<GetDataD>(ctx, 29);
            FlushD flush = Fn<FlushD>(ctx, 111);
            setCs(ctx, cs, IntPtr.Zero, 0);
            setUav(ctx, 0, 1, ref uav, IntPtr.Zero);

            // Dois lotes na fila: enquanto um termina, o outro já está rodando (GPU sempre ocupada).
            // Cada Dispatch é curto (milissegundos), longe do limite de 2 s em que o Windows reinicia o driver.
            int[] k = new int[] { 1, 1 };
            int kk = 1;
            Stopwatch sw = Stopwatch.StartNew();
            for (int b = 0; b < 2; b++) { for (int j = 0; j < kk; j++) dispatch(ctx, GROUPS, 1, 1); end(ctx, q[b]); }
            flush(ctx);
            GpuActive = true;
            int cur = 0;
            long last = sw.ElapsedMilliseconds;
            while (run)
            {
                int w = 0;
                while (run && (w = getData(ctx, q[cur], res, 4, 0)) == 1) Thread.Sleep(1);
                if (w < 0) throw new Exception("a GPU parou de responder (0x" + w.ToString("X8") + ")");
                if (!run) break;
                Interlocked.Add(ref GpuMflop, MFLOP_PER_DISPATCH * k[cur]);
                long now = sw.ElapsedMilliseconds;
                long dt = now - last; last = now;
                if (dt < 25 && kk < 4096) kk *= 2;
                else if (dt > 90 && kk > 1) kk /= 2;
                k[cur] = kk;
                for (int j = 0; j < kk; j++) dispatch(ctx, GROUPS, 1, 1);
                end(ctx, q[cur]);
                flush(ctx);
                cur ^= 1;
            }
            // espera a fila esvaziar antes de soltar os recursos
            for (int b = 0; b < 2; b++) { int t = 0; while (getData(ctx, q[b], res, 4, 0) == 1 && t++ < 3000) Thread.Sleep(1); }
            try { Fn<ClearStateD>(ctx, 110)(ctx); } catch { }
        }
        catch (Exception e) { GpuError = e.Message; }
        finally
        {
            GpuActive = false;
            Rel(q[0]); Rel(q[1]); Rel(uav); Rel(buf); Rel(cs); Rel(code); Rel(err); Rel(ctx); Rel(dev); Rel(ad);
            Marshal.FreeHGlobal(res);
        }
    }
}
'@
}

$Global:ABStressLimits = @{ GpuTemp = 90; CpuTemp = 95; SsdTemp = 75 }

# Temperatura do disco onde está o arquivo de teste (SMART). Leva ~1 s: roda fora da interface.
function Start-ABStressSsdTempPoll {
    $r = $Global:ABStressRun
    if (-not $r -or ($r.SsdPoll -and -not $r.SsdPoll.H.IsCompleted)) { return }
    if ($r.SsdPoll) {
        try { $v = @($r.SsdPoll.PS.EndInvoke($r.SsdPoll.H)); if ($v.Count -and $null -ne $v[0]) { $r.SsdTemp = [double]$v[0] } } catch {}
        try { $r.SsdPoll.PS.Dispose() } catch {}
        $r.SsdPoll = $null
    }
    $ps = [powershell]::Create()
    [void]$ps.AddScript({
        param($letter)
        try {
            $n = (Get-Partition -DriveLetter $letter -ErrorAction Stop | Get-Disk -ErrorAction Stop).Number
            $pd = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { [string]$_.DeviceId -eq [string]$n })[0]
            $t = ($pd | Get-StorageReliabilityCounter -ErrorAction Stop).Temperature
            if ($t -gt 0) { $t }
        } catch {}
    }).AddArgument($r.Drive)
    $r.SsdPoll = @{ PS = $ps; H = $ps.BeginInvoke() }
    $r.SsdPollAt = Get-Date
}

function Get-ABStressRamTargetMB {
    $m = [ABNative]::Memory()
    $avail = [double]$m[1] / 1MB
    # 65% do que está livre agora: carga pesada sem empurrar o Windows para o arquivo de paginação
    return [long]([math]::Max(0, [math]::Floor($avail * 0.65 / 64) * 64))
}

function Start-ABStress {
    param([bool]$Cpu, [bool]$Ram, [bool]$Ssd, [bool]$Gpu, [int]$Minutes = 10, [switch]$SoftwareGpu)
    if ([ABStress]::Running) { return 'já existe um teste rodando' }
    if (-not ($Cpu -or $Ram -or $Ssd -or $Gpu)) { return 'escolha pelo menos um componente' }
    $i = $Global:ABInfo
    if ($i -and $i.Power.Laptop -and $i.Power.OnBattery) { return 'notebook na bateria: ligue na tomada para fazer o teste' }
    $ramMB = 0
    if ($Ram) { $ramMB = Get-ABStressRamTargetMB; if ($ramMB -lt 256) { return 'pouca memória livre para testar a RAM (feche alguns programas)' } }
    $drive = ([IO.Path]::GetPathRoot($env:TEMP)).Substring(0, 1)
    $path = Join-Path $env:TEMP 'soapyboost-estresse.tmp'
    $ssdMB = 1024
    if ($Ssd) {
        try { $free = (New-Object IO.DriveInfo $drive).AvailableFreeSpace / 1MB } catch { $free = 0 }
        if ($free -lt ($ssdMB + 2048)) { return "pouco espaço livre no disco $($drive): (precisa de 3 GB)" }
        Remove-Item $path -Force -ErrorAction SilentlyContinue
    }
    Start-ABSensors
    [ABStress]::Start($Cpu, $Ram, $Ssd, $Gpu, $ramMB, $path, $ssdMB, [bool]$SoftwareGpu)
    $Global:ABStressRun = @{
        Start = Get-Date; Minutes = $Minutes; Cpu = $Cpu; Ram = $Ram; Ssd = $Ssd; Gpu = $Gpu; Drive = $drive
        Prev = @{ T = Get-Date; Cpu = 0L; Ssd = 0L; Gpu = 0L }
        Rate = @{ Cpu = [double]::NaN; Ssd = [double]::NaN; Gpu = [double]::NaN }
        Stat = @{}; SsdTemp = [double]::NaN; SsdPoll = $null; SsdPollAt = [datetime]::MinValue; BatAt = Get-Date
        Reason = $null
    }
    if ($Ssd) { Start-ABStressSsdTempPoll }
    if (-not $Global:ABStressTimer) {
        $Global:ABStressTimer = New-Object System.Windows.Threading.DispatcherTimer
        $Global:ABStressTimer.Interval = [TimeSpan]::FromSeconds(1)
        $Global:ABStressTimer.Add_Tick({ try { Invoke-ABStressTick } catch { Write-ABLog "Teste de estresse: $($_.Exception.Message)" 'ERRO' } })
    }
    $Global:ABStressTimer.Start()
    Write-ABLog "Teste de estresse iniciado: CPU=$Cpu RAM=$Ram ($ramMB MB) SSD=$Ssd GPU=$Gpu, $Minutes min"
    return $null
}

function Add-ABStressStat([string]$Key, $v) {
    if ($null -eq $v -or [double]::IsNaN([double]$v)) { return }
    $st = $Global:ABStressRun.Stat
    if (-not $st.Contains($Key)) { $st[$Key] = @{ Min = [double]$v; Max = [double]$v; Sum = 0.0; N = 0 } }
    $e = $st[$Key]
    if ($v -lt $e.Min) { $e.Min = [double]$v }
    if ($v -gt $e.Max) { $e.Max = [double]$v }
    $e.Sum += [double]$v; $e.N++
}

function Invoke-ABStressTick {
    $r = $Global:ABStressRun
    if (-not $r) { $Global:ABStressTimer.Stop(); return }
    $s = Read-ABSensors
    $now = Get-Date
    $el = ($now - $r.Start).TotalSeconds
    $dt = ($now - $r.Prev.T).TotalSeconds
    if ($dt -gt 0.3) {
        $c = [ABStress]::CpuMflop; $d = [ABStress]::SsdBytes; $g = [ABStress]::GpuMflop
        $r.Rate.Cpu = ($c - $r.Prev.Cpu) / $dt / 1000            # GFLOPS
        $r.Rate.Ssd = ($d - $r.Prev.Ssd) / $dt / 1MB             # MB/s
        $r.Rate.Gpu = ($g - $r.Prev.Gpu) / $dt / 1000            # GFLOPS
        $r.Prev = @{ T = $now; Cpu = $c; Ssd = $d; Gpu = $g }
    }
    if ($el -ge 5) {   # os primeiros segundos são aquecimento
        if ($r.Cpu) { Add-ABStressStat 'CpuClock' $s.CpuClock; Add-ABStressStat 'CpuLimit' $s.CpuLimit; Add-ABStressStat 'CpuTemp' $s.CpuTemp; Add-ABStressStat 'CpuUsage' $s.CpuUsage; Add-ABStressStat 'CpuRate' $r.Rate.Cpu }
        if ($r.Gpu) { Add-ABStressStat 'GpuTemp' $s.GpuTemp; Add-ABStressStat 'GpuClock' $s.GpuClock; Add-ABStressStat 'GpuUsage' $s.GpuUsage; Add-ABStressStat 'GpuWatts' $s.GpuWatts; Add-ABStressStat 'GpuFan' $s.GpuFan; if ([ABStress]::GpuActive) { Add-ABStressStat 'GpuRate' $r.Rate.Gpu } }
        if ($r.Ram) { Add-ABStressStat 'RamPct' $s.RamPct }
        if ($r.Ssd -and [ABStress]::SsdPhase -eq 'lendo') { Add-ABStressStat 'SsdRate' $r.Rate.Ssd }
    }
    if ($r.Ssd) {
        if (($now - $r.SsdPollAt).TotalSeconds -ge 10) { Start-ABStressSsdTempPoll }
        Add-ABStressStat 'SsdTemp' $r.SsdTemp
    }
    $lim = $Global:ABStressLimits
    if ($r.Gpu -and -not [double]::IsNaN($s.GpuTemp) -and $s.GpuTemp -ge $lim.GpuTemp) { Stop-ABStress "a placa de vídeo chegou a $([math]::Round($s.GpuTemp)) °C (limite de segurança: $($lim.GpuTemp) °C)" 'temp'; return }
    if ($r.Cpu -and -not [double]::IsNaN($s.CpuTemp) -and $s.CpuTemp -ge $lim.CpuTemp) { Stop-ABStress "o processador chegou a $([math]::Round($s.CpuTemp)) °C (limite de segurança: $($lim.CpuTemp) °C)" 'temp'; return }
    if ($r.Ssd -and -not [double]::IsNaN($r.SsdTemp) -and $r.SsdTemp -ge $lim.SsdTemp) { Stop-ABStress "o SSD chegou a $([math]::Round($r.SsdTemp)) °C (limite de segurança: $($lim.SsdTemp) °C)" 'temp'; return }
    $i = $Global:ABInfo
    if ($i -and $i.Power.Laptop -and ($now - $r.BatAt).TotalSeconds -ge 10) {
        $r.BatAt = $now
        try { if (@(Get-CimInstance Win32_Battery -ErrorAction Stop | Where-Object { $_.BatteryStatus -eq 1 }).Count) { Stop-ABStress 'o notebook saiu da tomada' 'power'; return } } catch {}
    }
    if ($el -ge $r.Minutes * 60) { Stop-ABStress $null 'done'; return }
    Update-ABStressUi
}

function Stop-ABStress([string]$Reason, [string]$Kind = 'user') {
    $r = $Global:ABStressRun
    if ($Global:ABStressTimer) { $Global:ABStressTimer.Stop() }
    if (-not $r) { if ([ABStress]::Running) { [ABStress]::Stop() }; return }
    [ABStress]::Stop()
    if ($r.SsdPoll) { try { $r.SsdPoll.PS.Stop(); $r.SsdPoll.PS.Dispose() } catch {} }
    $res = [pscustomobject]@{
        Date = $r.Start; Seconds = [int]((Get-Date) - $r.Start).TotalSeconds; Planned = $r.Minutes * 60
        Kind = $Kind; Reason = $Reason; Cpu = $r.Cpu; Ram = $r.Ram; Ssd = $r.Ssd; Gpu = $r.Gpu; Stat = $r.Stat
        RamErrors = [ABStress]::RamErrors; RamPasses = [ABStress]::RamPasses; RamGB = [ABStress]::RamAllocMB / 1024; RamBytes = [ABStress]::RamBytes
        RamError = [ABStress]::RamError; SsdError = [ABStress]::SsdError; GpuError = [ABStress]::GpuError; GpuName = [ABStress]::GpuName
        CpuThreads = [ABStress]::CpuThreads; BaseClock = $(if ($Global:ABSens) { $Global:ABSens.Base } else { 0 })
    }
    $res | Add-Member -NotePropertyName Verdict -NotePropertyValue @(Get-ABStressVerdict $res)
    $Global:ABStressLast = $res
    $Global:ABStressRun = $null
    Write-ABLog "Teste de estresse terminado ($Kind) após $($res.Seconds) s$(if ($Reason) { ": $Reason" })"
    try { Update-ABStressUi } catch {}
    if ($Kind -eq 'temp' -or $Kind -eq 'power') { try { Show-ABToast "⚠  Teste de estresse parado: $Reason" 'warn' } catch {} }
    elseif ($Kind -eq 'done') { try { Show-ABToast '✔  Teste de estresse concluído. Veja o resultado no Monitor.' 'ok' } catch {} }
}

function Get-ABStressVerdict($r) {
    $v = @()
    $st = $r.Stat
    if ($r.Kind -eq 'temp') { $v += @('bad', "Parado por segurança: $($r.Reason). Melhore a refrigeração (limpeza, pasta térmica, fluxo de ar, curva das ventoinhas) antes de jogar por muito tempo.") }
    if ($r.Seconds -lt 60 -and $r.Kind -eq 'user') { $v += @('info', 'O teste durou menos de 1 minuto: as temperaturas ainda não estabilizaram. Para um resultado confiável, deixe pelo menos 10 minutos.') }
    if ($r.Cpu) {
        $lm = $st['CpuLimit']; $ck = $st['CpuClock']; $tp = $st['CpuTemp']
        if ($lm -and $lm.Max -ge 10) { $v += @('warn', "Processador reduziu o clock em até $([math]::Round($lm.Max))% durante a carga (thermal ou power throttling). Clock médio: $(Format-ABNum ($ck.Sum / [math]::Max(1, $ck.N)) '{0:N0}') MHz. Confira cooler, pasta térmica, limites de energia na BIOS e o plano de energia.") }
        elseif ($ck) { $v += @('ok', "Processador segurou o clock: média de $(Format-ABNum ($ck.Sum / [math]::Max(1, $ck.N)) '{0:N0}') MHz (mín. $(Format-ABNum $ck.Min '{0:N0}'), máx. $(Format-ABNum $ck.Max '{0:N0}')) sem redução por temperatura ou energia.") }
        if ($tp) { $v += @($(if ($tp.Max -ge 90) { 'warn' } else { 'ok' }), "Temperatura da CPU (zona ACPI, aproximada): máxima de $([math]::Round($tp.Max)) °C.") }
        else { $v += @('info', 'Temperatura da CPU: o Windows não informa neste PC sem driver extra. Se quiser o valor exato por núcleo, deixe o HWiNFO64 aberto junto com o teste. O clock e a redução de clock acima já mostram se ela está esquentando demais.') }
    }
    if ($r.Ram) {
        if ($r.RamError) { $v += @('info', "Memória RAM: $($r.RamError).") }
        elseif ($r.RamErrors -gt 0) { $v += @('bad', "Memória RAM com ERROS: $($r.RamErrors) valor(es) voltaram diferentes do que foi gravado. Isso indica instabilidade: desative o XMP/EXPO ou o overclock da memória, teste um pente por vez e rode o MemTest86 para confirmar.") }
        elseif ($r.RamPasses -ge 1) { $v += @('ok', "Memória RAM sem erros: $(Format-ABNum $r.RamGB '{0:N1}') GB conferidos $($r.RamPasses) vez(es).") }
        else { $v += @('info', 'Memória RAM: o teste não completou nenhuma passada. Deixe rodar mais tempo.') }
    }
    if ($r.Ssd) {
        $sr = $st['SsdRate']; $tt = $st['SsdTemp']
        if ($r.SsdError) { $v += @('warn', "SSD: $($r.SsdError).") }
        if ($sr) { $v += @('ok', "SSD: leitura média de $(Format-ABNum ($sr.Sum / [math]::Max(1, $sr.N)) '{0:N0}') MB/s (mínima de $(Format-ABNum $sr.Min '{0:N0}') MB/s).") }
        if ($tt) {
            if ($tt.Max -ge 70) { $v += @('warn', "SSD chegou a $([math]::Round($tt.Max)) °C: acima de 70 °C ele reduz a velocidade. Um dissipador no M.2 resolve.") }
            else { $v += @('ok', "Temperatura do SSD: máxima de $([math]::Round($tt.Max)) °C.") }
        } else { $v += @('info', 'Temperatura do SSD: o disco não informou (alguns modelos e controladoras não expõem).') }
    }
    if ($r.Gpu) {
        $gt = $st['GpuTemp']; $gc = $st['GpuClock']; $gu = $st['GpuUsage']; $gw = $st['GpuWatts']
        if ($r.GpuError) { $v += @('warn', "Placa de vídeo: $($r.GpuError).") }
        if ($gt) {
            $sev = $(if ($gt.Max -ge 87) { 'warn' } else { 'ok' })
            $v += @($sev, "Placa de vídeo$(if ($r.GpuName) { " ($($r.GpuName))" }): temperatura máxima de $([math]::Round($gt.Max)) °C$(if ($gu) { ", uso médio de $([math]::Round($gu.Sum / [math]::Max(1, $gu.N)))%" })$(if ($gw) { ", consumo de até $([math]::Round($gw.Max)) W" }).$(if ($sev -eq 'warn') { ' Perto do ponto em que ela reduz o clock: limpe a placa e ajuste a curva da ventoinha.' })")
        }
        if ($gc -and $gc.N -gt 10) {
            $drop = $(if ($gc.Max -gt 0) { (1 - $gc.Min / $gc.Max) * 100 } else { 0 })
            $v += @($(if ($drop -ge 15) { 'warn' } else { 'ok' }), "Clock da GPU: entre $(Format-ABNum $gc.Min '{0:N0}') e $(Format-ABNum $gc.Max '{0:N0}') MHz$(if ($drop -ge 15) { " (caiu $([math]::Round($drop))% durante o teste: temperatura ou limite de energia)" } else { ' (estável)' }).")
        }
    }
    return $v
}
