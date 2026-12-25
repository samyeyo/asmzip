@rem asmzip
@rem Copyright (c) 2027 Tine Samir
@rem MIT License
@echo off
setlocal EnableExtensions
cd /d "%~dp0"

set "TARGET_ARG=%TARGET%"
set "TOOLCHAIN_ARG=%TOOLCHAIN%"
set "CLEAN=0"
set "CONFIG=0"

:parse_args
if "%~1"=="" goto parse_done
set "ARG=%~1"
if /i "%ARG%"=="--clean" (
    set "CLEAN=1"
    shift
    goto parse_args
)
if /i "%ARG%"=="--config" (
    set "CONFIG=1"
    shift
    goto parse_args
)
if /i "%ARG%"=="--help" goto print_help
if /i "%ARG%"=="-h" goto print_help
if /i "%ARG%"=="--target" goto opt_target
if /i "%ARG:~0,9%"=="--target=" goto opt_target_eq
if /i "%ARG%"=="--toolchain" goto opt_toolchain
if /i "%ARG:~0,12%"=="--toolchain=" goto opt_toolchain_eq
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

:print_help
echo usage: build.bat [options]
echo.
echo Options:
echo   --target NAME      select target (default: host target): win32, win64, winarm64
echo   --toolchain NAME   select tool set (default: auto): auto, msvc, llvm, mingw
echo                      (winarm64 uses msvc / armasm64 only)
echo   --config           print detected tools and outputs
echo   --clean            remove build outputs for the target
echo   --help, -h         print this help
echo.
echo Environment:
echo   CC, AS, AR         override tools used by the selected tool set
echo   TARGET, TOOLCHAIN  default values for --target and --toolchain
echo   ASMGZ_LIB          path or folder of libasmgz.lib or libasmgz.a
exit /b 0

:parse_done
if "%CONFIG%"=="1" if "%CLEAN%"=="1" goto error_config_clean
if not defined TOOLCHAIN_ARG set "TOOLCHAIN_ARG=auto"

set "CPU=x64"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "CPU=arm64"
if /i "%PROCESSOR_ARCHITEW6432%"=="ARM64" set "CPU=arm64"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86" if not defined PROCESSOR_ARCHITEW6432 set "CPU=x86"

if defined TARGET_ARG goto have_target
set "TARGET_ARG=win64"
if /i "%CPU%"=="x86" set "TARGET_ARG=win32"
if /i "%CPU%"=="arm64" set "TARGET_ARG=winarm64"

:have_target
if /i "%TARGET_ARG%"=="win64" goto target_win64
if /i "%TARGET_ARG%"=="win32" goto target_win32
if /i "%TARGET_ARG%"=="winarm64" goto target_winarm64
goto error_bad_target

:target_win64
set "TARGET_ARG=win64"
set "OUT=build\win64"
set "SRC=src\win64"
set "TRIPLE=x86_64-w64-windows-gnu"
set "MACHINE=x64"
goto target_ready

:target_win32
set "TARGET_ARG=win32"
set "OUT=build\win32"
set "SRC=src\win32"
set "TRIPLE=i686-w64-windows-gnu"
set "MACHINE=x86"
goto target_ready

:target_winarm64
set "TARGET_ARG=winarm64"
set "OUT=build\winarm64"
set "SRC=src\winarm64"
set "TRIPLE="
set "MACHINE=arm64"
goto target_ready

:target_ready
if not defined TOOLCHAIN_ARG set "TOOLCHAIN_ARG=auto"
if /i "%TARGET_ARG%"=="winarm64" goto toolchain_arm64
if /i "%TOOLCHAIN_ARG%"=="auto" goto detect_auto
if /i "%TOOLCHAIN_ARG%"=="msvc" goto explicit_msvc
if /i "%TOOLCHAIN_ARG%"=="llvm" goto explicit_llvm
if /i "%TOOLCHAIN_ARG%"=="mingw" goto explicit_mingw
goto error_bad_toolchain

:toolchain_arm64
if /i "%TOOLCHAIN_ARG%"=="auto" goto arm64_try_msvc
if /i "%TOOLCHAIN_ARG%"=="msvc" goto explicit_msvc
if /i "%TOOLCHAIN_ARG%"=="llvm" goto error_bad_combo
if /i "%TOOLCHAIN_ARG%"=="mingw" goto error_bad_combo
goto error_bad_toolchain

