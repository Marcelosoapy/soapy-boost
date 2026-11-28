<#
    Soapy Boost — gera o "Soapy Boost.exe" (com ícone e pedido de administrador)
    usando o compilador C# que já vem no Windows (.NET Framework 4.x). Nada é baixado.

    Uso:  powershell -ExecutionPolicy Bypass -File build\Build-Exe.ps1 [-Shortcuts]
          -Shortcuts  cria atalhos na Área de Trabalho e no Menu Iniciar
#>
param([switch]$Shortcuts, [string]$Root)

$root = $(if ($Root) { $Root } else { Split-Path -Path $PSScriptRoot -Parent })
$exe  = Join-Path $root 'Soapy Boost.exe'
$ico  = Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'assets\SoapyBoost.ico'
$csc  = @("$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe", "$env:windir\Microsoft.NET\Framework\v4.0.30319\csc.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $csc) { throw 'Compilador do .NET Framework (csc.exe) não encontrado neste Windows.' }

$log = Join-Path $env:TEMP 'SoapyBoost-build.log'
$argLine = "/nologo /target:winexe /platform:anycpu /optimize+ /codepage:65001 " +
           "/win32icon:`"$ico`" /win32manifest:`"$(Join-Path $PSScriptRoot 'app.manifest')`" " +
           "/reference:System.Windows.Forms.dll /out:`"$exe`" `"$(Join-Path $PSScriptRoot 'Launcher.cs')`""
$p = Start-Process -FilePath $csc -ArgumentList $argLine -Wait -PassThru -WindowStyle Hidden -RedirectStandardOutput $log
if ($p.ExitCode -ne 0 -or -not (Test-Path $exe)) {
    $detail = (Get-Content $log -ErrorAction SilentlyContinue) -join "`n"
    throw "Falha ao gerar o executável (código $($p.ExitCode)).`n$detail"
}
$msg = 'Soapy Boost.exe criado'

if ($Shortcuts) {
    $ws = New-Object -ComObject WScript.Shell
    $places = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))
    foreach ($d in $places) {
        if (-not $d -or -not (Test-Path $d)) { continue }
        $lnk = $ws.CreateShortcut((Join-Path $d 'Soapy Boost.lnk'))
        $lnk.TargetPath = $exe
        $lnk.WorkingDirectory = $root
        $lnk.IconLocation = "$exe,0"
        $lnk.Description = 'Soapy Boost — otimizador de PC para jogos'
        $lnk.Save()
    }
    $msg += ' + atalhos na Área de Trabalho e no Menu Iniciar'
}
$msg + '.'
