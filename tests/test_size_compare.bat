@rem asmzip size comparison test
@rem Copyright (c) 2027 Tine Samir
@rem MIT License
@echo off
setlocal EnableExtensions EnableDelayedExpansion
set "TESTS_DIR=%~dp0"
for %%I in ("%TESTS_DIR%..") do set "ROOT=%%~fI"
cd /d "%ROOT%"

if /i "%~1"=="--help" goto usage_ok
if /i "%~1"=="-h" goto usage_ok
if not "%~1"=="" goto error_arg

call "%TESTS_DIR%common.bat" :prepare
if errorlevel 1 exit /b 1
cd /d "%ROOT%"
where tar.exe >nul 2>nul
if errorlevel 1 goto error_tar

set "WORK=%ASMZIP_SIZE_WORK%"
if not defined WORK set "WORK=%ROOT%\build\%TARGET_ARG%\size-compare"
set "SRC=%WORK%\src"
set "OUT=%WORK%\out"
mkdir "%SRC%" >nul 2>nul
if exist "%OUT%" rmdir /s /q "%OUT%"
mkdir "%OUT%"
if errorlevel 1 exit /b 1

set "MINIZ_URL=https://github.com/richgel999/miniz/releases/download/3.1.2/miniz-3.1.2.zip"
set "KUBAZIP_URL=https://github.com/kuba--/zip/archive/de93e26c61d9899e6c415264122fabcb7aefb160.tar.gz"
set "ZLIB_URL=https://github.com/madler/zlib/archive/refs/tags/v1.3.1.tar.gz"
set "ZLIB_NG_URL=https://github.com/zlib-ng/zlib-ng/archive/refs/tags/2.3.3.tar.gz"
set "CANADA_URL=https://raw.githubusercontent.com/serde-rs/json-benchmark/17b13dd2d7a5e5fdd5594e847077932f955b5e2b/data/canada.json"
set "CANADA_SIZE=2251051"

echo == target: %TARGET_ARG% (toolchain: %TC%, compiler: %CC_PATH%) ==
echo == sources ==
if not exist "%SRC%\miniz-3.1.2\miniz.c" (
    if not exist "%SRC%\miniz-3.1.2.zip" call "%TESTS_DIR%common.bat" :download "%MINIZ_URL%" "%SRC%\miniz-3.1.2.zip"
    if errorlevel 1 goto error_download
    if not exist "%SRC%\miniz-3.1.2" mkdir "%SRC%\miniz-3.1.2"
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -LiteralPath '%SRC%\miniz-3.1.2.zip' -DestinationPath '%SRC%\miniz-3.1.2' -Force"
    if errorlevel 1 goto error_extract
)
if not exist "%SRC%\kubazip\src\zip.c" (
    if not exist "%SRC%\kubazip.tar.gz" call "%TESTS_DIR%common.bat" :download "%KUBAZIP_URL%" "%SRC%\kubazip.tar.gz"
    if errorlevel 1 goto error_download
    if not exist "%SRC%\kubazip" mkdir "%SRC%\kubazip"
    tar.exe -xzf "%SRC%\kubazip.tar.gz" -C "%SRC%\kubazip" --strip-components=1
    if errorlevel 1 goto error_extract
)
if not exist "%SRC%\zlib-1.3.1\zlib.h" (
    if not exist "%SRC%\zlib-1.3.1.tar.gz" call "%TESTS_DIR%common.bat" :download "%ZLIB_URL%" "%SRC%\zlib-1.3.1.tar.gz"
    if errorlevel 1 goto error_download
    if not exist "%SRC%\zlib-1.3.1" mkdir "%SRC%\zlib-1.3.1"
    tar.exe -xzf "%SRC%\zlib-1.3.1.tar.gz" -C "%SRC%\zlib-1.3.1" --strip-components=1
    if errorlevel 1 goto error_extract
)
if not exist "%SRC%\zlib-ng-2.3.3\configure" (
    if not exist "%SRC%\zlib-ng-2.3.3.tar.gz" call "%TESTS_DIR%common.bat" :download "%ZLIB_NG_URL%" "%SRC%\zlib-ng-2.3.3.tar.gz"
    if errorlevel 1 goto error_download
    if not exist "%SRC%\zlib-ng-2.3.3" mkdir "%SRC%\zlib-ng-2.3.3"
    tar.exe -xzf "%SRC%\zlib-ng-2.3.3.tar.gz" -C "%SRC%\zlib-ng-2.3.3" --strip-components=1
    if errorlevel 1 goto error_extract
)
if not exist "%SRC%\canada.json" call "%TESTS_DIR%common.bat" :download "%CANADA_URL%" "%SRC%\canada.json"
if errorlevel 1 goto error_download
for %%A in ("%SRC%\canada.json") do set "CSIZE=%%~zA"
if not "%CSIZE%"=="%CANADA_SIZE%" goto error_canada