:arm64_try_msvc
call :try_msvc
if errorlevel 1 goto error_no_toolchain
goto detected

:detect_auto
call :try_msvc
if not errorlevel 1 goto detected
call :try_llvm
if not errorlevel 1 goto detected
call :try_mingw
if not errorlevel 1 goto detected
goto error_no_toolchain

:explicit_msvc
call :try_msvc
if errorlevel 1 goto error_explicit_tool
goto detected

:explicit_llvm
call :try_llvm
if errorlevel 1 goto error_explicit_tool
goto detected

:explicit_mingw
call :try_mingw
if errorlevel 1 goto error_explicit_tool
goto detected

:detected
set "LIB_NAME=libasmzip.a"
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" set "LIB_NAME=libasmzip.lib"
if /i "%TOOLCHAIN_RESOLVED%"=="llvm" if /i "%CC_KIND%"=="clangcl" set "LIB_NAME=libasmzip.lib"
if "%CONFIG%"=="1" goto do_config
if "%CLEAN%"=="1" goto do_clean
call :resolve_asmgz
if errorlevel 1 exit /b 1
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" goto build_msvc
if /i "%TOOLCHAIN_RESOLVED%"=="llvm" goto build_llvm
if /i "%TOOLCHAIN_RESOLVED%"=="mingw" goto build_mingw
goto error_no_toolchain

:do_config
echo Target: %TARGET_ARG%
echo Toolchain: %TOOLCHAIN_RESOLVED%
echo Output dir: %OUT%
echo Outputs: %OUT%\%LIB_NAME%
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" goto config_msvc
echo Compiler: %CC_PATH%
echo Archiver: %AR_PATH%
exit /b 0
:config_msvc
echo Assembler: %ASM_PATH%
echo Archiver: %AR_PATH%
exit /b 0

:do_clean
call :clean_outputs
exit /b 0

:build_msvc
if not exist "%OUT%" (
    mkdir "%OUT%"
    if errorlevel 1 exit /b 1
)
call :clean_outputs
for %%F in (asmzip_util asmzip_writer asmzip_reader asmzip_file asmzip_filew) do (
    if /i "%TARGET_ARG%"=="winarm64" (
        "%ASM_PATH%" -nologo -I "%SRC%" %ASFLAGS% -o "%OUT%\%%F.obj" "%SRC%\%%F.asm"
    ) else (
        if /i "%TARGET_ARG%"=="win64" (
            "%ASM_PATH%" /nologo /c /Fo"%OUT%\%%F.obj" "%SRC%\%%F.asm"
        ) else (
            "%ASM_PATH%" /nologo /c /coff /Fo"%OUT%\%%F.obj" "%SRC%\%%F.asm"
        )
    )
    if errorlevel 1 exit /b 1
)
"%AR_PATH%" /nologo /out:"%OUT%\%LIB_NAME%" "%OUT%\asmzip_util.obj" "%OUT%\asmzip_writer.obj" "%OUT%\asmzip_reader.obj" "%OUT%\asmzip_file.obj" "%OUT%\asmzip_filew.obj" "%ASMGZ_LIB%"
if errorlevel 1 exit /b 1
echo built %OUT%\%LIB_NAME%
exit /b 0

:build_llvm
if not exist "%OUT%" (
    mkdir "%OUT%"
    if errorlevel 1 exit /b 1
)
call :clean_outputs
if /i "%CC_KIND%"=="clangcl" goto build_llvm_cl
for %%F in (asmzip_util asmzip_writer asmzip_reader asmzip_file asmzip_filew) do (
    "%CC_PATH%" --target=%TRIPLE% -c "%SRC%\%%F.s" -o "%OUT%\%%F.o"
    if errorlevel 1 exit /b 1
)
goto build_archive
:build_llvm_cl
for %%F in (asmzip_util asmzip_writer asmzip_reader asmzip_file asmzip_filew) do (
    "%CC_PATH%" /nologo /c /Fo"%OUT%\%%F.o" /clang:--target=%TRIPLE% "%SRC%\%%F.s"
    if errorlevel 1 exit /b 1
)
:build_archive
call :merge_asmgz
if errorlevel 1 exit /b 1
echo built %OUT%\%LIB_NAME%
exit /b 0

