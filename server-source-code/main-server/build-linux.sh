#!/bin/sh
#
# Package the server and its dependencies in buildresult/server.
#   ./build-linux.sh          normal Linux build
#   ./build-linux.sh --wsl    building inside WSL on /mnt/c with a modern
#                                    toolchain (GCC 15 / CMake 4)
# Set LEMON_CLIENT_BUILD_MODE to minified, unminified or existing to select the page in advance.
#
set -eu

# sh mode for zsh
if [ -n "${ZSH_VERSION:-}" ]; then emulate sh; fi

LRED=$(printf '\033[01;31m')
GREEN=$(printf '\033[0;32m')
LCYAN=$(printf '\033[1;36m')
LBLUE=$(printf '\033[1;34m')
NC=$(printf '\033[0m') # No Color
message ()
{
    printf '\n %s>>> %s %s %s\n' "$LBLUE" "$LCYAN" "$*" "$NC"
}

warning ()
{
    printf '\n %s>>> %s %s %s\n' "$LCYAN" "$LRED" "$*" "$NC"
}

ask_server_build()
{
    while true
    do
        printf '%s (y/n) [%s]: ' "$1" "$2"
        if ! IFS= read -r reply
        then
            printf '\n'
            reply=$2
        fi
        case "${reply:-$2}" in
            y|Y|[Yy][Ee][Ss]) return 0 ;;
            n|N|[Nn][Oo]) return 1 ;;
        esac
    done
}

select_server_page()
{
    CLIENT_PAGE="$PROJECT_DIR/buildresult/browser/client.html"
    EXISTING_PAGE="$CLIENT_PAGE"
    if [ ! -f "$EXISTING_PAGE" ]
    then
        EXISTING_PAGE="$PROJECT_DIR/client-source-code/client.html"
    fi

    CLIENT_MODE=${LEMON_CLIENT_BUILD_MODE:-}
    ALLOW_EXISTING=n
    case "$CLIENT_MODE" in
        existing|minified|unminified|'') ;;
        *)
            warning "Set LEMON_CLIENT_BUILD_MODE to minified, unminified or existing."
            return 1
            ;;
    esac

    # An unattended build needs a mode because Node cannot ask about minification.
    if [ -z "$CLIENT_MODE" ] && [ ! -t 0 ] && [ -f "$EXISTING_PAGE" ]
    then
        CLIENT_MODE=existing
    fi

    if [ "$CLIENT_MODE" != existing ] && ! command -v node >/dev/null 2>&1
    then
        warning "Node.js is unavailable. The browser client cannot be rebuilt."
        if [ -f "$EXISTING_PAGE" ] && ! ask_server_build "Use $EXISTING_PAGE without rebuilding?" n
        then
            warning "No page selected. Install Node.js or allow the existing client.html."
            return 1
        fi
        CLIENT_MODE=existing
    elif [ -z "$CLIENT_MODE" ] && [ -f "$EXISTING_PAGE" ]
    then
        message "Existing page: $EXISTING_PAGE"
        if ! ask_server_build "Rebuild client.html?" y
        then
            CLIENT_MODE=existing
        fi
    fi

    if [ "$CLIENT_MODE" = existing ]
    then
        if [ ! -f "$EXISTING_PAGE" ]
        then
            warning "No client.html found in buildresult/browser or client-source-code. Build the browser client first."
            return 1
        fi
        CLIENT_PAGE="$EXISTING_PAGE"
        message "Skipping the browser build. The server will use $CLIENT_PAGE"
    elif [ -f "$EXISTING_PAGE" ] && ask_server_build "Use the existing client.html if the rebuild fails?" n
    then
        ALLOW_EXISTING=y
    fi
}

build_server_page()
{
    if [ "$CLIENT_MODE" != existing ]
    then
        message "Building the browser client (client.html)"
        if ! node "$PROJECT_DIR/client-source-code/client-development/browser/build.cjs" --no-download-tools --no-server-copy
        then
            if [ "$ALLOW_EXISTING" != y ]
            then
                warning "Browser build failed. Use LEMON_CLIENT_BUILD_MODE=existing to package an existing page."
                return 1
            fi
            CLIENT_PAGE="$EXISTING_PAGE"
            warning "Browser build failed. Using the approved page $CLIENT_PAGE"
        fi
    fi

    if [ ! -f "$CLIENT_PAGE" ]
    then
        warning "The selected page $CLIENT_PAGE is missing. Packaging stopped."
        return 1
    fi
}

