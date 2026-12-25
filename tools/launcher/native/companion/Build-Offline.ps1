# The Social SDK fake-ABI tests and the real-backend companion build need no
# vendor files. -SdkInclude is accepted for old command lines and ignored.
param([string]$SdkInclude = '')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$build = Join-Path $root 'build'
New-Item -ItemType Directory -Path $build -Force | Out-Null
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
if (!(Test-Path -LiteralPath $vswhere)) { throw 'Installed MSVC discovery tool unavailable; no installation attempted.' }
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or !$installation) { throw 'Installed x64 MSVC tools unavailable; no installation attempted.' }
$dev = Join-Path $installation 'Common7/Tools/VsDevCmd.bat'
if (!(Test-Path -LiteralPath $dev)) { throw 'Installed MSVC environment unavailable.' }
foreach ($value in @($root, $build, $dev)) {
    if ($value -match '["%\r\n]') { throw 'Unsupported command path character.' }
}
$commands = @('@echo off', "call `"$dev`" -no_logo -arch=x64 -host_arch=x64 >nul", 'if errorlevel 1 exit /b 1')
$flags = '/nologo /std:c++20 /EHsc /W4 /WX /MT'
$commands += "cl $flags /Fe:`"$build/peer-tests.exe`" `"$root/peer.cpp`" `"$root/tests/peer_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/host-tests.exe`" `"$root/peer.cpp`" `"$root/host.cpp`" `"$root/tests/host_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/endpoint-tests.exe`" `"$root/peer.cpp`" `"$root/host.cpp`" `"$root/endpoint.cpp`" `"$root/tests/endpoint_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
# The real child endpoint: production build answers Hello with an unavailable
# backend (activation off); the loopback build exists only for child-tests.
$endpoint = "`"$root/peer.cpp`" `"$root/host.cpp`" `"$root/endpoint.cpp`" `"$root/windows_pipe_io.cpp`" `"$root/main.cpp`""
$commands += "cl $flags /Fe:`"$build/civ13-social-companion.exe`" $endpoint"
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /DCIV13_COMPANION_LOOPBACK_BACKEND /Fe:`"$build/loopback-companion.exe`" $endpoint"
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/voice-tests.exe`" `"$root/tests/voice_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/region-voice-tests.exe`" `"$root/tests/region_voice_tests.cpp`" bcrypt.lib"
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/team-chat-tests.exe`" `"$root/tests/team_chat_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/voice-sdk-tests.exe`" `"$root/tests/voice_sdk_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/voice-controls-tests.exe`" `"$root/tests/voice_controls_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/rigmesh-voice-tests.exe`" `"$root/tests/rigmesh_voice_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
# The release voice app compiles here too, with no vendor file (it loads the
# SDK DLL at run time); it is not run.
$commands += "cl $flags /I`"$root/voice`" /Fe:`"$build/civ13-voice.exe`" `"$root/voice/voice_client.cpp`" `"$root/voice/voice_sdk_loader.cpp`" ws2_32.lib winhttp.lib bcrypt.lib ole32.lib"
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /Fe:`"$build/child-tests.exe`" `"$root/peer.cpp`" `"$root/tests/child_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
# Fake-ABI backend tests, and the release companion build (which loads the SDK
# DLL at run time, so it compiles and links without any vendor file).
$commands += "cl $flags /Fe:`"$build/sdk-tests.exe`" `"$root/peer.cpp`" `"$root/discord_backend.cpp`" `"$root/discord_social.cpp`" `"$root/tests/sdk_tests.cpp`""
$commands += 'if errorlevel 1 exit /b 1'
$commands += "cl $flags /DCIV13_COMPANION_DISCORD_BACKEND /Fe:`"$build/discord-companion.exe`" $endpoint `"$root/discord_backend.cpp`" `"$root/discord_social.cpp`" `"$root/discord_loader.cpp`" `"$root/token_store_windows.cpp`" crypt32.lib"
$commands += 'if errorlevel 1 exit /b 1'
$commands += 'exit /b 0'
$batch = Join-Path $build 'compile.cmd'
Set-Content -LiteralPath $batch -Value $commands -Encoding ascii
function Invoke-Bounded([string]$executable, [string]$arguments, [string]$name, [int]$seconds = 45) {
    $stdout = Join-Path $build "$name.log"
    $stderr = Join-Path $build "$name.stderr.log"
    $options = @{FilePath=$executable; WorkingDirectory=$build; WindowStyle='Hidden'; PassThru=$true; RedirectStandardOutput=$stdout; RedirectStandardError=$stderr}
    if ($arguments) { $options.ArgumentList=$arguments }
    $process = Start-Process @options
    # Windows PowerShell 5.1 reports an empty ExitCode unless the handle is
    # opened while the process runs; pwsh 7 does not need this.
    $null = $process.Handle
    if (!$process.WaitForExit($seconds * 1000)) { $process.Kill(); [void]$process.WaitForExit(5000); throw "Owned offline $name process exceeded $seconds seconds." }
    $process.WaitForExit()
    Get-Content -LiteralPath $stdout
    Get-Content -LiteralPath $stderr
    if ($process.ExitCode -ne 0) { throw "Offline $name failed with exit $($process.ExitCode)." }
}
Invoke-Bounded $env:ComSpec ('/d /s /c ""' + $batch + '""') 'compile' 150
Invoke-Bounded (Join-Path $build 'peer-tests.exe') '' 'peer-tests'
Invoke-Bounded (Join-Path $build 'host-tests.exe') '' 'host-tests'
Invoke-Bounded (Join-Path $build 'endpoint-tests.exe') '' 'endpoint-tests'
Invoke-Bounded (Join-Path $build 'voice-tests.exe') '' 'voice-tests'
Invoke-Bounded (Join-Path $build 'region-voice-tests.exe') '' 'region-voice-tests'
Invoke-Bounded (Join-Path $build 'team-chat-tests.exe') '' 'team-chat-tests'
Invoke-Bounded (Join-Path $build 'voice-sdk-tests.exe') '' 'voice-sdk-tests'
Invoke-Bounded (Join-Path $build 'voice-controls-tests.exe') '' 'voice-controls-tests'
Invoke-Bounded (Join-Path $build 'rigmesh-voice-tests.exe') '' 'rigmesh-voice-tests'
Invoke-Bounded (Join-Path $build 'child-tests.exe') ('"' + (Join-Path $build 'loopback-companion.exe') + '" "' + (Join-Path $build 'civ13-social-companion.exe') + '" "' + (Join-Path $build 'discord-companion.exe') + '"') 'child-tests'
Invoke-Bounded (Join-Path $build 'sdk-tests.exe') '' 'sdk-tests'
