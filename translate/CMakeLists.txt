# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later

# Offline translation: the helper (parrotfish-translate).
find_package(Threads REQUIRED)

function(parrotfish_translate_standin name)
    add_executable(${name} helper/main.cpp)
    target_link_libraries(${name} PRIVATE parrotfish-helper-common Threads::Threads)
    target_compile_options(${name} PRIVATE -Wall -Wextra)
endfunction()

if(PARROTFISH_TESTS AND PARROTFISH_PLUGIN)
    parrotfish_translate_standin(parrotfish-translate-standin)
endif()
