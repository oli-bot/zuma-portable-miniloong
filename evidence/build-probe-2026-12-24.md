# Zuma · 主机（macOS Apple Silicon）无数据构建探测证据

- 日期：2026-12-24（Asia/Shanghai）
- 主机：`M5-MacBookPro.local`，Darwin 27.3.0 / macOS 27.3.1，arm64，AppleClang 21.0.0.21000503，Xcode 27.3（`/Applications/Xcode.app/Contents/Developer`）
- 工作目录：`/Users/lianganbang/Workspace/game/miniloong/Zuma`（本文件路径相对该目录）
- 范围：只做**无游戏数据**的源码落地与构建探测。未下载任何游戏数据/素材，未安装任何新工具（未执行 brew/pip/npm install），未 git commit，未改动 `Zuma/` 之外的文件。克隆和构建产物全部在 `work/`（已被 `.gitignore` 忽略）。

**结论速览**

| 项 | 结果 |
| --- | --- |
| 上游源码落地与固定 commit | 完成（两个 HEAD 均与任务给定一致） |
| `bash scripts/create_flat_directory.sh` | 完成（564 个符号链接；2 条无害的 `File exists` 提示） |
| host CMake 配置 | **失败**，首错 `CMakeLists.txt:106 find_library: Could not find VORBIS_LIBRARY using the following names: vorbis, libvorbis` |
| host 编译 | **未开始**（配置未通过，无构建系统生成，无二进制） |
| host 运行（host-verified） | 未做；既没有构建产物，也没有用户自备数据 |
| AArch64 交叉构建 | **未执行**（只读评估完成，见 §8） |
| 上游源码补丁 | 无（`patches/` 为空目录；未修改上游任何文件） |

---

## 1. 上游源码与 HEAD

工作区：`work/pvz-portable-zuma/`（即 PvZ-Portable 仓库根，构建在此进行）。

| 仓库 | 路径 | 期望 commit | 实测 `git rev-parse HEAD` | 备注 |
| --- | --- | --- | --- | --- |
| `kyle-sylvestre/PvZ-Portable` 分支 `zuma` | `work/pvz-portable-zuma` | `785d39089858b881ca1eb2ccb2c6794d87c89358` | `785d39089858b881ca1eb2ccb2c6794d87c89358` | `git log -1`：`2026-10-01 21:44:19 -0400 upstream: allow moving the Android app to external or adoptable storage`；checkout 后处于 detached HEAD |
| `kyle-sylvestre/CircleShootApp` | `work/pvz-portable-zuma/src/CircleShoot` | `7a6a24789ce5b622214d60019df0996c4c066973` | `7a6a24789ce5b622214d60019df0996c4c066973` | `git log -1`：`2026-09-25 22:06:24 -0400 bugfix sound cast warning`；`git describe --tags` = `0.9-1-g7a6a247`（标签 0.9 之后 1 个提交） |

实际命令（按时间顺序）：

```sh
mkdir -p work evidence patches
git clone --branch zuma https://github.com/kyle-sylvestre/PvZ-Portable.git work/pvz-portable-zuma
cd work/pvz-portable-zuma
git checkout -q 785d39089858b881ca1eb2ccb2c6794d87c89358
git rev-parse HEAD                       # 785d39089858b881ca1eb2ccb2c6794d87c89358
bash scripts/create_flat_directory.sh
git clone https://github.com/kyle-sylvestre/CircleShootApp.git src/CircleShoot
cd src/CircleShoot
git checkout -q 7a6a24789ce5b622214d60019df0996c4c066973
git rev-parse HEAD                       # 7a6a24789ce5b622214d60019df0996c4c066973
```

过程记录：

- 第一次 `git clone … CircleShootApp.git` 报 `fatal: unable to access …: TLS connect error: error:00000000:lib(0):func(0):reason(0)`，立即重试即成功（瞬时网络问题），没有改任何参数。
- 上游仓库无 `.gitmodules`（`cat: .gitmodules: No such file or directory`），`src/SexyAppFramework/sound/SDL-Mixer-X` 是直接随仓库跟踪的源码目录（含 `CMakeLists.txt`、`include/`、`src/`、`cmake/`），无需初始化子模块。
- CircleShootApp 克隆后 `du -sh` 为 13 MB；全仓只有 `source/ImageLib/png/pngnow.png`、`pngtest.png` 两张 zlib/libpng 自带的测试图，没有任何游戏素材文件（无 fonts/images/levels/music/properties/sounds 数据）。
- 克隆与 `create_flat_directory.sh` 之后，两个上游仓库的 `git status --porcelain` 均为空（工作树干净；`src/SexyAppFrameworkFlat/` 与 `src/CircleShoot/` 都被上游自身 `.gitignore` 忽略）。

`BUILD-ZUMA.md` 原文（252 字节，与本轮顺序核对一致）：

```
git clone https://github.com/kyle-sylvestre/PvZ-Portable --branch zuma
cd PvZ-Portable
bash scripts/create_flat_directory.sh
git clone https://github.com/kyle-sylvestre/CircleShootApp.git src/CircleShoot
cmake -S . -B build
cmake --build build
```

---

## 2. 只读检查：上游构建系统与 CI

### 2.1 `work/pvz-portable-zuma/CMakeLists.txt`

