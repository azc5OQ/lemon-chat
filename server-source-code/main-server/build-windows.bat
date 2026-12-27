@echo off
setlocal EnableExtensions DisableDelayedExpansion
if "%~1"=="--build-steps" if "%LEMON_BUILD_CONFIRMED%"=="1" goto build_steps

:: Build the Windows server and browser client into ..\..\buildresult.
:: Run this script from cmd; all paths are relative to this file.
::
:: Build the server and browser page before packaging them together.
:: The bootstrap offers to download missing tools. Git for Windows is needed
:: for the optional stunnel build; its Bash and Perl are selected explicitly.
:: Stop the server before copying a new EXE or DLL into buildresult.
:: Set LEMON_CLIENT_BUILD_MODE to minified, unminified or existing to select the page in advance.

:: =============================================================================
:: SETUP | Paths and build options
:: =============================================================================

:: >>> EDIT THIS to point at your own w64devkit "bin" folder <<<
SET "MINGWPATH=%USERPROFILE%\Downloads\w64devkit\bin"
set "BUILD_CONFIG=Release"
:: Set BUILD_JOBS before running to override automatic processor and memory detection.
set "ROOT_DIRECTORY=%~dp0"
set "THIRD_PARTY_DIRECTORY=%ROOT_DIRECTORY%third-party"
set "CMAKE_MAKE_PROGRAM=%MINGWPATH%\ninja.exe"
SET "PATH=%MINGWPATH%;%PATH%"

:: Keep older CMake projects compatible with CMake 4.
set "CMAKE_POLICY_VERSION_MINIMUM=3.5"

:: =============================================================================
:: SETUP | Download missing build tools
:: =============================================================================

:: every download lands in %USERPROFILE%\Downloads and is skipped when the tool
:: (or the downloaded file) is already there, so this section is a no-op on a
:: machine that is already set up. versions are pinned - bump them here.
set "W64DEVKIT_VERSION=2.8.0"
set "NINJA_VERSION=1.12.1"
set "CMAKE_VERSION=4.3.1"
:: Mbed TLS needs Python 3.8 or newer. Keep an existing compatible Python.
:: When changing this download version, update its directory and checksum too.
set "PYTHON_VERSION=3.14.8"
set "PYTHON_INSTALL_DIRECTORY=%LOCALAPPDATA%\Programs\Python\Python314"
set "PYTHON_INSTALLER_SHA256=759be887b96e736a3ca886daf8d575f18fcae1a09efab6902f42d59e8999f8ef"
set "TOOLDOWNLOADS=%USERPROFILE%\Downloads"
set "PYTHON_INSTALLER=%TOOLDOWNLOADS%\python-%PYTHON_VERSION%-amd64.exe"

:: ---- w64devkit (gcc, g++, ld, make, windres) ----
if exist "%MINGWPATH%\gcc.exe" goto bootstrap_have_w64devkit
echo.
echo w64devkit (the gcc toolchain) was not found at %MINGWPATH%
echo It can be downloaded now using bitsadmin (about 60 MB, from github.com/skeeto/w64devkit)
echo and unpacked into %TOOLDOWNLOADS%\w64devkit
set /p dlw64devkit= "download w64devkit v%W64DEVKIT_VERSION%? (y/n): "
if /i not "%dlw64devkit%"=="y" (
    echo Cannot build without a toolchain - download w64devkit yourself and point MINGWPATH at its bin folder.
    pause
    exit /b 1
)
if exist "%TOOLDOWNLOADS%\w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe" goto bootstrap_unpack_w64devkit
bitsadmin /transfer w64devkit_download /download /priority FOREGROUND ^
    "https://github.com/skeeto/w64devkit/releases/download/v%W64DEVKIT_VERSION%/w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe" ^
    "%TOOLDOWNLOADS%\w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe"
