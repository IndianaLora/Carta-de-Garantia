@echo off
REM ==========================================================================
REM  Cartas de garantia (Ex Gratia, Negatoria, Finiquito) -> Salesforce
REM  Sube: VOB_ExGratia, VOB_CartaNegatoria (con sus pruebas)
REM        y las paginas VOB_Carta_ExGratia_GT, VOB_Carta_Negatoria_Gt
REM ==========================================================================
setlocal
cd /d "%~dp0"

REM Usa "sf" del PATH; si Windows aun no lo reconoce, usa la ruta de instalacion
set "SF=sf"
where sf >nul 2>nul
if not errorlevel 1 goto sfok
set "SF=%ProgramFiles%\sf\bin\sf.cmd"
if exist "%SF%" goto sfok
set "SF=%LOCALAPPDATA%\sf\bin\sf.cmd"
if exist "%SF%" goto sfok
echo No se encontro Salesforce CLI ^(sf^). Instalalo desde:
echo https://developer.salesforce.com/tools/salesforcecli
pause
exit /b 1

:sfok
echo Usando Salesforce CLI: %SF%

set /p ORG=Alias del org (ej. bmi-sandbox): 

REM Si el alias no tiene sesion, abre el navegador para iniciar sesion una sola vez
call "%SF%" org display --target-org %ORG% >nul 2>nul
if not errorlevel 1 goto desplegar

set /p TIPO=Es SANDBOX? (S/N): 
set URL=https://login.salesforce.com
if /i "%TIPO%"=="S" set URL=https://test.salesforce.com
call "%SF%" org login web --alias %ORG% --instance-url %URL%
if errorlevel 1 (
  echo No se pudo iniciar sesion.
  pause
  exit /b 1
)

:desplegar

echo.
echo Desplegando en %ORG% ...
call "%SF%" project deploy start --source-dir force-app --target-org %ORG% ^
  --test-level RunSpecifiedTests ^
  --tests VOB_ExGratia_Test --tests VOB_CartaNegatoria_Test --tests VOB_CartaFundamento_Test ^
  --tests VOB_Finiquito_Test --tests VOB_CartaPdfService_Test ^
  --verbose

echo.
echo Revisa arriba: "Status: Succeeded" y cobertura de 75%% o mas en cada clase.
pause
