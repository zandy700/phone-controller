@echo off
rem Phone Controller helper for Windows. Double-click this file to start it.
setlocal
cd /d "%~dp0"
title Phone Controller

set "PY="
where py >nul 2>nul && set "PY=py -3"
if not defined PY (
  where python >nul 2>nul && set "PY=python"
)
if not defined PY goto nopython
%PY% -c "import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)" >nul 2>nul
if errorlevel 1 goto nopython

rem The HTTPS certificate needs either the openssl command or the cryptography package.
where openssl >nul 2>nul && goto run
%PY% -c "import cryptography" >nul 2>nul && goto run
echo Installing the one extra package the helper needs (cryptography)...
%PY% -m pip install --user --disable-pip-version-check cryptography
if errorlevel 1 (
  echo.
  echo Couldn't install it. Check the internet connection and try again.
  pause
  exit /b 1
)

:run
%PY% server.py %*
echo.
pause
exit /b 0

:nopython
echo Python 3.11 or newer isn't installed yet.
echo.
echo 1. Download it from https://www.python.org/downloads/
echo 2. In the installer, tick "Add python.exe to PATH", then click Install Now.
echo 3. Double-click start-windows.bat again.
echo.
pause
exit /b 1