if exist "%TOOLDOWNLOADS%\w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe" goto bootstrap_unpack_w64devkit
echo bitsadmin failed, retrying with curl...
curl -L -o ^
    "%TOOLDOWNLOADS%\w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe" ^
    "https://github.com/skeeto/w64devkit/releases/download/v%W64DEVKIT_VERSION%/w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe"
if exist "%TOOLDOWNLOADS%\w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe" goto bootstrap_unpack_w64devkit
echo ERROR: could not download w64devkit - get it manually from https://github.com/skeeto/w64devkit/releases
pause
exit /b 1

:bootstrap_unpack_w64devkit

:: the .7z.exe is a self-extractor; -y -o extracts silently, creating %TOOLDOWNLOADS%\w64devkit\
"%TOOLDOWNLOADS%\w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe" -y -o"%TOOLDOWNLOADS%"
if not exist "%MINGWPATH%\gcc.exe" (
    echo ERROR: w64devkit self-extraction failed - unpack %TOOLDOWNLOADS%\w64devkit-x64-%W64DEVKIT_VERSION%.7z.exe by hand.
    pause
    exit /b 1
)

:bootstrap_have_w64devkit

:: ---- ninja (goes into the w64devkit bin folder, where CMAKE_MAKE_PROGRAM expects it) ----
if exist "%MINGWPATH%\ninja.exe" goto bootstrap_have_ninja
echo.
echo ninja (the build tool cmake drives) was not found in %MINGWPATH%
echo It can be downloaded now using bitsadmin (under 1 MB, from github.com/ninja-build/ninja)
set /p dlninja= "download ninja v%NINJA_VERSION%? (y/n): "
if /i not "%dlninja%"=="y" (
    echo Cannot build without ninja - download ninja-win.zip yourself and unpack it into %MINGWPATH%
    pause
    exit /b 1
)
if exist "%TOOLDOWNLOADS%\ninja-win.zip" goto bootstrap_unpack_ninja
bitsadmin /transfer ninja_download /download /priority FOREGROUND ^
    "https://github.com/ninja-build/ninja/releases/download/v%NINJA_VERSION%/ninja-win.zip" ^
    "%TOOLDOWNLOADS%\ninja-win.zip"
if exist "%TOOLDOWNLOADS%\ninja-win.zip" goto bootstrap_unpack_ninja
echo bitsadmin failed, retrying with curl...
curl -L -o "%TOOLDOWNLOADS%\ninja-win.zip" "https://github.com/ninja-build/ninja/releases/download/v%NINJA_VERSION%/ninja-win.zip"
if exist "%TOOLDOWNLOADS%\ninja-win.zip" goto bootstrap_unpack_ninja
echo ERROR: could not download ninja - get ninja-win.zip manually from https://github.com/ninja-build/ninja/releases
pause
exit /b 1

:bootstrap_unpack_ninja

:: tar.exe ships with Windows 10+ and understands zip archives
tar -xf "%TOOLDOWNLOADS%\ninja-win.zip" -C "%MINGWPATH%"
if not exist "%MINGWPATH%\ninja.exe" (
    echo ERROR: could not unpack ninja-win.zip into %MINGWPATH%
    pause
    exit /b 1
)

:bootstrap_have_ninja

:: ---- cmake (only when no cmake is installed at all) ----
where cmake >nul 2>nul
if not errorlevel 1 goto bootstrap_have_cmake
if exist "%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64\bin\cmake.exe" goto bootstrap_path_cmake
echo.
echo cmake was not found on this machine
echo It can be downloaded now using bitsadmin (about 45 MB, from github.com/Kitware/CMake)
set /p dlcmake= "download cmake v%CMAKE_VERSION%? (y/n): "
if /i not "%dlcmake%"=="y" (
    echo Cannot build without cmake - install it manually from https://cmake.org/download/
    pause
    exit /b 1
)
if exist "%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64.zip" goto bootstrap_unpack_cmake
bitsadmin /transfer cmake_download /download /priority FOREGROUND ^
    "https://github.com/Kitware/CMake/releases/download/v%CMAKE_VERSION%/cmake-%CMAKE_VERSION%-windows-x86_64.zip" ^
    "%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64.zip"