| 行号 | 内容（要点） |
| --- | --- |
| 1 | `cmake_minimum_required(VERSION 3.5...4.0)` |
| 3 | `project(pvz-portable LANGUAGES C CXX ASM)` |
| 5-18 | `option(BUILD_STATIC …)`，非 Windows 下强制关掉（第 15-16 行 `message(WARNING "BUILD_STATIC is only supported on Windows with MinGW-based toolchains.")`） |
| 21-23 | Ninja 生成器下关闭 C++ 模块扫描 |
| 33-49 | `file(GLOB SOURCES …)`：`src/CircleShoot/source/CircleShoot/*.cpp`、`src/SexyAppFramework/{*.cpp,graphics,imagelib,misc,paklib,sound,widget}/*.cpp`、`fcaseopen/*.c` |
| 59-93 | 平台分支一：`NINTENDO_SWITCH`（60 行）、`NINTENDO_3DS`（68 行）、`EMSCRIPTEN`（82 行） |
| 94-123 | `else()` 桌面分支：`VCPKG_TOOLCHAIN` 走 `find_package(Vorbis/Ogg/libopenmpt/mpg123 CONFIG REQUIRED)`（95-103 行）；否则走 `find_library(… REQUIRED)`（105-109 行：`OGG_LIBRARY`、`VORBIS_LIBRARY`、`VORBISFILE_LIBRARY`、`OPENMPT_LIBRARY`、`MPG123_LIBRARY`）；源文件加入 `src/SexyAppFramework/platform/default/{Window.cpp,Input.cpp}`（116-119 行） |
| 143-147 | `find_package(Threads/ZLIB/JPEG/PNG/SDL2 REQUIRED)`（只有 EMSCRIPTEN 走第 138-141 行的 `-sUSE_*` 分支） |
| 150-173 | SDL2 目标选择：`BUILD_STATIC` + 存在 `SDL2::SDL2-static` 时用静态，否则 `SDL2::SDL2`（172 行） |
| 176-184 | SDL-Mixer-X 选项全部在顶层定死：`SDL_MIXER_X_STATIC ON`、`SDL_MIXER_X_SHARED OFF`、`USE_MIDI OFF`、`USE_MODPLUG OFF`、`USE_XMP OFF`、`USE_OPUS OFF`、`USE_DRFLAC OFF`、`USE_PXTONE OFF`，然后 `add_subdirectory(src/SexyAppFramework/sound/SDL-Mixer-X)` |
| 192-198 | `ANDROID` → `add_library(… SHARED)`；`IOS` → `add_executable(… MACOSX_BUNDLE)`；其他 → `add_executable(pvz-portable …)` |
| 200-207 | include 路径：`${PLAT_INCLUDES}`、`src`、`src/SexyAppFramework`、`src/SexyAppFrameworkFlat`、`SDL-Mixer-X/include`、`${SDL2_INCLUDE_DIRS}` |
| 208-215 | 编译宏：`_PVZ_DEBUG`（仅 Debug）、`_PVZ_LIMBO_PAGE`、`DO_FIX_BUGS`（默认 OFF）、`RELEASEFINAL`（固定） |
| 218 | `OUTPUT_NAME zuma-portable` |
| 219-236 | `APPLE AND NOT IOS` 分支：`Main.cpp` 以 `-x objective-c++` 编译（220-223 行）、链 `-framework Foundation` / `-framework AppKit`（224-227 行）、`MACOSX_BUNDLE TRUE` + bundle id `io.itch.ksylvestre.zuma-portable`（228-235 行） |
| 238 | `target_compile_features(… cxx_std_20)` |
| 243 | `IMG_DOWNSCALE=${DOWNSCALE_COUNT}`（默认 1，第 58 行） |
| 245-271 | EMSCRIPTEN 链接分支 |
| 273-286 | 其他平台链接：`SDL2_mixer_ext_Static`、`${OPENMPT_LIB}`、`${MPG123_LIB}`、`${VORBIS_LIB}`、`${OGG_LIB}`、`PNG::PNG`、`JPEG::JPEG`、`ZLIB::ZLIB`、`SDL2::SDL2main`、`${SDL2_LINK_TARGET}`、`Threads::Threads` |
| 288-311 | `WIN32` 分支（资源文件、`ws2_32 user32 gdi32 winmm imm32 shlwapi`、`WINDOWS` 宏、`-mwindows`） |
| 312-324 | `NINTENDO_SWITCH`：`GLESv2 EGL glapi drm_nouveau`（313 行）+ `.nro` 打包 |
| 325-338 | `NINTENDO_3DS`：`citro3d shaders` |
| 339-341 | `ANDROID`：`GLESv2 EGL android log`（340 行），输出名 `main` |
| 342-383 | `IOS`：`UIKit/OpenGLES/QuartzCore/CoreGraphics/CoreMotion/GameController/AVFoundation/AudioToolbox/Metal` |

补充事实（对目标机重要）：

- 桌面/默认平台的 `src/SexyAppFramework/platform/default/Window.cpp` 第 62-76 行先尝试 `SDL_GL_CONTEXT_PROFILE_ES` 2.0（`SDL_CreateWindow` + `SDL_GL_CreateContext`），失败后再退回桌面 OpenGL 2.1（第 99-125 行）。即这条路线**用 GLES2**，与目标机 Mali-G52 / GLES2 方向一致；没有桌面 `GL`/`GLEW` 依赖。
- 上游 `src/CircleShoot/source/CircleShoot/CircleShootApp.cpp` 已有 SDL2 手柄读取代码：`SDL_GameControllerOpen`（1821 行）、`SDL_CONTROLLERDEVICEADDED/REMOVED`（1821-1836 行）、左摇杆 `SDL_CONTROLLER_AXIS_LEFTX/LEFTY`（1850-1851 行）、十字键 `SDL_CONTROLLER_BUTTON_DPAD_LEFT/RIGHT`（243-245 行）；`CircleShootApp.h:67` 声明 `SDL_GameController *mController`。这只是源码事实，**未在设备上验证**。
- `src/CircleShoot/source/CircleShoot/Main.cpp` 第 7-10 行以 `<目录>/properties/resources.xml` 判断资源根；macOS 分支第 20-40 行会查找 `~/Library/Application Support/ZumaPortable/gamefolder.txt` 与 Steam 版 `Zuma Deluxe.app/Contents/Resources`。数据根约定仍为「用户自有六目录」。
- 依赖查找补充：`src/SexyAppFramework/sound/SDL-Mixer-X/CMakeLists.txt` 第 52 行 `option(DOWNLOAD_AUDIO_CODECS_DEPENDENCY … OFF)`，第 53 行 `AUDIO_CODECS_BUILD_LOCAL_SDL2 OFF`；未传 `AUDIO_CODECS_REPO_PATH/INSTALL_PATH` 时第 165 行打印 `AudioCodecs will NOT be used. Libraries will be recognized in the system.` 并走系统库查找。即默认配置**不会**联网下载 AudioCodecs，会去系统里找 ogg/vorbis/mpg123/openmpt。
- 仓库内 `cmake_minimum_required` 只有三处：根 `CMakeLists.txt:1`（3.5...4.0）、`src/CircleShoot/CMakeLists.txt:1`（3.18）、`SDL-Mixer-X/examples/MusPlay-Qt/CMakeLists.txt:1`（2.8.12，示例目录，未 add_subdirectory）。本机 CMake 4.4.4 对 3.5...4.0 报错前已通过版本检查，未出现 CMake 4 策略报错。

### 2.2 `.github/workflows/ci.yml` 的 Linux 构建（job `build-linux-static`，第 348-567 行）

