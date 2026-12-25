@rem asmzip large ZIP64 test
@rem Copyright (c) 2027 Tine Samir
@rem MIT License
@echo off
setlocal EnableExtensions
set "TESTS_DIR=%~dp0"
for %%I in ("%TESTS_DIR%..") do set "ROOT=%%~fI"
cd /d "%ROOT%"

if /i "%~1"=="--help" goto usage_ok
if /i "%~1"=="-h" goto usage_ok
if not "%~1"=="" goto error_arg

call "%TESTS_DIR%common.bat" :prepare
if errorlevel 1 exit /b 1
call "%TESTS_DIR%common.bat" :fetch_7zip
if errorlevel 1 exit /b 1
cd /d "%ROOT%"

set "BIG_MB=%ASMZIP_BIG_MB%"
if not defined BIG_MB set "BIG_MB=4380"
set "MANY=%ASMZIP_MANY_ENTRIES%"
if not defined MANY set "MANY=66000"
set "MIN_BYTES=%ASMZIP_MIN_BYTES%"
if not defined MIN_BYTES set "MIN_BYTES=4294967297"
set "KEEP=%ASMZIP_KEEP%"
if not defined KEEP set "KEEP=0"

set "WORK=%ASMZIP_BIG_WORK%"
if not defined WORK set "WORK=%ROOT%\build\%TARGET_ARG%\zip64-large"
mkdir "%WORK%" >nul 2>nul
call :cleanup

echo 7-Zip: %SEVENZ%
"%SEVENZ%" i 2>nul | findstr /m /c:"7-Zip" || echo.

rem Build the test tool against the current library.
set "TOOL=%WORK%\zip64_tool.exe"
if /i "%CC_STYLE%"=="cl" (
    "%CC_PATH%" /nologo /O2 /std:c11 /W3 /I"%ROOT%\src" "%ROOT%\tests\zip64_tool.c" "%ASMZIP_LIB_PATH%" /Fe:"%TOOL%"
) else (
    "%CC_PATH%" %CC_EXTRA% -O2 -std=c11 -Wall -Wextra -I"%ROOT%\src" -o "%TOOL%" "%ROOT%\tests\zip64_tool.c" "%ASMZIP_LIB_PATH%"
)
if errorlevel 1 exit /b 1

"%TOOL%" mb "%BIG_MB%" > "%WORK%\size.txt"
if errorlevel 1 goto error_size
set "SIZE="
for /f "tokens=2 delims==" %%A in ('type "%WORK%\size.txt"') do set "SIZE=%%A"
if not defined SIZE goto error_size

if "%ASMZIP_SKIP_DISK_CHECK%"=="1" goto skip_disk
set /a NEED_MB=%BIG_MB%*2+300
set "ASMZIP_PS_WORK=%WORK%"
powershell.exe -NoProfile -Command "[string][math]::Floor((New-Object System.IO.DriveInfo([System.IO.Path]::GetPathRoot($env:ASMZIP_PS_WORK))).AvailableFreeSpace / 1MB)" > "%WORK%\disk.txt"
if errorlevel 1 goto skip_disk
set "AVAIL_MB="
for /f "delims=" %%A in ('type "%WORK%\disk.txt"') do set "AVAIL_MB=%%A"
if defined AVAIL_MB if not "%AVAIL_MB%"=="" if %AVAIL_MB% LSS %NEED_MB% goto error_disk
:skip_disk

echo.
echo == 1. 7-Zip archive larger than 4 GiB with DEFLATE, read by asmzip ==
call :step1
if errorlevel 1 exit /b 1
echo.
echo == 2. 7-Zip archive with %MANY% entries, read by asmzip ==
call :step2
if errorlevel 1 exit /b 1
echo.
echo == 3. asmzip ZIP64 archives larger than 4 GiB, read by asmzip, unzip and 7-Zip ==
call :step3 patch
if errorlevel 1 exit /b 1
call :step3 desc
if errorlevel 1 exit /b 1

echo.
echo PASS: all large ZIP64 checks passed
if "%KEEP%"=="1" exit /b 0
call :cleanup
rmdir "%WORK%" 2>nul
exit /b 0