if exist "%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64.zip" goto bootstrap_unpack_cmake
echo bitsadmin failed, retrying with curl...
curl -L -o ^
    "%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64.zip" ^
    "https://github.com/Kitware/CMake/releases/download/v%CMAKE_VERSION%/cmake-%CMAKE_VERSION%-windows-x86_64.zip"
if exist "%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64.zip" goto bootstrap_unpack_cmake
echo ERROR: could not download cmake - install it manually from https://cmake.org/download/
pause
exit /b 1

:bootstrap_unpack_cmake
tar -xf "%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64.zip" -C "%TOOLDOWNLOADS%"

:bootstrap_path_cmake
if not exist "%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64\bin\cmake.exe" (
    echo ERROR: could not unpack cmake - install it manually from https://cmake.org/download/
    pause
    exit /b 1
)
set "PATH=%TOOLDOWNLOADS%\cmake-%CMAKE_VERSION%-windows-x86_64\bin;%PATH%"

:bootstrap_have_cmake

:: ---- Python (needed before configuring Mbed TLS) ----
call :find_python
if defined PYTHON_EXECUTABLE goto bootstrap_have_python

echo.
echo Python 3.8 or newer was not found.
echo Installing Python %PYTHON_VERSION% for your Windows account from python.org.
echo The installer will also add Python to your user PATH.
if not exist "%PYTHON_INSTALLER%" goto bootstrap_download_python
call :verify_python_installer
if not errorlevel 1 goto bootstrap_install_python
echo The cached Python installer is incomplete or does not match this version. Downloading it again.

:bootstrap_download_python
if not exist "%TOOLDOWNLOADS%" mkdir "%TOOLDOWNLOADS%"
curl --fail --location --retry 2 --output "%PYTHON_INSTALLER%" ^
    "https://www.python.org/ftp/python/%PYTHON_VERSION%/python-%PYTHON_VERSION%-amd64.exe"
if not errorlevel 1 goto bootstrap_check_python_download
echo curl failed, retrying with bitsadmin...
if exist "%PYTHON_INSTALLER%" del /q "%PYTHON_INSTALLER%"
bitsadmin /transfer lemon_python_download /download /priority FOREGROUND ^
    "https://www.python.org/ftp/python/%PYTHON_VERSION%/python-%PYTHON_VERSION%-amd64.exe" ^
    "%PYTHON_INSTALLER%"
if errorlevel 1 goto bootstrap_python_failed

:bootstrap_check_python_download
call :verify_python_installer
if errorlevel 1 (
    echo ERROR: The Python download does not match its published SHA-256 checksum.
    goto bootstrap_python_failed
)

:bootstrap_install_python
start "" /wait "%PYTHON_INSTALLER%" /quiet /norestart ^
    InstallAllUsers=0 PrependPath=1 Include_launcher=0 Include_test=0 Include_doc=0 ^
    TargetDir="%PYTHON_INSTALL_DIRECTORY%"
set "PYTHON_INSTALL_RESULT=%ERRORLEVEL%"
if not "%PYTHON_INSTALL_RESULT%"=="0" if not "%PYTHON_INSTALL_RESULT%"=="3010" (
    echo ERROR: Python installer returned %PYTHON_INSTALL_RESULT%.
    goto bootstrap_python_failed
)
call :try_python "%PYTHON_INSTALL_DIRECTORY%\python.exe"
if not defined PYTHON_EXECUTABLE goto bootstrap_python_failed

:bootstrap_have_python
:: Use it in this command window too; an installer cannot update its parent's PATH.
for %%P in ("%PYTHON_EXECUTABLE%") do set "PATH=%%~dpP;%PATH%"
echo.
echo Using Python: "%PYTHON_EXECUTABLE%"
"%PYTHON_EXECUTABLE%" --version
goto bootstrap_python_done