| 行号 | 内容（要点） |
| --- | --- |
| 348-365 | job `build-linux-static`，`if: inputs.build_linux_release`；matrix：`x86_64` → runner `ubuntu-latest` + 容器 `quay.io/pypa/manylinux_2_34_x86_64`；**`aarch64` → runner `ubuntu-24.04-arm` + 容器 `quay.io/pypa/manylinux_2_34_aarch64`**（第 362-364 行） |
| 366-383 | checkout PvZ-Portable（`ref: zuma`）、checkout CircleShootApp 到 `src/CircleShoot`、`bash scripts/create_flat_directory.sh`、`git config --global --add safe.directory` |
| 385-403 | `dnf install -y alsa-lib-devel libdecor-devel libXcursor-devel libXext-devel libXi-devel libXrandr-devel libXScrnSaver-devel libxkbcommon-devel mesa-libGL-devel nasm ninja-build pipewire-devel pkgconf-pkg-config pulseaudio-libs-devel wayland-devel wget` |
| 405-437 | 解析版本：SDL2（`release-2.*` 最新 tag，兜底 2.32.10）、libopenmpt（`libopenmpt-*`，兜底 0.8.4）、libpng（1.6.*）、libjpeg-turbo |
| 439-461 | 源码构建 **SDL2 静态** 到 `$HOME/pvz-deps`：`-DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TEST=OFF -DSDL_KMSDRM=OFF -DSDL_JACK=OFF -DSDL_SNDIO=OFF -DSDL_DBUS=OFF -DSDL_IBUS=OFF -DSDL_LIBUDEV=OFF -DSDL_LIBSAMPLERATE=OFF -DSDL_SYSTEM_ICONV=OFF` |
| 463-471 | zlib：`./configure --prefix=$HOME/pvz-deps --static` |
| 473-483 | ogg：`./autogen.sh && ./configure --prefix=$HOME/pvz-deps --disable-shared --enable-static` |
| 485-496 | vorbis：`--disable-shared --enable-static --with-ogg=$HOME/pvz-deps` |
| 498-508 | mpg123 1.32.10：`--disable-shared --enable-static` |
| 510-524 | libopenmpt 静态：`make CONFIG=gcc STATIC_LIB=1 SHARED_LIB=0 EXAMPLES=0 OPENMPT123=0 TEST=0 NO_ZLIB=1 NO_MPG123=1 NO_OGG=1 NO_VORBIS=1 NO_VORBISFILE=1 NO_PORTAUDIO=1 NO_PORTAUDIOCPP=1 NO_PULSEAUDIO=1 NO_SDL2=1 NO_FLAC=1 NO_SNDFILE=1`，再 `PREFIX=$HOME/pvz-deps install` |
| 526-547 | libpng（cmake，`PNG_SHARED=OFF PNG_STATIC=ON`）、libjpeg-turbo（cmake，`ENABLE_SHARED=OFF ENABLE_STATIC=ON WITH_TURBOJPEG=OFF`） |
| 549-561 | 构建本体：`cmake -G Ninja -B build -DCMAKE_BUILD_TYPE=Release -DBUILD_STATIC=ON -DCMAKE_EXE_LINKER_FLAGS="-static-libgcc -static-libstdc++" -DCMAKE_PREFIX_PATH="$HOME/pvz-deps"` → `cmake --build build` → `strip build/zuma-portable` → `dist/zuma-portable-linux-${{ matrix.arch }}` |
| 563-567 | `actions/upload-artifact` 上传 `zuma-portable-linux-${{ matrix.arch }}` |

其它 job：`build-switch`（31-83）、`build-windows-msvc-x86-release/debug`（85-197，用 vcpkg manifest，CMake 3.31.9）、`build-android`（198-346）。CI 的 Linux 产物是**全静态链接**（`-DBUILD_STATIC=ON` + 所有依赖 `--enable-static`），面向 glibc 2.34（manylinux_2_34）。

---

## 3. 主机已有工具（实际输出）

完整记录：`work/logs/host-tools-2026-12-24.txt`。要点：

| 命令 | 实际输出 |
| --- | --- |
| `uname -a` | `Darwin M5-MacBookPro.local 27.3.0 Darwin Kernel Version 27.3.0: Sat Nov 14 16:59:30 PST 2026; root:xnu-13432.61.2~6/RELEASE_ARM64_T6050 arm64` |
| `sw_vers -productVersion` | `27.3.1` |
| `cmake --version` | `cmake version 4.4.4`（`/opt/homebrew/bin/cmake`） |
| `ninja --version` | `1.13.2` |
| `pkg-config --modversion sdl2` | `Package sdl2 was not found in the pkg-config search path.` —— 原因是 `PATH` 中 `/opt/devkitpro/tools/bin/pkg-config` 排在 `/opt/homebrew/bin` 之前 |
| `/opt/homebrew/bin/pkg-config --modversion sdl2` | `2.32.74` |
| `brew --prefix sdl2` | `/opt/homebrew/opt/sdl2-compat`（Homebrew 的 `sdl2` 公式现在是 **sdl2-compat** 2.32.74，基于 SDL3 的兼容层，不是 SDL 2.x 本体） |
| `ls /opt/homebrew/lib \| grep -i -E 'SDL2\|mixer\|openmpt'` | `libSDL2-2.0.0.dylib`、`libSDL2-2.0.dylib`、`libSDL2.dylib`、`libSDL2_test.a`、`libSDL2main.a`（没有任何 `libSDL2_mixer_ext*` 或 `*openmpt*`） |
| `xcode-select -p` | `/Applications/Xcode.app/Contents/Developer` |
| `brew list --versions` 相关项 | `sdl2-compat 2.32.74`、`sdl3 3.4.12 3.4.18`、`mpg123 1.33.7`、`libogg 1.3.6`、`flac 1.5.0`、`libpng 1.6.58`、`jpeg-turbo 3.2.0`、`zlib 1.3.2`、`zlib-ng-compat 2.3.3_1`；**没有 libvorbis、libopenmpt、SDL2_mixer_ext** |
| 额外搜索 `libvorbis*/libopenmpt*/mpg123.h` 于 `/opt/homebrew`、`~/miniconda3`、`/opt/devkitpro`、`/usr/local`、`~/.cache` | 只命中 `/opt/homebrew` 下的 mpg123 与 libogg；无 vorbis、无 openmpt |

---

## 4. 配置探测（`cmake -S . -B build -DCMAKE_BUILD_TYPE=Release`）

命令（在 `work/pvz-portable-zuma` 下）：

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
```

退出码 `1`，日志 19 行，全文保存在 `work/logs/configure-1.log`，全文如下：

```
-- The C compiler identification is AppleClang 21.0.0.21000503
-- The CXX compiler identification is AppleClang 21.0.0.21000503
-- The ASM compiler identification is AppleClang
-- Found assembler: /usr/bin/cc
-- Detecting C compiler ABI info
-- Detecting C compiler ABI info - done
-- Check for working C compiler: /usr/bin/cc - skipped
-- Detecting C compile features
-- Detecting C compile features - done
-- Detecting CXX compiler ABI info
-- Detecting CXX compiler ABI info - done
-- Check for working CXX compiler: /usr/bin/c++ - skipped
-- Detecting CXX compile features
-- Detecting CXX compile features - done
CMake Error at CMakeLists.txt:106 (find_library):
  Could not find VORBIS_LIBRARY using the following names: vorbis, libvorbis


