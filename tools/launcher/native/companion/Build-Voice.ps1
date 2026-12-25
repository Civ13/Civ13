# Builds the launcher's voice app (civ13-voice.exe: region voice, team radio
# and team chat) and packs it with the Discord Social SDK runtime. Like the
# companion it compiles without any vendor file: voice/voice_sdk_loader.cpp
# loads discord_partner_sdk.dll from the app's own folder at run time. Only
# packing needs the SDK, and only its runtime DLL and license notices ship.
#
#   .\Build-Voice.ps1 -SdkRoot D:\GitHub\discord-social-sdk-1.10.19337
#   .\Build-Voice.ps1 -SdkRuntime <folder holding discord_partner_sdk.dll>
#   .\Build-Voice.ps1            # compile only, no zip
#
# Output in build\voice-release: civ13-voice.exe, civ13-voice.json and the SDK
# runtime beside them. build\civ13-voice.zip holds the same files; the
# launcher installs it into voice\ beside Civ13.exe.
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
$out = Join-Path $root 'build/voice-release'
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
$commands = @(
    '@echo off',
    "call `"$dev`" -no_logo -arch=x64 -host_arch=x64 >nul",
    'if errorlevel 1 exit /b 1',
    "cl $flags /I`"$root/voice`" /Fo:`"$out/`" /Fe:`"$out/civ13-voice.exe`" `"$root/voice/voice_client.cpp`" `"$root/voice/voice_sdk_loader.cpp`" ws2_32.lib winhttp.lib bcrypt.lib ole32.lib",
    'if errorlevel 1 exit /b 1',
    'exit /b 0'
)
$batch = Join-Path $out 'compile.cmd'
Set-Content -LiteralPath $batch -Value $commands -Encoding ascii
$log = Join-Path $root 'build/voice-release-compile.log'
& $env:ComSpec /d /s /c "`"$batch`" > `"$log`" 2>&1"
$code = $LASTEXITCODE
Get-Content -LiteralPath $log
if ($code -ne 0) { throw "Voice compile failed with exit $code." }
Remove-Item -Path (Join-Path $out '*.obj'), $batch -ErrorAction SilentlyContinue
# Tells the launcher this voice app takes --chat 1 (team chat, protocol 1).
Set-Content -LiteralPath (Join-Path $out 'civ13-voice.json') -Value '{"schema":1,"team_chat":2}' -Encoding ascii -NoNewline
Write-Output "Built $(Join-Path $out 'civ13-voice.exe')"
if ($dll) {
    Copy-Item -LiteralPath $dll -Destination $out -Force
    if (Test-Path -LiteralPath $notices) { Copy-Item -LiteralPath $notices -Destination $out -Force }
}
$zip = Join-Path $root 'build/civ13-voice.zip'
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
Compress-Archive -Path (Join-Path $out '*') -DestinationPath $zip
$mode = if ($dll) { 'hybrid (Rigmesh + Discord Social SDK)' } else { 'standalone (Rigmesh WASAPI, no Discord SDK)' }
Write-Output "Packed $zip [$mode]; the launcher installs it into a folder named voice beside Civ13.exe"
