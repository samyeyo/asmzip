@rem asmzip test helpers
@rem Copyright (c) 2027 Tine Samir
@rem MIT License
@echo off
if "%~1"=="" exit /b 1
set "FUNC=%~1"
shift
if /i "%FUNC%"==":prepare" goto prepare
if /i "%FUNC%"==":fetch_7zip" goto fetch_7zip
if /i "%FUNC%"==":download" goto download
echo error: unknown common.bat function: %FUNC% 1>&2
exit /b 1

:download
set "DL_URL=%~1"
set "DL_DEST=%~2"
if exist "%DL_DEST%" exit /b 0
if not exist "%~dp2" mkdir "%~dp2" >nul 2>nul
where curl.exe >nul 2>nul
if not errorlevel 1 (
    curl.exe -fsSL -o "%DL_DEST%.tmp" "%DL_URL%"
    if errorlevel 1 (
        del /q "%DL_DEST%.tmp" >nul 2>nul
        exit /b 1
    )
    move /y "%DL_DEST%.tmp" "%DL_DEST%" >nul
    exit /b 0
)
where powershell.exe >nul 2>nul
if errorlevel 1 exit /b 1
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -UseBasicParsing -Uri '%DL_URL%' -OutFile '%DL_DEST%.tmp'"
if errorlevel 1 (
    del /q "%DL_DEST%.tmp" >nul 2>nul
    exit /b 1
)
move /y "%DL_DEST%.tmp" "%DL_DEST%" >nul
exit /b 0

:prepare
if not defined ROOT for %%I in ("%~dp0..") do set "ROOT=%%~fI"
if not defined TARGET_ARG (
    set "TARGET_ARG=win64"
    if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "TARGET_ARG=winarm64"
    if /i "%PROCESSOR_ARCHITECTURE%"=="x86" if not defined PROCESSOR_ARCHITEW6432 set "TARGET_ARG=win32"
)
if not defined TOOLCHAIN_ARG set "TOOLCHAIN_ARG=auto"
cd /d "%ROOT%"

if exist "%ROOT%\..\asmgz\build.bat" if not defined ASMGZ_LIB call "%ROOT%\..\asmgz\build.bat" --target=%TARGET_ARG% --toolchain=%TOOLCHAIN_ARG%
if errorlevel 1 exit /b 1
call "%ROOT%\build.bat" --target=%TARGET_ARG% --toolchain=%TOOLCHAIN_ARG%
if errorlevel 1 exit /b 1
cd /d "%ROOT%"

set "ASMZIP_LIB_PATH=%ROOT%\build\%TARGET_ARG%\libasmzip.lib"
if exist "%ASMZIP_LIB_PATH%" goto have_asmzip_lib
set "ASMZIP_LIB_PATH=%ROOT%\build\%TARGET_ARG%\libasmzip.a"
if not exist "%ASMZIP_LIB_PATH%" goto error_no_libasmzip
:have_asmzip_lib

set "CFG=%ROOT%\build\%TARGET_ARG%\toolchain.txt"
call "%ROOT%\build.bat" --target=%TARGET_ARG% --toolchain=%TOOLCHAIN_ARG% --config > "%CFG%" 2> "%CFG%.err"
if errorlevel 1 (
    type "%CFG%.err" 1>&2
    exit /b 1
)
set "TC="
set "LINE="
for /f "delims=" %%A in ('findstr /b "Toolchain:" "%CFG%"') do set "LINE=%%A"
if defined LINE for /f "tokens=*" %%B in ("%LINE:~11%") do set "TC=%%B"
set "CC_PATH="
set "LINE="
for /f "delims=" %%A in ('findstr /b "Compiler:" "%CFG%"') do set "LINE=%%A"
if defined LINE for /f "tokens=*" %%B in ("%LINE:~10%") do set "CC_PATH=%%B"
set "AR_PATH="
set "LINE="
for /f "delims=" %%A in ('findstr /b "Archiver:" "%CFG%"') do set "LINE=%%A"
if defined LINE for /f "tokens=*" %%B in ("%LINE:~10%") do set "AR_PATH=%%B"
set "TRIPLE="
if /i "%TARGET_ARG%"=="win64" set "TRIPLE=x86_64-w64-windows-gnu"
if /i "%TARGET_ARG%"=="win32" set "TRIPLE=i686-w64-windows-gnu"
set "CC_STYLE="
set "CC_EXTRA="
if /i "%TC%"=="msvc" goto prepare_msvc
if /i "%TC%"=="llvm" goto prepare_llvm
if /i "%TC%"=="mingw" goto prepare_mingw
goto error_no_toolchain