echo == build ==
rem asmzip
set "OBJ_INC1=%ROOT%\src"
set "OBJ_INC2=%ROOT%\src"
call :compile_c "%OUT%\asmzip_zip.obj" "%ROOT%\examples\zip.c"
if errorlevel 1 exit /b 1
call :compile_c "%OUT%\asmzip_unzip.obj" "%ROOT%\examples\unzip.c"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\asmzip_zip.obj" "%ASMZIP_LIB_PATH%"
call :link_exe "%OUT%\asmzip_zip.exe"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\asmzip_unzip.obj" "%ASMZIP_LIB_PATH%"
call :link_exe "%OUT%\asmzip_unzip.exe"
if errorlevel 1 exit /b 1

rem miniz alone
set "OBJ_INC1=%SRC%\miniz-3.1.2"
set "OBJ_INC2=%SRC%\miniz-3.1.2"
call :compile_c "%OUT%\miniz.obj" "%SRC%\miniz-3.1.2\miniz.c"
if errorlevel 1 exit /b 1
call :compile_c "%OUT%\miniz_zip.obj" "%ROOT%\tests\size_compare\miniz_zip.c"
if errorlevel 1 exit /b 1
call :compile_c "%OUT%\miniz_unzip.obj" "%ROOT%\tests\size_compare\miniz_unzip.c"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\miniz_zip.obj" "%OUT%\miniz.obj"
call :link_exe "%OUT%\miniz_zip.exe"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\miniz_unzip.obj" "%OUT%\miniz.obj"
call :link_exe "%OUT%\miniz_unzip.exe"
if errorlevel 1 exit /b 1

rem miniz + kubazip
set "OBJ_INC1=%SRC%\kubazip\src"
set "OBJ_INC2=%SRC%\kubazip\src"
call :compile_c "%OUT%\kubazip.obj" "%SRC%\kubazip\src\zip.c"
if errorlevel 1 exit /b 1
call :compile_c "%OUT%\kubazip_zip.obj" "%ROOT%\tests\size_compare\kubazip_zip.c"
if errorlevel 1 exit /b 1
call :compile_c "%OUT%\kubazip_unzip.obj" "%ROOT%\tests\size_compare\kubazip_unzip.c"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\kubazip_zip.obj" "%OUT%\kubazip.obj"
call :link_exe "%OUT%\kubazip_zip.exe"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\kubazip_unzip.obj" "%OUT%\kubazip.obj"
call :link_exe "%OUT%\kubazip_unzip.exe"
if errorlevel 1 exit /b 1

