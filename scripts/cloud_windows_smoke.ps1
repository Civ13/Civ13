# Called only by client-smoke in the exact hosted Windows setup job.
param([switch]$Cleanup)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or $env:RUNNER_ENVIRONMENT -cne 'github-hosted' -or
    $env:RUNNER_OS -cne 'Windows' -or $env:GITHUB_EVENT_NAME -cne 'workflow_dispatch' -or
    $env:GITHUB_REPOSITORY -cne 'Civ13/Civ13' -or $env:GITHUB_JOB -cne 'client-setup' -or
    $env:GITHUB_RUN_ATTEMPT -ne '1' -or $env:SMOKE_MODE -cne 'client-smoke' -or
    !($env:GITHUB_REF -ceq 'refs/heads/master' -or
      ($env:GITHUB_REF -ceq 'refs/heads/ci/windows-loopback-smoke' -and $env:GITHUB_ACTOR -ieq 'valzargaming')) -or
    $env:GITHUB_WORKFLOW_REF -cne "Civ13/Civ13/.github/workflows/tree-refresh-native.yml@$env:GITHUB_REF" -or
    $env:SOURCE_SHA -cnotmatch '^[a-f0-9]{40}$' -or $env:SOURCE_SHA -cne $env:GITHUB_WORKFLOW_SHA -or
    $env:SOURCE_SHA -cne $env:GITHUB_SHA -or (git rev-parse HEAD) -cne $env:SOURCE_SHA) {
    throw 'Expected the exact maintainer-controlled disposable Windows smoke dispatch.'
}

$group = "Civ13-loopback-$env:GITHUB_RUN_ID-$env:GITHUB_RUN_ATTEMPT"
$root = Join-Path $env:RUNNER_TEMP 'civ13-smoke-witness'
$ledger = Join-Path $root 'rules.json'
function Remove-OwnedRules {
    if (!(Test-Path -LiteralPath $ledger)) { return }
    $entries = @(Get-Content -Raw $ledger | ConvertFrom-Json)
    foreach ($entry in $entries) {
        if ($entry.name -notmatch '^\{[a-f0-9-]{36}\}$') { throw 'Invalid cleanup record.' }
        $rule = @(Get-NetFirewallRule -PolicyStore PersistentStore -Group $group -ErrorAction SilentlyContinue |
            Where-Object Name -eq $entry.name)
        if (!$rule.Count) { continue }
        if (@($rule | Get-NetFirewallApplicationFilter).Program -ne $entry.program) { throw 'Unexpected cleanup path.' }
        if (Get-Process | Where-Object { $_.Path -eq $entry.program }) { throw 'Owned executable still active during cleanup.' }
        Remove-NetFirewallRule -InputObject $rule[0]
    }
    # Enumerate without a missing-group error and let policy read failures propagate.
    if (Get-NetFirewallRule -PolicyStore ActiveStore | Where-Object Group -eq $group) { throw 'Active rule survived cleanup.' }
    if (Get-NetFirewallRule -PolicyStore PersistentStore | Where-Object Group -eq $group) { throw 'Stored rule survived cleanup.' }
    Write-Host '::notice title=Firewall cleanup::Verified zero owned rules in ActiveStore and PersistentStore.'
}
function Get-VerifiedCoverage {
    foreach ($entry in $entries) {
        $active = Get-NetFirewallRule -Name $entry.name -PolicyStore ActiveStore
        if ($active.Enabled -ne 'True' -or $active.Group -ne $group -or $active.Profile -ne 'Any' -or
            $active.Action -ne 'Block' -or $active.Direction -ne $entry.direction -or
            ($active | Get-NetFirewallApplicationFilter).Program -ne $entry.program -or
            ($active | Get-NetFirewallPortFilter).Protocol -ne 'Any') { throw 'Active executable rule differs.' }
        $remote = @((Get-NetFirewallAddressFilter -AssociatedNetFirewallRule $active).RemoteAddress)
        if ($entry.name -eq $entries[0].name) { $effective = $remote }
        elseif (Compare-Object $remote $effective) { throw 'Different effective coverage across programs.' }
    }
    $effective
}
if ($Cleanup) { Remove-OwnedRules; return }

