# - itomproject software -
# URL: http://www.uni-stuttgart.de/ito
# Copyright (C) 2022, Institut fuer Technische Optik (ITO),
# Universitaet Stuttgart, Germany
#
# itomproject is free software; you can redistribute it and/or modify it
# under the terms of the GNU Library General Public Licence as published by
# the Free Software Foundation; either version 2 of the Licence, or (at
# your option) any later version.
#
# itomproject is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU Library
# General Public Licence for more details.
#
# You should have received a copy of the GNU Library General Public License
# along with multipoint. If not, see <http://www.gnu.org/licenses/>.


cmake_minimum_required(VERSION 3.12...3.29)

message(
    STATUS "------------------- PROJECT ItomProject ---------------------")

# Retrieve Version Number and Identifier from GIT-TAG
include(itom/cmake/VersionFromGit.cmake)
version_from_git(
  LOG       ON
  TIMESTAMP "%Y%m%d%H%M%S"
)

# define cmake project and version number
project(itomproject VERSION ${GIT_VERSION})

message(
    STATUS "------------------- Version = ${itomproject_VERSION} -----------------------\n")
# Every itom release is built with exactly one Qt version; this release uses Qt6
# (C++17). BUILD_QTVERSION is no user option, but a fixed variable evaluated by the
# CMake scripts of itom, plugins and designer plugins. A value from an older CMake
# cache is removed.
unset(BUILD_QTVERSION CACHE)
set(BUILD_QTVERSION "Qt6")
set(CMAKE_CXX_STANDARD 17)

set(CMAKE_CXX_STANDARD_REQUIRED ON)

message(STATUS "CMAKE_CXX_STANDARD: ${CMAKE_CXX_STANDARD}")

# Enable solution folders in the Visual Studio generator and move the
# Qt AUTOMOC/AUTOUIC/AUTORCC helper targets (<Target>_autogen and
# <Target>_autogen_timestamp_deps) into a dedicated folder so they no longer
# clutter the top level of the solution.
# These global properties are supported across CMake 3.12 up to 4.x.
set_property(GLOBAL PROPERTY USE_FOLDERS ON)
set_property(GLOBAL PROPERTY AUTOGEN_TARGETS_FOLDER "autogen")
set_property(GLOBAL PROPERTY PREDEFINED_TARGETS_FOLDER "CMakePredefinedTargets")

option(ENABLE_ITOM_EXTERNAL "Enable the the itom external dependencies." ON)
option(BUILD_ITOM_EXTERNAL "Build with the itom external dependencies." ON)

# ITOM_SETUP_RELEASE (Windows x64): complete release with the script
# <build>/itom_setup_release.cmake, forces the options of a release (see the file)
include(install/release/ItomSetupRelease.cmake)


list(APPEND CMAKE_MODULE_PATH
    "${CMAKE_CURRENT_LIST_DIR}/cmake"
    "${CMAKE_CURRENT_LIST_DIR}/external"
    "${CMAKE_CURRENT_LIST_DIR}/external/cmake"
    "${CMAKE_CURRENT_LIST_DIR}/external/cmake/modules"
    "${CMAKE_SOURCE_DIR}/cmake/modules/")

if(ENABLE_ITOM_EXTERNAL)
    if(BUILD_ITOM_EXTERNAL)
        # The generated projects of the externals are placed in
        # <build>/external/projects instead of the top level build directory.
        # (In Visual Studio, ExternalProject places them in the solution folder
        # ExternalProjectTargets/<name> itself.)
        add_subdirectory(external ${CMAKE_BINARY_DIR}/external/projects)
    endif(BUILD_ITOM_EXTERNAL)

    # Find the externals (built by the superbuild or downloaded) only in their install
    # directories itomProject/3rdParty/<platform>/<name>-<version> (see
    # EXTERNAL_INSTALL_ROOT, EXTERNAL_FIND_ONLY_INSTALLED). This scope is inherited by
    # itom, plugins and designer plugins; external_check_installed_usage() at the end of
    # this file verifies the result.
    include(external_use_installed)

    if(BUILD_ITOM_EXTERNAL)
        if(EXTERNAL_QT_FOUND)
            # Qt was found inside the external subdirectory; find it in this scope as
            # well (sets Qt6_VERSION_*, required by qt_standard_project_setup()).
            find_package(Qt6 COMPONENTS Core REQUIRED)
            qt_standard_project_setup()
        endif()
        itom_setup_release_externals_state("${EXTERNAL_FLAG_BUILD_COMPLETE}")
        if(NOT EXTERNAL_FLAG_BUILD_COMPLETE)
            return()
        endif(NOT EXTERNAL_FLAG_BUILD_COMPLETE)
    else(BUILD_ITOM_EXTERNAL)
        include(external_components)
        include(external_find_packages)
    endif(BUILD_ITOM_EXTERNAL)
endif(ENABLE_ITOM_EXTERNAL)

