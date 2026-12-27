# Building Lemon Chat

Run the build script in the folder for the part you want. The script builds that part and places the finished files in its output directory. You do not need to load the CMake project into an IDE.

## Build commands

Paths start at the Lemon Chat project directory.

| What you want to build | Folder | Command |
| --- | --- | --- |
| Server on Windows | `server-source-code/main-server` | `.\build-windows.bat` |
| Server on Linux | `server-source-code/main-server` | `bash build-linux.sh` |
| Server on macOS | `server-source-code/main-server` | `bash build-mac.sh` |
| Browser client | `client-source-code/client-development/browser` | Windows: `.\build-windows.bat`; Linux: `sh build-linux.sh`; macOS: `sh build-mac.sh` |
| Native desktop client | `client-source-code/client-development/desktop` | Windows: `.\build-windows.bat`; Linux: `sh build-linux.sh`; macOS: `sh build-mac.sh` |
| Electron desktop app | `client-source-code/client-development/electron` | Windows: `.\build-windows.bat`; Linux: `sh build-linux.sh`; macOS: `sh build-mac.sh` |
| Android client APK | `client-source-code/client-development/mobile/android` | Windows: `.\gradlew.bat :app:assembleDebug`; Linux/macOS: `sh ./gradlew :app:assembleDebug` |
| Native Android client APK | `client-source-code/client-development/mobile/android-native` | Windows: `.\build-windows.bat`; Linux: `bash build-linux.sh`; macOS: `bash build-mac.sh` |
| Android server APK | `server-source-code/android-server-app` | Windows: `.\gradlew.bat :app:assembleDebug`; Linux/macOS: `sh ./gradlew :app:assembleDebug` |

If you want to host a chat, build the server. When Node.js is installed, the server build also rebuilds the browser client's `client.html`.

## Server

When you want to run the Windows server, open `buildresult/server/windows-x86_64` and start `chat-server.exe`. The first run creates `server_settings.json` beside it. The browser page, GeoIP database, libraries, saved music and optional stunnel files belong in that same folder.

Native packages use `buildresult/<application>/<system>-<architecture>`. For example, a Windows build with w64devkit produces `windows-x86_64`. A Linux build for a 32 bit ARMv7 processor using the hard float ABI produces `linux-armv7hf`.

The architecture names describe the build target. They do not imply that the server or its dependencies have been tested on every architecture.

| Target | Directory suffix |
| --- | --- |
| 32 bit and 64 bit x86 | `x86`, `x86_64` |
| ARMv6 or ARMv7 with software or hardware float calling conventions | `armv6sf`, `armv6hf`, `armv7sf`, `armv7hf` |
| 64 bit ARM, little or big endian | `arm64`, `arm64_be` |
| MIPS, big or little endian | `mips`, `mipsel`, `mips64`, `mips64el` |
| SPARC | `sparc`, `sparc64` |
| Itanium | `ia64` |

Android uses its own ABI names, including `armeabi-v7a`, `arm64-v8a` and `x86_64`.

Stop the server before replacing its executable. A clean server build clears only that target's files in `buildresult/intermediate/server`. It keeps the published package, settings and saved music. The launchers print failures to the console.

If you already run an older server from `buildresult`, stop it and copy your `server_settings.json`, `music-bots-*.bin` and any relative certificate files into the new server folder before starting it. Keep these private files out of packages you share.

On Windows, Linux and macOS, answer **No** to **Rebuild client.html?** to keep the existing page and continue building the server. The script looks for `buildresult/browser/client.html` first, then `client-source-code/client.html`. It shows which file it will use.

If you choose to rebuild, the script asks separately whether it may use the existing page if the rebuild fails. Without Node.js, it asks whether to use the existing page directly.

Set `LEMON_CLIENT_BUILD_MODE=existing` to skip rebuilding. On Linux and macOS, unattended builds reuse an existing page by default. Set `LEMON_CLIENT_BUILD_MODE=minified` or `LEMON_CLIENT_BUILD_MODE=unminified` to request a fresh page.

### Opus and CPU optimizations

The server uses Opus 1.6.1 to encode music bots' audio. It has its own copy in
`server-source-code/main-server/third-party/libopus-1.6.1`. Voice packets from clients are
forwarded without re-encoding them.

