@echo off
setlocal DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "DOTNET=%ProgramFiles%\dotnet\dotnet.exe"
if defined ProgramW6432 set "DOTNET=%ProgramW6432%\dotnet\dotnet.exe"
if not exist "%DOTNET%" goto missing
"%DOTNET%" --list-sdks
"%DOTNET%" --version
if errorlevel 1 goto missing
if exist "dist\ToolboxTech_Portable_Stable" goto exists
rem Autonomous x64 publication: restore can require authorized NuGet access.
"%DOTNET%" publish "Source\ToolboxTech\ToolboxTech.csproj" -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o "dist\ToolboxTech_Portable_Stable"
if errorlevel 1 goto failed
if not exist "dist\ToolboxTech_Portable_Stable\ToolboxTech.exe" goto failed
copy /Y "README.md" "dist\ToolboxTech_Portable_Stable\README.md" >nul
if errorlevel 1 goto failed
copy /Y "LICENSE" "dist\ToolboxTech_Portable_Stable\LICENSE" >nul
if errorlevel 1 goto failed
copy /Y "THIRD-PARTY-NOTICES.txt" "dist\ToolboxTech_Portable_Stable\THIRD-PARTY-NOTICES.txt" >nul
if errorlevel 1 goto failed
copy /Y "Documentation\RECETTE_STABLE.md" "dist\ToolboxTech_Portable_Stable\RECETTE_STABLE.md" >nul
if errorlevel 1 goto failed
copy /Y "Documentation\RAPPORT_VALIDATION.md" "dist\ToolboxTech_Portable_Stable\RAPPORT_VALIDATION.md" >nul
if errorlevel 1 goto failed
copy /Y "Documentation\CHANGELOG.md" "dist\ToolboxTech_Portable_Stable\CHANGELOG.md" >nul
if errorlevel 1 goto failed
copy /Y "Documentation\GUIDE_UTILISATEUR.md" "dist\ToolboxTech_Portable_Stable\GUIDE_UTILISATEUR.md" >nul
if errorlevel 1 goto failed
copy /Y "Lancer-Toolbox.cmd" "dist\ToolboxTech_Portable_Stable\Lancer-Toolbox.cmd" >nul
if errorlevel 1 goto failed
copy /Y "Lancer-Recette.cmd" "dist\ToolboxTech_Portable_Stable\Lancer-Recette.cmd" >nul
if errorlevel 1 goto failed
> "dist\ToolboxTech_Portable_Stable\BUILD_OK.txt" echo Toolbox Tech v2.2 Stable - publication terminee
if errorlevel 1 goto failed
echo.
echo [OK] Publication terminee : dist\ToolboxTech_Portable_Stable\ToolboxTech.exe
echo Conserver le dossier complet. Valider la recette avant diffusion.
popd
pause
exit /b 0
:missing
echo [ERREUR] SDK .NET 10 x64 requis. Verifier dotnet --list-sdks.
goto failed
:exists
echo [ERREUR] Dossier dist existant. Renommer ce dossier avant de reconstruire.
:failed
echo [ERREUR] Publication non validee. Consulter les messages precedents.
popd
pause
exit /b 1