$null = New-Item -ItemType Directory -Path $root
$source = Join-Path $env:GITHUB_WORKSPACE 'tests/tree_refresh_native'
$probe = Join-Path $root 'Civ13SocketWitness.exe'
$csc = Join-Path $env:SystemRoot 'Microsoft.NET/Framework/v4.0.30319/csc.exe'
& $csc /nologo /target:exe "/out:$probe" (Join-Path $source 'SocketWitness.cs')
if ($LASTEXITCODE -ne 0) { throw 'Could not build harmless x86 socket witness.' }
$bin = (Get-Content -Raw "$env:RUNNER_TEMP/civ13-client/bin-path.txt").Trim()
$programs = @($probe) + @('dd.exe', 'dreamseeker.exe' | ForEach-Object { (Get-Item -LiteralPath (Join-Path $bin $_)).FullName })
$ranges = @('0.0.0.0-126.255.255.255','128.0.0.0-255.255.255.255','::/128','::2-ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff')
$interfaces = @(Get-NetIPAddress -AddressState Preferred | ForEach-Object {
    $ip = [ipaddress]$_.IPAddress
    if (![ipaddress]::IsLoopback($ip)) {
        if ($ip.IsIPv6LinkLocal) { "$($ip.IPAddressToString.Split('%')[0])%$($_.InterfaceIndex)" }
        else { $ip.IPAddressToString }
    }
} | Sort-Object -Unique)
$network = @{ interfaces = $interfaces; ranges = $ranges }
$network | ConvertTo-Json | Set-Content "$root/network.json"
& py -3 -B "$source/firewall_witness.py" baseline
if ($LASTEXITCODE -ne 0) { throw 'Unfiltered socket controls failed.' }

$entries = @(foreach ($program in $programs) {
    foreach ($direction in @('Inbound','Outbound')) {
        [pscustomobject]@{ name = [guid]::NewGuid().ToString('B'); program = $program; direction = $direction }
    }
})
if (Get-NetFirewallRule -PolicyStore ActiveStore | Where-Object Group -eq $group) { throw 'Owned group already exists.' }
$entries | ConvertTo-Json | Set-Content $ledger
try {
    foreach ($entry in $entries) {
        $null = New-NetFirewallRule -Name $entry.name -DisplayName "$group $($entry.direction)" -Group $group -PolicyStore PersistentStore -Program $entry.program -RemoteAddress $ranges -Protocol Any -Profile Any -Enabled True -Direction $entry.direction -Action Block
    }
    $started = Get-Date
    $effective = @(Get-VerifiedCoverage)
    $network.ranges = $effective
    $network | ConvertTo-Json | Set-Content "$root/network.json"
    Write-Host '::notice title=Firewall readback::Six executable-scoped rules active. Testing loopback and non-loopback delivery.'
    & py -3 -B "$source/firewall_witness.py" filtered
    if ($LASTEXITCODE -ne 0) { throw 'Filtered socket controls failed. Game launch blocked.' }
    $probeRule = $entries | Where-Object { $_.program -eq $probe -and $_.direction -eq 'Outbound' }
    $denials = Get-Content -Raw "$root/denials.json" | ConvertFrom-Json
    Start-Sleep -Seconds 2
    $drops = @(Get-WinEvent -FilterHashtable @{LogName='Security'; Id=5157; StartTime=$started} -MaxEvents 1024 |
        ForEach-Object {
            $fields = @{}
            foreach ($field in ([xml]$_.ToXml()).Event.EventData.Data) { $fields[$field.Name] = $field.'#text' }
            if ($fields.FilterOrigin -eq $probeRule.name) { $fields }
        })
    foreach ($d in $denials) {
        if (!($drops | Where-Object { $_.Direction -eq '%%14593' -and [long]$_.ProcessID -eq $d.pid -and
            $_.Protocol -eq $d.protocol -and $_.DestPort -eq $d.port -and
            ([ipaddress]$_.DestAddress).Equals([ipaddress]$d.address) })) { throw 'No matching outbound 5157 rule-origin receipt.' }
    }
    Write-Host "::notice title=Firewall proof::Matched $($denials.Count) policy-denied network trials to the witness rule."
    $setup = & ./scripts/cloud_windows_client_setup.ps1
    if ($setup -notin @('installed', 'already-installed')) { throw 'DirectX setup failed.' }
    $finalCoverage = @(Get-VerifiedCoverage)
    if (Compare-Object $effective $finalCoverage) { throw 'Effective coverage changed before game startup.' }
    foreach ($connection in Get-NetConnectionProfile) {
        $profile = $connection.NetworkCategory.ToString().Replace('DomainAuthenticated','Domain')
        if ((Get-NetFirewallProfile -PolicyStore ActiveStore -Name $profile).Enabled -ne 'True') {
            throw 'Firewall disabled on an active network profile.'
        }
    }
    "verified-$env:GITHUB_RUN_ID-$env:SOURCE_SHA" | py -3 -B "$source/guest_smoke.py"
    if ($LASTEXITCODE -ne 0) { throw 'Guest input smoke failed.' }
} finally {
    Remove-OwnedRules
}