:bootstrap_python_failed
echo.
echo ERROR: A working Python 3.8 or newer could not be installed.
echo Check the download or installer error above, or install Python from https://www.python.org/downloads/windows/
echo Then run this build script again. No libraries have been built yet.
pause
exit /b 1

:bootstrap_python_done

:: =============================================================================
:: SETUP | Confirm the selected toolchain
:: =============================================================================

:: BUILD_JOBS takes priority over CMAKE_BUILD_PARALLEL_LEVEL.
set "REPORTER=%ROOT_DIRECTORY%..\..\tools\server_build_output.py"
for %%D in ("%ROOT_DIRECTORY%..\..") do set "PROJECT_DIR=%%~fD"
set "TARGET_NAME=windows-x86_64"
set "WORK=%PROJECT_DIR%\buildresult\intermediate\server\%TARGET_NAME%"
set "SERVER_BUILD_DIRECTORY=%WORK%\cmake"
set "DEPS=%WORK%\dependencies"
set "LINK_DIR=%WORK%\libraries"
set "OUTPUT_DIR=%PROJECT_DIR%\buildresult\server\%TARGET_NAME%"
set "CLIENT_SCRIPT=%PROJECT_DIR%\client-source-code\client-development\browser\build.cjs"
set "CLIENT_PAGE=%PROJECT_DIR%\buildresult\browser\client.html"
set "EXISTING_PAGE=%CLIENT_PAGE%"
if not exist "%EXISTING_PAGE%" set "EXISTING_PAGE=%PROJECT_DIR%\client-source-code\client.html"

:: Static libraries use the MinGW .a suffix. libdatachannel also supplies a DLL.
echo.
echo Tools used for building : cmake, ninja, Python, w64devkit  [gcc, g++, ld, make, windres]
echo The optional stunnel/wss build runs in Git for Windows' bash (no extra Perl needed).

:: ---- show the paths this build will use, and confirm before doing anything ----
echo.
echo The build will use these paths:
echo.
echo    MINGWPATH      = %MINGWPATH%
echo    ninja          = %CMAKE_MAKE_PROGRAM%
echo    Python         = "%PYTHON_EXECUTABLE%"
echo    gcc            = %MINGWPATH%/gcc.exe
echo    g++            = %MINGWPATH%/g++.exe
echo    ld             = %MINGWPATH%/ld.exe
echo    project root   = %ROOT_DIRECTORY%
echo    third-party    = %THIRD_PARTY_DIRECTORY%
echo    server package = %OUTPUT_DIR%
echo    build files    = %WORK%
echo.
set /p pathsok= "Are these paths correct? (y/n): "
if /i not "%pathsok%"=="y" (
    echo Aborting - edit MINGWPATH at the top of this script and run it again.
    pause
    exit /b 1
)

:: =============================================================================
:: OPTIONS | Choose parallel jobs, cleanup and optional components
:: =============================================================================

set "JOB_COUNT="
for /f "tokens=1,*" %%J in ('call "%PYTHON_EXECUTABLE%" -B "%REPORTER%" --choose-jobs') do (
    set "JOB_COUNT=%%J"
    set "JOB_SOURCE=%%K"
)
if not defined JOB_COUNT (
    pause
    exit /b 1
)
set "BUILD_JOBS=%JOB_COUNT%"
set "CMAKE_BUILD_PARALLEL_LEVEL=%JOB_COUNT%"
echo Selected parallel jobs: %BUILD_JOBS% ^(%JOB_SOURCE%^)
echo.

:: Keep the server package and settings during a clean build.
set "CLEAN_BUILD=n"
set /p CLEAN_BUILD= "Clean compiler files only? The server folder and data are kept. (y/n) [n]: "

:: Keep existing stunnel files when its optional build is skipped.
set "BUILD_STUNNEL=n"
set /p BUILD_STUNNEL= "Build stunnel and its OpenSSL dependency too? (y/n) [n]: "

set "SHOW_FILES=y"
set /p SHOW_FILES= "Show compiler progress for each file? (y/n) [y]: "
set "BUILD_OUTPUT=verbose"
if /i "%SHOW_FILES%"=="n" set "BUILD_OUTPUT=compact"