:build_mingw
if not exist "%OUT%" (
    mkdir "%OUT%"
    if errorlevel 1 exit /b 1
)
call :clean_outputs
for %%F in (asmzip_util asmzip_writer asmzip_reader asmzip_file asmzip_filew) do (
    "%CC_PATH%" -c "%SRC%\%%F.s" -o "%OUT%\%%F.o"
    if errorlevel 1 exit /b 1
)
call :merge_asmgz
if errorlevel 1 exit /b 1
echo built %OUT%\%LIB_NAME%
exit /b 0

:merge_asmgz
set "MERGE_DIR=%OUT%\merge"
if exist "%MERGE_DIR%" rmdir /s /q "%MERGE_DIR%"
mkdir "%MERGE_DIR%"
pushd "%MERGE_DIR%"
"%AR_PATH%" x "%ASMGZ_LIB%"
if errorlevel 1 (
    popd
    exit /b 1
)
popd
"%AR_PATH%" rcs "%OUT%\%LIB_NAME%" "%OUT%\asmzip_util.o" "%OUT%\asmzip_writer.o" "%OUT%\asmzip_reader.o" "%OUT%\asmzip_file.o" "%OUT%\asmzip_filew.o" "%MERGE_DIR%\*.o"
if errorlevel 1 exit /b 1
rmdir /s /q "%MERGE_DIR%"
exit /b 0

:resolve_asmgz
if not defined ASMGZ_LIB goto ra_default
if exist "%ASMGZ_LIB%\" goto ra_dir
if exist "%ASMGZ_LIB%" exit /b 0
goto ra_missing
:ra_dir
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" set "RA_FILE=libasmgz.lib"
if /i not "%TOOLCHAIN_RESOLVED%"=="msvc" set "RA_FILE=libasmgz.a"
if exist "%ASMGZ_LIB%\%RA_FILE%" set "ASMGZ_LIB=%ASMGZ_LIB%\%RA_FILE%"
if not exist "%ASMGZ_LIB%" goto ra_missing
exit /b 0
:ra_default
set "RA_FILE=libasmgz.a"
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" set "RA_FILE=libasmgz.lib"
set "ASMGZ_LIB=..\asmgz\build\%TARGET_ARG%\%RA_FILE%"
if not exist "%ASMGZ_LIB%" goto ra_missing
exit /b 0
:ra_missing
echo error: asmgz library not found: %ASMGZ_LIB% ^(build asmgz first, or set ASMGZ_LIB^) >&2
exit /b 1

:clean_outputs
if exist "%OUT%" (
    for %%F in (asmzip_util asmzip_writer asmzip_reader asmzip_file asmzip_filew) do (
        if exist "%OUT%\%%F.o" del /q "%OUT%\%%F.o"
        if exist "%OUT%\%%F.obj" del /q "%OUT%\%%F.obj"
    )
    if exist "%OUT%\libasmzip.a" del /q "%OUT%\libasmzip.a"
    if exist "%OUT%\libasmzip.lib" del /q "%OUT%\libasmzip.lib"
    if exist "%OUT%\merge" rmdir /s /q "%OUT%\merge"
)
exit /b 0

:find_tool
set "TOOL_PATH="
if exist "%~1" set "TOOL_PATH=%~1"
if defined TOOL_PATH exit /b 0
for /f "delims=" %%I in ('where "%~1" 2^>nul') do if not defined TOOL_PATH set "TOOL_PATH=%%I"
if not defined TOOL_PATH exit /b 1
exit /b 0

:try_msvc
set "ASM_PATH="
set "AR_PATH="
set "TOOLCHAIN_RESOLVED="
if /i "%TARGET_ARG%"=="winarm64" set "DEF_ASM=armasm64.exe"
if /i "%TARGET_ARG%"=="win64" set "DEF_ASM=ml64.exe"
if /i "%TARGET_ARG%"=="win32" set "DEF_ASM=ml.exe"
if defined AS goto msvc_as_override
set "CAND=%DEF_ASM%"
goto msvc_as_find
:msvc_as_override
set "CAND=%AS%"
:msvc_as_find
call :find_tool "%CAND%"
if errorlevel 1 exit /b 1
set "ASM_PATH=%TOOL_PATH%"
if defined AR goto msvc_ar_override
set "CAND=lib.exe"
goto msvc_ar_find
:msvc_ar_override
set "CAND=%AR%"
:msvc_ar_find
call :find_tool "%CAND%"
if errorlevel 1 exit /b 1
set "AR_PATH=%TOOL_PATH%"
set "TOOLCHAIN_RESOLVED=msvc"
exit /b 0