rem zlib + minizip
set "OBJ_INC1=%SRC%\zlib-1.3.1"
set "OBJ_INC2=%SRC%\zlib-1.3.1"
set "ZLIB_OBJS="
for %%F in (adler32 compress crc32 deflate gzclose gzlib gzread gzwrite infback inffast inflate inftrees trees uncompr zutil) do (
    call :compile_c "%OUT%\zlib_%%F.obj" "%SRC%\zlib-1.3.1\%%F.c"
    if errorlevel 1 exit /b 1
    set "ZLIB_OBJS=!ZLIB_OBJS! "%OUT%\zlib_%%F.obj""
)
set "MZ=%SRC%\zlib-1.3.1\contrib\minizip"
set "OBJ_INC1=%SRC%\zlib-1.3.1"
set "OBJ_INC2=%MZ%"
for %%F in (zip unzip ioapi) do (
    call :compile_c "%OUT%\minizip_%%F.obj" "%MZ%\%%F.c"
    if errorlevel 1 exit /b 1
)
call :compile_c "%OUT%\minizip_zipmain.obj" "%ROOT%\tests\size_compare\minizip_zip.c"
if errorlevel 1 exit /b 1
call :compile_c "%OUT%\minizip_unzipmain.obj" "%ROOT%\tests\size_compare\minizip_unzip.c"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\minizip_zipmain.obj" "%OUT%\minizip_zip.obj" "%OUT%\minizip_ioapi.obj" !ZLIB_OBJS!
call :link_exe "%OUT%\minizip_zip.exe"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\minizip_unzipmain.obj" "%OUT%\minizip_unzip.obj" "%OUT%\minizip_ioapi.obj" !ZLIB_OBJS!
call :link_exe "%OUT%\minizip_unzip.exe"
if errorlevel 1 exit /b 1

set "LIBS=asmzip miniz kubazip minizip"
echo zlib-ng+minizip skipped on Windows (needs POSIX configure)

rem timer
set "OBJ_INC1=%ROOT%\tests\size_compare"
set "OBJ_INC2=%ROOT%\tests\size_compare"
call :compile_c "%OUT%\timer.obj" "%ROOT%\tests\size_compare\timer.c"
if errorlevel 1 exit /b 1
set L_OBJS="%OUT%\timer.obj"
call :link_exe "%OUT%\timer.exe"
if errorlevel 1 exit /b 1

echo == round trip checks ==
for %%L in (%LIBS%) do (
    set "RT=%WORK%\rt\%%L"
    if exist "!RT!" rmdir /s /q "!RT!"
    mkdir "!RT!\in"
    mkdir "!RT!\out"
    echo hello size compare> "!RT!\in\a.txt"
    copy /y "%SRC%\canada.json" "!RT!\in\b.bin" >nul
    pushd "!RT!\in"
    "%OUT%\%%L_zip.exe" "!RT!\t.zip" a.txt b.bin >nul
    if errorlevel 1 (
        popd
        exit /b 1
    )
    popd
    pushd "!RT!\out"
    "%OUT%\%%L_unzip.exe" "!RT!\t.zip" >nul
    if errorlevel 1 (
        popd
        exit /b 1
    )
    popd
    fc /b "!RT!\in\a.txt" "!RT!\out\a.txt" >nul
    if errorlevel 1 goto error_roundtrip
    fc /b "!RT!\in\b.bin" "!RT!\out\b.bin" >nul
    if errorlevel 1 goto error_roundtrip
    where unzip.exe >nul 2>nul
    if not errorlevel 1 (
        unzip.exe -tq "!RT!\t.zip" >nul
        if errorlevel 1 goto error_roundtrip
    )
    rmdir /s /q "!RT!"
)
echo all %LIBS% zip/unzip pairs round-trip

