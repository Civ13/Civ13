param(
    [string]$ByondApiDir = "",
    [switch]$SkipOfflineTest
)

$ErrorActionPreference = "Stop"

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$SrcDir = Join-Path $Here "src"
$TestDir = Join-Path $Here "tests"
$OutDir = Join-Path $Here "bin\windows"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Resolve-ByondApi {
    param([string]$Explicit)
    $candidates = @()
    if ($Explicit) { $candidates += $Explicit }
    if ($env:BYOND_ROOT) { $candidates += (Join-Path $env:BYOND_ROOT "byondapi") }
    if ($env:BYOND_BIN) { $candidates += (Join-Path (Split-Path -Parent $env:BYOND_BIN) "byondapi") }
    $candidates += "C:\Program Files (x86)\BYOND\byondapi"
    foreach ($cand in $candidates) {
        if ($cand -and (Test-Path (Join-Path $cand "byondapi.h")) -and (Test-Path (Join-Path $cand "byondapi.lib"))) {
            return (Resolve-Path $cand).Path
        }
    }
    throw "Could not locate byondapi.h and byondapi.lib. Set BYOND_ROOT, BYOND_BIN, or pass -ByondApiDir."
}

function Resolve-VcvarsAll {
    $candidates = @(
        "C:\BuildTools\VC\Auxiliary\Build\vcvarsall.bat",
        "C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvarsall.bat",
        "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvarsall.bat",
        "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvarsall.bat",
        "C:\Program Files (x86)\Microsoft Visual Studio\2019\BuildTools\VC\Auxiliary\Build\vcvarsall.bat"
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
    throw "Could not locate vcvarsall.bat for MSVC x86 build."
}

$ApiDir = Resolve-ByondApi -Explicit $ByondApiDir
$Vcvars = Resolve-VcvarsAll
$DllPath = Join-Path $OutDir "civ13_runtime.dll"
$TestExePath = Join-Path $OutDir "test_native_runtime_offline.exe"
$SrcCpp = Join-Path $SrcDir "civ13_runtime.cpp"
$TestCpp = Join-Path $TestDir "test_native_runtime_offline.cpp"
$LibPath = Join-Path $ApiDir "byondapi.lib"

$BuildCmd = @"
call "$Vcvars" x86 >nul || exit /b 1
cl /nologo /std:c++17 /O2 /EHsc /W4 /WX /MT /LD /I"$ApiDir" /I"$SrcDir" "$SrcCpp" /Fe:"$DllPath" /Fo:"$OutDir\civ13_runtime.obj" /link /LIBPATH:"$ApiDir" byondapi.lib || exit /b 1
cl /nologo /std:c++17 /O2 /EHsc /W4 /WX /MT /DCIV13_NATIVE_OFFLINE_TEST /I"$SrcDir" "$SrcCpp" "$TestCpp" /Fe:"$TestExePath" /Fo:"$OutDir\\" || exit /b 1
"@

$TmpBat = Join-Path $OutDir "build_msvc.cmd"
Set-Content -Path $TmpBat -Value $BuildCmd -Encoding ASCII
try {
    & cmd.exe /c "`"$TmpBat`""
    if ($LASTEXITCODE -ne 0) {
        throw "MSVC x86 build failed with exit code $LASTEXITCODE"
    }
} finally {
    Remove-Item -Path $TmpBat -ErrorAction SilentlyContinue
}

if (-not $SkipOfflineTest) {
    & $TestExePath
    if ($LASTEXITCODE -ne 0) {
        throw "test_native_runtime_offline.exe failed with exit code $LASTEXITCODE"
    }
}

Write-Host "Built $DllPath and $TestExePath"
