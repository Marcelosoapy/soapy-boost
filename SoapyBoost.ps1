<#
    Soapy Boost — Otimizador de PC para jogos
    Windows 10 (1809+) e Windows 11  ·  PowerShell 5.1 + WPF  ·  sem instalação

    Abra pelo "Soapy Boost.exe" (ou, na primeira vez, pelo "Iniciar Soapy Boost.bat", que gera o .exe).
    Tudo que for alterado é salvo antes em %ProgramData%\SoapyBoost\backup.json
#>
param()

# --- 64 bits + administrador + STA -------------------------------------
$sysPS = "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { $sysPS = "$env:windir\sysnative\WindowsPowerShell\v1.0\powershell.exe" }
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$needRelaunch = (-not $isAdmin) -or ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') -or ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess)
if ($needRelaunch) {
    $argLine = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSCommandPath`""
    try { Start-Process -FilePath $sysPS -ArgumentList $argLine -Verb RunAs | Out-Null } catch {}
    exit
}

$ErrorActionPreference = 'Continue'
$Global:AB_Root = $PSScriptRoot
try { Get-ChildItem -Path $PSScriptRoot -Recurse -File | Unblock-File -ErrorAction SilentlyContinue } catch {}

try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing
    . (Join-Path $PSScriptRoot 'src\Config.ps1')
    . (Join-Path $PSScriptRoot 'src\Core.ps1')
    . (Join-Path $PSScriptRoot 'src\Hardware.ps1')
    . (Join-Path $PSScriptRoot 'src\Cleaner.ps1')
    . (Join-Path $PSScriptRoot 'src\Tweaks.ps1')
    . (Join-Path $PSScriptRoot 'src\Amd.ps1')
    . (Join-Path $PSScriptRoot 'src\Games.ps1')
    . (Join-Path $PSScriptRoot 'src\Bench.ps1')
    . (Join-Path $PSScriptRoot 'src\Sensors.ps1')
    . (Join-Path $PSScriptRoot 'src\Profiles.ps1')
    . (Join-Path $PSScriptRoot 'src\Drivers.ps1')
    . (Join-Path $PSScriptRoot 'src\Bios.ps1')
    . (Join-Path $PSScriptRoot 'src\GameProfiles.ps1')
    . (Join-Path $PSScriptRoot 'src\Network.ps1')
    . (Join-Path $PSScriptRoot 'src\Focus.ps1')
    . (Join-Path $PSScriptRoot 'src\Health.ps1')
    . (Join-Path $PSScriptRoot 'src\Licensing.ps1')
    . (Join-Path $PSScriptRoot 'src\Updater.ps1')
    . (Join-Path $PSScriptRoot 'src\UI.ps1')
    . (Join-Path $PSScriptRoot 'src\UI2.ps1')
    . (Join-Path $PSScriptRoot 'src\UI3.ps1')
    . (Join-Path $PSScriptRoot 'src\UI4.ps1')
    . (Join-Path $PSScriptRoot 'src\UI5.ps1')
    Start-ABApp
} catch {
    $msg = "O Soapy Boost encontrou um erro ao iniciar:`n`n$($_.Exception.Message)`n`n$($_.ScriptStackTrace)"
    try { Write-ABLog $msg 'FATAL' } catch {}
    [void][System.Windows.MessageBox]::Show($msg, 'Soapy Boost', 'OK', 'Error')
}
