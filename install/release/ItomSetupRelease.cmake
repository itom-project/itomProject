# ITOM_SETUP_RELEASE (Windows x64): complete release of itom with one command
#
# If ITOM_SETUP_RELEASE is ON, this file (included by the top level CMakeLists.txt before
# the externals are added)
#  - forces the options that are needed for a release: ENABLE_ITOM_EXTERNAL,
#    BUILD_ITOM_EXTERNAL, EXTERNAL_EXPORT, BUILD_ITOM_CORE, BUILD_ITOM_DESIGNERPLUGINS,
#    BUILD_ITOM_PLUGINS, BUILD_UNITTEST and BUILD_UNITTEST_INTERNAL_ENABLE are set to ON,
#    EXTERNAL_DOWNLOAD_PREBUILT to OFF (the externals of a release are built, not downloaded),
#  - writes the release script <build>/itom_setup_release.cmake.
#
# The release itself is started with this script (not as a target of the build, since it
# builds and reconfigures this build folder itself):
#
#   cmake [-DSTART_AT=<step>] -P <build>/itom_setup_release.cmake
#
# Steps (itom_setup_release_steps.cmake), the release stops at the first failing step:
#   externals    build the externals, reconfigure until all of them are built
#   build        build itom, the designer plugins and the plugins (Release)
#   unittests    GoogleTest executables (itom/itom_unittests/ci/run_unittests.py)
#   pythontests  Python tests of itom (itom/python_unittests), run inside qitom
#   docs         user documentation (qthelp and html) with doxygen, run inside qitom
#   package      setup of itom (CPack, NSIS)
#   website      update the files of the website (submodule itom-project.github.io):
#                plugin documentation, main pages, latest/docs and latest/doxygen;
#                nothing is committed or pushed
#   export       archive of the externals (target external_export)
#   github       upload the setup and the archive to GitHub releases (gh, draft by default)
# With -DSTART_AT=<step> (before -P) the release continues at this step (e.g. after fixing
# an error).

# Called by the top level CMakeLists.txt after the externals were added: tells the
# release script, whether all externals are built (then itom is configured as well).
function(itom_setup_release_externals_state complete)
    if(ITOM_SETUP_RELEASE)
        if(complete)
            set(_state TRUE)
        else()
            set(_state FALSE)
        endif()
        file(WRITE "${CMAKE_BINARY_DIR}/itom_setup_release/externals_complete.txt" "${_state}")
    endif()
endfunction()

option(ITOM_SETUP_RELEASE
    "Windows x64: build externals, itom, plugins and designer plugins, run all tests, build the documentation, the setup and the website, export the setup and the 3rd party archive (script <build>/itom_setup_release.cmake). Forces EXTERNAL_EXPORT=ON." OFF)

if(NOT ITOM_SETUP_RELEASE)
    return()
endif()

if(NOT (WIN32 AND CMAKE_SIZEOF_VOID_P EQUAL 8))
    message(WARNING "ITOM_SETUP_RELEASE is only supported for Windows x64, it is ignored.")
    set(ITOM_SETUP_RELEASE OFF CACHE BOOL "" FORCE)
    return()
endif()

foreach(_opt ENABLE_ITOM_EXTERNAL BUILD_ITOM_EXTERNAL EXTERNAL_EXPORT BUILD_ITOM_CORE
        BUILD_ITOM_DESIGNERPLUGINS BUILD_ITOM_PLUGINS BUILD_UNITTEST
        BUILD_UNITTEST_INTERNAL_ENABLE)
    if(NOT ${_opt})
        message(STATUS "ITOM_SETUP_RELEASE: ${_opt} is set to ON")
    endif()
    set(${_opt} ON CACHE BOOL "Set to ON by ITOM_SETUP_RELEASE." FORCE)
endforeach()
if(NOT DEFINED EXTERNAL_DOWNLOAD_PREBUILT OR EXTERNAL_DOWNLOAD_PREBUILT)
    message(STATUS "ITOM_SETUP_RELEASE: EXTERNAL_DOWNLOAD_PREBUILT is set to OFF")
