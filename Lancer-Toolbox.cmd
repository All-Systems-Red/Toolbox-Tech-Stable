@echo off
setlocal DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "APP_DIR=%CD%"
if not exist "%APP_DIR%\ToolboxTech.exe" set "APP_DIR=%CD%\dist\ToolboxTech_Portable_Stable"
if not exist "%APP_DIR%\ToolboxTech.exe" goto failed
if not exist "%APP_DIR%\BUILD_OK.txt" goto failed

start "" "%APP_DIR%\ToolboxTech.exe"

set "RC=%ERRORLEVEL%"
popd
exit /b %RC%
:failed
echo [ERREUR] Publication Stable non disponible. Compiler avec Build-Stable.cmd.
popd
pause
exit /b 1