:: Resolve the client choice before starting any compilation.
set "ALLOW_EXISTING=n"
if /i "%LEMON_CLIENT_BUILD_MODE%"=="existing" goto reuse_client
where node >nul 2>nul
if errorlevel 1 goto no_node
if /i "%LEMON_CLIENT_BUILD_MODE%"=="unminified" goto client_fallback
if /i "%LEMON_CLIENT_BUILD_MODE%"=="minified" goto check_minifier
if defined LEMON_CLIENT_BUILD_MODE (
    echo ERROR: Set LEMON_CLIENT_BUILD_MODE to minified, unminified or existing.
    goto client_setup_failed
)

if not exist "%EXISTING_PAGE%" goto check_minifier
echo Existing page: "%EXISTING_PAGE%"
:choose_rebuild
set "REBUILD_CLIENT=y"
set /p "REBUILD_CLIENT=Rebuild client.html? (y/n) [y]: "
if /i "%REBUILD_CLIENT%"=="n" goto reuse_client
if /i not "%REBUILD_CLIENT%"=="y" goto choose_rebuild

:check_minifier
node "%CLIENT_SCRIPT%" --check-minifier >nul 2>nul
if errorlevel 1 (
    if defined LEMON_CLIENT_BUILD_MODE (
        echo ERROR: Minification was requested but Terser is unavailable.
        goto client_setup_failed
    )
    echo Browser client: unminified. Minification is disabled because Terser is unavailable.
    set "LEMON_CLIENT_BUILD_MODE=unminified"
    goto client_fallback
)
if defined LEMON_CLIENT_BUILD_MODE goto client_fallback
echo 1. Minified browser client
echo 2. Unminified browser client
:choose_client
set "CLIENT_CHOICE=1"
set /p CLIENT_CHOICE= "Choose [1/2] [1]: "
if "%CLIENT_CHOICE%"=="1" set "LEMON_CLIENT_BUILD_MODE=minified"
if "%CLIENT_CHOICE%"=="2" set "LEMON_CLIENT_BUILD_MODE=unminified"
if not defined LEMON_CLIENT_BUILD_MODE goto choose_client

:client_fallback
if exist "%EXISTING_PAGE%" set /p "ALLOW_EXISTING=Use the existing client.html if the rebuild fails? (y/n) [n]: "
goto client_options_done

:no_node
echo WARNING: Node.js is unavailable. The browser client cannot be rebuilt.
if not exist "%EXISTING_PAGE%" goto missing_client
echo Existing page: "%EXISTING_PAGE%"
set /p "ALLOW_EXISTING=Use this client.html without rebuilding? (y/n) [n]: "
if /i not "%ALLOW_EXISTING%"=="y" (
    echo ERROR: No page selected. Install Node.js or allow the existing client.html.
    goto client_setup_failed
)

:reuse_client
if not exist "%EXISTING_PAGE%" goto missing_client
set "LEMON_CLIENT_BUILD_MODE=existing"
echo Skipping the browser build. The server will use "%EXISTING_PAGE%".
goto client_options_done

:missing_client
echo ERROR: No client.html found in buildresult\browser or client-source-code. Build the browser client first.
:client_setup_failed
pause
exit /b 1

:client_options_done
set "STAGES=10"
if /i "%BUILD_STUNNEL%"=="y" set "STAGES=11"
set "buildok="
set /p buildok= "Proceed with the build? (y/n): "
if /i not "%buildok%"=="y" (
    echo Build cancelled - no build files were removed.
    pause
    exit /b 0
)

:: Stream the build once. The reporter preserves the batch exit code.
set "LEMON_BUILD_CONFIRMED=1"
"%PYTHON_EXECUTABLE%" -B "%REPORTER%"
set "BUILD_STATUS=%errorlevel%"
pause
exit /b %BUILD_STATUS%

