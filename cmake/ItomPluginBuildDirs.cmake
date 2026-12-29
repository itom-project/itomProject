# Output folders of the plugins, designer plugins, ... of this build
#
# The post build steps of itom, the plugins and the designer plugins copy their files to
# ITOM_APP_DIR (cache variable, <build>/itom). Plugins and designer plugins are not copied
# to the itom folder, but to <build>/<name>/install (sub-folders plugins, designer, lib).
# itom reads these folders from the file pluginSearchPaths.txt next to qitom and loads the
# plugins from there. The installation packages contain all files in one itom folder (see
# install/).
#
# macOS: the plugins must be located in the bundle itom.app, they are still copied to the
# itom folder.

set(ITOM_PLUGIN_BUILD_DIRS "")     # all folders, loaded by the itom of this build
set(ITOM_PACKAGE_PLUGIN_DIRS "")   # folders, that are part of the installation packages

# Redirects ITOM_APP_DIR in the current scope to <build>/<name>/install. Call
# itom_end_plugin_build_dir() after the related add_subdirectory().
macro(itom_begin_plugin_build_dir name)
    if(NOT APPLE)
        # hides the cache variable of the same name
        set(ITOM_APP_DIR "${CMAKE_BINARY_DIR}/${name}/install")
        list(APPEND ITOM_PLUGIN_BUILD_DIRS "${ITOM_APP_DIR}")
        list(APPEND ITOM_PACKAGE_PLUGIN_DIRS "${ITOM_APP_DIR}")
    endif()
endmacro()

macro(itom_end_plugin_build_dir)
    if(NOT APPLE)
        unset(ITOM_APP_DIR)
    endif()
endmacro()

# Previous builds copied the libraries to the itom folder, which is searched first by itom.
# Remove these outdated libraries of all targets in the given source directory.
function(itom_remove_outdated_plugins dir)
    get_property(_subdirs DIRECTORY "${dir}" PROPERTY SUBDIRECTORIES)
    foreach(_subdir IN LISTS _subdirs)
        itom_remove_outdated_plugins("${_subdir}")
    endforeach()

    get_property(_targets DIRECTORY "${dir}" PROPERTY BUILDSYSTEM_TARGETS)
    foreach(_target IN LISTS _targets)
        get_target_property(_type ${_target} TYPE)
        if(NOT _type MATCHES "^(SHARED|MODULE)_LIBRARY$")
            continue()
        endif()
        set(_files "")
        foreach(_folder "plugins/${_target}" "designer")
            foreach(_name "${_target}" "${_target}${CMAKE_DEBUG_POSTFIX}")
                foreach(_file "${_name}.dll" "${_name}.lib" "lib${_name}.so")
                    if(EXISTS "${ITOM_APP_DIR}/${_folder}/${_file}")
                        list(APPEND _files "${ITOM_APP_DIR}/${_folder}/${_file}")
                    endif()
                endforeach()
            endforeach()
        endforeach()
        foreach(_file IN LISTS _files)
            message(STATUS "remove outdated library of a previous build: ${_file}")
            file(REMOVE "${_file}")
            if(EXISTS "${_file}")
                message(WARNING "${_file} could not be removed. Is itom still running?")
            endif()
        endforeach()
    endforeach()
endfunction()

# Writes the list of all folders for the itom of this build.
function(itom_write_plugin_build_dirs)
    if(NOT ITOM_APP_DIR OR APPLE)
        return()
    endif()
    # itom expects its own folders, even if they contain no plugins
    file(MAKE_DIRECTORY "${ITOM_APP_DIR}/plugins" "${ITOM_APP_DIR}/designer" "${ITOM_APP_DIR}/lib")
    foreach(_dir plugins designerplugins archive)
        if("${CMAKE_BINARY_DIR}/${_dir}/install" IN_LIST ITOM_PLUGIN_BUILD_DIRS)
            itom_remove_outdated_plugins("${CMAKE_SOURCE_DIR}/${_dir}")
        endif()
    endforeach()
    string(REPLACE ";" "\n" _content "${ITOM_PLUGIN_BUILD_DIRS}")
    file(WRITE "${ITOM_APP_DIR}/pluginSearchPaths.txt" "${_content}\n")
    message(STATUS "itom loads the plugins of this build from: ${ITOM_PLUGIN_BUILD_DIRS}")
endfunction()