endif()
set(EXTERNAL_DOWNLOAD_PREBUILT OFF CACHE BOOL "Set to OFF by ITOM_SETUP_RELEASE." FORCE)

# tools and settings of the release
find_program(ITOM_RELEASE_DOXYGEN doxygen
    PATHS "$ENV{ProgramFiles}/doxygen/bin"
    DOC "doxygen, required by ITOM_SETUP_RELEASE (step docs)")
find_program(ITOM_RELEASE_GH gh
    PATHS "$ENV{ProgramFiles}/GitHub CLI"
    DOC "GitHub CLI, required by ITOM_SETUP_RELEASE (step github)")
set(ITOM_RELEASE_UNITTEST_KNOWN_FAILURES "" CACHE FILEPATH
    "ITOM_SETUP_RELEASE: optional file with known failures of the unit tests (format: see itom/itom_unittests/ci/run_unittests.py)")
set(ITOM_RELEASE_QITOM_TIMEOUT 10800 CACHE STRING
    "ITOM_SETUP_RELEASE: timeout in seconds of one step that runs inside qitom (Python tests, documentation, website)")
option(ITOM_RELEASE_GITHUB
    "ITOM_SETUP_RELEASE: upload the setup and the 3rd party archive to GitHub releases (step github)" ON)
option(ITOM_RELEASE_GITHUB_DRAFT
    "ITOM_SETUP_RELEASE: create new GitHub releases as draft (publish them by hand)" ON)
set(ITOM_RELEASE_GITHUB_REPO "itom-project/itom" CACHE STRING
    "ITOM_SETUP_RELEASE: GitHub repository of the release of the setup (tag: latest tag of itom)")
set(ITOM_RELEASE_EXTERNAL_GITHUB_REPO "itom-project/external" CACHE STRING
    "ITOM_SETUP_RELEASE: GitHub repository of the release of the 3rd party archive (tag: latest tag of external, see EXTERNAL_PREBUILT_URL)")

# release script of this build folder: settings and the steps
set(_release_dir "${CMAKE_CURRENT_LIST_DIR}")
file(WRITE "${CMAKE_BINARY_DIR}/itom_setup_release.cmake"
"# generated by install/release/ItomSetupRelease.cmake (ITOM_SETUP_RELEASE)\n"
"# usage: cmake [-DSTART_AT=<step>] -P \"${CMAKE_BINARY_DIR}/itom_setup_release.cmake\"\n"
"set(REL_SOURCE_DIR \"${CMAKE_SOURCE_DIR}\")\n"
"set(REL_BINARY_DIR \"${CMAKE_BINARY_DIR}\")\n"
"set(REL_SCRIPT_DIR \"${_release_dir}\")\n"
"set(REL_CMAKE \"${CMAKE_COMMAND}\")\n"
"set(REL_CPACK \"${CMAKE_CPACK_COMMAND}\")\n"
"set(REL_CONFIG \"Release\")\n"
"set(REL_DOXYGEN \"${ITOM_RELEASE_DOXYGEN}\")\n"
"set(REL_GH \"${ITOM_RELEASE_GH}\")\n"
"set(REL_UNITTEST_KNOWN_FAILURES \"${ITOM_RELEASE_UNITTEST_KNOWN_FAILURES}\")\n"
"set(REL_QITOM_TIMEOUT \"${ITOM_RELEASE_QITOM_TIMEOUT}\")\n"
"set(REL_GITHUB \"${ITOM_RELEASE_GITHUB}\")\n"
"set(REL_GITHUB_DRAFT \"${ITOM_RELEASE_GITHUB_DRAFT}\")\n"
"set(REL_GITHUB_REPO \"${ITOM_RELEASE_GITHUB_REPO}\")\n"
"set(REL_EXTERNAL_GITHUB_REPO \"${ITOM_RELEASE_EXTERNAL_GITHUB_REPO}\")\n"
"include(\"${_release_dir}/itom_setup_release_steps.cmake\")\n")

message(STATUS "ITOM_SETUP_RELEASE: start the release with: cmake -P \"${CMAKE_BINARY_DIR}/itom_setup_release.cmake\"")
