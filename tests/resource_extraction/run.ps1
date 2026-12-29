param(
    [Parameter(Mandatory)][string]$ByondBin,
    [ValidateSet('tests/resource_extraction/probe.dm','tests/medicine_items/probe.dm','tests/petroleum_lifecycle/probe.dm','tests/petroleum_lifecycle/offshore_probe.dm','tests/petroleum_lifecycle/land_probe.dm','tests/hydraulic_fracturing/probe.dm','tests/automated_sifting/probe.dm','tests/mining_yields/probe.dm','tests/resource_extraction/digging_probe.dm','tests/stone_crushing/probe.dm','tests/hydroponics/probe.dm','tests/elevation_climate/probe.dm','tests/weather_air/probe.dm','tests/weather_fronts/probe.dm','tests/weather_wind/probe.dm','tests/weather_precip/probe.dm','tests/weather_fog/probe.dm','tests/crop_frost/probe.dm','tests/synthetic_fuel/probe.dm','tests/snowfall_depth/probe.dm','tests/landing_craft/ramp_probe.dm','tests/feels_like/probe.dm','tests/weather_instruments/probe.dm','tests/world_calendar/probe.dm','tests/weather_shared/probe.dm','tests/factory_automation/probe.dm','tests/factory_automation/belts_probe.dm','tests/factory_automation/routing_probe.dm','tests/factory_automation/machines_probe.dm','tests/ecology_spawning/probe.dm','tests/ecology_spawning/freeze_probe.dm','tests/ecology_spawning/on_demand_probe.dm','tests/ecology_spawning/eco_offworld_probe.dm','tests/ecology_spawning/eco_perf_probe.dm','tests/flora_regrowth/probe.dm','tests/jungle_hiding/probe.dm','tests/factory_automation/fabricators_probe.dm','tests/factory_automation/logistics_probe.dm','tests/factory_automation/chemistry_probe.dm','tests/factory_automation/pipes_probe.dm','tests/factory_automation/vessel_probe.dm','tests/factory_automation/packaging_probe.dm','tests/factory_automation/meter_probe.dm','tests/factory_automation/plating_probe.dm','tests/gilding_dish/probe.dm','tests/factory_automation/tanning_probe.dm','tests/liminal_mode/probe.dm','tests/space_settlement/probe.dm','tests/space_settlement/home_pad_probe.dm','tests/wildlife_spawner/probe.dm','tests/aircraft/probe.dm','tests/save_policy/material_recipes_probe.dm','tests/aircraft/radar_scope_scene.dm','tests/train_edge/recovery_probe.dm','tests/ground_crossing/recovery_probe.dm','tests/ground_crossing/probe.dm','tests/vehicle_storage/probe.dm','tests/party_freight/probe.dm','tests/freight_abroad/probe.dm','tests/faction_away_travel/probe.dm','tests/faction_away_travel/hands_probe.dm','tests/faction_away_travel/truck_probe.dm','tests/faction_away_travel/truck_far_probe.dm','tests/faction_away_travel/truck_home_probe.dm','tests/faction_away_travel/truck_stuck_probe.dm','tests/faction_away_travel/ship_probe.dm','tests/faction_away_travel/plane_probe.dm','tests/faction_away_travel/plane_far_probe.dm','tests/pigeon_post/probe.dm','tests/pigeon_post/abroad_probe.dm','tests/specialist_traders/probe.dm','tests/safehouse_rooms/probe.dm','tests/submarine/probe.dm','tests/vehicle_breaches/probe.dm','tests/vehicle_wear/probe.dm','tests/vehicle_body_parts/probe.dm','tests/vehicle_electrics/probe.dm','tests/vehicle_part_locks/probe.dm','tests/vehicle_part_groups/probe.dm','tests/vehicle_panels/probe.dm','tests/spring_gun/probe.dm','tests/vehicle_inspection/probe.dm','tests/vehicle_wheel_upgrades/probe.dm','tests/vehicle_conversions/probe.dm','tests/aircraft_maintenance/probe.dm','tests/airship_maintenance/probe.dm','tests/naval_carrier/probe.dm','tests/naval_carrier/island_storey_probe.dm','tests/naval_carrier/lower_storey_probe.dm','tests/naval_carrier/second_deck_probe.dm','tests/naval_carrier/deck_lighting_probe.dm','tests/naval_carrier/berth_probe.dm','tests/naval_carrier/flight_deck_probe.dm','tests/naval_carrier/shipyard_probe.dm','tests/naval_carrier/damage_probe.dm','tests/naval_carrier/fitout_probe.dm','tests/naval_carrier/arming_probe.dm','tests/naval_carrier/slipway_probe.dm','tests/naval_carrier/boathouse_probe.dm','tests/naval_carrier/crossing_probe.dm','tests/naval_carrier/cargo_probe.dm','tests/naval_carrier/voyage_probe.dm','tests/naval_carrier/voyage_hold_probe.dm','tests/vehicle_projects/probe.dm','tests/harvest_skills/probe.dm','tests/naval_carrier/craft_probe.dm','tests/naval_carrier/papers_probe.dm','tests/naval_carrier/built_hull_probe.dm','tests/naval_carrier/frame_ship_crossing_probe.dm','tests/naval_carrier/hull_push_probe.dm','tests/naval_carrier/bilge_probe.dm','tests/naval_carrier/ports_probe.dm','tests/naval_carrier/upper_deck_probe.dm','tests/naval_carrier/hold_refit_probe.dm','tests/naval_carrier/draught_probe.dm','tests/naval_carrier/chart_probe.dm','tests/naval_carrier/hull_mfd_probe.dm','tests/naval_carrier/hull_course_probe.dm','tests/naval_carrier/harbour_approach_probe.dm','tests/naval_carrier/voyage_plan_probe.dm','tests/naval_carrier/wheel_mfd_probe.dm','tests/naval_carrier/deck_sawmill_probe.dm', 'tests/naval_carrier/ship_steer_probe.dm','tests/naval_carrier/sea_current_probe.dm','tests/naval_carrier/sea_bearings_probe.dm','tests/naval_carrier/sea_instruments_probe.dm','tests/naval_carrier/sea_shadows_probe.dm','tests/naval_carrier/ferry_probe.dm','tests/naval_carrier/freight_probe.dm','tests/naval_carrier/depot_jobs_probe.dm','tests/naval_carrier/standing_requests_probe.dm','tests/machine_parts/spares_probe.dm','tests/naval_carrier/open_sea_probe.dm','tests/orbit_world/spacecraft_probe.dm','tests/orbit_world/multideck_ship_probe.dm','tests/orbit_world/spacecraft_plan_probe.dm','tests/orbit_world/sites_probe.dm','tests/orbit_world/drift_probe.dm','tests/naval_carrier/mines_probe.dm','tests/naval_carrier/degaussing_probe.dm','tests/naval_carrier/sweeping_probe.dm','tests/naval_carrier/torpedo_probe.dm','tests/vehicle_tow/probe.dm','tests/vehicle_carry/probe.dm','tests/vehicle_wrecks/probe.dm','tests/vehicle_joints/probe.dm','tests/early_vehicles/probe.dm','tests/vehicle_papers/probe.dm','tests/vehicle_papers/assembly_probe.dm','tests/vehicle_papers/tank_crew_probe.dm','tests/vehicle_papers/vehicle_mfd_probe.dm','tests/vehicle_papers/sheet_probe.dm','tests/vehicle_papers/sheet_works_probe.dm','tests/vehicle_papers/sheet_projects_probe.dm','tests/vehicle_papers/weights_probe.dm','tests/vehicle_papers/balance_probe.dm','tests/vehicle_papers/parity_probe.dm','tests/airship_sheets/probe.dm','tests/airship_hull/voyage_probe.dm','tests/airship_hull/air_mfd_probe.dm','tests/rocket_plans/probe.dm','tests/rocket_plans/works_probe.dm','tests/rocket_plans/reuse_probe.dm','tests/rocket_plans/missions_probe.dm','tests/train_draught/probe.dm','tests/vehicle_load/probe.dm','tests/aluminium/probe.dm','tests/draft_carriage/probe.dm','tests/foraging/probe.dm','tests/ore_extraction_kit/probe.dm','tests/rubber_tapping/probe.dm','tests/resin/probe.dm','tests/silk/probe.dm','tests/treated_cloth/probe.dm','tests/lacquer/probe.dm','tests/resin_laminate/probe.dm','tests/particle_board/probe.dm','tests/fiberglass/probe.dm','tests/antarctic_frontier/probe.dm','tests/underwater_bases/probe.dm','tests/submarine/submersible_probe.dm','tests/naval_carrier/diving_probe.dm','tests/naval_carrier/sub_storeys_probe.dm','tests/naval_carrier/sea_storey_dive_probe.dm','tests/naval_carrier/sea_storey_habitat_probe.dm','tests/vehicle_upkeep/probe.dm','tests/train_inspection/probe.dm','tests/naval_carrier/inspect_ship_probe.dm','tests/orbit_world/spacecraft_upkeep_probe.dm','tests/lander_upkeep/probe.dm','tests/landing_party/probe.dm','tests/landing_party/perf_probe.dm','tests/landing_party/mars_hazards_probe.dm','tests/landing_party/survival_probe.dm','tests/landing_party/persistence_probe.dm','tests/landing_party/multilander_probe.dm','tests/lander_kettle/probe.dm','tests/loom/probe.dm','tests/factory_automation/shaft_probe.dm','tests/orbit_world/docking_view_probe.dm','tests/orbit_world/orbit_panel_probe.dm','tests/orbit_world/spacecraft_docking_probe.dm','tests/wild_forage/probe.dm','tests/submarine/sea_life_probe.dm','tests/submarine/crew_stations_probe.dm','tests/submarine/hull_damage_probe.dm','tests/deep_crew/mode_probe.dm','tests/vehicle_speed_calibration/probe.dm')]
    [string]$Probe = 'tests/resource_extraction/probe.dm'
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$pin = Get-Content -LiteralPath (Join-Path $repo 'tools/byond/version.json') -Raw | ConvertFrom-Json
$versionPattern = [regex]::Escape($pin.version)
$versionParts = $pin.version.Split('.')
$prefix = '.resource_probe_' + [guid]::NewGuid().ToString('N')
$temporary = Join-Path ([IO.Path]::GetTempPath()) ('civ13-resource-' + [guid]::NewGuid())
$runtime = $null
$options = @{}
if ($IsWindows -or $env:OS -eq 'Windows_NT') { $options.WindowStyle = 'Hidden' }
$compilerName = if ($options.Count) { 'dm.exe' } else { 'DreamMaker' }
$daemonName = if ($options.Count) { 'dd.exe' } else { 'DreamDaemon' }
New-Item -ItemType Directory -Path $temporary | Out-Null
Push-Location -LiteralPath $repo
try {
    $commit = git rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw 'Cannot determine source revision' }
    $dirty = git status --porcelain
    if ($LASTEXITCODE -ne 0) { throw 'Cannot determine dirty source state' }
    $world = Get-Content -LiteralPath 'code/world.dm' -Raw
    $world = $world.Replace('/world/New()', '/world/proc/unused_resource_startup()')
    $offset = $world.IndexOf('/world/proc/unused_resource_startup()')
    $world = [regex]::new('(?m)^\t\.\.\(\)\r?$').Replace($world, '', 1, $offset)
    $world = $world.Replace('/datum/global_init/New()', "/datum/global_init/New()`n`treturn")
    [IO.File]::WriteAllText((Join-Path $repo ($prefix + '_world.dm')), $world)
    $globals = Get-Content -LiteralPath 'code/controllers/mc/globals.dm' -Raw
    $globals = $globals.Replace('/datum/controller/global_vars/New()', "/datum/controller/global_vars/New()`n`tGLOB = src`n`treturn")
    [IO.File]::WriteAllText((Join-Path $repo ($prefix + '_globals.dm')), $globals)
    $source = Get-Content -LiteralPath 'civ13.dme' -Raw
    $source = $source.Replace('code\world.dm', $prefix + '_world.dm').Replace('code\controllers\mc\globals.dm', $prefix + '_globals.dm')
    $source = [regex]::Replace($source, '(?m)^#include ".*\.dmm"\s*$', '')
    if ($Probe -eq 'tests/resource_extraction/digging_probe.dm') {
        # Adapt only action waits; execute the complete production attackby body.
        $digging = Get-Content -LiteralPath 'code/game/turfs/floor_attackby.dm' -Raw
        $digging = $digging.Replace('do_after(', 'digging_probe_wait(')
        [IO.File]::WriteAllText((Join-Path $repo ($prefix + '_mining.dm')), $digging)
        $source = $source.Replace('code\game\turfs\floor_attackby.dm', $prefix + '_mining.dm')
    }
    if ($Probe -eq 'tests/mining_yields/probe.dm') {
        # Only deterministic RNG calls in the production mining body are adapted.
        $mining = Get-Content -LiteralPath 'code/game/turfs/floor_attackby.dm' -Raw
        $begin = $mining.IndexOf('/turf/proc/mining_proc(')
        $end = $mining.IndexOf('/turf/floor/dirt/underground/attack_hand(', $begin)
        if ($begin -lt 0 -or $end -le $begin) { throw 'Mining adapter boundaries missing' }
        $body = $mining.Substring($begin, $end - $begin)
        $body = [regex]::Replace($body, '\bprob\(', 'yield_prob(')
        $body = [regex]::Replace($body, '\brand\(', 'yield_rand(')
        $mining = $mining.Substring(0, $begin) + $body + $mining.Substring($end)
        [IO.File]::WriteAllText((Join-Path $repo ($prefix + '_mining.dm')), $mining)
        $source = $source.Replace('code\game\turfs\floor_attackby.dm', $prefix + '_mining.dm')
    }
    [IO.File]::WriteAllText((Join-Path $repo ($prefix + '.dme')), $source + "`n#include `"$Probe`"`n")
    $build = & (Join-Path $ByondBin $compilerName) -max_errors 0 ($prefix + '.dme') 2>&1
    $build | Tee-Object -FilePath (Join-Path $temporary 'compile.log')
    if ($LASTEXITCODE -ne 0 -or ($build -join "`n") -notmatch '0 errors, 0 warnings' -or ($build -join "`n") -notmatch "(?m)^DM compiler version $versionPattern\r?$") { throw 'Pinned probe compile failed' }
    foreach ($extension in @('.dmb','.rsc')) { Copy-Item -LiteralPath ($prefix + $extension) -Destination (Join-Path $temporary ('probe' + $extension)) }
    Copy-Item -LiteralPath 'config' -Destination $temporary -Recurse
    [IO.File]::WriteAllText((Join-Path $temporary 'source-state.txt'), "commit=$commit`ndirty=$dirty")
    $runtime = Start-Process -FilePath (Join-Path $ByondBin $daemonName) -ArgumentList @('probe.dmb', '0', '-invisible', '-close', '-trusted', '-params', "tested_commit=$commit", '-log', 'runtime.log') -WorkingDirectory $temporary -PassThru @options
    # 60 s: the mining-yields matrix (13 ore rolls, every era) runs close to 30 s on hosted runners.
    # A whole voyage or flight takes longer than the others.
    $limit = if ($Probe -match '^tests/faction_away_travel/(ship|plane|plane_far)_probe\.dm$') { 300000 } else { 60000 }
    $timedOut = !$runtime.WaitForExit($limit)
    if ($timedOut) { Stop-Process -Id $runtime.Id; $runtime.WaitForExit() }
    # A probe that stops without its result shows why: the tail of its runtime log.
    if ($timedOut -or !(Test-Path -LiteralPath (Join-Path $temporary 'result.json'))) {
        $logPath = Join-Path $temporary 'runtime.log'
        if (Test-Path -LiteralPath $logPath) { $lines = @(Get-Content -LiteralPath $logPath); Write-Output "Runtime log: $($lines.Count) lines, $(@($lines | Where-Object { $_ -like 'PASS:*' }).Count) passes, $(@($lines | Where-Object { $_ -like 'FAIL:*' }).Count) failures"; $lines | Select-Object -Last 160 | Write-Output }
        Write-Output "Probe exit code: $($runtime.ExitCode)"
        if ($timedOut) { throw 'Task-owned probe timed out' } else { throw 'Task-owned probe stopped without a result' }
    }
    $result = Get-Content -LiteralPath (Join-Path $temporary 'result.json') -Raw | ConvertFrom-Json
    $runtimeLog = Get-Content -LiteralPath (Join-Path $temporary 'runtime.log') -Raw
    Write-Output $runtimeLog
    $result | ConvertTo-Json -Compress
    if ($runtime.ExitCode -ne 0 -or ($result.failures -ne 0) -or $result.runtime_error -or $runtimeLog -match 'runtime error' -or $result.commit -ne $commit -or $result.byond_version -ne [int]$versionParts[0] -or $result.byond_build -ne [int]$versionParts[1]) { throw 'Production-path extraction probe failed' }
} finally {
    if ($runtime -and !$runtime.HasExited) { Stop-Process -Id $runtime.Id; $runtime.WaitForExit() }
    foreach ($extension in @('.dme','_world.dm','_globals.dm','_mining.dm','.dmb','.rsc')) {
        $target = Join-Path $repo ($prefix + $extension)
        if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Force }
    }
    Pop-Location
    Write-Output "Retained isolated evidence: $temporary"
}