-- Configuring incomplete, errors occurred!
```

**首错**：`CMakeLists.txt:106` — `find_library(VORBIS_LIBRARY NAMES vorbis libvorbis REQUIRED)` 失败。配置在编译器探测之后、尚未进入 `add_subdirectory(SDL-Mixer-X)` 就中止；`build/` 下只有 `CMakeCache.txt` 和 `CMakeFiles/`，没有生成构建系统。

### 4.1 逐项依赖探测（独立小 CMake 工程，`/tmp/zuma-dep-probe`）

为把「缺失依赖清单」落到实测，而不是只凭首错推断，用同一 `find_library/find_package` 语义逐项查了一次：

| 依赖（CMake 变量） | 结果 | 来源 |
| --- | --- | --- |
| `ogg`（`OGG_LIBRARY`） | 找到 | `/opt/homebrew/lib/libogg.dylib` |
| `vorbis`（`VORBIS_LIBRARY`） | **NOTFOUND** | — |
| `vorbisfile`（`VORBISFILE_LIBRARY`） | **NOTFOUND** | — |
| `openmpt`（`OPENMPT_LIBRARY`） | **NOTFOUND** | — |
| `mpg123`（`MPG123_LIBRARY`） | 找到 | `/opt/homebrew/lib/libmpg123.dylib` |
| `ZLIB` | 找到，1.2.12 | macOS SDK |
| `JPEG` | 找到（`JPEG_LIB_VERSION=80`） | `/opt/homebrew` jpeg-turbo 3.2.0 |
| `PNG` | 找到，1.6.58 | `/opt/homebrew` |
| `SDL2` | 找到，2.32.74 | `/opt/homebrew/lib/cmake/SDL2`（sdl2-compat） |
| `Threads` | 找到 | — |

### 4.2 host 缺失依赖清单

| # | 缺失项 | 上游需要位置 | 说明 |
| --- | --- | --- | --- |
| 1 | **libvorbis**（含 `libvorbis.dylib/.a` 与 `vorbisfile`） | `CMakeLists.txt:106-107`，链接于 `:277` | 首错就卡在这里；Homebrew 未装 `libvorbis` |
| 2 | **libopenmpt** | `CMakeLists.txt:108`，链接于 `:275` | Homebrew 未装 `libopenmpt`；上游要求至少 0.8.x（CI 兜底 tag `libopenmpt-0.8.4`） |

已具备、不构成阻塞的项：SDL2（2.32.74，但为 sdl2-compat）、zlib、libpng、libjpeg-turbo、libogg、mpg123、Threads。SDL-Mixer-X 随仓库源码提供，会在 `add_subdirectory` 阶段一起编译（`SDL_MIXER_X_STATIC ON`）。

为什么没有用补丁绕过：`CMakeLists.txt:105-109` 是五个 `find_library(… REQUIRED)`，随后 `:273-285` 直接把这些库链接进可执行文件，`SDLMusicInterface.h:30-31` 又无条件 `#include <SDL_mixer_ext/SDL_mixer_ext.h>` 并依赖 vorbis/openmpt 解码后端。要让配置「通过」只能改动链接库集合或关闭音频解码后端，那属于改上游功能逻辑，不是最小改动；同时任务明确禁止安装新工具/新依赖（brew install）。因此**不打补丁**，如实记录为「host 配置 blocked（缺 host 系统库）」。

---

## 5. 编译探测结果

- **未进入编译阶段**：配置失败，未生成 `build.ninja`/Makefile，没有执行 `cmake --build`，没有任何 `.o`/`.app`/`zuma-portable` 产物，也无编译错误可记。
- 额外尝试（未完成）：原本想用 AppleClang 对上游 37 个 CircleShoot `.cpp` + SexyAppFramework `.cpp` 做 `-fsyntax-only` 纯语法探针来分离「缺库」与「源码/编译器兼容性」两类问题；该探针脚本在运行前被用户拒绝执行，故**没有任何源码级编译结论**，本证据中也不做任何相关推断。
- 结论等级：host 状态只能标 **blocked**（缺 host 依赖），不能标 built，更不能标 host-verified（既无二进制，也无用户数据）。

---

## 6. 补丁清单

| 补丁 | 说明 |
| --- | --- |
| （无） | `patches/` 目录已建但为空；`work/pvz-portable-zuma`、`work/pvz-portable-zuma/src/CircleShoot` 两个上游仓库 `git status --porcelain` 均为空，未被修改 |

---

## 7. 本轮产生的文件

| 路径 | 是否入库 | 说明 |
| --- | --- | --- |
| `.gitignore` | 是（新增） | 忽略 `work/`、`build/`、`dist/`、`out/`、`data/`、`assets/`、六目录名、`*.pak/*.dat/*.zip/...`、`*.log`、`*.o/*.a/*.dylib/*.so`、`*.dSYM/`、`.DS_Store` |
| `evidence/build-probe-2026-12-24.md` | 是（新增） | 本文件 |
| `patches/` | 是（空目录，不随 git 记录） | 本轮无补丁 |
| `work/pvz-portable-zuma/` | 否（被忽略） | PvZ-Portable@`785d3908…`，含 `build/`（仅 CMakeCache）、`src/CircleShoot/`@`7a6a2478…`、`src/SexyAppFrameworkFlat/`（564 个符号链接） |
| `work/logs/configure-1.log` | 否（被忽略） | 首次配置日志（19 行） |
| `work/logs/host-tools-2026-12-24.txt` | 否（被忽略） | 主机工具探测输出 |
| `/tmp/zuma-dep-probe/`、`/tmp/zuma-dep-probe-build/` | 否 | 逐项依赖探测用的临时 CMake 工程，结束后可删 |

---

## 8. AArch64 交叉构建评估（只读，未执行任何交叉构建）

### 8.1 `../RoadRash/work/mlp1-cross` 实查

