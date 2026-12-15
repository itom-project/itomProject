# Steps of the release of itom (ITOM_SETUP_RELEASE, see ItomSetupRelease.cmake).
#
# Included by the generated script <build>/itom_setup_release.cmake, which sets the
# variables REL_*:
#   cmake [-DSTART_AT=<step>] -P <build>/itom_setup_release.cmake
#
# Every step must succeed, otherwise the release stops. A finished step is noted in
# <build>/itom_setup_release/summary.txt; START_AT continues the release at a step.

cmake_minimum_required(VERSION 3.12)

set(_steps externals build unittests pythontests docs package website export github)
if(NOT START_AT)
    set(START_AT externals)
endif()
list(FIND _steps "${START_AT}" _start_index)
if(_start_index LESS 0)
    string(REPLACE ";" ", " _list "${_steps}")
    message(FATAL_ERROR "ITOM_SETUP_RELEASE: unknown START_AT '${START_AT}', possible steps: ${_list}")
endif()

set(REL_STATE_DIR "${REL_BINARY_DIR}/itom_setup_release")
set(REL_SUMMARY "${REL_STATE_DIR}/summary.txt")
set(REL_WEBSITE_DIR "${REL_SOURCE_DIR}/itom-project.github.io")
file(MAKE_DIRECTORY "${REL_STATE_DIR}")
string(TIMESTAMP _now "%Y-%m-%d %H:%M:%S")
file(APPEND "${REL_SUMMARY}" "\n=== release started ${_now} at step ${START_AT}\n")

# ---------------------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------------------
function(rel_fail msg)
    file(APPEND "${REL_SUMMARY}" "FAILED  ${REL_CURRENT_STEP}: ${msg}\n")
    message(FATAL_ERROR
        "ITOM_SETUP_RELEASE: step '${REL_CURRENT_STEP}' failed: ${msg}\n"
        "Fix the error and continue the release with:\n"
        "  cmake -DSTART_AT=${REL_CURRENT_STEP} -P \"${REL_BINARY_DIR}/itom_setup_release.cmake\"")
endfunction()

# rel_run(<description> COMMAND <cmd> [<arg>...] [WORKING_DIRECTORY <dir>])
function(rel_run description)
    cmake_parse_arguments(R "" "WORKING_DIRECTORY" "COMMAND" ${ARGN})
    string(REPLACE ";" " " _cmd "${R_COMMAND}")
    message(STATUS "[release] ${description}: ${_cmd}")
    set(_wd)
    if(R_WORKING_DIRECTORY)
        set(_wd WORKING_DIRECTORY "${R_WORKING_DIRECTORY}")
    endif()
    execute_process(COMMAND ${R_COMMAND} ${_wd} RESULT_VARIABLE _result)
    if(NOT _result EQUAL 0)
        rel_fail("${description} (result: ${_result}):\n  ${_cmd}")
    endif()
endfunction()

# rel_step(<name> <result variable>): TRUE, if the step is run (not before START_AT)
function(rel_step name out)
    list(FIND _steps "${name}" _index)
    if(_index LESS _start_index)
        set(${out} FALSE PARENT_SCOPE)
        return()
    endif()
    set(REL_CURRENT_STEP "${name}" PARENT_SCOPE)
    string(TIMESTAMP _now "%H:%M:%S")
    message(STATUS "")
    message(STATUS "================ ITOM_SETUP_RELEASE: ${name} (${_now}) ================")
    set(${out} TRUE PARENT_SCOPE)
endfunction()

function(rel_done name)
    string(TIMESTAMP _now "%Y-%m-%d %H:%M:%S")
    file(APPEND "${REL_SUMMARY}" "OK      ${name} (${_now})\n")
endfunction()

# value of an entry of the CMake cache of the build folder
function(rel_cache_value name out)
    set(_value "")
    if(EXISTS "${REL_BINARY_DIR}/CMakeCache.txt")
        file(STRINGS "${REL_BINARY_DIR}/CMakeCache.txt" _lines REGEX "^${name}:[A-Z]+=")
        if(_lines)
            list(GET _lines 0 _line)
            string(REGEX REPLACE "^${name}:[A-Z]+=" "" _value "${_line}")
        endif()
    endif()
    set(${out} "${_value}" PARENT_SCOPE)
endfunction()