Use a Release build for normal use. Debug builds leave compiler optimization
off, which can produce Opus's "compiling without optimization" warning and make
encoding much slower. Release builds use `-O3` on Windows, Linux and macOS.

On x86, the build includes the CPU optimizations supported by the compiler.
Opus selects a supported instruction set when it runs: an AVX2-capable machine
can use AVX2, while an older processor can use an earlier instruction set.
The build scripts reset cached x86 overrides to Opus's automatic defaults.

The CMake feature list can be confusing. `OPUS_X86_MAY_HAVE_AVX2` enabled means
AVX2 code is included and selected after checking the CPU.
`OPUS_X86_PRESUME_AVX2` disabled means that check is still required; it does not
disable AVX2. Likewise, `OPUS_DISABLE_INTRINSICS` disabled means CPU
optimizations are allowed. These lines are configuration information, not
performance warnings.

### Windows

Open a terminal in `server-source-code/main-server`, then run:

```bat
build-windows.bat
```

The script can download w64devkit, CMake, Ninja and Python when they are missing. It reuses installed tools when possible. The result is `buildresult/server/windows-x86_64/chat-server.exe` with its supporting files. Keep those files together.

The optional stunnel build needs Git for Windows because it supplies Bash and Perl.

If you want to rebuild the Windows server and its libraries from scratch, answer `y` to **Clean previous Windows build files?** The cleanup runs after you confirm the build. Answer `n` to reuse previous build files and compile only what changed.

The clean option clears `buildresult/intermediate/server/windows-x86_64`, including cached libraries. The previous package and its optional stunnel executables remain available until replaced.

You can also preview a separate cleanup of Windows intermediate files from the repository root.

```bat
python tools\clean.py --scope server-windows --dry-run
```

Add `--include-stunnel` to include the optional stunnel cache in the preview.

### Linux

Install GCC, G++, CMake, Ninja, Make, pkg-config, Python 3, Perl, curl, tar, autoconf, automake and libtool. From `server-source-code/main-server`, run `bash build-linux.sh`.

An x86_64 build produces `buildresult/server/linux-x86_64/chat-server.bin` with its supporting files and `start_server.sh`. The script also builds stunnel. Use `--wsl` when building a Linux executable under Windows Subsystem for Linux.

### macOS

Install the Xcode command-line tools, CMake, Ninja, pkg-config and Python 3. The stunnel build also uses Make and Perl. From `server-source-code/main-server`, run `bash build-mac.sh`.

An Apple silicon build produces `buildresult/server/macos-arm64/chat-server.bin` with its supporting files and `start_server.sh`. The script builds for the compiler's selected architecture.

For hosting and public access after building, read the [self-hosting guide](../tools/selfhosting-tools/README.md).

## Browser client

Open `client-source-code/client-development/browser`, then run `build-windows.bat` on Windows, `sh build-linux.sh` on Linux or `sh build-mac.sh` on macOS. The result is `buildresult/browser/client.html`.

The wrappers offer to download missing Node.js and Zig tools locally. Zig 0.15.2 compiles all four WebAssembly modules. Node.js assembles the page and checks the JavaScript. Use `--wasm-tests` to run the module tests before packaging.

