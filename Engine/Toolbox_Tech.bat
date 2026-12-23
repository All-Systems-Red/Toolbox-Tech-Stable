@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Toolbox Tech v2.1 RC4a
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS_EXE=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS_EXE%" (
    echo [ERREUR] Windows PowerShell introuvable.
    pause
    exit /b 3
)
if not exist "%~dp0Toolbox_Tech.ps1" (
    echo [ERREUR] Archive incomplete.
    pause
    exit /b 2
)
rem Aucun argument libre; aucune modification de politique persistante.
"%PS_EXE%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; try { $p=@(Get-ExecutionPolicy -List); if($p.Count -ne 5){exit 20}; $a=[Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()); if(@($p | Where-Object {$_.ExecutionPolicy -ne 'Undefined'}).Count -eq 0 -and (Get-ExecutionPolicy) -eq 'Restricted' -and -not $a.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){exit 10}; exit 0 } catch {exit 20}"
set "CHECK=%ERRORLEVEL%"
if "%CHECK%"=="0" goto normal
if not "%CHECK%"=="10" (
    echo [ERREUR] Verification de la strategie impossible. Lancement annule.
    pause
    exit /b 4
)
echo Aucune strategie explicite; politique par defaut Restricted.
echo En recette autorisee uniquement, RemoteSigned peut etre applique
echo au seul processus enfant, sans modification persistante.
echo Ne pas poursuivre si le SI interdit cette execution.
echo La politique RemoteSigned peut refuser les scripts telecharges non signes.
"%SystemRoot%\System32\choice.exe" /C ON /N /T 30 /D N /M "Autoriser ce lancement ponctuel ? (O/N)"
if not "%ERRORLEVEL%"=="1" exit /b 0
"%PS_EXE%" -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Toolbox_Tech.ps1"
goto done
:normal
"%PS_EXE%" -NoLogo -NoProfile -File "%~dp0Toolbox_Tech.ps1"
:done
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
    echo [INFO] Echec du lancement. Respecter les strategies du SI.
    pause
)
exit /b %RC%
