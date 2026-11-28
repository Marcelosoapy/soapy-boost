@echo off
title Soapy Boost
cd /d "%~dp0"

rem  Primeira vez: gera o "Soapy Boost.exe" (com icone) e cria os atalhos
if not exist "%~dp0Soapy Boost.exe" (
    echo Preparando o Soapy Boost pela primeira vez...
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0build\Build-Exe.ps1" -Shortcuts
)

if exist "%~dp0Soapy Boost.exe" (
    start "" "%~dp0Soapy Boost.exe"
    exit /b
)

rem  Plano B (sem executavel): abre direto pelo PowerShell como administrador
net session >nul 2>&1
if %errorlevel% neq 0 (
    powershell.exe -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
start "" "%windir%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0SoapyBoost.ps1"
exit /b
