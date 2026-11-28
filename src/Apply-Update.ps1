<#
    Soapy Boost — aplica uma atualização já baixada e conferida.
    Roda de uma cópia em %TEMP%, espera o app fechar, copia os arquivos novos
    por cima da instalação e abre o Soapy Boost de novo.
    Os dados do cliente (backup, licença, jogos, benchmarks) ficam em
    %ProgramData%\SoapyBoost e não são tocados.
#>
param([int]$WaitPid, [string]$Pending)

$log = Join-Path $env:ProgramData 'SoapyBoost\soapy.log'
function Log($m) { try { Add-Content -Path $log -Value ('{0:yyyy-MM-dd HH:mm:ss} [UPDATE] {1}' -f (Get-Date), $m) -Encoding UTF8 } catch {} }

try {
    if ($WaitPid) {
        $p = Get-Process -Id $WaitPid -ErrorAction SilentlyContinue
        if ($p) { [void]$p.WaitForExit(30000) }
    }
    Start-Sleep -Milliseconds 800
    $info = Get-Content -Path $Pending -Raw -Encoding UTF8 | ConvertFrom-Json
    $src = [string]$info.Source; $dst = [string]$info.Target
    if (-not (Test-Path (Join-Path $src 'SoapyBoost.ps1'))) { throw "Pacote não encontrado em $src" }

    # copia tudo, tentando de novo arquivos que ainda estejam em uso
    foreach ($f in Get-ChildItem -Path $src -Recurse -File) {
        $rel = $f.FullName.Substring($src.Length).TrimStart('\')
        $to = Join-Path $dst $rel
        $dir = Split-Path $to -Parent
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $ok = $false
        for ($i = 0; $i -lt 10 -and -not $ok; $i++) {
            try { Copy-Item -Path $f.FullName -Destination $to -Force -ErrorAction Stop; $ok = $true } catch { Start-Sleep -Milliseconds 500 }
        }
        if (-not $ok) { Log "Não foi possível substituir $rel" }
    }
    Get-ChildItem -Path $dst -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
    Log "Atualizado para a versão $($info.Version)."
    Remove-Item -Path (Split-Path $Pending -Parent) -Recurse -Force -ErrorAction SilentlyContinue
} catch {
    Log "Falha ao aplicar atualização: $($_.Exception.Message)"
}

# reabre o app
$exe = Join-Path $dst 'Soapy Boost.exe'
if (Test-Path $exe) { Start-Process -FilePath $exe }
else {
    $ps1 = Join-Path $dst 'SoapyBoost.ps1'
    Start-Process -FilePath "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$ps1`"" -Verb RunAs
}