- 该目录**只是一个 CMake 构建树**（`CMakeCache.txt`、`Makefile`、`librr-net.a`、`librr-resource.a`、`rr-game`、`rr-game-stripped`、`rr-import`、`freetype/`、`jpeg-scalar/`、`_deps/`、`build-info.json` 等），**不含** sysroot 或 toolchain 文件本身。`build-info.json`：`GCC` 编译、`GNU-12.3.0`、`Release`。
- `work/mlp1-cross/CMakeCache.txt:294`：`CMAKE_TOOLCHAIN_FILE:UNINITIALIZED=/opt/mlp1-toolchain/Toolchain.cmake`。宿主机上 **`/opt/mlp1-toolchain` 不存在**（`ls: No such file or directory`）；该路径只存在于 Podman 镜像里。
- `../RoadRash/platforms/miniloong/tools/REPRODUCIBLE-BUILD-ROADRASH.md` 记录了配方：镜像 `ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest`（Buildroot 2024.02、GCC 12.3.0、glibc 2.38），宿主 `RoadRash/` 以 `-v "$PWD:/src"` 挂进容器，脚本里 `SRC=/src/...`、`BUILD=/src/work/...`；`reference/mlp1-toolchain/` 是该工具链镜像的 Dockerfile/源码副本（不是可执行 sysroot）。
- 本机现状（只读查询）：
  - `podman machine list`：`podman-machine-default*`（libkrun，Currently running，4 CPU / 8 GiB / 40 GiB）。
  - `podman images`：本地已有 `ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain  latest  bbd8ff32bdb6  3 months ago  1.36 GB`（与 RoadRash 文档记录一致），另有 `localhost/mlp1-smoke`、`postgres`。**没有** `quay.io/pypa/manylinux_2_34_aarch64`。
  - 只读 `podman run --rm --platform linux/arm64 …` 查镜像内容（未构建、未改文件）：
    - `/opt/mlp1-toolchain/Toolchain.cmake`：`CMAKE_SYSTEM_NAME Linux`、`CMAKE_SYSTEM_PROCESSOR aarch64`，`CMAKE_C_COMPILER=$ENV{CC}`、`CMAKE_CXX_COMPILER=$ENV{CXX}`、`CMAKE_SYSROOT=$ENV{SYSROOT}`，`CMAKE_FIND_ROOT_PATH` 追加 `${cross_root} ${sys_root}`，`PROGRAM NEVER` / `LIBRARY ONLY` / `INCLUDE ONLY` / `PACKAGE ONLY`。容器预置环境：`CROSS_TRIPLE=aarch64-buildroot-linux-gnu`、`CROSS_ROOT=/opt/mlp1-toolchain`、`SYSROOT=/opt/mlp1-toolchain/aarch64-buildroot-linux-gnu/sysroot`、`CC=…/bin/aarch64-buildroot-linux-gnu-gcc`、`CXX=…/bin/aarch64-buildroot-linux-gnu-g++`。
    - 工具：`aarch64-buildroot-linux-gnu-gcc.br_real (Buildroot -gcd6895b) 12.3.0`、`cmake 3.28.3`、`ninja 1.11.1.git.kitware.jobserver-1`、`make`、`autoconf/automake/libtool/pkg-config`（`/opt/mlp1-toolchain/bin`）、`git/wget/curl`。容器内 `wget -q -O /dev/null https://github.com` 成功（有外网）。
    - sysroot（208 MB）已有：**SDL2 2.28.5**（`usr/lib/pkgconfig/sdl2.pc` + `usr/lib/cmake/SDL2/sdl2-config.cmake`，`libSDL2-2.0.so.0.2800.5` + `libSDL2.a` + `libSDL2main.a`，与目标机官方版本相同）、`EGL`/`GLESv1_CM`/`GLESv2`、wayland 1.22.0（client/cursor/egl/server）、libdrm、libgbm、ALSA、PulseAudio、libjpeg-turbo（`libjpeg.so.8` + `jpeglib.h`）、libpng16、zlib、freetype、SDL2_image/ttf。
    - sysroot **没有**：`libogg`、`libvorbis`、`libmpg123`、`libopenmpt`（`ls usr/lib`、`usr/include`、`usr/lib/pkgconfig` 均无命中）；也没有 `xkbcommon`、`libdecor`、X11（`xcb`/`X11`）。
    - sysroot 里 `libSDL2-2.0.so.0.2800.5` 的 `DT_NEEDED` 只有 `libm.so.6`、`libc.so.6`、`ld-linux-aarch64.so.1`；其 `SDL_config.h` 只定义了 `SDL_VIDEO_DRIVER_KMSDRM`（没有 `SDL_VIDEO_DRIVER_WAYLAND`/`X11`），音频有 ALSA/DISK/DUMMY/OSS，渲染有 `SDL_VIDEO_RENDER_OGL_ES`/`OGL_ES2`。即**该 sysroot 的 SDL2 是 KMSDRM-only 构建，不能在 Wayland 下开窗**；目标机的官方 SDL2 2.28.5 才是带 Wayland 的。
    - `sdl2-config.cmake` 定义了 `SDL2::SDL2`、`SDL2::SDL2-static`、`SDL2::SDL2main`（第 78-80 行）、`SDL2::SDL2test`，`SDL2_INCLUDE_DIRS` 指向 `include;include/SDL2`，`SDL2MAIN_LIBRARY=SDL2::SDL2main`；PvZ 的 `find_package(SDL2 REQUIRED)` + `SDL2::SDL2main` + `SDL2::SDL2` 可被满足。

### 8.2 与 CI `manylinux_2_34_aarch64` 静态构建的对照

| 维度 | CI（ci.yml:348-567） | mlp1-toolchain 镜像（本机已有） |
| --- | --- | --- |
| 架构/glibc | aarch64，manylinux_2_34（glibc 2.34） | aarch64，Buildroot GCC 12.3.0，glibc 2.38（RoadRash 产物在设备上验证过 GLIBC_2.38 可运行） |
| SDL2 | 源码构建静态 SDL2（`release-2.x`），`-DSDL_KMSDRM=OFF` 等，Wayland/X11 走 dnf 安装的 dev 包 | sysroot 现成 SDL2 2.28.5，但 KMSDRM-only；无 xkbcommon/libdecor |
| 其它依赖 | dnf 装 alsa/libdecor/X11/xkbcommon/mesa/pipewire/pulse/wayland 后，源码静态构建 ogg/vorbis/mpg123/openmpt/png/jpeg/zlib | sysroot 有 alsa/pulse/wayland/GLES2/EGL/png/jpeg/zlib；**缺 ogg/vorbis/mpg123/openmpt**，需要用镜像里的 autotools + gcc 交叉编译补齐 |
| 链接方式 | `-DBUILD_STATIC=ON -DCMAKE_EXE_LINKER_FLAGS="-static-libgcc -static-libstdc++" -DCMAKE_PREFIX_PATH=$HOME/pvz-deps`，全静态依赖，产物 `zuma-portable-linux-aarch64` | PvZ 根 `CMakeLists.txt:5-18` 在非 Windows 会**强制把 `BUILD_STATIC` 关掉**；因此镜像路线只能走动态链接（`SDL2::SDL2`），不会复用 CI 的静态开关 |
| 容器/网络 | 需要拉取 `quay.io/pypa/manylinux_2_34_aarch64` 并 `dnf install`（本机无该镜像） | 镜像已在本地（ID `bbd8ff32bdb6`），容器有外网，可直接 `git clone` 依赖源码 |
| 设备匹配 | SDL2 为自建静态版，不用设备 SDL2 | sysroot SDL2=2.28.5 与设备官方版本一致；若动态链接、设备运行时用系统 `libSDL2-2.0.so.0`（Wayland 版），则与 mlp1 sysroot 里 KMSDRM-only 的 `.so` 只是链接期占位，运行期被设备库替换 |

