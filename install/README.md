# Installation packages of itom

The installation packages are created with CMake/CPack. The configuration is in
`ItomPackaging.cmake` (included by the top level `CMakeLists.txt`), the install step in
`cmake/itom_install.cmake.in`.

| Platform | Package                 | Content                                                          |
| -------- | ----------------------- | ---------------------------------------------------------------- |
| Windows  | NSIS setup (`.exe`)     | itom, Qt runtime and tools, third party DLLs, Python of the build with the packages of `PythonRequirements`, MSVC runtime; optional component SDK |
| Ubuntu   | `.deb`                  | itom in `/opt/itom`, launcher `/usr/bin/itom`; Qt, OpenCV, Python, numpy are package dependencies |
| Raspberry Pi OS, Jetson | `.deb` (arm64)  | like Ubuntu                                                       |
| macOS    | `.dmg` with `itom.app`  | itom with the Qt frameworks (macdeployqt) and the Python of the externals with the packages of `PythonRequirements` (in `itom.app/Contents/MacOS/python3`) |

The install step does not use `install()` rules of the single targets: it copies the finished
itom folder of the build (`<build>/itom`, Release files only) together with the plugins and
designer plugins (`<build>/plugins/install`, `<build>/designerplugins/install`) into one folder and
adds the runtime dependencies.

## Create a package

Build itom, the plugins and the designer plugins in **Release**, then:

```shell
cd <build>
cpack -C Release                       # creates <build>/packages/itom-<version>-<platform>.*
                                       # <version>: version of the itom tag, e.g. 5.0.0-dev
cmake --install . --config Release --prefix <folder>   # installation without package
```

Requirements:

- Windows: [NSIS](https://nsis.sourceforge.io) 3.x (`winget install NSIS.NSIS`). The Python wheels
  must be downloaded to `PythonRequirements` before (see `requirementsMandatory.txt`).
- Ubuntu: `dpkg-dev` and `file` (dependencies of the package via `dpkg-shlibdeps`).
- macOS: `macdeployqt` of the Qt installation.

The GitHub workflow `.github/workflows/packages.yml` builds, installs and tests the packages for
Ubuntu, macOS, Raspberry Pi OS (Debian 13, arm64) and NVIDIA Jetson (Ubuntu 22.04, arm64). The
private plugins are not accessible from GitHub Actions and are not part of these packages.

The plugins that are built by default depend on the platform: the column of the plugin tables
(`cmake/plugins_options.cmake` of plugins, designerplugins and the private plugins) is detected
automatically (Windows, macOS, Linux, Raspbian, Jetson) and can be set with the CMake variable
`ITOM_PLUGIN_PLATFORM`, e.g. when building in a container.

## Complete release (Windows x64, `ITOM_SETUP_RELEASE`)

With the CMake option `ITOM_SETUP_RELEASE=ON` (file `release/ItomSetupRelease.cmake`) one
command builds and publishes a release. The option forces `EXTERNAL_EXPORT`,
`ENABLE_ITOM_EXTERNAL`, `BUILD_ITOM_EXTERNAL`, `BUILD_ITOM_CORE`, `BUILD_ITOM_DESIGNERPLUGINS`,
`BUILD_ITOM_PLUGINS`, `BUILD_UNITTEST` and `BUILD_UNITTEST_INTERNAL_ENABLE` to `ON` and
`EXTERNAL_DOWNLOAD_PREBUILT` to `OFF`, and writes the script `<build>/itom_setup_release.cmake`:

```shell
cmake -S <itomProject> -B <build> -DITOM_SETUP_RELEASE=ON
cmake -P <build>/itom_setup_release.cmake
```

The release is a script and not a target, because it builds and reconfigures the build folder
itself. It runs the following steps and stops at the first failing one
(`release/itom_setup_release_steps.cmake`):

| Step          | Content                                                                          |
| ------------- | -------------------------------------------------------------------------------- |
| `externals`   | build the externals, reconfigure until all of them are built                    |
| `build`       | build itom, the designer plugins and the plugins (Release)                       |
| `unittests`   | GoogleTest executables (`itom/itom_unittests/ci/run_unittests.py`)               |
| `pythontests` | Python tests `itom/python_unittests/run_suite.py`, inside qitom                  |
| `docs`        | doxygen and the user documentation (qthelp and html), inside qitom               |
| `package`     | setup `<build>/packages/itom-<version>-win64.exe` (+ `.sha256`)                  |
| `website`     | update the files of the submodule `itom-project.github.io`: plugin documentation, main pages, `latest/docs` and `latest/doxygen` (nothing is committed or pushed) |
| `export`      | archive of the externals `3rdParty/itom-3rdParty-<tag>-<platform>.tar.xz` (target `external_export`) |
| `github`      | upload the setup to the GitHub release `<itom tag>` of `ITOM_RELEASE_GITHUB_REPO` and the archive to the release `<external tag>` of `ITOM_RELEASE_EXTERNAL_GITHUB_REPO` (GitHub CLI `gh`, must be logged in) |

After fixing an error, the release continues at a step with
`cmake -DSTART_AT=<step> -P <build>/itom_setup_release.cmake`. The results of the steps are
listed in `<build>/itom_setup_release/summary.txt`; the output of the steps inside qitom is in
`<build>/itom_setup_release/<step>/log.txt`.

Steps inside qitom are started by `release/run_in_qitom.py`: it runs
`release/qitom_release_task.py` in qitom, which answers dialogs automatically and terminates
qitom at the end (timeout `ITOM_RELEASE_QITOM_TIMEOUT`).

Further CMake variables: `ITOM_RELEASE_DOXYGEN`, `ITOM_RELEASE_GH`,
`ITOM_RELEASE_UNITTEST_KNOWN_FAILURES` (file of known failures of the unit tests),
`ITOM_RELEASE_GITHUB` (`OFF`: no upload), `ITOM_RELEASE_GITHUB_DRAFT` (default `ON`: new
releases are drafts and must be published by hand; the prebuilt externals can only be
downloaded, see `EXTERNAL_PREBUILT_URL`, after the release of the externals is published).
A tag with `-` (e.g. `v5.0.0-dev`) creates a pre-release. The tags must already exist on GitHub.

Still manual: the new version in `mainsite_hidden/source/documentation.rst` and the folder
`vM-M-P` of the website, and the commit and push of the website.

## Test

`tests/package_smoke_test.py` checks an installed itom (Python, numpy, plugins, camera, plots):

```shell
qitom run=install/tests/package_smoke_test.py
```

With the environment variable `ITOM_SMOKE_TEST_EXIT=1`, itom exits after the test with exit code
0 (passed) or 1.

## Silent installation (Windows)

```shell
itom-<version>-win64.exe /S [/D=C:\path\to\itom]      # /D must be the last argument
"<installation>\Uninstall.exe" /S
```
