@rem asmzip test runner
@rem Copyright (c) 2027 Tine Samir
@rem MIT License
@echo off
setlocal EnableExtensions
set "TESTS_DIR=%~dp0"
for %%I in ("%TESTS_DIR%..") do set "ROOT=%%~fI"
cd /d "%ROOT%"

set "TARGET_ARG=%TARGET%"
set "TOOLCHAIN_ARG=%TOOLCHAIN%"
set "FUZZ=0"
set "SKIP_SIZE=0"
set "SKIP_ZIP64=0"

:parse_args
if "%~1"=="" goto args_done
set "ARG=%~1"
if /i "%ARG%"=="--help" goto usage_ok
if /i "%ARG%"=="-h" goto usage_ok
if /i "%ARG%"=="--target" goto opt_target
if /i "%ARG:~0,9%"=="--target=" goto opt_target_eq
if /i "%ARG%"=="--toolchain" goto opt_toolchain
if /i "%ARG:~0,12%"=="--toolchain=" goto opt_toolchain_eq
if /i "%ARG%"=="--fuzz" goto opt_fuzz
if /i "%ARG%"=="--skip-size" (
    set "SKIP_SIZE=1"
    shift
    goto parse_args
)
if /i "%ARG%"=="--skip-zip64" (
    set "SKIP_ZIP64=1"
    shift
    goto parse_args
)
if "%ARG:~0,2%"=="--" goto error_unknown_option
goto error_unknown_arg

:opt_target
if "%~2"=="" goto error_target_value
set "TARGET_ARG=%~2"
shift
shift
goto parse_args

:opt_target_eq
set "TARGET_ARG=%ARG:~9%"
if not defined TARGET_ARG goto error_target_value
shift
goto parse_args

:opt_toolchain
if "%~2"=="" goto error_toolchain_value
set "TOOLCHAIN_ARG=%~2"
shift
shift
goto parse_args

:opt_toolchain_eq
set "TOOLCHAIN_ARG=%ARG:~12%"
if not defined TOOLCHAIN_ARG goto error_toolchain_value
shift
goto parse_args

:opt_fuzz
set "FUZZ=100000"
if not "%~2"=="" (
    echo %~2| findstr /r "^[0-9][0-9]*$" >nul
    if not errorlevel 1 (
        set "FUZZ=%~2"
        shift
    )
)
shift
goto parse_args

:args_done
if defined TARGET_ARG (
    if /i "%TARGET_ARG%"=="win32" set "TARGET_ARG=win32"
    if /i "%TARGET_ARG%"=="win64" set "TARGET_ARG=win64"
    if /i "%TARGET_ARG%"=="winarm64" set "TARGET_ARG=winarm64"
)
if not defined TOOLCHAIN_ARG set "TOOLCHAIN_ARG=auto"
call "%TESTS_DIR%common.bat" :prepare
if errorlevel 1 exit /b 1
cd /d "%ROOT%"

set "WORK=%ROOT%\build\%TARGET_ARG%\test-work"
if exist "%WORK%" rmdir /s /q "%WORK%"
mkdir "%WORK%"
cd /d "%WORK%"

echo == unit tests (%TARGET_ARG%) ==
if /i "%CC_STYLE%"=="cl" (
    "%CC_PATH%" /nologo /O2 /std:c11 /W3 /I"%ROOT%\src" "%ROOT%\tests\test_asmzip.c" "%ASMZIP_LIB_PATH%" /Fe:"%WORK%\test_asmzip.exe"
) else (
    "%CC_PATH%" %CC_EXTRA% -O2 -std=c11 -Wall -Wextra -I"%ROOT%\src" -o "%WORK%\test_asmzip.exe" "%ROOT%\tests\test_asmzip.c" "%ASMZIP_LIB_PATH%"
)
if errorlevel 1 exit /b 1
"%WORK%\test_asmzip.exe"
if errorlevel 1 exit /b 1

echo == example unzip ==
if /i "%CC_STYLE%"=="cl" (
    "%CC_PATH%" /nologo /O2 /std:c11 /W3 /I"%ROOT%\src" "%ROOT%\examples\unzip.c" "%ASMZIP_LIB_PATH%" /Fe:"%WORK%\unzip_example.exe"
) else (
    "%CC_PATH%" %CC_EXTRA% -O2 -std=c11 -Wall -Wextra -I"%ROOT%\src" -o "%WORK%\unzip_example.exe" "%ROOT%\examples\unzip.c" "%ASMZIP_LIB_PATH%"
)
if errorlevel 1 exit /b 1
mkdir "%WORK%\example_work"
cd /d "%WORK%\example_work"
..\unzip_example.exe ..\asmzip_file_test.zip >nul
if errorlevel 1 exit /b 1
if not exist from_file.bin exit /b 1
cd /d "%WORK%"

if "%FUZZ%"=="0" goto after_fuzz
echo == fuzz (%FUZZ% iterations) ==
if /i "%CC_STYLE%"=="cl" (
    "%CC_PATH%" /nologo /O2 /std:c11 /W3 /I"%ROOT%\src" "%ROOT%\tests\fuzz_reader.c" "%ASMZIP_LIB_PATH%" /Fe:"%WORK%\fuzz_reader.exe"
) else (
    "%CC_PATH%" %CC_EXTRA% -O2 -std=c11 -Wall -Wextra -I"%ROOT%\src" -o "%WORK%\fuzz_reader.exe" "%ROOT%\tests\fuzz_reader.c" "%ASMZIP_LIB_PATH%"
)
if errorlevel 1 exit /b 1
"%WORK%\fuzz_reader.exe" %FUZZ%
if errorlevel 1 exit /b 1
:after_fuzz

if "%SKIP_SIZE%"=="1" goto after_size
echo.
echo == size comparison ==
cd /d "%ROOT%"
call "%ROOT%\tests\test_size_compare.bat"
if errorlevel 1 exit /b 1
:after_size

if "%SKIP_ZIP64%"=="1" goto done
echo.
echo == large ZIP64 ==
cd /d "%ROOT%"
call "%ROOT%\tests\test_zip64_large.bat"
if errorlevel 1 exit /b 1

:done
echo.
echo all selected tests passed
exit /b 0

:usage_ok
echo usage: tests\test.bat [options]
echo.
echo Options:
echo   --target NAME      select target: win32, win64, or winarm64
echo   --toolchain NAME   select tool set: auto, msvc, llvm, or mingw
echo   --fuzz [N]         also run the reader fuzz harness (default 100000)
echo   --skip-size        skip tests\test_size_compare.bat
echo   --skip-zip64       skip tests\test_zip64_large.bat
echo   --help, -h         print this help
echo.
echo Environment:
echo   ASMGZ_LIB          path or folder of libasmgz.lib or libasmgz.a
echo   SEVENZ             existing 7-Zip binary (downloaded if missing)
echo.
echo Run this from a developer prompt for the target architecture.
exit /b 0

:error_unknown_option
echo error: unknown option: %ARG% ^(see --help^) 1>&2
exit /b 1
:error_unknown_arg
echo error: unknown argument: %ARG% ^(see --help^) 1>&2
exit /b 1
:error_target_value
echo error: --target needs a value 1>&2
exit /b 1
:error_toolchain_value
echo error: --toolchain needs a value 1>&2
exit /b 1