### 8.3 缺口清单（按优先级）

1. **四个音频/编解码依赖在 sysroot 中缺失**：libogg、libvorbis（含 vorbisfile）、libmpg123、libopenmpt。需在容器内交叉编译为静态库并装到 staging 前缀（如 `/src/work/mlp1-deps`），再把该前缀加入 CMake 查找根；这是 PvZ 配置 (`CMakeLists.txt:105-109`) 的硬性要求。
2. **libopenmpt 交叉编译方式未验证**：它是 Makefile 工程（CI 用 `make CONFIG=gcc …`），交叉需覆盖 `CC/CXX/AR/RANLIB/LD/STRIP` 等变量；CI 的 `NO_*=1` 开关（不用 zlib/mpg123/ogg/vorbis/pulse/sdl2/flac/sndfile）适合纯静态最小构建，但尚无本机成功记录。
3. **sysroot SDL2 是 KMSDRM-only**：直接静态链它会在目标机 Wayland 下开不了窗。两条出路：(a) **推荐先试**：动态链接（默认路径），链接期用 sysroot 的 `libSDL2-2.0.so.0.2800.5` 满足符号，运行期由设备提供带 Wayland 的官方 SDL2 2.28.5（同 SONAME、同版本），部署后用 `readelf -d` 核对 `DT_NEEDED` 只写 `libSDL2-2.0.so.0` 并确认设备库存在；(b) 若要像 CI 一样产出不依赖设备 SDL2 的静态 ELF，需要向 sysroot 补 `xkbcommon`(+`wayland-protocols`，可选 `libdecor`) 并源码构建 `-DSDL_STATIC=ON -DSDL_SHARED=OFF` 的 SDL2 2.28.5。
4. **`CMAKE_FIND_ROOT_PATH` 需要显式加入 staging 前缀**：`Toolchain.cmake` 只把 `${cross_root} ${sys_root}` 设为 `CMAKE_FIND_ROOT_PATH`，且 `LIBRARY/INCLUDE/PACKAGE` 都是 `ONLY`。装到 `/src/work/mlp1-deps`（不在 `/opt/mlp1-toolchain` 之下）的库必须通过 `-DCMAKE_FIND_ROOT_PATH=...` 显式追加，否则 `find_library` 找不到。
5. **PvZ 根 CMake 的非 Windows `BUILD_STATIC` 限制**：`CMakeLists.txt:5-18` 在 Linux 下强制 `BUILD_STATIC OFF`，所以镜像路线无法直接套用 CI 的 `-DBUILD_STATIC=ON`；要么接受动态链接到 sysroot/设备库，要么把该项作为补丁（本轮不打）。
6. **manylinux_2_34_aarch64 镜像本机没有**：若要严格复刻 CI 的静态包，需要 `podman pull quay.io/pypa/manylinux_2_34_aarch64` 并联网 `dnf install`（ci.yml:387-403）；本机 podman 容器网络可用（已测 github 可达），但该镜像与 dnf 源未在本轮验证。
7. **资源根与运行验证**：`properties/resources.xml` 需要用户自备六目录；设备 `192.168.31.98:2222` 本轮按任务给定不可达，部署/运行/手柄验证都不在本轮范围。
8. **glibc 基线**：mlp1 toolchain 是 glibc 2.38，RoadRash 设备包已验证 GLIBC_2.38 可在 LoongOS 运行，但 PvZ 二进制是否引入更高符号版本需在出包后 `readelf --version-info` 核对；CI 的 manylinux 路线是 glibc 2.34。

---

## 9. 下一步命令草案：在主机上用 mlp1 工具链实际构建 Linux AArch64 包

> 说明：以下为**草案，本轮未执行**。路线选 §8.3 的「mlp1 镜像 + 动态链接设备 SDL2」，因为镜像已在本机、SDL2 版本与目标机一致，不需要拉新镜像。所有路径以 `Zuma/` 挂进容器的 `/src` 书写。依赖源码版本参照 ci.yml:405-547。

### 9.0 先确认镜像与目录

```sh
cd /Users/lianganbang/Workspace/game/miniloong/Zuma
podman images | grep mlp1-toolchain          # 期望 bbd8ff32bdb6
ls work/pvz-portable-zuma/CMakeLists.txt work/pvz-portable-zuma/src/CircleShoot/CMakeLists.txt
```

### 9.1 写容器内构建脚本 `work/mnl-build-zuma-mlp1.sh`（草案）

```sh
#!/bin/sh
# 在 ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest 内运行；/src = 宿主机 Zuma/
set -eu
DEPS=/src/work/mlp1-deps
DL=/src/work/mlp1-deps-src
SRC=/src/work/pvz-portable-zuma
BUILD=/src/work/build-mlp1-zuma
mkdir -p "$DEPS" "$DL" "$BUILD"

# 1) 缺的四个库，全部交叉编译为静态库装进 $DEPS（mlp1 镜像自带 autotools/gcc 12.3）
cd "$DL"
[ -d ogg ]    || git clone --depth=1 https://github.com/xiph/ogg.git ogg
[ -d vorbis ] || git clone --depth=1 https://github.com/xiph/vorbis.git vorbis
[ -d mpg123-src ] || { wget -q https://www.mpg123.de/download/mpg123-1.32.10.tar.bz2 && tar -xf mpg123-1.32.10.tar.bz2 && mv mpg123-1.32.10 mpg123-src; }
[ -d openmpt ] || git clone --depth=1 --branch libopenmpt-0.8.4 https://github.com/OpenMPT/openmpt.git openmpt

( cd ogg && ./autogen.sh && ./configure --host=aarch64-buildroot-linux-gnu --prefix="$DEPS" --disable-shared --enable-static && make -j4 && make install )
( cd vorbis && ./autogen.sh && ./configure --host=aarch64-buildroot-linux-gnu --prefix="$DEPS" --disable-shared --enable-static --with-ogg="$DEPS" && make -j4 && make install )
( cd mpg123-src && ./configure --host=aarch64-buildroot-linux-gnu --prefix="$DEPS" --disable-shared --enable-static && make -j4 && make install )
( cd openmpt && make CONFIG=gcc \
    CC=aarch64-buildroot-linux-gnu-gcc CXX=aarch64-buildroot-linux-gnu-g++ \
    AR=aarch64-buildroot-linux-gnu-ar RANLIB=aarch64-buildroot-linux-gnu-ranlib \
    STRIP=aarch64-buildroot-linux-gnu-strip \
    STATIC_LIB=1 SHARED_LIB=0 EXAMPLES=0 OPENMPT123=0 TEST=0 \
    NO_ZLIB=1 NO_MPG123=1 NO_OGG=1 NO_VORBIS=1 NO_VORBISFILE=1 \
    NO_PORTAUDIO=1 NO_PORTAUDIOCPP=1 NO_PULSEAUDIO=1 \
    NO_SDL2=1 NO_FLAC=1 NO_SNDFILE=1 -j4 && \
  make CONFIG=gcc \
    CC=aarch64-buildroot-linux-gnu-gcc CXX=aarch64-buildroot-linux-gnu-g++ \
    AR=aarch64-buildroot-linux-gnu-ar RANLIB=aarch64-buildroot-linux-gnu-ranlib \
    STATIC_LIB=1 SHARED_LIB=0 PREFIX="$DEPS" install )

# 2) 配置 PvZ（动态链接；staging 前缀加入查找根）
cmake -G Ninja -S "$SRC" -B "$BUILD" \
  -DCMAKE_TOOLCHAIN_FILE=/opt/mlp1-toolchain/Toolchain.cmake \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_PREFIX_PATH="$DEPS" \
  -DCMAKE_FIND_ROOT_PATH="/src/work/mlp1-deps;/opt/mlp1-toolchain;/opt/mlp1-toolchain/aarch64-buildroot-linux-gnu/sysroot" \
  -DCMAKE_SKIP_RPATH=ON

# 3) 编译
cmake --build "$BUILD" -j 4
ls -l "$BUILD/zuma-portable"
```

