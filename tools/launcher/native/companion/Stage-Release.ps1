# Builds civ13-social.zip (and, with -VoiceResult, civ13-voice.zip) for a
# launcher release from the pinned Social SDK runtime in sdk-runtime.json. The runtime archive is fetched from a release
# asset of this repository, and every file in it must match its pinned SHA256.
# Writes the zip's path to -Result (the voice zip's to -VoiceResult), or
# nothing when no runtime is configured (an empty "url"): the launcher release
# then ships without the companion and the voice app.
#
#   .\Stage-Release.ps1 -Result out.txt                  # CI: download, verify, build
#   .\Stage-Release.ps1 -Result out.txt -RuntimeDir DIR  # local: verify DIR, build
param([Parameter(Mandatory = $true)][string]$Result, [string]$RuntimeDir = '', [string]$VoiceResult = '')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$pin = Get-Content -LiteralPath (Join-Path $root 'sdk-runtime.json') -Raw | ConvertFrom-Json
if ($pin.schema -ne 1 -or !$pin.files) { throw 'sdk-runtime.json: expected schema 1 with pinned files.' }
$files = @($pin.files.PSObject.Properties)
if (!($files | Where-Object Name -ceq 'discord_partner_sdk.dll')) { throw 'sdk-runtime.json: discord_partner_sdk.dll is not pinned.' }
foreach ($file in $files) {
    if ($file.Name -cnotmatch '^[A-Za-z0-9_.-]+$' -or $file.Value -cnotmatch '^[0-9a-f]{64}$') { throw "sdk-runtime.json: bad pin for $($file.Name)." }
}
Set-Content -LiteralPath $Result -Value '' -NoNewline
if ($VoiceResult) { Set-Content -LiteralPath $VoiceResult -Value '' -NoNewline }
if (!$RuntimeDir) {
    $url = [string]$pin.url
    if (!$url) { Write-Output 'No Social SDK runtime configured (sdk-runtime.json url is empty); skipping the companion.'; exit 0 }
    if (!$url.StartsWith('https://github.com/valzargaming/byond-server-manager/releases/download/', [StringComparison]::Ordinal) -or
        $url -match '[?#]' -or !$url.EndsWith('.zip', [StringComparison]::Ordinal)) {
        throw 'sdk-runtime.json url must be a .zip release asset of valzargaming/byond-server-manager.'
    }
    $work = Join-Path ([IO.Path]::GetTempPath()) ('civ13-sdk-runtime-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    $archive = Join-Path $work 'runtime.zip'
    Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing -MaximumRedirection 5
    $RuntimeDir = Join-Path $work 'runtime'
    Expand-Archive -LiteralPath $archive -DestinationPath $RuntimeDir
}
$RuntimeDir = (Resolve-Path -LiteralPath $RuntimeDir).Path
foreach ($file in $files) {
    $path = Join-Path $RuntimeDir $file.Name
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Social SDK runtime is missing $($file.Name)." }
    $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($hash -cne $file.Value) { throw "Social SDK runtime file $($file.Name) does not match its pinned SHA256." }
}
Write-Output "Social SDK $($pin.sdk) runtime verified."
& (Join-Path $root 'Build-Companion.ps1') -SdkRuntime $RuntimeDir
$zip = Join-Path $root 'build/civ13-social.zip'
if (!(Test-Path -LiteralPath $zip)) { throw 'Companion packing produced no zip.' }
Set-Content -LiteralPath $Result -Value $zip -NoNewline
if ($VoiceResult) {
    & (Join-Path $root 'Build-Voice.ps1') -SdkRuntime $RuntimeDir
    $voiceZip = Join-Path $root 'build/civ13-voice.zip'
    if (!(Test-Path -LiteralPath $voiceZip)) { throw 'Voice packing produced no zip.' }
    Set-Content -LiteralPath $VoiceResult -Value $voiceZip -NoNewline
}
