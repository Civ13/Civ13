# Standard DirectX setup for the manual Civ13 GitHub-hosted Windows client job.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$reviewRef = 'refs/heads/ci/windows-cloud-directx-setup'
$trustedRef = $env:GITHUB_REF -ceq 'refs/heads/master' -or (
    $env:GITHUB_REF -ceq $reviewRef -and $env:GITHUB_ACTOR -ieq 'valzargaming')
if (!$IsWindows -or ![Environment]::Is64BitProcess -or
    $env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or $env:RUNNER_OS -cne 'Windows' -or
    $env:GITHUB_REPOSITORY -cne 'Civ13/Civ13' -or $env:GITHUB_EVENT_NAME -cne 'workflow_dispatch' -or
    $env:GITHUB_JOB -cne 'client-setup' -or $env:GITHUB_RUN_ATTEMPT -ne '1' -or !$trustedRef -or
    $env:GITHUB_WORKFLOW_REF -cne "Civ13/Civ13/.github/workflows/tree-refresh-native.yml@$env:GITHUB_REF" -or
    $env:SOURCE_SHA -cnotmatch '^[a-f0-9]{40}$' -or $env:SOURCE_SHA -cne $env:GITHUB_WORKFLOW_SHA -or
    $env:SOURCE_SHA -cne $env:GITHUB_SHA) {
    throw 'Expected the reviewed manual client setup on a disposable Civ13 GitHub-hosted Windows runner.'
}
$head = git -C $env:GITHUB_WORKSPACE rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $head -cne $env:SOURCE_SHA) { throw 'Unexpected checkout.' }

# SysWOW64 is the x86 system directory on the x64 hosted image.
$providers = [ordered]@{
    'd3dx9_43.dll' = '0b28546be22c71834501f7d7185ede5d79742457331c7ee09efc14490dd64f5f'
    'D3DCompiler_43.dll' = '2f23182ec6f4889397ac4bf03d62536136c5bdba825c7d2c4ef08c827f3a8a1c'
}
function Get-MissingProviders {
    foreach ($name in $providers.Keys) {
        $path = Join-Path $env:SystemRoot "SysWOW64/$name"
        if (!(Test-Path -LiteralPath $path)) { $name; continue }
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $providers[$name]) {
            throw "Unexpected installed x86 provider: $name"
        }
    }
}
$missing = @(Get-MissingProviders)
if (!$missing.Count) {
    Write-Host '::notice title=Windows DirectX setup::Already installed. Both x86 system DLLs match their reviewed SHA-256.'
    return 'already-installed'
}

# Download Center 8109, June 2010 redistribution (2021 re-sign).
$uri = 'https://download.microsoft.com/download/8/4/a/84a35bf1-dafe-4ae8-82af-ad2ae20b6b14/directx_Jun2010_redist.exe'
$expected = '053f76dcbb28802e23341b6a787e3b0791c0fa5c8d4d011b1044172dbf89c73b'
$stage = New-Item -ItemType Directory -Path (Join-Path $env:RUNNER_TEMP ([guid]::NewGuid().ToString()))
try {
    $package = Join-Path $stage.FullName 'redist.exe'
    Invoke-WebRequest -Uri $uri -OutFile $package -MaximumRedirection 0 -TimeoutSec 120
    if ((Get-FileHash -LiteralPath $package -Algorithm SHA256).Hash -ne $expected) {
        throw 'DirectX redistributable SHA-256 mismatch.'
    }
    $signature = Get-AuthenticodeSignature -LiteralPath $package
    if ($signature.Status -ne 'Valid' -or
        $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -cne 'Microsoft Corporation') {
        throw "Unexpected Microsoft package signature ($($signature.Status))."
    }
    $files = @('DXSETUP.exe', 'DSETUP.dll', 'dsetup32.dll', 'dxupdate.cab')
    $files += foreach ($name in $missing) { 'Jun2010_' + [IO.Path]::GetFileNameWithoutExtension($name) + '_x86.cab' }
    $setup = New-Item -ItemType Directory -Path (Join-Path $stage.FullName 'setup')
    $sevenZip = Join-Path $env:ProgramFiles '7-Zip/7z.exe'
    & $sevenZip e $package "-o$($setup.FullName)" -y @files | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'DirectX subset extraction failed.' }
    $extracted = @(Get-ChildItem -LiteralPath $setup.FullName -Force | ForEach-Object Name)
    if (Compare-Object $files $extracted) { throw 'Unexpected DirectX setup file set.' }
    $process = Start-Process -FilePath (Join-Path $setup.FullName 'DXSETUP.exe') -ArgumentList '/silent' -WorkingDirectory $setup.FullName -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "DXSETUP exit $($process.ExitCode)." }
    if (@(Get-MissingProviders).Count) { throw 'Incomplete DirectX installation.' }
    Write-Host "::notice title=Windows DirectX setup::Installed $($missing -join ', ') from verified Microsoft package. Both x86 system DLLs match their reviewed SHA-256."
    return 'installed'
} finally {
    Remove-Item -LiteralPath $stage.FullName -Recurse -Force
}
