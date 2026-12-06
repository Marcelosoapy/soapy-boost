<#
    Soapy Boost — monta o pacote de release (usado pelo GitHub Actions).
    Saída:
      dist\SoapyBoost.zip   pasta "Soapy Boost" pronta: exe + scripts + ui + assets
      dist\latest.json      versão, link, SHA-256 e notas — lido pelo atualizador do app

    Uso:  powershell -ExecutionPolicy Bypass -File build\Package.ps1 -Version 2.3.15 [-Notes "texto"] [-Repo dono/repo]
#>
param(
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$Notes = '',
    [string]$NotesFile = '',
    [string]$Repo = 'Marcelosoapy/soapy-boost'
)
$ErrorActionPreference = 'Stop'
if ($NotesFile -and (Test-Path $NotesFile)) { $Notes = (Get-Content -Path $NotesFile -Raw -Encoding UTF8).Trim() }
$root  = Split-Path -Path $PSScriptRoot -Parent
$dist  = Join-Path $root 'dist'
$stage = Join-Path $dist 'Soapy Boost'
if (Test-Path $dist) { Remove-Item -Path $dist -Recurse -Force }
New-Item -ItemType Directory -Path $stage -Force | Out-Null

# arquivos que o cliente recebe
foreach ($d in 'src', 'ui', 'assets', 'build', 'bin') { if (-not (Test-Path (Join-Path $root $d))) { continue }; Copy-Item -Path (Join-Path $root $d) -Destination $stage -Recurse -Force }
foreach ($f in 'SoapyBoost.ps1', 'Iniciar Soapy Boost.bat', 'README.md', 'TERMOS-DE-USO.txt') { Copy-Item -Path (Join-Path $root $f) -Destination $stage -Force }
foreach ($junk in 'build\Package.ps1', 'build\Test-Build.ps1', 'build\Test-Apply.ps1') { Remove-Item -Path (Join-Path $stage $junk) -Force -ErrorAction SilentlyContinue }
Set-Content -Path (Join-Path $stage 'version.txt') -Value $Version -Encoding ASCII -NoNewline

# executável com ícone e pedido de administrador
& (Join-Path $PSScriptRoot 'Build-Exe.ps1') -Root $stage | Write-Host
if (-not (Test-Path (Join-Path $stage 'Soapy Boost.exe'))) { throw 'Executável não foi gerado.' }

$zip = Join-Path $dist 'SoapyBoost.zip'
# zip com barras normais (o Compress-Archive do PS 5.1 grava '\' e alguns extratores reclamam)
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$fs = [IO.File]::Open($zip, 'Create')
$za = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
foreach ($f in Get-ChildItem -Path $stage -Recurse -File) {
    $name = 'Soapy Boost/' + $f.FullName.Substring($stage.Length).TrimStart('\').Replace('\', '/')
    [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($za, $f.FullName, $name, [System.IO.Compression.CompressionLevel]::Optimal)
}
$za.Dispose(); $fs.Dispose()
$sha = (Get-FileHash -Path $zip -Algorithm SHA256).Hash

$latest = [ordered]@{
    version = $Version
    url     = "https://github.com/$Repo/releases/download/v$Version/SoapyBoost.zip"
    sha256  = $sha
    notes   = $Notes
    date    = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
}
[IO.File]::WriteAllText((Join-Path $dist 'latest.json'), (ConvertTo-Json -InputObject $latest), (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Pacote $Version pronto: $zip ($([math]::Round((Get-Item $zip).Length / 1KB)) KB) sha256=$sha"
