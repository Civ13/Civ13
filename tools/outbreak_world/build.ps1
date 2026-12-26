param(
    [string]$ByondApiDir = "",
    [string]$SapphireRoot = "D:\GitHub\sapphire",
    [string]$WslDistro = "Ubuntu-24.04",
    [switch]$SkipSelfTest
)

$ErrorActionPreference = "Stop"

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$SrcDir = Join-Path $Here "src"
$SapDir = Join-Path $Here "sapphire"
$OutDir = Join-Path $Here "bin\windows"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Resolve-ByondApi {
    param([string]$Explicit)
    $candidates = @()
    if ($Explicit) { $candidates += $Explicit }
    if ($env:BYOND_ROOT) { $candidates += (Join-Path $env:BYOND_ROOT "byondapi") }
    if ($env:BYOND_BIN) { $candidates += (Join-Path (Split-Path -Parent $env:BYOND_BIN) "byondapi") }
    $candidates += "C:\Civ13Tools\byond-516.1694\byond\byondapi"
    $candidates += "C:\Program Files (x86)\BYOND\byondapi"
    foreach ($cand in $candidates) {
        if ($cand -and (Test-Path (Join-Path $cand "byondapi.h")) -and (Test-Path (Join-Path $cand "byondapi.lib"))) {
            return (Resolve-Path $cand).Path
        }
    }
    throw "Could not locate byondapi.h and byondapi.lib. Pass -ByondApiDir or set BYOND_ROOT."
}

function Resolve-VcvarsAll {
    $candidates = @(
        "C:\BuildTools\VC\Auxiliary\Build\vcvarsall.bat",
        "C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvarsall.bat",
        "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvarsall.bat"
    )
    foreach ($cand in $candidates) {
        if (Test-Path $cand) { return $cand }
    }
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vswhere) {
        $install = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if ($install) {
            $vc = Join-Path $install "VC\Auxiliary\Build\vcvarsall.bat"
            if (Test-Path $vc) { return $vc }
        }
    }
    throw "Could not locate vcvarsall.bat for MSVC."
}

function To-WslPath([string]$WinPath) {
    $full = (Resolve-Path $WinPath).Path
    $drive = $full.Substring(0, 1).ToLowerInvariant()
    $rest = $full.Substring(2).Replace('\', '/')
    return "/mnt/$drive$rest"
}

$ApiDir = Resolve-ByondApi -Explicit $ByondApiDir
$Vcvars = Resolve-VcvarsAll

$WslSap = To-WslPath $SapphireRoot
$WslHere = To-WslPath $Here
$WslOut = To-WslPath $OutDir

Write-Host "=== 1. Sapphire contract verification & COFF emission (win64_x64 + win32_x86) ==="
$wslCmd = "$WslSap/bootstrap/sapphire-sysv_x64 check --emit obj --target win64_x64 --contracts --lint --fmt --pin-safe --std $WslSap/std $WslHere/sapphire/world_store.asm" +
    " && $WslSap/bootstrap/sapphire-sysv_x64 build --emit obj --target win64_x64 --std $WslSap/std $WslHere/sapphire/world_store.asm -o $WslOut/world_store_x64.obj" +
    " && $WslSap/bootstrap/sapphire-sysv_x64 check --emit obj --target win32_x86 --contracts --lint --fmt --pin-safe --std $WslSap/std $WslHere/sapphire/shim_proc.asm" +
    " && $WslSap/bootstrap/sapphire-sysv_x64 build --emit obj --target win32_x86 --std $WslSap/std $WslHere/sapphire/shim_proc.asm -o $WslOut/shim_proc_x86.obj"

& wsl -d $WslDistro -- bash -c $wslCmd
if ($LASTEXITCODE -ne 0) {
    throw "Sapphire verification/build failed with exit code $LASTEXITCODE"
}

$WorldExe = Join-Path $OutDir "outbreak_world.exe"
$ShimDll = Join-Path $OutDir "outbreak_shim.dll"
$ShimTestExe = Join-Path $OutDir "test_outbreak_shim_x86.exe"
$WorldObj = Join-Path $OutDir "world_store_x64.obj"
$ProcObj = Join-Path $OutDir "shim_proc_x86.obj"
$MainC = Join-Path $SrcDir "outbreak_world_main.c"
$ShimC = Join-Path $SrcDir "outbreak_shim.c"

Write-Host "=== 2. Building 64-bit outbreak_world.exe (MSVC x64 + Sapphire COFF64) ==="
$Bat64 = Join-Path $OutDir "build_x64.cmd"
$Cmd64 = @"
call "$Vcvars" x64 >nul || exit /b 1
cl /nologo /std:c11 /O2 /W3 /MT /D_CRT_SECURE_NO_WARNINGS /I"$SrcDir" "$MainC" "$WorldObj" /Fe:"$WorldExe" /Fo:"$OutDir\outbreak_world_main.obj" || exit /b 1
"@
Set-Content -Path $Bat64 -Value $Cmd64 -Encoding ASCII
try {
    & cmd.exe /c "`"$Bat64`""
    if ($LASTEXITCODE -ne 0) { throw "MSVC x64 build failed ($LASTEXITCODE)" }
} finally {
    Remove-Item -Force -ErrorAction SilentlyContinue $Bat64
}

Write-Host "=== 3. Building 32-bit outbreak_shim.dll (MSVC x86 + Sapphire COFF32 + byondapi.lib) ==="
$Bat32 = Join-Path $OutDir "build_x86.cmd"
$Cmd32 = @"
call "$Vcvars" x86 >nul || exit /b 1
cl /nologo /std:c++17 /EHsc /O2 /W3 /MT /LD /D_CRT_SECURE_NO_WARNINGS /I"$ApiDir" /I"$SrcDir" /Tp"$ShimC" "$ProcObj" /Fe:"$ShimDll" /Fo:"$OutDir\outbreak_shim.obj" /link /LIBPATH:"$ApiDir" byondapi.lib psapi.lib kernel32.lib || exit /b 1
cl /nologo /std:c++17 /EHsc /O2 /W3 /MT /D_CRT_SECURE_NO_WARNINGS /DOW_SHIM_OFFLINE_TEST /I"$SrcDir" /Tp"$ShimC" "$ProcObj" /Fe:"$ShimTestExe" /Fo:"$OutDir\outbreak_shim_test.obj" /link psapi.lib kernel32.lib || exit /b 1
"@
Set-Content -Path $Bat32 -Value $Cmd32 -Encoding ASCII
try {
    & cmd.exe /c "`"$Bat32`""
    if ($LASTEXITCODE -ne 0) { throw "MSVC x86 build failed ($LASTEXITCODE)" }
} finally {
    Remove-Item -Force -ErrorAction SilentlyContinue $Bat32
}

if (-not $SkipSelfTest) {
    Write-Host "=== 4. Running 64-bit sidecar + 32-bit shim offline verification ==="
    $TmpDir = Join-Path ([IO.Path]::GetTempPath()) ("outbreak-world-test-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null
    try {
        & $WorldExe --self-test $TmpDir
        if ($LASTEXITCODE -ne 0) { throw "outbreak_world.exe --self-test failed" }
        $SpkPath = Join-Path $TmpDir "knox_demo.spk"
        & $ShimTestExe $WorldExe $TmpDir $SpkPath
        if ($LASTEXITCODE -ne 0) { throw "test_outbreak_shim_x86.exe failed" }
    } finally {
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $TmpDir
    }
}

Write-Host "Built: $WorldExe and $ShimDll"
