# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later

# Offline translation: the helper (parrotfish-translate), linked with the
# engine translate/build-deps.sh built into PARROTFISH_TRANSLATE_PREFIX.
# Without the engine (PARROTFISH_TRANSLATE_UI, the emulator; the PC tests), a
# stand-in that "translates" by putting the language in front
# (helper/engine-standin.cpp).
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

if(PARROTFISH_TRANSLATE AND PARROTFISH_TRANSLATE_PREBUILT_HELPER)
    install(PROGRAMS ${PARROTFISH_TRANSLATE_PREBUILT_HELPER}
            DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/parrotfish-keyboard-translate)
elseif(PARROTFISH_TRANSLATE)
    include(${PARROTFISH_TRANSLATE_PREFIX}/engine.cmake)
    add_executable(parrotfish-translate helper/main.cpp helper/packs.cpp helper/engine-bergamot.cpp)
    target_link_libraries(parrotfish-translate PRIVATE parrotfish-helper-common bergamot::engine Threads::Threads)
    target_compile_options(parrotfish-translate PRIVATE -Wall -Wextra)
    # Stripped: the engine's static libraries make it large otherwise. OFF
    # for a backtrace (the smoke job, on failure).
    option(PARROTFISH_TRANSLATE_STRIP "Strip the translation helper" ON)
    if(PARROTFISH_TRANSLATE_STRIP)
        target_link_options(parrotfish-translate PRIVATE -s)
    endif()
    install(TARGETS parrotfish-translate DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/parrotfish-keyboard-translate)
endif()