# latest Git tag of a repository
function(rel_git_tag dir out)
    find_package(Git REQUIRED)
    execute_process(
        COMMAND "${GIT_EXECUTABLE}" describe --tags --abbrev=0
        WORKING_DIRECTORY "${dir}"
        RESULT_VARIABLE _result
        OUTPUT_VARIABLE _tag
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET)
    if(NOT _result EQUAL 0 OR NOT _tag)
        rel_fail("no Git tag found in ${dir}")
    endif()
    set(${out} "${_tag}" PARENT_SCOPE)
endfunction()

# Python of the externals (also used by itom)
function(rel_find_python out)
    foreach(_name Python_EXECUTABLE Python3_EXECUTABLE PYTHON_EXECUTABLE)
        rel_cache_value(${_name} _exe)
        if(_exe AND EXISTS "${_exe}")
            set(${out} "${_exe}" PARENT_SCOPE)
            return()
        endif()
    endforeach()
    rel_cache_value(Python_ROOT_DIR _root)
    if(_root AND EXISTS "${_root}/python.exe")
        set(${out} "${_root}/python.exe" PARENT_SCOPE)
        return()
    endif()
    rel_cache_value(EXTERNAL_INSTALL_ROOT _install_root)
    file(GLOB _candidates "${_install_root}/*/python-*/python.exe")
    if(_candidates)
        list(SORT _candidates)
        list(REVERSE _candidates)
        list(GET _candidates 0 _exe)
        set(${out} "${_exe}" PARENT_SCOPE)
        return()
    endif()
    rel_fail("Python of the externals not found")
endfunction()

# PATH for the executables of the build: externals (itom_external_env.bat) and itom
function(rel_setup_path)
    set(_env_script "${REL_BINARY_DIR}/external/itom_external_env.bat")
    if(NOT EXISTS "${_env_script}")
        rel_fail("${_env_script} not found")
    endif()
    file(STRINGS "${_env_script}" _lines REGEX "^set \"PATH=")
    list(GET _lines 0 _line)
    string(REGEX REPLACE "^set \"PATH=(.*);%PATH%\"$" "\\1" _dirs "${_line}")
    file(TO_NATIVE_PATH "${REL_BINARY_DIR}/itom" _itom_dir)
    set(ENV{PATH} "${_itom_dir};${_dirs};$ENV{PATH}")
endfunction()

# run_in_qitom.py <task>: runs qitom_release_task.py inside qitom of the build
function(rel_qitom_task task)
    rel_run("${task} (inside qitom)" COMMAND "${REL_PYTHON}"
        "${REL_SCRIPT_DIR}/run_in_qitom.py"
        --qitom "${REL_BINARY_DIR}/itom/qitom.exe"
        --task ${task}
        --source-dir "${REL_SOURCE_DIR}"
        --binary-dir "${REL_BINARY_DIR}"
        --output-dir "${REL_STATE_DIR}/${task}"
        --timeout ${REL_QITOM_TIMEOUT}
        --doxygen "${REL_DOXYGEN}")
endfunction()

# remove <dest> and copy <src> to <dest>
function(rel_replace_folder src dest)
    if(NOT IS_DIRECTORY "${src}")
        rel_fail("folder ${src} not found")
    endif()
    if(IS_DIRECTORY "${dest}")
        file(REMOVE_RECURSE "${dest}")
    endif()
    message(STATUS "[release] copy ${src} -> ${dest}")
    file(COPY "${src}/" DESTINATION "${dest}")
endfunction()

# upload files to the GitHub release <tag> of <repo>, the release is created if needed
function(rel_github_upload repo tag)
    set(_files ${ARGN})
    execute_process(
        COMMAND "${REL_GH}" release view "${tag}" --repo "${repo}"
        RESULT_VARIABLE _result OUTPUT_QUIET ERROR_QUIET)
    if(NOT _result EQUAL 0)
        set(_args release create "${tag}" --repo "${repo}" --verify-tag
            --title "${tag}" --notes "itom ${tag}")
        if(REL_GITHUB_DRAFT)
            list(APPEND _args --draft)
        endif()
        if(tag MATCHES "-")
            list(APPEND _args --prerelease)
        endif()
        rel_run("create the GitHub release ${repo} ${tag}" COMMAND "${REL_GH}" ${_args})
    endif()
    rel_run("upload to the GitHub release ${repo} ${tag}"
        COMMAND "${REL_GH}" release upload "${tag}" ${_files} --repo "${repo}" --clobber)
endfunction()

