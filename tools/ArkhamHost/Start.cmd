@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
title Arkham Host
cd /d "%~dp0"
if not exist "%~dp0app\host.py" goto :extract
set "AH_ROOT=%LOCALAPPDATA%\ArkhamHost"
if not exist "%AH_ROOT%" mkdir "%AH_ROOT%"
if not exist "%AH_ROOT%" goto :fail
set "AH_PY=%AH_ROOT%\runtime-3.14.11"
set "AH_ZIP=%AH_ROOT%\python-3.14.11-embed-amd64.zip"
if exist "%AH_PY%\.ready" if exist "%AH_PY%\python.exe" goto :ready
echo 首次開啟會向 Python.org 取得免安裝執行環境，約 12 MB。
echo 正在準備房主控制台，請稍候...
powershell.exe -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $z=$env:AH_ZIP; $hash='52b9775fe08eb7344068fb2ea161482cd78fdccbbe921603271cd60aaaec5964'; if(!(Test-Path -LiteralPath $z) -or (Get-FileHash -LiteralPath $z -Algorithm SHA256).Hash -ne $hash){ Invoke-WebRequest -UseBasicParsing -Uri 'https://www.python.org/ftp/python/3.14.11/python-3.14.11-embed-amd64.zip' -OutFile $z -TimeoutSec 180 }; if((Get-FileHash -LiteralPath $z -Algorithm SHA256).Hash -ne $hash){ throw 'Python ZIP checksum mismatch' }; Expand-Archive -LiteralPath $z -DestinationPath $env:AH_PY -Force; [IO.File]::WriteAllText((Join-Path $env:AH_PY '.ready'), '3.14.11')"
if errorlevel 1 goto :fail
:ready
"%AH_PY%\python.exe" -I -B -X utf8 "%~dp0app\host.py"
if errorlevel 1 goto :fail
exit /b 0
:extract
echo 請先完整解壓縮，保留 app 子資料夾，再雙擊 Start.cmd。
pause
exit /b 1
:fail
echo.
echo 控制台未能啟動。請保留上方訊息並參閱 docs\troubleshooting.md。
pause
exit /b 1