ROOT_DIRECTORY="$(cd "$(dirname "$0")" && pwd)"
THIRD_PARTY_DIRECTORY="$ROOT_DIRECTORY/third-party"
PROJECT_DIR="$(cd "$ROOT_DIRECTORY/../.." && pwd)"
TARGET_NAME=$(sh "$PROJECT_DIR/tools/native-target.sh" linux gcc)
WORK="$PROJECT_DIR/buildresult/intermediate/server/$TARGET_NAME"
DEPS="$WORK/dependencies"
LINK_DIR="$WORK/libraries"
OUTPUT_DIR="$PROJECT_DIR/buildresult/server/$TARGET_NAME"

# =============================================================================
# SETUP | Compiler and build options
# =============================================================================

CMAKE_CXX_COMPILER="g++"
CMAKE_C_COMPILER="gcc"
CMAKE_LINKER="ld"
CMAKE_C_FLAGS="-Wno-expansion-to-defined -Wno-shadow -Wno-declaration-after-statement -DUSE_LTM -DLTM_DESC"
CMAKE_C_FLAGS_RELEASE="-O3 -DNDEBUG -Wno-expansion-to-defined -Wno-shadow -Wno-declaration-after-statement"
BUILD_CONFIG="Release"

#BUILD_CONFIG="Debug"
# optional WSL mode: ./build-linux.sh --wsl  (modern toolchain on /mnt/c: -std=gnu17,
# a CMake policy floor, /mnt metadata check)
WSL_MODE=0
case "${1:-}" in
    --wsl|-w)
        WSL_MODE=1
    ;;
esac

# Keep explicit job counts on both Linux and WSL.
if [ "$WSL_MODE" = "1" ] && [ -n "${NJOBS:-}" ]
then
    JOBS="$NJOBS"
fi
JOBS="${JOBS:-${CMAKE_BUILD_PARALLEL_LEVEL:-}}"
if [ -z "$JOBS" ]
then
    JOBS=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || printf '1')
    # Leave memory for the system during C++ compilation.
    if [ -r /proc/meminfo ]
    then
        available_kib=$(sed -n 's/^MemAvailable:[[:space:]]*\([0-9]*\).*/\1/p' /proc/meminfo)
        if [ -n "$available_kib" ]
        then
            memory_jobs=$(( (available_kib - 1048576) / 1572864 ))
            if [ "$memory_jobs" -lt "$JOBS" ]
            then
                JOBS="$memory_jobs"
            fi
            if [ "$JOBS" -lt 1 ]
            then
                JOBS=1
            fi
        fi
    fi
fi
case "$JOBS" in
    ''|*[!0-9]*|0*)
        printf 'Invalid parallel job count: %s\n' "$JOBS" >&2
        exit 1
        ;;
esac

message "Debian/Ubuntu: install the build packages with: apt install build-essential cmake ninja-build pkg-config perl curl tar autoconf automake libtool"

cmake "-DLEMON_SERVER_BUILD=$ROOT_DIRECTORY/build-linux.sh" -DLEMON_BUILD_STUNNEL=ON \
    -P "$PROJECT_DIR/tools/build_libraries.cmake"

message "Server package: $OUTPUT_DIR"
message "Build files: $WORK"
answer=n
if ask_server_build "Clean previous build files for $TARGET_NAME?" n
then
    answer=y
fi
select_server_page
cmake "-DTARGET_NAME=$TARGET_NAME" "-DCLEAN_BUILD=$answer" -DBUILD_STUNNEL=ON \
    -P "$PROJECT_DIR/tools/prepare_server_build.cmake"

# =============================================================================
# SETUP | WSL compatibility adjustments
# =============================================================================