# files of the release (setup, 3rd party archive): written by the steps package and
# export, read by the step github (also when the release continues with START_AT)
set(REL_SETUP_LIST "${REL_STATE_DIR}/setup_files.txt")
set(REL_ARCHIVE_LIST "${REL_STATE_DIR}/archive_files.txt")

# ---------------------------------------------------------------------------------------
# externals: configure and build until all externals are built
# ---------------------------------------------------------------------------------------
rel_step(externals _run)
if(_run)
    set(_complete FALSE)
    foreach(_pass RANGE 1 8)
        rel_run("configure (pass ${_pass})"
            COMMAND "${REL_CMAKE}" -S "${REL_SOURCE_DIR}" -B "${REL_BINARY_DIR}")
        file(READ "${REL_STATE_DIR}/externals_complete.txt" _state)
        if(_state STREQUAL "TRUE")
            set(_complete TRUE)
            break()
        endif()
        rel_run("build the externals (pass ${_pass})"
            COMMAND "${REL_CMAKE}" --build "${REL_BINARY_DIR}" --config ${REL_CONFIG})
    endforeach()
    if(NOT _complete)
        rel_fail("the externals are still incomplete after 8 passes")
    endif()
    rel_done(externals)
endif()

# ---------------------------------------------------------------------------------------
# build: itom, designer plugins, plugins (and the unit tests)
# ---------------------------------------------------------------------------------------
rel_step(build _run)
if(_run)
    rel_run("build itom, designer plugins and plugins"
        COMMAND "${REL_CMAKE}" --build "${REL_BINARY_DIR}" --config ${REL_CONFIG} --parallel)
    rel_done(build)
endif()

# Python and PATH (externals, itom) for the steps unittests ... website
if(_start_index LESS_EQUAL 6)
    rel_find_python(REL_PYTHON)
    rel_setup_path()
endif()

# ---------------------------------------------------------------------------------------
# unittests: GoogleTest executables
# ---------------------------------------------------------------------------------------
rel_step(unittests _run)
if(_run)
    set(_args "${REL_SOURCE_DIR}/itom/itom_unittests/ci/run_unittests.py"
        --build-dir "${REL_BINARY_DIR}" --json-dir "${REL_STATE_DIR}/unittests")
    if(REL_UNITTEST_KNOWN_FAILURES)
        list(APPEND _args --known "${REL_UNITTEST_KNOWN_FAILURES}")
    endif()
    rel_run("unit tests" COMMAND "${REL_PYTHON}" ${_args} WORKING_DIRECTORY "${REL_BINARY_DIR}")
    rel_done(unittests)
endif()

# ---------------------------------------------------------------------------------------
# pythontests: itom/python_unittests inside qitom
# ---------------------------------------------------------------------------------------
rel_step(pythontests _run)
if(_run)
    rel_qitom_task(pythontests)
    rel_done(pythontests)
endif()

# ---------------------------------------------------------------------------------------
# docs: doxygen and user documentation (qthelp for the setup, html for the website)
# ---------------------------------------------------------------------------------------
rel_step(docs _run)
if(_run)
    if(NOT REL_DOXYGEN OR NOT EXISTS "${REL_DOXYGEN}")
        rel_fail("doxygen not found, set ITOM_RELEASE_DOXYGEN")
    endif()
    rel_qitom_task(docs)
    rel_done(docs)
endif()

# ---------------------------------------------------------------------------------------
# package: setup (CPack, NSIS)
# ---------------------------------------------------------------------------------------
rel_step(package _run)
if(_run)
    rel_run("create the setup"
        COMMAND "${REL_CPACK}" -C ${REL_CONFIG} --config "${REL_BINARY_DIR}/CPackConfig.cmake"
        WORKING_DIRECTORY "${REL_BINARY_DIR}")
    file(STRINGS "${REL_BINARY_DIR}/CPackConfig.cmake" _lines
        REGEX "^set\\(CPACK_PACKAGE_FILE_NAME ")
    string(REGEX REPLACE "^set\\(CPACK_PACKAGE_FILE_NAME \"([^\"]*)\"\\).*" "\\1" _name "${_lines}")
    set(_setup "${REL_BINARY_DIR}/packages/${_name}.exe")
    if(NOT EXISTS "${_setup}")
        rel_fail("setup ${_setup} not found")
    endif()
    file(SHA256 "${_setup}" _hash)
    file(WRITE "${_setup}.sha256" "${_hash}  ${_name}.exe\n")
    file(WRITE "${REL_SETUP_LIST}" "${_setup};${_setup}.sha256")
    message(STATUS "[release] setup: ${_setup}")
    rel_done(package)
