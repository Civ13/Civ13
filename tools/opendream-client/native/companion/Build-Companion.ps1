# Builds the launcher's Social SDK companion against an external Discord
# Social SDK directory, then packs it. Not run in CI: the SDK is a vendor
# download and is never committed.
#
#   .\Build-Companion.ps1 -SdkRoot D:\GitHub\discord-social-sdk-1.10.19337
#
# Output in build\social: civ13-social-companion.exe with the SDK runtime
# beside it. build\civ13-social.zip holds the same files. Unzip it so the
# launcher has social\civ13-social-companion.exe beside Civ13.exe; the
# launcher only starts it when discord.json has "sdk_presence": true.
param([Parameter(Mandatory = $true)][string]$SdkRoot)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$SdkRoot = (Resolve-Path -LiteralPath $SdkRoot).Path
$include = Join-Path $SdkRoot 'include'
$lib = Join-Path $SdkRoot 'lib/release/discord_partner_sdk.lib'
$bin = Join-Path $SdkRoot 'bin/release'
foreach ($required in @((Join-Path $include 'cdiscord.h'), $lib, (Join-Path $bin 'discord_partner_sdk.dll'))) {
    if (!(Test-Path -LiteralPath $required)) { throw "Discord Social SDK file missing: $required" }
}
$out = Join-Path $root 'build/social'
New-Item -ItemType Directory -Path $out -Force | Out-Null
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
if (!(Test-Path -LiteralPath $vswhere)) { throw 'Installed MSVC discovery tool unavailable; no installation attempted.' }
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or !$installation) { throw 'Installed x64 MSVC tools unavailable; no installation attempted.' }
$dev = Join-Path $installation 'Common7/Tools/VsDevCmd.bat'
foreach ($value in @($root, $out, $dev, $include, $lib)) {
    if ($value -match '["%\r\n]') { throw 'Unsupported command path character.' }
}
$flags = '/nologo /std:c++20 /EHsc /W4 /WX /MT /external:W0'
$sources = "`"$root/peer.cpp`" `"$root/host.cpp`" `"$root/endpoint.cpp`" `"$root/windows_pipe_io.cpp`" `"$root/discord_backend.cpp`" `"$root/main.cpp`""
$commands = @(
    '@echo off',
    "call `"$dev`" -no_logo -arch=x64 -host_arch=x64 >nul",
    'if errorlevel 1 exit /b 1',
    "cl $flags /DCIV13_COMPANION_DISCORD_BACKEND /external:I`"$include`" /Fo:`"$out/`" /Fe:`"$out/civ13-social-companion.exe`" $sources `"$lib`"",
    'if errorlevel 1 exit /b 1',
    'exit /b 0'
)
$batch = Join-Path $out 'compile.cmd'
Set-Content -LiteralPath $batch -Value $commands -Encoding ascii
$log = Join-Path $root 'build/social-compile.log'
& $env:ComSpec /d /s /c "`"$batch`" > `"$log`" 2>&1"
$code = $LASTEXITCODE
Get-Content -LiteralPath $log
if ($code -ne 0) { throw "Companion compile failed with exit $code." }
Copy-Item -Path (Join-Path $bin '*') -Destination $out -Force
$notices = Join-Path $SdkRoot 'License-Notices.txt'
if (Test-Path -LiteralPath $notices) { Copy-Item -LiteralPath $notices -Destination $out -Force }
Remove-Item -Path (Join-Path $out '*.obj'), $batch -ErrorAction SilentlyContinue
$zip = Join-Path $root 'build/civ13-social.zip'
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
Compress-Archive -Path (Join-Path $out '*') -DestinationPath $zip
Write-Output "Built $(Join-Path $out 'civ13-social-companion.exe')"
Write-Output "Packed $zip; unzip it into a folder named social beside Civ13.exe"
