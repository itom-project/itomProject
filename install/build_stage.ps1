# Builds a self-contained itom folder (stage) that is packed by itom_setup.iss.
#
# Sources: the Release build in itomProject\build_pcl, the Qt runtime collected by
# build_pcl\itom\setup\win64\start_qt_deployment.bat, the development Python (without its
# site-packages) and all third party DLLs that the staged binaries depend on (resolved
# with dumpbin from the folders of build_pcl\external\itom_external_env.bat).
param(
    [string]$Root = 'C:\code\itom_development_VS2026_Qt6.12.0_x64'
)
$ErrorActionPreference = 'Stop'

$proj = Join-Path $Root 'itomProject'
$build = Join-Path $proj 'build_pcl\itom'
$work = $PSScriptRoot   # itomProject\install
$stage = Join-Path $work 'stage'
$sdkStage = Join-Path $work 'stage_sdk'
$python = Join-Path $Root '3rdParty\Python'
$dumpbin = 'C:\Program Files\Microsoft Visual Studio\18\Community\VC\Tools\MSVC\14.52.37025\bin\Hostx64\x64\dumpbin.exe'

$third = Join-Path $proj '3rdParty\Win11x64'
$searchDirs = @(
    "$third\qt-6.12.0\bin", "$third\opencv-5.1.0\x64\vc18\bin", "$third\pcl-1.15.1\bin",
    "$third\vtk-9.5.2\bin", "$third\boost-1.91.0\lib", "$third\flann-1.9.2\bin",
    "$third\qhull-8.0.2\bin", "$third\glew-2.2.0\bin", "$third\libusb-1.0.30\bin",
    "$third\genicam-2026.07\bin\Win64_x64"
) | Where-Object { Test-Path $_ }

$skipExt = @('*.pdb', '*.lib', '*.exp', '*.ilk', '*.iobj', '*.ipdb')

function Copy-Tree([string]$from, [string]$to, [string[]]$extraArgs = @()) {
    $null = robocopy $from $to /E /NFL /NDL /NJH /NJS /NP /XF @skipExt /XD __pycache__ @extraArgs
    if ($LASTEXITCODE -ge 8) { throw "robocopy $from -> $to failed ($LASTEXITCODE)" }
}

Write-Output "clean $stage"
foreach ($d in $stage, $sdkStage) {
    if (Test-Path $d) { Remove-Item $d -Recurse -Force }
    New-Item -ItemType Directory $d | Out-Null
}

# --- itom core
Copy-Item "$build\qitom.exe", "$build\*.dll", "$build\*.rcc", "$build\itoDebugger.py", `
    "$build\itoFunctions.py", "$build\COPYING.txt" $stage
foreach ($d in 'styles', 'translation', 'itom-packages', 'designer', 'plugins', 'lib', 'licenses', 'demo') {
    Copy-Tree "$build\$d" "$stage\$d"
}
New-Item -ItemType Directory "$stage\itomSettings" | Out-Null
Copy-Item "$build\itomSettings\itomDefault.ini" "$stage\itomSettings"
Copy-Tree "$build\SDK" "$sdkStage\SDK"   # optional setup component

# --- Qt runtime (windeployqt) and Qt tools
# (without Qt Designer's own plugins: itom's designer folder may only contain itom designer plugins)
Copy-Tree "$build\setup\qt_deployment" $stage @('/XD', "$build\setup\qt_deployment\designer")
$qtBin = "$third\qt-6.12.0\bin"
foreach ($exe in 'assistant', 'designer', 'linguist', 'lrelease', 'lupdate', 'uic', 'rcc', 'qhelpgenerator') {
    Copy-Item "$qtBin\$exe.exe" $stage
}

# --- Python (without the packages of the development installation; pip is kept, the
#     setup installs the mandatory packages from the bundled wheels)
Copy-Tree $python "$stage\python3" @('/XD', "$python\Lib\site-packages", "$python\Doc")
Copy-Item "$python\python313.dll", "$python\python3.dll" $stage   # loaded by qitom.exe at start
New-Item -ItemType Directory "$stage\python3\Lib\site-packages" -Force | Out-Null
Copy-Item "$python\Lib\site-packages\README.txt" "$stage\python3\Lib\site-packages" -ErrorAction SilentlyContinue
Get-ChildItem "$python\Lib\site-packages" -Directory | Where-Object { $_.Name -eq 'pip' -or $_.Name -like 'pip-*.dist-info' } |
    ForEach-Object { Copy-Tree $_.FullName "$stage\python3\Lib\site-packages\$($_.Name)" }

# --- third party DLLs: transitive closure of the dependencies of all staged binaries
$known = @{}
Get-ChildItem $stage -Recurse -File -Include *.dll, *.exe | Where-Object { $_.FullName -notlike "$stage\python3\*" } |
    ForEach-Object { $known[$_.Name.ToLower()] = $true }

$queue = New-Object System.Collections.Queue
Get-ChildItem $stage -Recurse -File -Include *.dll, *.exe | Where-Object { $_.FullName -notlike "$stage\python3\*" } |
    ForEach-Object { $queue.Enqueue($_.FullName) }

$added = New-Object System.Collections.Generic.List[string]
$missing = @{}
while ($queue.Count -gt 0) {
    $file = $queue.Dequeue()
    $deps = & $dumpbin /nologo /dependents $file | Where-Object { $_ -match '^\s+\S+\.dll\s*$' } | ForEach-Object { $_.Trim() }
    foreach ($dep in $deps) {
        $key = $dep.ToLower()
        if ($known.ContainsKey($key)) { continue }
        $src = $searchDirs | ForEach-Object { Join-Path $_ $dep } | Where-Object { Test-Path $_ } | Select-Object -First 1
        $known[$key] = $true
        if ($src) {
            Copy-Item $src $stage
            $added.Add($dep)
            $queue.Enqueue((Join-Path $stage $dep))
        }
        elseif (-not (Test-Path (Join-Path "$env:SystemRoot\System32" $dep)) -and $key -notlike 'api-ms-*' -and $key -notlike 'ext-ms-*') {
            $missing[$dep] = $file
        }
    }
}

Write-Output ("third party DLLs added: {0}" -f $added.Count)
Write-Output ($added -join ', ')
if ($missing.Count) {
    Write-Output "dependencies not found (neither 3rd party nor system):"
    $missing.GetEnumerator() | ForEach-Object { Write-Output ("  {0}  <- {1}" -f $_.Key, $_.Value) }
}
$size = (Get-ChildItem $stage -Recurse -File | Measure-Object Length -Sum).Sum / 1MB
Write-Output ("stage: {0:N0} MB, {1} files" -f $size, (Get-ChildItem $stage -Recurse -File).Count)
