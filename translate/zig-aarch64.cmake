# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# CMake toolchain for the zig cross-build of the translation engine and its
# helper (ci/build-translate-engine.sh zig): aarch64 Linux, glibc 2.28 (the
# phone has a newer one). The script puts the zig wrappers in
# translate/deps/zig/bin and PCRE2 in translate/deps/zig/pcre2.
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
set(_zig ${CMAKE_CURRENT_LIST_DIR}/deps/zig)
set(CMAKE_C_COMPILER ${_zig}/bin/zig-cc)
set(CMAKE_CXX_COMPILER ${_zig}/bin/zig-c++)
set(CMAKE_AR ${_zig}/bin/zig-ar CACHE FILEPATH "zig ar")
set(CMAKE_RANLIB ${_zig}/bin/zig-ranlib CACHE FILEPATH "zig ranlib")
set(CMAKE_FIND_ROOT_PATH ${_zig}/pcre2)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