### 9.2 执行与核对

```sh
cd /Users/lianganbang/Workspace/game/miniloong/Zuma
podman run --rm --platform linux/arm64 -v "$PWD:/src" -w /src \
  ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest \
  sh /src/work/mnl-build-zuma-mlp1.sh 2>&1 | tee work/logs/mlp1-build.log

# 产物检查（在容器里做，宿主机无 aarch64 readelf）
podman run --rm --platform linux/arm64 -v "$PWD:/src" -w /src \
  ghcr.io/utility-muffin-research-kitchen/mlp1-toolchain:latest sh -lc \
  'file /src/work/build-mlp1-zuma/zuma-portable; \
   aarch64-buildroot-linux-gnu-readelf -d /src/work/build-mlp1-zuma/zuma-portable | grep NEEDED; \
   aarch64-buildroot-linux-gnu-readelf --version-info /src/work/build-mlp1-zuma/zuma-portable | grep -o "GLIBC_[0-9.]*" | sort -Vu | tail -3'
```

期望：`ELF 64-bit LSB executable, ARM aarch64`；`DT_NEEDED` 至少含 `libSDL2-2.0.so.0`、`libGLESv2.so.2`/`libEGL.so.1`（经 SDL_GL 时由 SDL 运行期 `dlopen`，未必出现在 NEEDED）、`libc.so.6`、`libm.so.6`、`libstdc++.so.6`、`libgcc_s.so.1`、`libpthread.so.0`、`libdl.so.2`；最高 GLIBC 需求 ≤ 设备支持值。若 `libSDL2-2.0.so.0` 不在 NEEDED 或出现 `libSDL2-2.0.so.0` 之外的 SDL 私有库名，需回看 §8.3 第 3 条改走静态 SDL2。

### 9.3 （备选）严格复刻 CI 的 manylinux_2_34_aarch64 静态包

```sh
podman pull --platform linux/arm64 quay.io/pypa/manylinux_2_34_aarch64
cd /Users/lianganbang/Workspace/game/miniloong/Zuma
podman run --rm --platform linux/arm64 -v "$PWD:/src" -w /src/work/pvz-portable-zuma \
  quay.io/pypa/manylinux_2_34_aarch64 bash -lc '
    set -e
    # 对应 ci.yml:385-403 的 dnf install（需要容器外网）
    dnf install -y alsa-lib-devel libdecor-devel libXcursor-devel libXext-devel libXi-devel \
      libXrandr-devel libXScrnSaver-devel libxkbcommon-devel mesa-libGL-devel nasm ninja-build \
      pipewire-devel pkgconf-pkg-config pulseaudio-libs-devel wayland-devel wget
    # 之后按 ci.yml:405-561 顺序：源码构建 SDL2 静态 + zlib/ogg/vorbis/mpg123/openmpt/libpng/libjpeg-turbo 到 ~/pvz-deps，
    # 再 cmake -G Ninja -B build -DCMAKE_BUILD_TYPE=Release -DBUILD_STATIC=ON \
    #      -DCMAKE_EXE_LINKER_FLAGS="-static-libgcc -static-libstdc++" -DCMAKE_PREFIX_PATH="$HOME/pvz-deps"
    # 建议先把 ci.yml:405-561 抽成一个容器内脚本再执行，避免手敲长命令。
  '
```

该备选路线需要拉取约 1 GB 级镜像 + dnf 装包 + 编译 SDL2/libopenmpt，本轮未验证。

---

## 10. 未做的事项（如实声明）

- 没有下载、复制任何游戏数据或素材；没有任何 host 运行/截图/`host-verified` 证据。
- 没有执行 `cmake --build`，没有二进制产物。
- 没有修改上游源码，`patches/` 无补丁。
- 没有执行 AArch64 交叉配置/编译/链接，§9 只是命令草案。
- 没有做「源码语法/编译兼容性」探测（用户拒绝执行该脚本），因此不推断 AppleClang 或 GCC 12 能否编译上游源码。
- 没有安装、升级或卸载任何 brew/pip/npm 包；没有 git commit；没有写 `Zuma/` 之外的文件（`/tmp/zuma-dep-probe*` 为临时探测文件，不在仓库内）。

---

## 11. host 构建第二轮（2026-12-24）

目标：补 `libvorbis` / `libopenmpt` 后真正编出 host 二进制并做无数据冒烟。

### 11.1 依赖现状（安装前实测）

| 检查 | 结果 |
| --- | --- |
| `brew list --versions libvorbis libopenmpt` | 无输出（均未安装） |
| `/opt/homebrew/bin/pkg-config --modversion vorbis openmpt` | `Package vorbis was not found in the pkg-config search path`；`Package 'openmpt' not found` |
| `ls /opt/homebrew/lib \| grep -Ei 'vorbis\|openmpt'` | 无匹配 |
| `/opt/homebrew/Cellar`、`/opt/homebrew/opt`、`/usr/local/lib` | 无 `libvorbis*` / `libopenmpt*`；仅 Steam 自带 `Steam.AppBundle/.../libvorbisfile.3.dylib`（不可用作构建依赖） |

### 11.2 安装尝试与结果

- 执行 `brew install libvorbis libopenmpt` 时，安全确认提示被**用户拒绝**，命令未执行。未安装、未从源码构建任何依赖，未改写为其它安装路径（按拒绝后不绕过原则停止）。
- 因此本轮无法补依赖；`libvorbis`/`libopenmpt` 仍缺失，host 构建仍阻塞。

