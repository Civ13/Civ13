# Builds the launcher's Social SDK companion and packs it with the Discord
# Social SDK runtime. The companion compiles without any vendor file: it loads
# discord_partner_sdk.dll from its own folder at run time. Only packing needs
# the SDK, and only its runtime DLL and license notices are shipped.
#
#   .\Build-Companion.ps1 -SdkRoot D:\GitHub\discord-social-sdk-1.10.19337
#   .\Build-Companion.ps1 -SdkRuntime <folder holding discord_partner_sdk.dll>
#   .\Build-Companion.ps1            # compile only, no zip
#
# Output in build\social: civ13-social-companion.exe with the SDK runtime
# beside it. build\civ13-social.zip holds the same files. Unzip it so the
# launcher has social\civ13-social-companion.exe beside Civ13.exe; the
# launcher only starts it when discord.json has "sdk_presence": true.
param([string]$SdkRoot = '', [string]$SdkRuntime = '')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if ($SdkRoot -and $SdkRuntime) { throw 'Pass -SdkRoot or -SdkRuntime, not both.' }
$runtime = ''
$notices = ''
if ($SdkRoot) {
    $SdkRoot = (Resolve-Path -LiteralPath $SdkRoot).Path
    $runtime = Join-Path $SdkRoot 'bin/release'
    $notices = Join-Path $SdkRoot 'License-Notices.txt'
} elseif ($SdkRuntime) {
    $runtime = (Resolve-Path -LiteralPath $SdkRuntime).Path
    $notices = Join-Path $runtime 'License-Notices.txt'
}
$dll = if ($runtime) { Join-Path $runtime 'discord_partner_sdk.dll' } else { '' }
if ($dll -and !(Test-Path -LiteralPath $dll)) { throw "Discord Social SDK runtime missing: $dll" }
$out = Join-Path $root 'build/social'
if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Recurse -Force }
New-Item -ItemType Directory -Path $out -Force | Out-Null
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
if (!(Test-Path -LiteralPath $vswhere)) { throw 'Installed MSVC discovery tool unavailable; no installation attempted.' }
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or !$installation) { throw 'Installed x64 MSVC tools unavailable; no installation attempted.' }
$dev = Join-Path $installation 'Common7/Tools/VsDevCmd.bat'
foreach ($value in @($root, $out, $dev)) {
    if ($value -match '["%\r\n]') { throw 'Unsupported command path character.' }
}
$flags = '/nologo /std:c++20 /EHsc /W4 /WX /MT /external:W0'
$sources = "`"$root/peer.cpp`" `"$root/host.cpp`" `"$root/endpoint.cpp`" `"$root/windows_pipe_io.cpp`" `"$root/discord_backend.cpp`" `"$root/discord_social.cpp`" `"$root/discord_loader.cpp`" `"$root/token_store_windows.cpp`" `"$root/main.cpp`""
$commands = @(
    '@echo off',
    "call `"$dev`" -no_logo -arch=x64 -host_arch=x64 >nul",
    'if errorlevel 1 exit /b 1',
    "cl $flags /DCIV13_COMPANION_DISCORD_BACKEND /Fo:`"$out/`" /Fe:`"$out/civ13-social-companion.exe`" $sources crypt32.lib",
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
Remove-Item -Path (Join-Path $out '*.obj'), $batch -ErrorAction SilentlyContinue
# The launcher reads this to know which wire extensions the companion speaks;
# a companion without it gets presence and Join only. Level 2 adds invites
# and Ask to Join on top of friends and messages (level 1); level 3 adds
# friend requests, remove and block; level 4 adds server-side DM moderation.
Set-Content -LiteralPath (Join-Path $out 'civ13-social.json') -Value '{"schema":1,"social":4}' -Encoding ascii -NoNewline
Write-Output "Built $(Join-Path $out 'civ13-social-companion.exe')"
if (!$dll) { Write-Output 'No SDK runtime given: compiled only, not packed.'; exit 0 }
Copy-Item -LiteralPath $dll -Destination $out -Force
if (Test-Path -LiteralPath $notices) { Copy-Item -LiteralPath $notices -Destination $out -Force }
$zip = Join-Path $root 'build/civ13-social.zip'
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
Compress-Archive -Path (Join-Path $out '*') -DestinationPath $zip
Write-Output "Packed $zip; unzip it into a folder named social beside Civ13.exe"