Minifying requires Terser. Use `--download-tools` for unattended tool downloads or `--no-download-tools` to prevent downloads. The [browser build guide](../client-source-code/client-development/browser/README.md#building) explains the available options.

## Android client

The Android client requires JDK 17 or newer, Android SDK 36, NDK `27.2.12479018`, CMake `3.22.1`, Node.js and Python 3. Android Studio can install the Android tools.

Run the Gradle command from the table above. The hybrid APK is written to `buildresult/android/client/lemon-hybrid-debug.apk`. The native builder puts its APK in the same folder with the selected architecture in the name, for example `lemon-native-arm64-v8a-debug.apk`.

The APK supports Android 8.0 or newer and includes ARM64 and 32-bit ARM. See the [mobile client guide](../client-source-code/client-development/mobile/README.md) for setup details.

## Android server

The Android server requires the same Android tools, plus Python 3 and Go `1.27.1` or newer. Run the Gradle command from the table above. The APK is written to `buildresult/android/server/lemon-server-debug.apk`.

The default build includes ARM64. Supply `-PserverAbis=arm64-v8a,armeabi-v7a` to include 32-bit ARM too, or choose from `arm64-v8a`, `armeabi-v7a` and `x86_64`. See the [Android server guide](../server-source-code/android-server-app/README.md) for starting it and configuring public access.

## Native desktop client

The native C client is intended for low-overhead use and for its game overlay. It is still being developed and does not yet contain every browser-client feature.

Use a C11 compiler and CMake 3.22 or newer. Run the desktop build script from the table above. Its package is written under `buildresult/desktop` at the repository root.

| System | Output |
| --- | --- |
| Windows | `buildresult/desktop/windows-x86_64/lemon-chat-desktop.exe` |
| Linux | `buildresult/desktop/linux-x86_64/lemon-chat-desktop` |
| macOS | `buildresult/desktop/macos-arm64/lemon-chat-desktop` |

Keep the entire platform directory together because it contains the libraries, interface files and fonts used by the executable. The Windows package also contains the D3D11 game overlay.

The [desktop guide](../client-source-code/client-development/desktop/README.md) lists the platform dependencies, build options and current feature coverage.

## Processor types

Native programs must be built for the operating system and processor that will run them. The browser client uses one `client.html` on every processor. The Android client includes both ARM builds by default, while the Android server uses ARM64 unless other ABIs are selected.

The Windows server and desktop build for x86-64 with the supplied w64devkit setup. Linux and macOS use the selected compiler's target. A script accepting a target does not by itself mean that target has been tested.

## Source formatting

Before every commit, run `tools\format-before-commit.bat` on Windows or `sh tools/format-before-commit.sh` on Linux and macOS. It formats the changed C, C++, Java and JavaScript files with the project rules in `tools/before-commit.clang-format` (clang-format 23.1.5) and `tools/before-commit.jsbeautifyrc` (js-beautify 2.0.3), which it offers to download. [Committing](committing.md) describes the steps. `tools\format-codebase.bat` and `sh tools/format-codebase.sh` format C and C++ in the server, client or both using `tools/.clang-format`. [Java formatting and undo](../tools/clang-format.md#undo-accidental-java-formatting) have separate options. Both scripts skip bundled libraries except the modified server copy of Theldus WebSocket. They also skip build directories and directory links. The [project README](../README.md#code-formatting) lists the rules and describes the workflow.

Formatting changes source files in place. To check formatting without changing files, add `--check` after the script name. The scripts stop and return an error if formatting or checking fails. Formatting is separate from building and is not required for a build.

## Rebuilding browser WebAssembly

Suppose you change a browser cipher. Edit its own source under
`client-source-code/client-development/browser/client-webassemblies/connection-crypto/main/crypto`,
then run the normal browser build. It now compiles and tests **all four** modules
before embedding them; changing a C source no longer requires a separate manual
binary-copy step. These browser projects do not compile desktop or server source.

For a source build with tools already installed, run from the repository root:

```powershell
$env:ZIG = 'C:\tools\zig-0.15.2\zig.exe'
node client-source-code/client-development/browser/build.cjs --unminified --no-download-tools
```

The generated modules have no external host imports. The client embeds them as
Base64 and loads them from the page itself. Each project owns its required
third-party libraries; the desktop and server retain their own separate sources.
The [browser build guide](../client-source-code/client-development/browser/README.md#building)
explains staging, tests, tool downloads, backups, rollback and failure handling.
The [WebAssembly guide](../client-source-code/client-development/browser/client-webassemblies/README.md)
lists the individual projects and isolated compile/test commands.

If you cannot compile the modules, `--prebuilt-wasm` deliberately embeds the
checked set from `client-webassemblies/prebuilt-backup`, with its matching older
Opus loader. RSA and MP3 in that set include the current secret-clearing and
input-bounds fixes. The build verifies hashes and compatibility before writing
the page. That directory is never overwritten by a build, and a normal build
does not fall back silently. A client build failure always remains optional for
a server build: the server still builds and packages the existing page when
available.

The Android Node bundle is generated from browser sources, so regenerate that
bundle and APK when shipping a protocol change. Node.js remains a browser build
tool; users opening the HTML run its JavaScript and WebAssembly in their browser.