:build_steps
echo ==^> Preparing %BUILD_CONFIG% build ^(%BUILD_OUTPUT% output, parallel jobs: %BUILD_JOBS%^)
cmake "-DLEMON_SERVER_BUILD=%ROOT_DIRECTORY%build-windows.bat" "-DLEMON_BUILD_STUNNEL=%BUILD_STUNNEL%" -P "%PROJECT_DIR%\tools\build_libraries.cmake"
if errorlevel 1 exit /b 1

:: =============================================================================
:: Prepare this Windows target
:: =============================================================================

cmake "-DTARGET_NAME=%TARGET_NAME%" "-DCLEAN_BUILD=%CLEAN_BUILD%" "-DBUILD_STUNNEL=%BUILD_STUNNEL%" -P "%PROJECT_DIR%\tools\prepare_server_build.cmake"
if errorlevel 1 exit /b 1

:: =============================================================================
:: SETUP | Compiler flags shared by CMake projects
:: =============================================================================

set "CMAKE_CXX_COMPILER=%MINGWPATH%/g++.exe"
set "CMAKE_C_COMPILER=%MINGWPATH%/gcc.exe"
set "CMAKE_C_COMPILER_AR=%MINGWPATH%/gcc-ar.exe"
set "CMAKE_C_COMPILER_RANLIB=%MINGWPATH%/gcc-ranlib.exe"
set "CMAKE_C_FLAGS= -Wno-expansion-to-defined -Wno-shadow -Wno-declaration-after-statement -DUSE_LTM -DLTM_DESC"
set "CMAKE_C_FLAGS_DEBUG= -g"
set "CMAKE_C_FLAGS_RELEASE=-O3 -DNDEBUG -Wno-expansion-to-defined -Wno-shadow -Wno-declaration-after-statement"
set "CMAKE_C_FLAGS_MINSIZEREL= -Os -DNDEBUG"
set "CMAKE_C_FLAGS_RELWITHDEBINFO= -O2 -g -DNDEBUG"
set "CMAKE_LINKER=%MINGWPATH%\ld.exe"

:: =============================================================================
:: DEPENDENCIES | Configure each library with its own options
:: =============================================================================

echo ==^> [1/%STAGES%] Mbed TLS
call :dependency "mbedtls-3.6.8"
if errorlevel 1 exit /b 1
call :configure_cmake -DCMAKE_POLICY_VERSION_MINIMUM=3.10 "-DPython3_EXECUTABLE:FILEPATH=%PYTHON_EXECUTABLE%"
if errorlevel 1 exit /b 1
cmake --build . -j%BUILD_JOBS% --target mbedtls
if errorlevel 1 exit /b 1

cmake -E copy_if_different library\libmbedtls.a library\libmbedx509.a library\libmbedcrypto.a "%LINK_DIR%"
if errorlevel 1 exit /b 1

echo ==^> [2/%STAGES%] libdatachannel
call :dependency "libdatachannel-0.25.0"
if errorlevel 1 exit /b 1
call :configure_cmake "-DCMAKE_CXX_COMPILER=%CMAKE_CXX_COMPILER%" -C "%PROJECT_DIR%\tools\mbedtls_paths.cmake"
if errorlevel 1 exit /b 1
cmake --build . -j%BUILD_JOBS% --target datachannel
if errorlevel 1 exit /b 1
cmake -E copy_if_different libdatachannel.dll libdatachannel.dll.a "%LINK_DIR%"
if errorlevel 1 exit /b 1

echo ==^> [3/%STAGES%] LibTomMath
call :dependency "libtom\libtommath"
if errorlevel 1 exit /b 1
:: LibTomMath enables warnings in compiler headers. Keep its own warnings enabled.
call :configure_cmake -DLTM_CFLAGS=-Wno-system-headers
if errorlevel 1 exit /b 1
call :build_library libtommath libtommath.a
if errorlevel 1 exit /b 1