WSL_CMAKE_POLICY=''
if [ "$WSL_MODE" = "1" ]
then
    WSL_CMAKE_POLICY='-DCMAKE_POLICY_VERSION_MINIMUM=3.5'     # CMake 4 dropped <3.5 compat
    CMAKE_C_FLAGS_RELEASE="$CMAKE_C_FLAGS_RELEASE -std=gnu17"  # GCC 15 defaults to C23
    case "$ROOT_DIRECTORY" in
        /mnt/*)
            mp="$(printf '%s' "$ROOT_DIRECTORY" | cut -d/ -f1-3)"
            if ! findmnt -no OPTIONS "$mp" 2>/dev/null | grep -q metadata
            then
                echo "ERROR: $mp is not mounted with 'metadata' - CMake will fail."
                echo "Add [automount] options=\"metadata\" to /etc/wsl.conf, then run 'wsl --shutdown'."
                exit 1
            fi
        ;;
    esac
    message "WSL mode: -j$JOBS, gnu17, CMake policy >=3.5"
fi

echo
printf '%s ====================================================================%s\n' "$LCYAN" "$NC"
printf '%s   parallel build jobs (-j): %s%s%s\n' "$LCYAN" "$GREEN" "$JOBS" "$NC"
printf '%s   To override the detected count, use %sJOBS=N ./build-linux.sh%s\n' "$LCYAN" "$GREEN" "$NC"
printf '%s ====================================================================%s\n' "$LCYAN" "$NC"
echo

# =============================================================================
# HELPERS | Shared CMake configuration
# =============================================================================

# Discard configuration that refers to a previous checkout location.
remove_configuration_of_other_folder()
{
    configured_folder=$1

    # missing folder
    if [ ! -d "$configured_folder" ]
    then
        return 0
    fi

    # path without links
    physical_folder=$(cd "$configured_folder" && pwd -P)

    # cmake cache
    if [ -f "$configured_folder/CMakeCache.txt" ]
    then
        recorded_folder=$(sed -n 's/^CMAKE_CACHEFILE_DIR:INTERNAL=//p' "$configured_folder/CMakeCache.txt")
        if [ "$recorded_folder" != "$configured_folder" ] && [ "$recorded_folder" != "$physical_folder" ]
        then
            message "removing the CMake configuration of $recorded_folder in $configured_folder"
            rm -rf "$configured_folder/CMakeCache.txt" "$configured_folder/CMakeFiles"
        fi
    fi

    # configure results
    if [ -f "$configured_folder/config.status" ]
    then
        recorded_folder=$(sed -n "s/^ac_pwd='\(.*\)'\$/\1/p" "$configured_folder/config.status")
        if [ "$recorded_folder" != "$configured_folder" ] && [ "$recorded_folder" != "$physical_folder" ]
        then
            message "removing the configure results of $recorded_folder in $configured_folder"
            rm -f "$configured_folder/config.status" "$configured_folder/config.log"
            find "$configured_folder" -type d -name .deps -prune -exec rm -rf {} \;
        fi
    fi
}

# Additional options remain separate arguments, so paths and flags keep their spaces.
cmake_lib()
{
    source_dir="$1"
    shift
    if [ "$source_dir" = main ]
    then
        source_dir="$ROOT_DIRECTORY/main"
        build_dir="$WORK/cmake"
    else
        build_dir="$DEPS/$source_dir"
        source_dir="$THIRD_PARTY_DIRECTORY/$source_dir"
    fi
    remove_configuration_of_other_folder "$build_dir"
    mkdir -p "$build_dir"
    cd "$build_dir"

    # policy floor of WSL mode
    if [ -n "$WSL_CMAKE_POLICY" ]
    then
        set -- "$WSL_CMAKE_POLICY" "$@"
    fi
    cmake -G Ninja -S "$source_dir" -B "$build_dir" \
        -DCMAKE_BUILD_TYPE="$BUILD_CONFIG" \
        -DCMAKE_LINKER="$CMAKE_LINKER" \
        -DCMAKE_C_COMPILER="$CMAKE_C_COMPILER" \
        -DCMAKE_CXX_COMPILER="$CMAKE_CXX_COMPILER" \
        -DCMAKE_C_FLAGS_RELEASE="$CMAKE_C_FLAGS_RELEASE" \
        "$@"
}

# =============================================================================
# DEPENDENCY 1/7 | Mbed TLS: TLS and RSA libraries
# =============================================================================

message "building mbedtls (libmbedtls.a, libmbedx509.a, libmbedcrypto.a)"
cmake_lib mbedtls-3.6.8 -DCMAKE_C_FLAGS="-fPIC" -DCMAKE_CXX_FLAGS="-fPIC"
cmake --build . -j"$JOBS" --target mbedtls
message "mbedtls build finished, moving some mbedtls files to their destination"

cp -v "$DEPS/mbedtls-3.6.8/library/libmbedtls.a" "$LINK_DIR/libmbedtls.a"
cp -v "$DEPS/mbedtls-3.6.8/library/libmbedx509.a" "$LINK_DIR/libmbedx509.a"
cp -v "$DEPS/mbedtls-3.6.8/library/libmbedcrypto.a" "$LINK_DIR/libmbedcrypto.a"

# =============================================================================
# DEPENDENCY 2/7 | libdatachannel: WebRTC transport
# =============================================================================

message "building libdatachannel.so and its dependencies (libjuice, libsrtp, usrsctp)"
cmake_lib libdatachannel-0.25.0 -C "$PROJECT_DIR/tools/mbedtls_paths.cmake"
cmake --build . -j"$JOBS" --target datachannel
cp -v "$DEPS/libdatachannel-0.25.0/libdatachannel.so" "$LINK_DIR/libdatachannel.so"

# =============================================================================
# DEPENDENCY 3/7 | LibTomMath: integer arithmetic
# =============================================================================

message "building libtommath.a"
cmake_lib libtom/libtommath
cmake --build . -j"$JOBS"  --target libtommath
cp -v "$DEPS/libtom/libtommath/libtommath.a" "$LINK_DIR/libtommath.a"

# =============================================================================
# DEPENDENCY 4/7 | LibTomCrypt: cryptographic primitives
# =============================================================================

message "building libtomcrypt.a"
cd "$DEPS/libtom/libtomcrypt"
make -f makefile.unix -j"$JOBS"
cp -v "$DEPS/libtom/libtomcrypt/libtomcrypt.a" "$LINK_DIR/libtomcrypt.a"

# =============================================================================
# DEPENDENCY 5/7 | Violet
# =============================================================================

message "building libviolet.a"
cmake_lib libviolet-0.5.4
cmake --build . -j"$JOBS"  --target violet
cp -v "$DEPS/libviolet-0.5.4/libviolet.a" "$LINK_DIR/libviolet.a"

# =============================================================================
# DEPENDENCY 6/7 | MaxMind DB: country lookup
# =============================================================================

message "building libmaxminddb-1.12.2"
cmake_lib libmaxminddb-1.12.2
cmake --build . -j"$JOBS" --target maxminddb
cp -v libmaxminddb.a "$LINK_DIR/"

# =============================================================================
# DEPENDENCY 7/7 | Opus: audio codec
# =============================================================================

message "building libopus-1.6.1"
# Restore upstream CPU detection defaults, including runtime SSE4.1/AVX2 selection.
cmake_lib libopus-1.6.1 -DOPUS_DISABLE_INTRINSICS=OFF "-UOPUS_X86_*"
cmake --build . -j"$JOBS"  --target opus
cp -v "$DEPS/libopus-1.6.1/libopus.a" "$LINK_DIR/libopus.a"

# =============================================================================
# CLIENT | Prepare the selected browser page
# =============================================================================

build_server_page

# =============================================================================
# SERVER | Build chat-server
# =============================================================================

message "building chat server executable"
cmake_lib main "-DLEMON_PACKAGE_TARGET=$TARGET_NAME"
cmake --build "$WORK/cmake" -j"$JOBS"

# =============================================================================
# PACKAGE | Server, shared library, launcher, and browser page
# =============================================================================

cp -v "$WORK/cmake/chat-server" "$OUTPUT_DIR/chat-server.bin"
cp -v "$LINK_DIR/libdatachannel.so" "$OUTPUT_DIR/libdatachannel.so"

# The loader looks for the versioned SONAME; its target must stay relative.
if [ ! -e "$OUTPUT_DIR/libdatachannel.so.0.25" ] || [ -L "$OUTPUT_DIR/libdatachannel.so.0.25" ]
then
    ln -sfn libdatachannel.so "$OUTPUT_DIR/libdatachannel.so.0.25"
fi

# Include the launcher that sets the shared-library path and handles restarts.
cp -v "$ROOT_DIRECTORY/templates/unix_start_template" "$OUTPUT_DIR/start_server.sh"
chmod +x "$OUTPUT_DIR/start_server.sh"
cp -v "$THIRD_PARTY_DIRECTORY/libmaxminddb-1.12.2/dbip-country-lite-2025-06.mmdb" "$OUTPUT_DIR/"

cp -v "$CLIENT_PAGE" "$OUTPUT_DIR/client.html"

# =============================================================================
# TLS FRONT-END | Build and collect stunnel
# =============================================================================

# Package stunnel beside the server.
message "building + collecting bundled stunnel (wss front-end)"
STUNNEL_DIRECTORY="$DEPS/stunnel"
if [ -f "$STUNNEL_DIRECTORY/_bundle_and_build.sh" ]
then
    remove_configuration_of_other_folder "$STUNNEL_DIRECTORY/stunnel-5.75"

    # The bundled OpenSSL keeps its install folder compiled in. Build it again when that folder has another path now.
    openssl_recorded=$(sed -n 's/^prefix=//p' "$STUNNEL_DIRECTORY"/openssl/lib*/pkgconfig/openssl.pc 2>/dev/null | head -n 1)
    if [ -n "$openssl_recorded" ] && [ "$openssl_recorded" != "$STUNNEL_DIRECTORY/openssl" ] && [ "$openssl_recorded" != "$(cd "$STUNNEL_DIRECTORY" && pwd -P)/openssl" ]
    then
        message "removing the bundled OpenSSL installed for $openssl_recorded, it is built again"
        rm -rf "$STUNNEL_DIRECTORY/openssl"
    fi
    LEMON_OPENSSL_BUILD_ROOT="$DEPS/openssl-src" sh "$STUNNEL_DIRECTORY/_bundle_and_build.sh"
    cp -v "$STUNNEL_DIRECTORY/stunnel-5.75/src/stunnel" "$OUTPUT_DIR/stunnel"
    chmod +x "$OUTPUT_DIR/stunnel"
else
    warning "stunnel/_bundle_and_build.sh not found - wss auto-launch will be unavailable"
fi

message "Build finished. Run $OUTPUT_DIR/start_server.sh"
