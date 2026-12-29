# Installation and packaging (CPack) of itom, included at the end of the top level
# CMakeLists.txt of itomProject.
#
# The install step does not use install() rules of the single targets. It copies the
# finished itom application folder ITOM_APP_DIR (<build>/itom) together with the folders of
# the plugins and designer plugins ITOM_PACKAGE_PLUGIN_DIRS (<build>/plugins/install, ..., see
# cmake/ItomPluginBuildDirs.cmake; macOS: contained in ITOM_APP_DIR) and adds everything that itom needs at
# runtime (see cmake/itom_install.cmake.in):
#
#   Windows: Qt runtime (windeployqt), Qt tools, third party DLLs (resolved with
#            file(GET_RUNTIME_DEPENDENCIES)), the Python of the build (without its
#            site-packages), the MSVC runtime and the Python wheels in PythonRequirements.
#            Package: NSIS setup (.exe), optionally ZIP.
#   Linux:   relocatable folder /opt/itom; Qt, Python, OpenCV ... come from the
#            distribution (dependencies of the .deb package via dpkg-shlibdeps).
#            Package: DEB.
#   macOS:   itom.app with the Qt frameworks (macdeployqt). Package: DragNDrop (.dmg).
#
# Usage (Release build of itom, plugins and designer plugins):
#   cmake --build <build> --config Release
#   cpack --config <build>/CPackConfig.cmake -C Release       (or: build target PACKAGE)
#   cmake --install <build> --config Release --prefix <dir>    (installation without package)

option(ITOM_PACKAGING "Add the install rules and the CPack configuration of itom." ON)
if(NOT ITOM_PACKAGING)
    return()
endif()

if(NOT ITOM_APP_DIR)
    message(STATUS "itom packaging: ITOM_APP_DIR is not set (itom core not configured), no install rules.")
    return()
endif()

set(ITOM_PACKAGING_DIR "${CMAKE_CURRENT_LIST_DIR}")

# ---------------------------------------------------------------------------------------
# version and general package information
# ---------------------------------------------------------------------------------------
# version of itom (from the git tags of the itom repository), else of itomProject
set(ITOM_PACKAGE_VERSION "")
if(BUILD_ITOM_CORE AND EXISTS "${CMAKE_SOURCE_DIR}/itom/CMakeLists.txt")
    get_directory_property(ITOM_PACKAGE_VERSION DIRECTORY "${CMAKE_SOURCE_DIR}/itom"
        DEFINITION itom_VERSION)
endif()
if(NOT ITOM_PACKAGE_VERSION)
    set(ITOM_PACKAGE_VERSION "${itomproject_VERSION}")
endif()
if(NOT ITOM_PACKAGE_VERSION)
    set(ITOM_PACKAGE_VERSION "0.0.0")
endif()
# full version of the git tag with its identifiers (tag v5.0.0-dev: 5.0.0-dev), used for
# the package file name and the displayed names. CPACK_PACKAGE_VERSION stays numeric.
set(ITOM_PACKAGE_VERSION_FULL "${ITOM_PACKAGE_VERSION}")
if(BUILD_ITOM_CORE AND EXISTS "${CMAKE_SOURCE_DIR}/itom/CMakeLists.txt")
    get_directory_property(_identifiers DIRECTORY "${CMAKE_SOURCE_DIR}/itom"
        DEFINITION itom_VERSION_IDENTIFIERS)
    if(_identifiers)
        set(ITOM_PACKAGE_VERSION_FULL "${ITOM_PACKAGE_VERSION}-${_identifiers}")
    endif()
endif()

set(CPACK_PACKAGE_NAME "itom")
set(CPACK_PACKAGE_VENDOR "Institut fuer Technische Optik (ITO), University of Stuttgart")
set(CPACK_PACKAGE_CONTACT "itom team <itom@ito.uni-stuttgart.de>")
set(CPACK_PACKAGE_HOMEPAGE_URL "https://itom-project.github.io/")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY
    "itom - open source software for measurement, automation and evaluation")