:step1
"%TOOL%" gen "%WORK%\src.bin" "%SIZE%" > "%WORK%\gen.txt"
if errorlevel 1 exit /b 1
set "HASH="
for /f "tokens=2 delims==" %%A in ('findstr /b /c:"fnv=" "%WORK%\gen.txt"') do set "HASH=%%A"
if not defined HASH goto error_hash
echo source: %SIZE% bytes, fnv=%HASH%
pushd "%WORK%"
"%SEVENZ%" a -tzip -mm=Deflate -mx=1 -bso0 -bsp0 "zip7z_big.zip" "src.bin"
if errorlevel 1 (
    popd
    exit /b 1
)
popd
call :check_min "%WORK%\zip7z_big.zip" "%MIN_BYTES%"
if errorlevel 1 goto error_small7z
echo 7-Zip archive: %FSIZE% bytes
del /q "%WORK%\src.bin"
"%TOOL%" asmread "%WORK%\zip7z_big.zip" > "%WORK%\out_7z_big.txt"
if errorlevel 1 goto error_read7z
findstr /b /c:"count=1 " "%WORK%\out_7z_big.txt" >nul || goto error_7z_big
findstr /b /c:"entry idx=0 " "%WORK%\out_7z_big.txt" | findstr /c:" method=8 " | findstr /c:" uncomp=%SIZE% " | findstr /c:" zip64=1 " | findstr /c:" fnv=%HASH% " >nul
if errorlevel 1 goto error_7z_big
findstr /b /c:"summary=ok" "%WORK%\out_7z_big.txt" >nul || goto error_7z_big
echo asmzip read the 7-Zip DEFLATE ZIP64 archive: size and hash match
del /q "%WORK%\zip7z_big.zip"
exit /b 0

:step2
"%TOOL%" mkmany "%WORK%\many" "%MANY%" >nul
if errorlevel 1 exit /b 1
pushd "%WORK%\many"
"%SEVENZ%" a -tzip -mx=1 -bso0 -bsp0 "%WORK%\zip7z_many.zip" *.txt
if errorlevel 1 (
    popd
    exit /b 1
)
popd
call :get_size "%WORK%\zip7z_many.zip"
echo 7-Zip archive: %FSIZE% bytes, %MANY% entries
rmdir /s /q "%WORK%\many"
"%TOOL%" asmread "%WORK%\zip7z_many.zip" --sample > "%WORK%\out_7z_many.txt"
if errorlevel 1 goto error_read7z_many
findstr /b /c:"count=%MANY% " "%WORK%\out_7z_many.txt" >nul || goto error_7z_many
set "POK=0"
for /f %%A in ('findstr /b /c:"pattern=ok" "%WORK%\out_7z_many.txt" ^| find /c /v ""') do set "POK=%%A"
if not "%POK%"=="3" goto error_7z_many
findstr /b /c:"summary=ok" "%WORK%\out_7z_many.txt" >nul || goto error_7z_many
echo asmzip read the 7-Zip archive with %MANY% entries; sample entries match
del /q "%WORK%\zip7z_many.zip"
exit /b 0

:step3
set "MODE=%~1"
set "ZIP=%WORK%\asmzip_big_%MODE%.zip"
"%TOOL%" asmwrite "%ZIP%" "%SIZE%" "%MODE%" > "%WORK%\write_%MODE%.txt"
if errorlevel 1 exit /b 1
set "WHASH="
for /f "tokens=2 delims==" %%A in ('findstr /b /c:"fnv=" "%WORK%\write_%MODE%.txt"') do set "WHASH=%%A"
if /i not "%WHASH%"=="%HASH%" goto error_write_hash
call :check_min "%ZIP%" "%MIN_BYTES%"
if errorlevel 1 goto error_smallasm
echo asmzip %MODE% archive: %FSIZE% bytes
"%TOOL%" asmread "%ZIP%" > "%WORK%\out_asm_%MODE%.txt"
if errorlevel 1 goto error_readasm
findstr /b /c:"count=2 " "%WORK%\out_asm_%MODE%.txt" >nul || goto error_asm_check
findstr /b /c:"entry idx=0 name=big.bin method=0 " "%WORK%\out_asm_%MODE%.txt" | findstr /c:" comp=%SIZE% uncomp=%SIZE% " | findstr /c:" zip64=1 " | findstr /c:" fnv=%HASH% " >nul
if errorlevel 1 goto error_asm_check
findstr /b /c:"entry idx=1 name=small.txt method=8 " "%WORK%\out_asm_%MODE%.txt" >nul || goto error_asm_check
findstr /b /c:"verify idx=1 small=ok" "%WORK%\out_asm_%MODE%.txt" >nul || goto error_asm_check
findstr /b /c:"summary=ok" "%WORK%\out_asm_%MODE%.txt" >nul || goto error_asm_check
where unzip.exe >nul 2>nul
if errorlevel 1 (
    echo unzip not found; skip unzip -t
    goto step3_7z
)
unzip.exe -tq "%ZIP%" > "%WORK%\unzip_%MODE%.txt" 2>&1
if errorlevel 1 (
    type "%WORK%\unzip_%MODE%.txt" 1>&2
    exit /b 1
)
findstr /c:"No errors detected" "%WORK%\unzip_%MODE%.txt" >nul || goto error_unzip
type "%WORK%\unzip_%MODE%.txt"
:step3_7z
"%SEVENZ%" t "%ZIP%" > "%WORK%\7z_%MODE%.txt" 2>&1
if errorlevel 1 (
    type "%WORK%\7z_%MODE%.txt" 1>&2
    exit /b 1
)
findstr /c:"Everything is Ok" "%WORK%\7z_%MODE%.txt" >nul || goto error_7z_test
echo 7-Zip test: Everything is Ok
del /q "%ZIP%"
exit /b 0

