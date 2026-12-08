# Installation packages of itom

The installation packages are created with CMake/CPack. The configuration is in
`ItomPackaging.cmake` (included by the top level `CMakeLists.txt`), the install step in
`cmake/itom_install.cmake.in`.

| Platform | Package                 | Content                                                          |
| -------- | ----------------------- | ---------------------------------------------------------------- |
| Windows  | NSIS setup (`.exe`)     | itom, Qt runtime and tools, third party DLLs, Python of the build with the packages of `PythonRequirements`, MSVC runtime; optional component SDK |
| Ubuntu   | `.deb`                  | itom in `/opt/itom`, launcher `/usr/bin/itom`; Qt, OpenCV, Python, numpy are package dependencies |
| macOS    | `.dmg` with `itom.app`  | itom with the Qt frameworks (macdeployqt)                         |

The install step does not use `install()` rules of the single targets: it copies the finished
itom folder of the build (`<build>/itom`, Release files only) and adds the runtime dependencies.

## Create a package

Build itom, the plugins and the designer plugins in **Release**, then:

```shell
cd <build>
cpack -C Release                       # creates <build>/packages/itom-<version>-<platform>.*
cmake --install . --config Release --prefix <folder>   # installation without package
```

Requirements:

- Windows: [NSIS](https://nsis.sourceforge.io) 3.x (`winget install NSIS.NSIS`). The Python wheels
  must be downloaded to `PythonRequirements` before (see `requirementsMandatory.txt`).
- Ubuntu: `dpkg-dev` and `file` (dependencies of the package via `dpkg-shlibdeps`).
- macOS: `macdeployqt` of the Qt installation.

The GitHub workflow `.github/workflows/packages.yml` builds and tests the Ubuntu and macOS packages.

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
