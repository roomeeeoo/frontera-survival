@echo off
title FRONTERA SURVIVAL
if not exist "%~dp0archivos\instalar.ps1" (
  echo.
  echo   Primero hay que descomprimir: clic derecho en el ZIP, "Extraer todo",
  echo   y abre INSTALAR.bat desde la carpeta nueva.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0archivos\instalar.ps1" %*