:check_min
set "FSIZE="
set "CMIN=%~2"
"%TOOL%" checkmin "%~1" "%CMIN%" > "%WORK%\size.txt"
if errorlevel 1 exit /b 1
for /f "tokens=2 delims==" %%A in ('type "%WORK%\size.txt"') do set "FSIZE=%%A"
if not defined FSIZE exit /b 1
exit /b 0

:get_size
set "FSIZE="
set "SZFILE=%~1"
"%TOOL%" size "%SZFILE%" > "%WORK%\size.txt"
if errorlevel 1 exit /b 1
for /f "tokens=2 delims==" %%A in ('type "%WORK%\size.txt"') do set "FSIZE=%%A"
if not defined FSIZE exit /b 1
exit /b 0

:cleanup
for %%F in (src.bin zip7z_big.zip zip7z_many.zip asmzip_big_patch.zip asmzip_big_desc.zip gen.txt out_7z_big.txt out_7z_many.txt write_patch.txt write_desc.txt out_asm_patch.txt out_asm_desc.txt unzip_patch.txt unzip_desc.txt 7z_patch.txt 7z_desc.txt size.txt) do (
    if exist "%WORK%\%%F" del /q "%WORK%\%%F"
)
if exist "%WORK%\many" rmdir /s /q "%WORK%\many"
exit /b 0

:usage_ok
echo usage: tests\test_zip64_large.bat
echo.
echo Environment:
echo   SEVENZ                 existing 7-Zip binary (downloaded if missing)
echo   ASMZIP_BIG_WORK        work directory (default: build\^<target^>\zip64-large)
echo   ASMZIP_BIG_MB          big entry size in MiB (default: 4380)
echo   ASMZIP_MANY_ENTRIES    entry count for the many-entries archive (default: 66000)
echo   ASMZIP_MIN_BYTES       minimum archive size (default: 4294967297)
echo   ASMZIP_SKIP_DISK_CHECK=1  skip the free space check
echo   ASMZIP_KEEP=1          keep the work directory
exit /b 0

:error_arg
echo error: unknown argument: %~1 (see --help) 1>&2
exit /b 1
:error_size
echo error: could not compute size from ASMZIP_BIG_MB 1>&2
exit /b 1
:error_disk
echo error: not enough free space in %WORK%: need %NEED_MB% MiB, have %AVAIL_MB% MiB 1>&2
exit /b 1
:error_hash
echo error: gen did not print a hash 1>&2
exit /b 1
:error_small7z
echo error: 7-Zip archive is too small 1>&2
exit /b 1
:error_read7z
echo error: asmzip failed to read the 7-Zip big archive 1>&2
exit /b 1
:error_7z_big
echo error: 7-Zip big entry check failed 1>&2
exit /b 1
:error_read7z_many
echo error: asmzip failed to read the 7-Zip many-entries archive 1>&2
exit /b 1
:error_7z_many
echo error: 7-Zip many-entries archive check failed 1>&2
exit /b 1
:error_write_hash
echo error: asmzip write hash mismatch 1>&2
exit /b 1
:error_smallasm
echo error: asmzip ZIP64 archive is too small 1>&2
exit /b 1
:error_readasm
echo error: asmzip failed to read its own ZIP64 archive 1>&2
exit /b 1
:error_asm_check
echo error: asmzip ZIP64 archive check failed 1>&2
exit /b 1
:error_unzip
echo error: unzip did not report an OK result 1>&2
exit /b 1
:error_7z_test
echo error: 7-Zip did not report an OK result 1>&2
exit /b 1