echo ==^> [4/%STAGES%] LibTomCrypt
cd /d "%DEPS%\libtom\libtomcrypt" || exit /b 1
make -f makefile.mingw -j%BUILD_JOBS%
if errorlevel 1 exit /b 1
cmake -E copy_if_different libtomcrypt.a "%LINK_DIR%"
if errorlevel 1 exit /b 1

echo ==^> [5/%STAGES%] Violet
call :dependency "libviolet-0.5.4"
if errorlevel 1 exit /b 1
call :configure_cmake
if errorlevel 1 exit /b 1
call :build_library violet libviolet.a
if errorlevel 1 exit /b 1

echo ==^> [6/%STAGES%] MaxMind DB
call :dependency "libmaxminddb-1.12.2"
if errorlevel 1 exit /b 1
call :configure_cmake
if errorlevel 1 exit /b 1
call :build_library maxminddb libmaxminddb.a
if errorlevel 1 exit /b 1

echo ==^> [7/%STAGES%] Opus
call :dependency "libopus-1.6.1"
if errorlevel 1 exit /b 1
call :configure_cmake -DOPUS_DISABLE_INTRINSICS=OFF -UOPUS_X86_*
if errorlevel 1 exit /b 1
call :build_library opus libopus.a
if errorlevel 1 exit /b 1

:: =============================================================================
:: SERVER | Build the executable before generating the browser page
:: =============================================================================

echo ==^> [8/%STAGES%] Chat server
set "CMAKE_SOURCE=%ROOT_DIRECTORY%main"
call :configure_cmake -B "%SERVER_BUILD_DIRECTORY%" "-DLEMON_PACKAGE_TARGET=%TARGET_NAME%"
if errorlevel 1 exit /b 1
cmake --build "%SERVER_BUILD_DIRECTORY%" -j%BUILD_JOBS%
if errorlevel 1 exit /b 1

echo ==^> [9/%STAGES%] Browser client
if /i "%LEMON_CLIENT_BUILD_MODE%"=="existing" goto existing_client
node "%CLIENT_SCRIPT%" --no-download-tools --no-server-copy
if not errorlevel 1 goto client_ready

if /i not "%ALLOW_EXISTING%"=="y" (
    echo ERROR: No fresh browser client. Packaging stopped because the existing page was not approved.
    exit /b 1
)
echo WARNING: The browser build failed. Using the approved existing page.
set "LEMON_CLIENT_BUILD_MODE=existing"

:existing_client
set "CLIENT_PAGE=%EXISTING_PAGE%"
if not exist "%CLIENT_PAGE%" (
    echo ERROR: The selected page "%CLIENT_PAGE%" is missing. Packaging stopped.
    exit /b 1
)
echo     Browser page: "%CLIENT_PAGE%"

:client_ready
if /i not "%BUILD_STUNNEL%"=="y" goto package
echo ==^> [10/%STAGES%] stunnel and OpenSSL
set "STUNNEL_BIN=%DEPS%\stunnel\stunnel-5.75\bin\MGW32"
call "%DEPS%\stunnel\_bundle_and_build_windows.bat"
if errorlevel 1 exit /b 1
if not exist "%STUNNEL_BIN%\stunnel.exe" if not exist "%STUNNEL_BIN%\tstunnel.exe" (
    echo ERROR: stunnel produced no executable.
    exit /b 1
)

:: =============================================================================
:: PACKAGE | Report only the files copied by this build
:: =============================================================================

:package
echo ==^> [%STAGES%/%STAGES%] Packaging into "%OUTPUT_DIR%"
echo     Browser client: %LEMON_CLIENT_BUILD_MODE%
call :publish "%THIRD_PARTY_DIRECTORY%\libmaxminddb-1.12.2\dbip-country-lite-2025-06.mmdb"
if errorlevel 1 exit /b 1
call :publish "%LINK_DIR%\libdatachannel.dll"
if errorlevel 1 exit /b 1
call :publish "%SERVER_BUILD_DIRECTORY%\chat-server.exe"
if errorlevel 1 exit /b 1
call :publish "%CLIENT_PAGE%"
if errorlevel 1 exit /b 1
if /i not "%BUILD_STUNNEL%"=="y" exit /b 0
for %%F in (stunnel.exe tstunnel.exe) do (
    if exist "%STUNNEL_BIN%\%%F" (
        call :publish "%STUNNEL_BIN%\%%F"
        if errorlevel 1 exit /b 1
    )
)
exit /b 0

