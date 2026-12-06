// =====================================================================
//  Soapy Boost — inicializador (.exe)
//  Pede administrador (manifesto), não abre console e chama o app em PowerShell/WPF.
//  Compilado no próprio PC pelo csc.exe do .NET Framework (build\Build-Exe.ps1).
// =====================================================================
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Soapy Boost")]
[assembly: AssemblyProduct("Soapy Boost")]
[assembly: AssemblyDescription("Otimizador de PC para jogos")]
[assembly: AssemblyCompany("Soapy Boost")]
[assembly: AssemblyCopyright("Soapy Boost")]
[assembly: AssemblyVersion("2.3.0.0")]
[assembly: AssemblyFileVersion("2.3.0.0")]

static class SoapyLauncher
{
    [STAThread]
    static int Main(string[] args)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(dir, "SoapyBoost.ps1");
        if (!File.Exists(script))
        {
            MessageBox.Show("Não encontrei o arquivo SoapyBoost.ps1 ao lado do executável.\n\nMantenha o \"Soapy Boost.exe\" dentro da pasta do Soapy Boost (junto das pastas src, ui e assets).",
                            "Soapy Boost", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), @"System32\WindowsPowerShell\v1.0\powershell.exe");
        if (!Environment.Is64BitProcess && Environment.Is64BitOperatingSystem)
            ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), @"Sysnative\WindowsPowerShell\v1.0\powershell.exe");
        try
        {
            // "-Tray" = iniciar em segundo plano (usado ao ligar o Windows)
            bool tray = false;
            foreach (string a in args) { if (a.Trim().ToLowerInvariant().TrimStart('-', '/') == "tray") tray = true; }
            ProcessStartInfo si = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -STA -File \"" + script + "\"" + (tray ? " -Tray" : ""));
            si.UseShellExecute = false;
            si.CreateNoWindow = true;
            si.WorkingDirectory = dir;
            Process.Start(si);
            return 0;
        }
        catch (Exception ex)
        {
            MessageBox.Show("Não foi possível iniciar o Soapy Boost:\n\n" + ex.Message, "Soapy Boost", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 2;
        }
    }
}