set(CPACK_PACKAGE_DESCRIPTION
    "itom is a software for laboratory automation, measurement and data evaluation. It combines a Python scripting environment with plugins for cameras, actuators and algorithms and with interactive plots.")
set(CPACK_PACKAGE_VERSION "${ITOM_PACKAGE_VERSION}")
set(CPACK_RESOURCE_FILE_LICENSE "${CMAKE_SOURCE_DIR}/itom/COPYING.txt")
set(CPACK_PACKAGE_CHECKSUM SHA256)
set(CPACK_SOURCE_GENERATOR "")
set(CPACK_PACKAGE_DIRECTORY "${CMAKE_BINARY_DIR}/packages")
set(CPACK_VERBATIM_VARIABLES ON)

# components: the application (always installed) and the SDK for own plugins (optional)
set(CPACK_COMPONENTS_ALL itom sdk)
set(CPACK_COMPONENT_ITOM_DISPLAY_NAME "itom")
set(CPACK_COMPONENT_ITOM_DESCRIPTION "itom with plugins, designer plugins and the Python packages")
set(CPACK_COMPONENT_ITOM_REQUIRED ON)
set(CPACK_COMPONENT_SDK_DISPLAY_NAME "SDK")
set(CPACK_COMPONENT_SDK_DESCRIPTION "Header files and libraries for the development of own plugins")

if(WIN32)
    set(ITOM_PACKAGE_PLATFORM "windows")
    set(_platform "win64")
elseif(APPLE)
    set(ITOM_PACKAGE_PLATFORM "macos")
    set(_platform "macos-${CMAKE_SYSTEM_PROCESSOR}")
else()
    set(ITOM_PACKAGE_PLATFORM "linux")
    set(_platform "linux-${CMAKE_SYSTEM_PROCESSOR}")
endif()
set(CPACK_PACKAGE_FILE_NAME "itom-${ITOM_PACKAGE_VERSION_FULL}-${_platform}")

# ---------------------------------------------------------------------------------------
# folders with third party runtime libraries (Windows: DLL folders) that are bundled
# ---------------------------------------------------------------------------------------
set(ITOM_PACKAGE_LIBRARY_DIRS "" CACHE STRING
    "Additional folders (;-separated) with runtime libraries that are bundled with itom.")

set(_lib_dirs ${ITOM_PACKAGE_LIBRARY_DIRS})
if(EXTERNAL_INSTALL_PREFIX AND EXISTS "${EXTERNAL_INSTALL_PREFIX}")
    # the externals of itomProject/3rdParty, same folders as in itom_external_env.bat/.sh
    if(WIN32)
        file(GLOB _libs
            "${EXTERNAL_INSTALL_PREFIX}/*/bin/*.dll"
            "${EXTERNAL_INSTALL_PREFIX}/*/lib/*.dll"
            "${EXTERNAL_INSTALL_PREFIX}/*/x64/*/bin/*.dll"
            "${EXTERNAL_INSTALL_PREFIX}/*/bin/*/*.dll")
    elseif(APPLE)
        file(GLOB _libs "${EXTERNAL_INSTALL_PREFIX}/*/lib/*.dylib")
    else()
        file(GLOB _libs
            "${EXTERNAL_INSTALL_PREFIX}/*/lib/*.so*"
            "${EXTERNAL_INSTALL_PREFIX}/*/lib64/*.so*"
            "${EXTERNAL_INSTALL_PREFIX}/*/lib/*-linux-*/*.so*")
    endif()
    foreach(_lib IN LISTS _libs)
        get_filename_component(_dir "${_lib}" DIRECTORY)
        if(NOT _dir MATCHES "/vcpkg-[^/]*/")
            list(APPEND _lib_dirs "${_dir}")
        endif()
    endforeach()
endif()

# Qt
if(Qt6_DIR)
    get_filename_component(ITOM_PACKAGE_QT_PREFIX "${Qt6_DIR}/../../.." ABSOLUTE)
    if(WIN32)
        list(APPEND _lib_dirs "${ITOM_PACKAGE_QT_PREFIX}/bin")
    endif()