# On Windows, qt_standard_project_setup() lets all targets write their dll, pdb and ilk
# files directly to the top level build directory. itom does not need this, since every
# target copies its library to the itom folder. Therefore every target keeps these files in
# its own binary directory. A value given by the user (-D...) is not changed.
if("${CMAKE_RUNTIME_OUTPUT_DIRECTORY}" STREQUAL "${CMAKE_CURRENT_BINARY_DIR}")
    unset(CMAKE_RUNTIME_OUTPUT_DIRECTORY)
endif()

include(cmake/ItomPluginBuildDirs.cmake)

option(BUILD_ITOM_CORE "Build the itom core library and executables." ON)
if(BUILD_ITOM_CORE )
    set(CMAKE_FOLDER "itom")
    add_subdirectory(itom)
endif(BUILD_ITOM_CORE )

option(BUILD_ITOM_DESIGNERPLUGINS "Build the itom Designerplugins." ON)
if(BUILD_ITOM_DESIGNERPLUGINS )
    set(CMAKE_FOLDER "designerPlugins")
    itom_begin_plugin_build_dir(designerplugins)
    add_subdirectory(designerplugins)
    itom_end_plugin_build_dir()
endif(BUILD_ITOM_DESIGNERPLUGINS)

option(BUILD_ITOM_PLUGINS "Build the itom plugins." ON)
if(BUILD_ITOM_PLUGINS )
    set(CMAKE_FOLDER "plugins")
    itom_begin_plugin_build_dir(plugins)
    add_subdirectory(plugins)
    itom_end_plugin_build_dir()
endif(BUILD_ITOM_PLUGINS)

option(BUILD_ITOM_PRIVATEPLUGINS "Build the itom private plugins." OFF)
if(BUILD_ITOM_PRIVATEPLUGINS )
    set(CMAKE_FOLDER "ITOM_PrivatePlugins")
    add_subdirectory(ITOM_PrivatePlugins)
    # own install folder (see ITOM_PrivatePlugins/CMakeLists.txt), not part of the packages
    if(ITOM_PRIVATEPLUGINS_INSTALL_DIR AND NOT APPLE)
        list(APPEND ITOM_PLUGIN_BUILD_DIRS "${ITOM_PRIVATEPLUGINS_INSTALL_DIR}")
    endif()
endif(BUILD_ITOM_PRIVATEPLUGINS)

option(BUILD_ITOM_PRIVATERELEASE "Include the private release data (submodule ITOM_PrivateRelease)." OFF)
if(BUILD_ITOM_PRIVATERELEASE)
    if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/ITOM_PrivateRelease/CMakeLists.txt")
        message(FATAL_ERROR "BUILD_ITOM_PRIVATERELEASE is ON, but the submodule ITOM_PrivateRelease "
            "is missing. Run: git submodule update --init ITOM_PrivateRelease")
    endif()
    set(CMAKE_FOLDER "ITOM_PrivateRelease")
    add_subdirectory(ITOM_PrivateRelease)
endif(BUILD_ITOM_PRIVATERELEASE)

option(BUILD_ITOM_ARCHIVE "Build the archived itom plugins, which are no longer supported (select them with PLUGIN_<name>)." OFF)
if(BUILD_ITOM_ARCHIVE)
    set(CMAKE_FOLDER "archive")
    itom_begin_plugin_build_dir(archive)
    add_subdirectory(archive)
    itom_end_plugin_build_dir()
endif(BUILD_ITOM_ARCHIVE)

itom_write_plugin_build_dirs()

# ---------------------------------------------------------------------------
# Move the Qt AUTOMOC/AUTOUIC/AUTORCC helper targets (<Target>_autogen and
# <Target>_autogen_timestamp_deps) into a dedicated solution folder.
#
# The CMAKE_AUTOGEN_TARGETS_FOLDER variable alone is not reliable here
# (especially for the newer *_autogen_timestamp_deps targets and when targets
# are created in sub directories), therefore we walk over every target that has
# been defined and assign its FOLDER property explicitly. This must run AFTER
# all add_subdirectory() calls so that all targets already exist.
# ---------------------------------------------------------------------------
function(itom_group_autogen_targets dir)
    get_property(subdirs DIRECTORY "${dir}" PROPERTY SUBDIRECTORIES)
    foreach(subdir IN LISTS subdirs)
        itom_group_autogen_targets("${subdir}")
    endforeach()

    get_property(targets DIRECTORY "${dir}" PROPERTY BUILDSYSTEM_TARGETS)
    foreach(target IN LISTS targets)
        if(target MATCHES "_autogen(_timestamp_deps)?$")
            set_target_properties(${target} PROPERTIES FOLDER "autogen")
        endif()
    endforeach()
endfunction()

itom_group_autogen_targets("${CMAKE_CURRENT_SOURCE_DIR}")

# All packages of the externals must come from their install directories.
if(ENABLE_ITOM_EXTERNAL)
    external_check_installed_usage()
endif()

# install rules and installation packages (CPack): NSIS setup, .deb, .dmg
include(install/ItomPackaging.cmake)