:prepare_msvc
where cl.exe >nul 2>nul
if errorlevel 1 goto error_no_cl
set "CC_PATH=cl.exe"
set "CC_STYLE=cl"
exit /b 0

:prepare_llvm
if not defined CC_PATH goto error_no_toolchain
echo "%CC_PATH%" | findstr /i /c:"clang-cl" >nul
if not errorlevel 1 (
    set "CC_STYLE=cl"
    exit /b 0
)
set "CC_STYLE=gcc"
if defined TRIPLE set "CC_EXTRA=--target=%TRIPLE%"
exit /b 0

:prepare_mingw
if not defined CC_PATH goto error_no_toolchain
set "CC_STYLE=gcc"
exit /b 0

:fetch_7zip
if defined SEVENZ if exist "%SEVENZ%" goto fetch_7zip_ok
for %%T in (7za.exe 7zz.exe 7z.exe) do (
    if not defined SEVENZ (
        for /f "delims=" %%I in ('where %%T 2^>nul') do if not defined SEVENZ set "SEVENZ=%%I"
    )
)
if defined SEVENZ goto fetch_7zip_ok

set "TOOLS_DIR=%ROOT%\build\tools"
set "ZIP7_DIR=%TOOLS_DIR%\7zip-26.06-win"
if /i "%TARGET_ARG%"=="winarm64" set "Z7MEMBER=arm64\7za.exe"
if /i "%TARGET_ARG%"=="win64" set "Z7MEMBER=x64\7za.exe"
if /i "%TARGET_ARG%"=="win32" set "Z7MEMBER=7za.exe"
if not defined Z7MEMBER set "Z7MEMBER=x64\7za.exe"
if /i "%TARGET_ARG%"=="win32" (
    set "Z7CACHE=%ZIP7_DIR%\7za.exe"
) else (
    set "Z7CACHE=%ZIP7_DIR%\%Z7MEMBER%"
)
if exist "%Z7CACHE%" (
    set "SEVENZ=%Z7CACHE%"
    goto fetch_7zip_ok
)

if not exist "%TOOLS_DIR%" mkdir "%TOOLS_DIR%"
set "EXTRA=%TOOLS_DIR%\7z2606-extra.7z"
set "BOOT=%TOOLS_DIR%\7zr.exe"
if not exist "%BOOT%" call :download "https://github.com/ip7z/7zip/releases/download/26.06/7zr.exe" "%BOOT%"
if errorlevel 1 goto error_7zip_download
if not exist "%EXTRA%" call :download "https://github.com/ip7z/7zip/releases/download/26.06/7z2606-extra.7z" "%EXTRA%"
if errorlevel 1 goto error_7zip_download
if not exist "%ZIP7_DIR%" mkdir "%ZIP7_DIR%"
"%BOOT%" x -y "-o%ZIP7_DIR%" "%EXTRA%" "%Z7MEMBER%" >nul
if errorlevel 1 goto error_7zip_extract
if not exist "%Z7CACHE%" goto error_7zip_extract
set "SEVENZ=%Z7CACHE%"
:fetch_7zip_ok
"%SEVENZ%" i >nul 2>nul
if errorlevel 1 goto error_7zip_run
exit /b 0

:error_no_libasmzip
echo error: libasmzip.a or libasmzip.lib not found in %ROOT%\build\%TARGET_ARG% 1>&2
exit /b 1
:error_no_toolchain
echo error: no supported toolchain found for %TARGET_ARG% 1>&2
exit /b 1
:error_no_cl
echo error: cl.exe not found. Run this from an MSVC developer prompt. 1>&2
exit /b 1
:error_7zip_download
echo error: could not download 7-Zip (set SEVENZ to an existing 7za.exe) 1>&2
exit /b 1
:error_7zip_extract
echo error: could not extract 7-Zip (set SEVENZ to an existing 7za.exe) 1>&2
exit /b 1
:error_7zip_run
echo error: 7-Zip is not executable: %SEVENZ% 1>&2
exit /b 1
