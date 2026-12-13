@echo off
rem Registra el protocolo comfy-ai:// en este usuario de Windows
rem (HKCU, sin admin) apuntando al comfy.bat que este junto a
rem este archivo. Ejecutar una sola vez; si mueves la carpeta,
rem vuelve a ejecutarlo desde la nueva ubicacion.
rem
rem Despues, el boton "Arrancar en mi PC" de la web abre
rem comfy-ai://arrancar y Windows lanza comfy.bat. El navegador
rem pedira permiso la primera vez.
setlocal
set "COMFY_BAT=%~dp0comfy.bat"

if not exist "%COMFY_BAT%" (
  echo No encuentro comfy.bat junto a este archivo.
  echo Descarga comfy.bat y registrar-comfy.bat en la misma carpeta.
  pause
  exit /b 1
)

reg add "HKCU\Software\Classes\comfy-ai" /ve /d "URL:ComfyUI de Ai" /f >nul
if errorlevel 1 goto :error
reg add "HKCU\Software\Classes\comfy-ai" /v "URL Protocol" /d "" /f >nul
if errorlevel 1 goto :error
reg add "HKCU\Software\Classes\comfy-ai\DefaultIcon" /ve /d "%SystemRoot%\System32\cmd.exe,0" /f >nul
if errorlevel 1 goto :error
reg add "HKCU\Software\Classes\comfy-ai\shell\open\command" /ve /d "\"%COMFY_BAT%\" \"%%1\"" /f >nul
if errorlevel 1 goto :error

echo Protocolo comfy-ai:// registrado para tu usuario.
echo Apunta a: %COMFY_BAT%
echo Ya puedes usar el boton "Arrancar en mi PC" de la web.
pause
exit /b 0

:error
echo No se pudo escribir en el registro de Windows.
pause
exit /b 1