:publish
cmake -E copy_if_different "%~1" "%OUTPUT_DIR%\%~nx1"
if errorlevel 1 (
    echo ERROR: Could not package "%~nx1". Check the source file and stop any program using the destination.
    exit /b 1
)
for %%F in ("%OUTPUT_DIR%\%~nx1") do echo     Output %%~nxF    %%~zF bytes
exit /b 0

:build_library
cmake --build . -j%BUILD_JOBS% --target %1
if errorlevel 1 exit /b 1
cmake -E copy_if_different "%~2" "%LINK_DIR%"
exit /b %errorlevel%

:: =============================================================================
:: HELPERS | Find a working Python and check its installer
:: =============================================================================

:find_python
set "PYTHON_EXECUTABLE="
call :try_python python
call :try_python python3
call :try_python py -3
:: An installation may exist even when its directory was never added to PATH.
for /d %%P in ("%LOCALAPPDATA%\Programs\Python\Python3*") do call :try_python "%%P\python.exe"
for /d %%P in ("%ProgramFiles%\Python3*") do call :try_python "%%P\python.exe"
exit /b 0

:try_python
if defined PYTHON_EXECUTABLE exit /b 0
:: Running code rejects Python 2, old releases, and Store aliases that have no interpreter.
for /f "delims=" %%P in ('call %* -c "import sys; sys.exit(1) if sys.version_info[0] != 3 or sys.version_info < (3, 8) else print(sys.executable)" 2^>nul') do (
    if exist "%%P" set "PYTHON_EXECUTABLE=%%P"
)
exit /b 0

:verify_python_installer
:: Check both cached and newly downloaded installers before running them.
certutil -hashfile "%PYTHON_INSTALLER%" SHA256 | findstr /i /x /c:"%PYTHON_INSTALLER_SHA256%" >nul
exit /b %ERRORLEVEL%

:: =============================================================================
:: HELPERS | Configure the current CMake project
:: =============================================================================

:dependency
set "CMAKE_SOURCE=%THIRD_PARTY_DIRECTORY%\%~1"
cmake -E make_directory "%DEPS%\%~1"
if errorlevel 1 exit /b 1
cd /d "%DEPS%\%~1" || exit /b 1
exit /b 0

:configure_cmake
cmake -G Ninja -S "%CMAKE_SOURCE%" %* ^
    -DCMAKE_BUILD_TYPE=%BUILD_CONFIG% ^
    "-DCMAKE_MAKE_PROGRAM=%CMAKE_MAKE_PROGRAM%" ^
    "-DCMAKE_LINKER=%CMAKE_LINKER%" ^
    -DCMAKE_C_COMPILER="%CMAKE_C_COMPILER%" ^
    "-DCMAKE_C_COMPILER_AR=%CMAKE_C_COMPILER_AR%" ^
    "-DCMAKE_C_COMPILER_RANLIB=%CMAKE_C_COMPILER_RANLIB%" ^
    "-DCMAKE_C_FLAGS=%CMAKE_C_FLAGS%" ^
    "-DCMAKE_C_FLAGS_DEBUG=%CMAKE_C_FLAGS_DEBUG%" ^
    "-DCMAKE_C_FLAGS_RELEASE=%CMAKE_C_FLAGS_RELEASE%" ^
    "-DCMAKE_C_FLAGS_MINSIZEREL=%CMAKE_C_FLAGS_MINSIZEREL%" ^
    "-DCMAKE_C_FLAGS_RELWITHDEBINFO=%CMAKE_C_FLAGS_RELWITHDEBINFO%"
exit /b %errorlevel%
