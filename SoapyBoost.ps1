<#
    Soapy Boost — Otimizador de PC para jogos
    Windows 10 (1809+) e Windows 11  ·  PowerShell 5.1 + WPF  ·  sem instalação

    Abra pelo "Soapy Boost.exe" (ou, na primeira vez, pelo "Iniciar Soapy Boost.bat", que gera o .exe).
    Tudo que for alterado é salvo antes em %ProgramData%\SoapyBoost\backup.json
#>
param([switch]$Tray)

# --- 64 bits + administrador + STA -------------------------------------
$sysPS = "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { $sysPS = "$env:windir\sysnative\WindowsPowerShell\v1.0\powershell.exe" }
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$needRelaunch = (-not $isAdmin) -or ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') -or ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess)
if ($needRelaunch) {
    $argLine = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSCommandPath`"" + $(if ($Tray) { ' -Tray' } else { '' })
    try { Start-Process -FilePath $sysPS -ArgumentList $argLine -Verb RunAs | Out-Null } catch {}
    exit
}

$ErrorActionPreference = 'Continue'
$Global:AB_Root = $PSScriptRoot
$Global:AB_StartInTray = [bool]$Tray

# --- uma cópia só: se já está rodando (ex.: perto do relógio), só mostra a janela dela ---
$createdNew = $false
$Global:AB_Mutex = New-Object System.Threading.Mutex($true, 'Global\SoapyBoostApp', [ref]$createdNew)
$Global:AB_ShowEvent = $null
try { $Global:AB_ShowEvent = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', 'Global\SoapyBoostShow') } catch {}
if (-not $createdNew) {
    if (-not $Tray -and $Global:AB_ShowEvent) { [void]$Global:AB_ShowEvent.Set() }
    exit
}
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
    . (Join-Path $PSScriptRoot 'src\AntiCheat.ps1')
    . (Join-Path $PSScriptRoot 'src\GameProfiles.ps1')
    . (Join-Path $PSScriptRoot 'src\Network.ps1')
    . (Join-Path $PSScriptRoot 'src\Focus.ps1')
    . (Join-Path $PSScriptRoot 'src\Health.ps1')
    . (Join-Path $PSScriptRoot 'src\Background.ps1')
    . (Join-Path $PSScriptRoot 'src\Licensing.ps1')
    . (Join-Path $PSScriptRoot 'src\Overlay.ps1')
    . (Join-Path $PSScriptRoot 'src\Cs2.ps1')
    . (Join-Path $PSScriptRoot 'src\Updater.ps1')
    . (Join-Path $PSScriptRoot 'src\UI.ps1')
    . (Join-Path $PSScriptRoot 'src\UI2.ps1')
    . (Join-Path $PSScriptRoot 'src\UI3.ps1')
    . (Join-Path $PSScriptRoot 'src\UI4.ps1')
    . (Join-Path $PSScriptRoot 'src\UI5.ps1')
    . (Join-Path $PSScriptRoot 'src\UI6.ps1')
    . (Join-Path $PSScriptRoot 'src\UI7.ps1')
    Start-ABApp
} catch {
    $msg = "O Soapy Boost encontrou um erro ao iniciar:`n`n$($_.Exception.Message)`n`n$($_.ScriptStackTrace)"
    try { Write-ABLog $msg 'FATAL' } catch {}
    [void][System.Windows.MessageBox]::Show($msg, 'Soapy Boost', 'OK', 'Error')
}