:try_llvm
set "CC_PATH="
set "CC_KIND="
set "AR_PATH="
set "TOOLCHAIN_RESOLVED="
if defined CC goto llvm_cc_override
call :find_tool clang.exe
if not errorlevel 1 goto llvm_cc_found
call :find_tool clang-cl.exe
if errorlevel 1 exit /b 1
goto llvm_cc_found
:llvm_cc_override
call :find_tool "%CC%"
if errorlevel 1 exit /b 1
:llvm_cc_found
set "CC_PATH=%TOOL_PATH%"
set "CC_EXE="
for %%I in ("%CC_PATH%") do set "CC_EXE=%%~nxI"
echo "%CC_EXE%" | findstr /i /c:"clang-cl" >nul
if not errorlevel 1 set "CC_KIND=clangcl"
if defined CC_KIND goto llvm_kind_ok
echo "%CC_EXE%" | findstr /i /c:"clang" >nul
if errorlevel 1 exit /b 1
:llvm_kind_ok
if defined AR goto llvm_ar_override
call :find_tool llvm-ar.exe
if not errorlevel 1 goto llvm_ar_found
call :find_tool ar.exe
if errorlevel 1 exit /b 1
goto llvm_ar_found
:llvm_ar_override
call :find_tool "%AR%"
if errorlevel 1 exit /b 1
:llvm_ar_found
set "AR_PATH=%TOOL_PATH%"
set "TOOLCHAIN_RESOLVED=llvm"
exit /b 0

:try_mingw
set "CC_PATH="
set "AR_PATH="
set "TOOLCHAIN_RESOLVED="
if defined CC goto mingw_cc_override
set "CAND=gcc.exe"
goto mingw_cc_find
:mingw_cc_override
set "CAND=%CC%"
:mingw_cc_find
call :find_tool "%CAND%"
if errorlevel 1 exit /b 1
set "CC_PATH=%TOOL_PATH%"
for /f "delims=" %%I in ('"%CC_PATH%" -dumpmachine 2^>nul') do set "GCC_MACHINE=%%I"
echo "%GCC_MACHINE%" | findstr /i /c:"mingw" >nul
if errorlevel 1 exit /b 1
if defined AR goto mingw_ar_override
set "CAND=ar.exe"
goto mingw_ar_find
:mingw_ar_override
set "CAND=%AR%"
:mingw_ar_find
call :find_tool "%CAND%"
if errorlevel 1 exit /b 1
set "AR_PATH=%TOOL_PATH%"
set "TOOLCHAIN_RESOLVED=mingw"
exit /b 0

:error_unknown_option
echo error: unknown option: %ARG% ^(see --help^) >&2
exit /b 1
:error_unknown_arg
echo error: unknown argument: %ARG% ^(see --help^) >&2
exit /b 1
:error_target_value
echo error: --target needs a value >&2
exit /b 1
:error_toolchain_value
echo error: --toolchain needs a value >&2
exit /b 1
:error_bad_target
echo error: unknown target: %TARGET_ARG% ^(use win32, win64, or winarm64^) >&2
exit /b 1
:error_bad_toolchain
echo error: unknown toolchain: %TOOLCHAIN_ARG% ^(use auto, msvc, llvm, or mingw^) >&2
exit /b 1
:error_no_toolchain
echo error: no supported toolchain found for %TARGET_ARG% >&2
exit /b 1
:error_explicit_tool
echo error: requested toolchain %TOOLCHAIN_ARG% not found for %TARGET_ARG% >&2
exit /b 1
:error_bad_combo
echo error: target %TARGET_ARG% does not support toolchain %TOOLCHAIN_ARG% >&2
exit /b 1
:error_config_clean
echo error: --config and --clean cannot be combined >&2
exit /b 1
