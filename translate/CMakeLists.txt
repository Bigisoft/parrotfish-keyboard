# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later

# Offline translation: the helper (parrotfish-translate). Without the engine
# (PARROTFISH_TRANSLATE_UI, the emulator; the PC tests), a stand-in that
# "translates" by putting the language in front (helper/engine-standin.cpp).
find_package(Threads REQUIRED)

function(parrotfish_translate_standin name)
    add_executable(${name} helper/main.cpp helper/packs.cpp helper/engine-standin.cpp)
    target_link_libraries(${name} PRIVATE parrotfish-helper-common Threads::Threads)
    target_compile_definitions(${name} PRIVATE PARROTFISH_TRANSLATE_STANDIN)
    target_compile_options(${name} PRIVATE -Wall -Wextra)
endfunction()

if(PARROTFISH_TESTS AND PARROTFISH_PLUGIN)
    parrotfish_translate_standin(parrotfish-translate-standin)
endif()

if(PARROTFISH_TRANSLATE_UI AND NOT PARROTFISH_TRANSLATE)
    parrotfish_translate_standin(parrotfish-translate)
    install(TARGETS parrotfish-translate DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/parrotfish-keyboard-translate)
endif()