endif()
# OpenCV (Windows: <OpenCV_DIR>/x64/vcNN/lib -> ../bin)
if(WIN32 AND OpenCV_DIR)
    file(GLOB _cv_bins "${OpenCV_DIR}/bin" "${OpenCV_DIR}/../bin" "${OpenCV_DIR}/x64/*/bin")
    list(APPEND _lib_dirs ${_cv_bins})
endif()
# macOS with Homebrew: the libraries (e.g. OpenCV) are referenced as @rpath/...;
# macdeployqt needs their folder as -libpath to resolve and bundle them
if(APPLE)
    find_program(ITOM_PACKAGE_BREW brew)
    mark_as_advanced(ITOM_PACKAGE_BREW)
    if(ITOM_PACKAGE_BREW)
        execute_process(COMMAND "${ITOM_PACKAGE_BREW}" --prefix
            OUTPUT_VARIABLE _brew_prefix OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
        if(IS_DIRECTORY "${_brew_prefix}/lib")
            list(APPEND _lib_dirs "${_brew_prefix}/lib")
        endif()
    endif()
endif()
if(_lib_dirs)
    list(REMOVE_DUPLICATES _lib_dirs)
endif()
set(ITOM_PACKAGE_SEARCH_DIRS "${_lib_dirs}")

# ---------------------------------------------------------------------------------------
# tools used at install time
# ---------------------------------------------------------------------------------------
set(ITOM_PACKAGE_DEPLOYQT "")
set(ITOM_PACKAGE_DEPENDENCY_TOOL "")
set(ITOM_PACKAGE_DEPENDENCY_COMMAND "")
if(WIN32)
    find_program(ITOM_WINDEPLOYQT windeployqt HINTS "${ITOM_PACKAGE_QT_PREFIX}/bin" NO_DEFAULT_PATH)
    set(ITOM_PACKAGE_DEPLOYQT "${ITOM_WINDEPLOYQT}")
    # dumpbin is next to the linker of MSVC
    get_filename_component(_linker_dir "${CMAKE_LINKER}" DIRECTORY)
    find_program(ITOM_DUMPBIN dumpbin HINTS "${_linker_dir}")
    set(ITOM_PACKAGE_DEPENDENCY_TOOL "dumpbin")
    set(ITOM_PACKAGE_DEPENDENCY_COMMAND "${ITOM_DUMPBIN}")
elseif(APPLE)
    find_program(ITOM_MACDEPLOYQT macdeployqt HINTS "${ITOM_PACKAGE_QT_PREFIX}/bin")
    set(ITOM_PACKAGE_DEPLOYQT "${ITOM_MACDEPLOYQT}")
endif()

# Python (Windows: the Python of the build is shipped in the subfolder python3)
set(ITOM_PACKAGE_PYTHON_DIR "")
if(WIN32 AND Python_EXECUTABLE)
    get_filename_component(ITOM_PACKAGE_PYTHON_DIR "${Python_EXECUTABLE}" DIRECTORY)
endif()

# Python wheels that are installed offline by the Windows setup
set(ITOM_PACKAGE_PYTHON_WHEELS_DIR "${ITOM_PACKAGING_DIR}/PythonRequirements" CACHE PATH
    "Folder with requirementsMandatory.txt and the Python wheels for the Windows setup.")

# Linux with the externals of itomProject/3rdParty (Qt and Python are not the ones of the
# distribution): Qt (plugins, QtWebEngine) and Python (standard library and the packages
# of requirementsMandatory.txt) are shipped with itom. Qt is found by qt.conf, Python
# in the subfolder python3 (see PythonEngine::pythonSetup).
#
# macOS: the Python of the externals is shipped in itom.app/Contents/MacOS/python3 (same
# layout as on Linux); a system or Homebrew Python is not bundled.
set(ITOM_PACKAGE_BUNDLE_QT OFF)
set(ITOM_PACKAGE_PYTHON_PACKAGES "")
if(NOT WIN32)
    if(NOT APPLE AND ITOM_PACKAGE_QT_PREFIX AND NOT ITOM_PACKAGE_QT_PREFIX MATCHES "^/usr(/|$)")
        set(ITOM_PACKAGE_BUNDLE_QT ON)
    endif()
    if(Python_EXECUTABLE AND NOT Python_EXECUTABLE MATCHES "^/usr/"
        AND NOT Python_EXECUTABLE MATCHES "^/(opt/homebrew|usr/local)/"
        AND NOT Python_EXECUTABLE MATCHES "\\.framework/")
        get_filename_component(_py_bin "${Python_EXECUTABLE}" DIRECTORY)
        get_filename_component(ITOM_PACKAGE_PYTHON_DIR "${_py_bin}" DIRECTORY)
        if(EXISTS "${ITOM_PACKAGE_PYTHON_WHEELS_DIR}/requirementsMandatory.txt")
            file(STRINGS "${ITOM_PACKAGE_PYTHON_WHEELS_DIR}/requirementsMandatory.txt" _reqs)
            foreach(_req IN LISTS _reqs)
                if(_req MATCHES "^[ \t]*([A-Za-z0-9][A-Za-z0-9._-]*)")
                    list(APPEND ITOM_PACKAGE_PYTHON_PACKAGES "${CMAKE_MATCH_1}")
                endif()
            endforeach()
        endif()
    endif()
endif()

# ---------------------------------------------------------------------------------------
# install rules
# ---------------------------------------------------------------------------------------
if(WIN32)
    # MSVC runtime next to qitom.exe (no system wide VC++ redistributable required).
    # Installed before the install script, such that its dependency scan finds it.
    set(CMAKE_INSTALL_SYSTEM_RUNTIME_DESTINATION ".")
    set(CMAKE_INSTALL_SYSTEM_RUNTIME_COMPONENT itom)
    set(CMAKE_INSTALL_UCRT_LIBRARIES OFF)
    include(InstallRequiredSystemLibraries)
endif()

configure_file("${ITOM_PACKAGING_DIR}/cmake/itom_install.cmake.in"
    "${CMAKE_BINARY_DIR}/itom_install.cmake" @ONLY)
install(SCRIPT "${CMAKE_BINARY_DIR}/itom_install.cmake" COMPONENT itom)

# macOS: next to itom.app in the disk image, not inside the bundle. The sdk component is
# installed after the itom component (macdeployqt); inside the bundle, it would overwrite
# the deployed libraries (Contents/MacOS/SDK/lib/...) with the undeployed ones of the
# build, which still reference Homebrew (libomp loaded twice, OMP: Error #15).
if(EXISTS "${ITOM_APP_DIR}/SDK")
    install(DIRECTORY "${ITOM_APP_DIR}/SDK" DESTINATION "." COMPONENT sdk
        PATTERN "*.pdb" EXCLUDE PATTERN "__pycache__" EXCLUDE)
endif()

if(WIN32)
    if(EXISTS "${ITOM_PACKAGE_PYTHON_WHEELS_DIR}/requirementsMandatory.txt")
        install(DIRECTORY "${ITOM_PACKAGE_PYTHON_WHEELS_DIR}/" DESTINATION "pythonPackages"
            COMPONENT itom FILES_MATCHING PATTERN "*.whl" PATTERN "*.txt")
    else()
        message(WARNING "itom packaging: ${ITOM_PACKAGE_PYTHON_WHEELS_DIR}/requirementsMandatory.txt "
            "not found, the Windows setup installs no Python packages.")
    endif()
elseif(NOT APPLE)
    # launcher, desktop entry and icon (linked to /usr by the postinst script of the .deb)
    install(PROGRAMS "${ITOM_PACKAGING_DIR}/linux/itom.sh" DESTINATION "." COMPONENT itom)
    install(FILES "${ITOM_PACKAGING_DIR}/linux/itom.desktop" DESTINATION "share" COMPONENT itom)
    install(FILES "${CMAKE_SOURCE_DIR}/itom/Qitom/icons/itomicon/itomLogo.svg"
        DESTINATION "share" RENAME "itom.svg" COMPONENT itom)
endif()

# ---------------------------------------------------------------------------------------
# CPack generators
# ---------------------------------------------------------------------------------------
if(WIN32)
    set(CPACK_GENERATOR "NSIS")
    # installed names and folder: like in itom_setup.iss (tag v5.0.0-dev: itom (x64) 5.0.0dev)
    string(REPLACE "${ITOM_PACKAGE_VERSION}-" "${ITOM_PACKAGE_VERSION}"
        ITOM_PACKAGE_VERSION_INSTALLED "${ITOM_PACKAGE_VERSION_FULL}")
    set(CPACK_PACKAGE_INSTALL_DIRECTORY "itom (x64) ${ITOM_PACKAGE_VERSION_INSTALLED}")
    set(CPACK_PACKAGE_INSTALL_REGISTRY_KEY "itom (x64) ${ITOM_PACKAGE_VERSION_INSTALLED}")
    set(CPACK_NSIS_INSTALL_ROOT "$PROGRAMFILES64")
    set(CPACK_NSIS_DISPLAY_NAME "itom (x64) ${ITOM_PACKAGE_VERSION_INSTALLED}")
    set(CPACK_NSIS_PACKAGE_NAME "itom (x64) ${ITOM_PACKAGE_VERSION_INSTALLED}")
    # NSIS only reads the license as UTF-8 if it starts with a byte order mark: use a copy with it
    file(READ "${CPACK_RESOURCE_FILE_LICENSE}" _license)
    string(ASCII 239 187 191 _bom)
    set(CPACK_RESOURCE_FILE_LICENSE "${CMAKE_BINARY_DIR}/itom_license.txt")
    file(WRITE "${CPACK_RESOURCE_FILE_LICENSE}" "${_bom}${_license}")
    # same icon as qitom.exe (itomicon64.rc) and pictures with the current itom logo
    set(CPACK_NSIS_MUI_ICON "${CMAKE_SOURCE_DIR}/itom/Qitom/appicon/windows/itomicon4.ico")
    set(CPACK_NSIS_MUI_UNIICON "${CPACK_NSIS_MUI_ICON}")
    set(CPACK_NSIS_MUI_HEADERIMAGE "${ITOM_PACKAGING_DIR}/windows/setup_header.bmp")
    set(CPACK_NSIS_MUI_WELCOMEFINISHPAGE_BITMAP "${ITOM_PACKAGING_DIR}/windows/setup_welcome.bmp")
    set(CPACK_NSIS_MUI_UNWELCOMEFINISHPAGE_BITMAP "${CPACK_NSIS_MUI_WELCOMEFINISHPAGE_BITMAP}")
    set(CPACK_NSIS_INSTALLED_ICON_NAME "qitom.exe")
    set(CPACK_NSIS_URL_INFO_ABOUT "${CPACK_PACKAGE_HOMEPAGE_URL}")
    set(CPACK_NSIS_HELP_LINK "${CPACK_PACKAGE_HOMEPAGE_URL}")
    set(CPACK_NSIS_ENABLE_UNINSTALL_BEFORE_INSTALL ON)
    set(CPACK_NSIS_MANIFEST_DPI_AWARE ON)
    set(CPACK_NSIS_BRANDING_TEXT "itom ${ITOM_PACKAGE_VERSION_FULL}")
    set(CPACK_NSIS_EXECUTABLES_DIRECTORY ".")
    set(CPACK_PACKAGE_EXECUTABLES "qitom" "itom")
    set(CPACK_CREATE_DESKTOP_LINKS "qitom")
    set(CPACK_NSIS_MUI_FINISHPAGE_RUN "qitom.exe")
    # - itom writes its settings to <installation>/itomSettings: allow all users to modify
    #   the installation folder (S-1-5-32-545: Users)
    # - install the mandatory Python packages offline from the bundled wheels
    set(CPACK_NSIS_EXTRA_INSTALL_COMMANDS [=[
  DetailPrint "Allowing all users to modify the itom folder (itomSettings)..."
  nsExec::ExecToLog 'icacls "$INSTDIR" /grant *S-1-5-32-545:(OI)(CI)M /T /C /Q'
  IfFileExists "$INSTDIR\pythonPackages\requirementsMandatory.txt" 0 itom_no_python_packages
    DetailPrint "Installing the Python packages..."
    nsExec::ExecToLog '"$INSTDIR\python3\python.exe" -m pip install --disable-pip-version-check --no-warn-script-location --no-index --find-links "$INSTDIR\pythonPackages" -r "$INSTDIR\pythonPackages\requirementsMandatory.txt"'
    Pop $0
    StrCmp $0 "0" +2
      MessageBox MB_OK|MB_ICONEXCLAMATION "The installation of the Python packages failed (pip exit code $0)." /SD IDOK
  itom_no_python_packages:
]=])
    # files that are not part of the package, but created by pip or at runtime
    set(CPACK_NSIS_EXTRA_UNINSTALL_COMMANDS [=[
  RMDir /r "$INSTDIR\python3"
  RMDir /r "$INSTDIR\pythonPackages"
  RMDir /r "$INSTDIR\help"
  RMDir /r "$INSTDIR\__pycache__"
  RMDir /r "$INSTDIR\itom-packages\__pycache__"
  Delete "$INSTDIR\itomSettings\itom.ini"
]=])
    # the CPack template only removes the key of this version: also remove the vendor key above
    # it, but only if it is empty (no other installed version uses it)
    set(CPACK_NSIS_DELETE_ICONS_EXTRA
        "  DeleteRegKey /ifempty SHCTX \"Software\\${CPACK_PACKAGE_VENDOR}\"")
elseif(APPLE)
    set(CPACK_GENERATOR "DragNDrop")
    set(CPACK_DMG_VOLUME_NAME "itom ${ITOM_PACKAGE_VERSION_FULL}")
    set(CPACK_PACKAGE_ICON "${CMAKE_SOURCE_DIR}/itom/Qitom/appicon/osx/itomicon.icns")
    set(CPACK_DMG_FORMAT "UDBZ")
else()
    set(CPACK_GENERATOR "DEB")
    set(CPACK_PACKAGING_INSTALL_PREFIX "/opt/itom")
    set(CPACK_DEBIAN_FILE_NAME DEB-DEFAULT)
    set(CPACK_DEBIAN_PACKAGE_SECTION "science")
    set(CPACK_DEBIAN_PACKAGE_MAINTAINER "${CPACK_PACKAGE_CONTACT}")
    # shared library dependencies (Qt, OpenCV, Python, ...) are determined by dpkg-shlibdeps
    set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS ON)
    # itom's own libraries (relative to the staging folder, where dpkg-shlibdeps runs)
    set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS_PRIVATE_DIRS
        "opt/itom;opt/itom/lib;opt/itom/designer;opt/itom/python3/lib")
    if(ITOM_PACKAGE_PYTHON_DIR)
        # Python is shipped in opt/itom/python3
        set(CPACK_DEBIAN_PACKAGE_DEPENDS "")
    else()
        set(CPACK_DEBIAN_PACKAGE_DEPENDS "python3, python3-numpy")
    endif()
    if(ITOM_PACKAGE_BUNDLE_QT)
        set(CPACK_DEBIAN_PACKAGE_RECOMMENDS "")
    else()
        set(CPACK_DEBIAN_PACKAGE_RECOMMENDS
            "python3-pip, python3-jedi, python3-flake8, black, qt6-tools-dev-tools, designer-qt6")
    endif()
    set(CPACK_DEBIAN_PACKAGE_CONTROL_EXTRA
        "${ITOM_PACKAGING_DIR}/linux/postinst;${ITOM_PACKAGING_DIR}/linux/prerm")
    set(CPACK_DEBIAN_PACKAGE_CONTROL_STRICT_PERMISSION ON)
endif()

message(STATUS "itom packaging: ${CPACK_GENERATOR} package ${CPACK_PACKAGE_FILE_NAME} (target PACKAGE or cpack)")

# DEB and DragNDrop create one package with all components, NSIS shows them as options
include(CPack)