echo.
echo == canada.json speed test (default compression levels, ms per run) ==
set "SPEED_REPS=%ASMZIP_SPEED_REPS%"
if not defined SPEED_REPS set "SPEED_REPS=10"
echo %SPEED_REPS%| findstr /r "^[0-9][0-9]*$" >nul
if errorlevel 1 goto error_reps
if "%SPEED_REPS%"=="0" goto error_reps
set "SP=%WORK%\speed"
if exist "%SP%" rmdir /s /q "%SP%"
mkdir "%SP%\in"
mkdir "%SP%\out"
copy /y "%SRC%\canada.json" "%SP%\in\canada.json" >nul
echo library         zip ms       unzip ms      archive B      ratio
for %%L in (%LIBS%) do (
    set "LIBNAME=%%L"
    if "%%L"=="kubazip" set "LIBNAME=miniz+kubazip"
    if "%%L"=="minizip" set "LIBNAME=zlib+minizip"
    del /q "%SP%\t.zip" >nul 2>nul
    del /q "%SP%\out\canada.json" >nul 2>nul
    "%OUT%\timer.exe" "%SPEED_REPS%" "%SP%\in" "%OUT%\%%L_zip.exe" "%SP%\t.zip" "%SP%\in\canada.json" > "%OUT%\timer.txt"
    if errorlevel 1 exit /b 1
    set "ZMS="
    for /f "delims=" %%A in ('type "%OUT%\timer.txt"') do set "ZMS=%%A"
    "%OUT%\timer.exe" "%SPEED_REPS%" "%SP%\out" "%OUT%\%%L_unzip.exe" "%SP%\t.zip" > "%OUT%\timer.txt"
    if errorlevel 1 exit /b 1
    set "UMS="
    for /f "delims=" %%A in ('type "%OUT%\timer.txt"') do set "UMS=%%A"
    fc /b "%SP%\in\canada.json" "%SP%\out\canada.json" >nul
    if errorlevel 1 goto error_roundtrip
    for %%A in ("%SP%\t.zip") do set "ASIZE=%%~zA"
    set /a R10=2251051*10/!ASIZE!
    set /a R1=!R10!/10
    set /a R2=!R10!-!R1!*10
    echo !LIBNAME!        !ZMS!        !UMS!        !ASIZE!        !R1!.!R2!x
)
if exist "%SP%" rmdir /s /q "%SP%"

echo.
echo == executable sizes (bytes) ==
echo library         zip           unzip         total
for %%L in (%LIBS%) do (
    set "LIBNAME=%%L"
    if "%%L"=="kubazip" set "LIBNAME=miniz+kubazip"
    if "%%L"=="minizip" set "LIBNAME=zlib+minizip"
    for %%A in ("%OUT%\%%L_zip.exe") do set "ZS=%%~zA"
    for %%A in ("%OUT%\%%L_unzip.exe") do set "US=%%~zA"
    set /a TOT=!ZS!+!US!
    echo !LIBNAME!        !ZS!        !US!        !TOT!
)
echo.
echo binaries are in %OUT%
echo PASS: size comparison done
exit /b 0

:compile_c
set "C_OUT=%~1"
set "C_SRC=%~2"
if /i "%CC_STYLE%"=="cl" (
    "%CC_PATH%" /nologo /O1 /Gy /GS- /D_CRT_SECURE_NO_WARNINGS /I"%OBJ_INC1%" /I"%OBJ_INC2%" /Fo:"%C_OUT%" /c "%C_SRC%"
) else (
    "%CC_PATH%" %CC_EXTRA% -Os -ffunction-sections -fdata-sections -I"%OBJ_INC1%" -I"%OBJ_INC2%" -c "%C_SRC%" -o "%C_OUT%"
)
if errorlevel 1 exit /b 1
exit /b 0

:link_exe
set "L_OUT=%~1"
if /i "%CC_STYLE%"=="cl" (
    "%CC_PATH%" /nologo /O1 /Gy /GS- /Fe:"%L_OUT%" %L_OBJS% /link /OPT:REF /OPT:ICF
) else (
    "%CC_PATH%" %CC_EXTRA% -Os -ffunction-sections -fdata-sections -Wl,--gc-sections -s -o "%L_OUT%" %L_OBJS%
)
if errorlevel 1 exit /b 1
exit /b 0

:usage_ok
echo usage: tests\test_size_compare.bat
echo.
echo Environment:
echo   ASMZIP_SIZE_WORK   work directory (default: build\^<target^>\size-compare)
echo   ASMZIP_SPEED_REPS  timed runs per library (default: 10)
echo.
echo Needs a C compiler matching the selected toolchain, curl or PowerShell,
echo Windows tar, and network access for the first run.
exit /b 0

:error_arg
echo error: unknown argument: %~1 (see --help) 1>&2
exit /b 1
:error_tar
echo error: tar.exe not found 1>&2
exit /b 1
:error_download
echo error: download failed 1>&2
exit /b 1
:error_extract
echo error: source extract failed 1>&2
exit /b 1
:error_canada
echo error: canada.json size mismatch 1>&2
exit /b 1
:error_roundtrip
echo error: round trip content mismatch 1>&2
exit /b 1
:error_reps
echo error: ASMZIP_SPEED_REPS must be a positive number 1>&2
exit /b 1