### 11.3 复跑配置（记录首错）

```sh
cd work/pvz-portable-zuma
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release   # 退出码 1，日志 work/logs/configure-2.log
```

首错与上一轮一致：

```
CMake Error at CMakeLists.txt:106 (find_library):
  Could not find VORBIS_LIBRARY using the following names: vorbis, libvorbis
```

未生成构建系统，未执行 `cmake --build`，无二进制、无 `file`/`otool -L`、无无数据冒烟、无截图。

### 11.4 正版 Zuma Deluxe 数据检查（只读）

- `~/Library/Application Support/Steam/steamapps/common/Zuma Deluxe`：不存在。
- `~/Library/Application Support/Steam/steamapps/common/`：目录本身不存在。
- 结论：**未发现**。未复制、未上传任何数据。

### 11.5 未做的事项

- 未安装任何包（brew 安装被用户拒绝）；未下载任何游戏数据/素材；未 git commit；未改上游源码（`git -C work/pvz-portable-zuma status --porcelain` 为空）；未在 `Zuma/` 之外写入。
- 本文件新增本节；`PROGRESS.md` 状态保持 built 之下：host 配置/编译仍为 **blocked（缺 host 依赖，安装被拒）**，不得标记 built 或 host-verified。
## 12. host 构建第三轮（依赖已装）

时间：2026-12-24（Asia/Shanghai）。宿主：macOS Apple Silicon（arm64）。依赖已由协调者预先安装：libvorbis 1.3.7、libopenmpt 0.8.11（`/opt/homebrew`）；本轮未安装任何包、未下载数据、未改上游代码、未 git commit。

### 12.1 依赖复核

```
$ /opt/homebrew/bin/pkg-config --modversion vorbis openmpt
Package openmpt was not found in the pkg-config search path.
exit=1
```

默认搜索路径找不到 `openmpt`，但文件实际存在：`/opt/homebrew/lib/pkgconfig/libopenmpt.pc`、`vorbis.pc`、`vorbisfile.pc`；`/opt/homebrew/lib` 下 `libopenmpt.0.dylib`、`libopenmpt.a`、`libvorbis.0.dylib` 等均在。处理方式：配置时显式加 `PKG_CONFIG_PATH=/opt/homebrew/lib/pkgconfig`。

### 12.2 配置（成功）

```
$ PKG_CONFIG_PATH=/opt/homebrew/lib/pkgconfig cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
exit=0
-- Configuring done (14.3s)
-- Build files have been written to: .../work/pvz-portable-zuma/build
```

日志：`work/logs/configure-3.log`。SDL2 后端由 SDL2-compat 提供；音频格式表显示 PCM 7 种 + Tracker 54 种。

### 12.3 编译（成功）

```
$ cmake --build build -j4
exit=0  elapsed=47s
[100%] Linking CXX executable zuma-portable.app/Contents/MacOS/zuma-portable
[100%] Built target pvz-portable
```

日志：`work/logs/build-3.log`。错误 0 条，警告 12 条（均为上游源码告警，如 `sprintf` deprecated、`-Wdelete-incomplete`、枚举未处理、`SDL_Log` 格式多余参数等；未改动上游代码）。

### 12.4 产物

- 路径：`work/pvz-portable-zuma/build/zuma-portable.app/Contents/MacOS/zuma-portable`（bundle 内只有可执行文件与 `Info.plist`）。
- `file`：`Mach-O 64-bit executable arm64`
- `ls -lh`：`1.9M`
- `otool -L`（前 30 行内）：
  - 系统框架：Foundation、AppKit、CoreAudio、CoreVideo、CoreFoundation、IOKit、AudioToolbox、Cocoa、ForceFeedback、Carbon、libobjc、libc++、libSystem、libz
  - 第三方：`/opt/homebrew/opt/libopenmpt/lib/libopenmpt.0.dylib`、`/opt/homebrew/opt/mpg123/lib/libmpg123.0.dylib`、`/opt/homebrew/opt/libvorbis/lib/libvorbisfile.3.dylib`、`/opt/homebrew/opt/libvorbis/lib/libvorbis.0.dylib`、`/opt/homebrew/opt/libogg/lib/libogg.0.dylib`、`/opt/homebrew/opt/libpng/lib/libpng16.16.dylib`、`/opt/homebrew/opt/jpeg-turbo/lib/libjpeg.8.dylib`、`/opt/homebrew/opt/sdl2-compat/lib/libSDL2-2.0.0.dylib`
- `du -sh build`：20M
- `git -C work/pvz-portable-zuma status --porcelain`：空（build/ 被上游忽略，工作树干净）。

### 12.5 无数据冒烟：未执行（用户拒绝）

- 计划：在 `work/smoke-empty`（空目录，无 properties/images/sounds/levels/music/fonts）运行产物并抓屏到 `evidence/host-nodata-2026-12-24.png`。
- 实际：执行前安全确认被用户拒绝（提示为“是否允许在空目录运行游戏程序并截取屏幕？”），该命令未执行；未启动进程，未产生日志（`work/logs/nodata-3.log` 不存在），未产生截图（`evidence/host-nodata-2026-12-24.png` 不存在）。未重试。
- 因此：**无 host-verified 证据**，首屏行为与退出码均未观测。
- 仅静态阅读（未运行）：`src/main.cpp:109-133` 的缺资源提示框仅在 `__IPHONEOS__` 下生效；macOS 上无该守卫，缺数据时预期进入 `LawnApp::Init()` 常规加载路径（具体表现需实际运行确认，本轮未验证）。

### 12.6 最小假数据（仅空 properties/resources.xml）：未执行

- 依赖 12.5 的运行，因运行未获授权而未进行。

### 12.7 正版 Zuma Deluxe 数据检查（只读，未复制）

- `~/Library/Application Support/Steam`：存在。
- `~/Library/Application Support/Steam/steamapps/common/Zuma Deluxe`：不存在。
- `~/Library/Application Support/Steam/steamapps/common/Zuma`：不存在。
- `~/Library/Application Support/Steam/steamapps/common`：不存在。
- 结论：**未发现**。未复制、未上传任何数据。

### 12.8 本轮新增/修改文件（Zuma/ 内）

- 新增：`work/logs/configure-3.log`、`work/logs/build-3.log`（被 `.gitignore` 忽略）；`work/pvz-portable-zuma/build/`（20M，被忽略）。`work/smoke-empty/` 因整条命令被拒绝而未创建。
- 修改：`evidence/build-probe-2026-12-24.md`（本节）、`PROGRESS.md`、`README.md`（一句进展）。
- 未新增 `evidence/host-nodata-2026-12-24.png`。