endif()

# ---------------------------------------------------------------------------------------
# website: update the files of the submodule itom-project.github.io (no commit, no push)
# ---------------------------------------------------------------------------------------
rel_step(website _run)
if(_run)
    if(NOT IS_DIRECTORY "${REL_WEBSITE_DIR}/mainsite_hidden")
        rel_fail("website ${REL_WEBSITE_DIR} not found (git submodule update --init itom-project.github.io)")
    endif()
    # check the inputs before anything of the website is changed
    set(_userdoc_html "${REL_BINARY_DIR}/itom/docs/userDoc/build/html")
    set(_doxygen_html "${REL_BINARY_DIR}/itom/docs/doxygen/html")
    foreach(_dir "${_userdoc_html}" "${_doxygen_html}")
        if(NOT EXISTS "${_dir}/index.html")
            rel_fail("${_dir}/index.html not found, run the step docs first")
        endif()
    endforeach()
    # plugin documentation and main pages (scripts of mainsite_hidden, inside qitom)
    rel_qitom_task(website)
    # documentation of this version
    rel_replace_folder("${_userdoc_html}" "${REL_WEBSITE_DIR}/latest/docs")
    rel_replace_folder("${_doxygen_html}" "${REL_WEBSITE_DIR}/latest/doxygen")
    rel_done(website)
endif()

# ---------------------------------------------------------------------------------------
# export: archive of the externals (target external_export)
# ---------------------------------------------------------------------------------------
rel_step(export _run)
if(_run)
    rel_run("export the externals"
        COMMAND "${REL_CMAKE}" --build "${REL_BINARY_DIR}" --config ${REL_CONFIG}
            --target external_export)
    rel_git_tag("${REL_SOURCE_DIR}/external" _external_tag)
    rel_cache_value(EXTERNAL_INSTALL_ROOT _install_root)
    file(GLOB _archives "${_install_root}/itom-3rdParty-${_external_tag}-*.tar.xz")
    list(LENGTH _archives _count)
    if(NOT _count EQUAL 1)
        rel_fail("expected one archive ${_install_root}/itom-3rdParty-${_external_tag}-*.tar.xz, found: ${_archives}")
    endif()
    file(WRITE "${REL_ARCHIVE_LIST}" "${_archives};${_archives}.sha256")
    message(STATUS "[release] 3rd party archive: ${_archives}")
    rel_done(export)
endif()

# ---------------------------------------------------------------------------------------
# github: setup -> release <itom tag> of REL_GITHUB_REPO,
#         3rd party archive -> release <external tag> of REL_EXTERNAL_GITHUB_REPO
# ---------------------------------------------------------------------------------------
rel_step(github _run)
if(_run)
    if(NOT REL_GITHUB)
        message(STATUS "[release] ITOM_RELEASE_GITHUB is OFF, nothing is uploaded")
    else()
        if(NOT REL_GH OR NOT EXISTS "${REL_GH}")
            rel_fail("GitHub CLI (gh) not found, set ITOM_RELEASE_GH")
        endif()
        foreach(_list "${REL_SETUP_LIST}" "${REL_ARCHIVE_LIST}")
            if(NOT EXISTS "${_list}")
                rel_fail("${_list} not found, run the steps package and export first")
            endif()
        endforeach()
        file(READ "${REL_SETUP_LIST}" _setup_files)
        file(READ "${REL_ARCHIVE_LIST}" _archive_files)
        rel_git_tag("${REL_SOURCE_DIR}/itom" _itom_tag)
        rel_git_tag("${REL_SOURCE_DIR}/external" _external_tag)
        rel_github_upload("${REL_GITHUB_REPO}" "${_itom_tag}" ${_setup_files})
        rel_github_upload("${REL_EXTERNAL_GITHUB_REPO}" "${_external_tag}" ${_archive_files})
    endif()
    rel_done(github)
endif()

string(TIMESTAMP _now "%Y-%m-%d %H:%M:%S")
file(APPEND "${REL_SUMMARY}" "=== release finished ${_now}\n")
message(STATUS "")
message(STATUS "ITOM_SETUP_RELEASE finished, summary: ${REL_SUMMARY}")
message(STATUS "The website (itom-project.github.io) is only updated locally: check, commit and push it yourself.")
