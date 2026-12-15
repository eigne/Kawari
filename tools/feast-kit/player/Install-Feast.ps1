# Sets up this PC to play the Feast on a friend's Kawari server.
#
#   1. Checks the game is the supported build.
#   2. Applies the Feast client data patches (or completes them after a game
#      update replaced some pages). Keeps backups for -Restore.
#   3. Installs the Feast HUD plugin and turns on Dalamud in Astra.
#
# Run it with Install-Feast.cmd. Close the game and Astra first.
# -Restore undoes the data patches and unregisters the HUD.
param(
    [switch]$Restore,
    [string]$GamePath,
    [int]$ProfileNumber = -1,
    [switch]$Elevated
)
$ErrorActionPreference = 'Stop'

$SupportedBuild = '2026.11.25.0000.0000'
$Kit = $PSScriptRoot
$Data = Join-Path $env:LOCALAPPDATA 'KawariFeast'
$AstraState = Join-Path $env:LOCALAPPDATA 'State\astrastaterc'
$HudName = 'Kawari.FeastHud.dll'

function Say($text) { Write-Host $text -ForegroundColor Cyan }
function Done($text) { Write-Host "  OK  $text" -ForegroundColor Green }
function Fail($text) { throw $text }
function Stamp { Get-Date -Format 'yyyyMMdd-HHmmss' }

# --- Astra profiles -----------------------------------------------------------
# astrastaterc is an INI file: [profile-{id}] has Account= and GamePath[$e]=,
# [account-{id}] has Name= and FrontierServer=.
function Read-Astra {
    if (!(Test-Path -LiteralPath $AstraState)) {
        Fail "Astra isn't set up yet. Install Astra, add your account and download this server's configuration first (README, step 3)."
    }
    $groups = @{}; $current = $null
    foreach ($line in [IO.File]::ReadAllLines($AstraState)) {
        if ($line -match '^\[(.+)\]$') { $current = $Matches[1]; $groups[$current] = @{}; continue }
        if ($current -and $line -match '^([^=]+)=(.*)$') { $groups[$current][$Matches[1]] = $Matches[2] }
    }
    $profiles = @()
    foreach ($name in ($groups.Keys | Sort-Object)) {
        if ($name -notmatch '^profile-(.+)$') { continue }
        $p = $groups[$name]; $account = $p['Account']
        $a = if ($account) { $groups["account-$account"] } else { $null }
        $game = $p['GamePath[$e]']; if (!$game) { $game = $p['GamePath'] }
        $profiles += [pscustomobject]@{
            Group = $name; Account = $account
            AccountName = if ($a) { $a['Name'] } else { '' }
            Frontier = if ($a) { $a['FrontierServer'] } else { '' }
            GamePath = $game
        }
    }
    return $profiles
}

function Select-Profile($profiles) {
    if ($ProfileNumber -ge 0) {
        if ($ProfileNumber -ge $profiles.Count) { Fail "There is no Astra profile number $ProfileNumber." }
        return $profiles[$ProfileNumber]
    }
    # Profiles whose account was configured for a Kawari server (port 21058).
    $kawari = @($profiles | Where-Object { $_.Frontier -match ':21058' })
    if ($kawari.Count -eq 1) { return $kawari[0] }
    Write-Host ''
    Write-Host 'Astra profiles:'
    for ($i = 0; $i -lt $profiles.Count; $i++) {
        Write-Host ("  {0}: account '{1}', server {2}, game {3}" -f $i, $profiles[$i].AccountName, $profiles[$i].Frontier, $profiles[$i].GamePath)
    }
    if ($kawari.Count -eq 0) {
        Fail "No Astra account is set up for the Feast server yet. In Astra, set the account's Server URL and press Download Configuration (README, step 3), or run again with -ProfileNumber <number>."
    }
    Fail 'Several Astra profiles use a Kawari server. Run again with -ProfileNumber <number> from the list above.'
}

function Resolve-Game($astra) {
    $path = $GamePath
    if (!$path -and $astra) { $path = [Environment]::ExpandEnvironmentVariables(($astra.GamePath -replace '\$HOME', $env:USERPROFILE)) }
    if (!$path) { $path = 'C:\Program Files (x86)\SquareEnix\FINAL FANTASY XIV - A Realm Reborn' }
    $path = $path -replace '/', '\'
    if (Test-Path -LiteralPath (Join-Path $path 'game\ffxivgame.ver')) { $path = Join-Path $path 'game' }
    $ver = Join-Path $path 'ffxivgame.ver'
    if (!(Test-Path -LiteralPath $ver)) { Fail "Can't find the game at '$path'. Run again with -GamePath <folder containing 'game'>." }
    $build = (Get-Content -LiteralPath $ver -Raw).Trim()
    if ($build -ne $SupportedBuild) {
        Fail "Your game is version $build, but this kit is for $SupportedBuild. Update the game with the official launcher, or ask the host for a newer kit."
    }
    return (Resolve-Path -LiteralPath $path).Path
}

# --- Python -------------------------------------------------------------------
function Find-Python {
    $ErrorActionPreference = 'Continue'
    foreach ($candidate in @(@('py', '-3'), @('python'), @('python3'))) {
        $exe = Get-Command $candidate[0] -ErrorAction SilentlyContinue
        if (!$exe -or $exe.Source -match 'WindowsApps') { continue }  # Store stub
        $args0 = @($candidate | Select-Object -Skip 1)
        try { $v = & $exe.Source @args0 -c 'import sys; print(sys.version_info >= (3, 9))' 2>$null } catch { continue }
        if ($v -eq 'True') { return @($exe.Source) + $args0 }
    }
    Fail 'Python 3.9 or newer is needed for the data patches. Install it with:  winget install Python.Python.3.12  then run this again.'
}

function Invoke-Python($python, [string[]]$arguments) {
    # Python writes errors to stderr; with 'Stop', Windows PowerShell would throw on them.
    $ErrorActionPreference = 'Continue'
    $exe = $python[0]; $rest = @($python | Select-Object -Skip 1)
    $output = & $exe @rest @arguments 2>&1
    $code = $LASTEXITCODE
    # Answer: the last line Python printed (stderr warnings are not part of it).
    $stdout = @($output | Where-Object { $_ -isnot [Management.Automation.ErrorRecord] } | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    $errors = @($output | Where-Object { $_ -is [Management.Automation.ErrorRecord] } | ForEach-Object { $_.Exception.Message })
    return [pscustomobject]@{
        Code = $code
        Answer = if ($stdout.Count) { $stdout[-1] } else { '' }
        Text = (($stdout + $errors) -join "`n").Trim()
    }
}

function Patch-Tool($name) { Join-Path $Kit "patch\$name" }

function Move-Aside($dir) {
    if (Test-Path -LiteralPath $dir) { Rename-Item -LiteralPath $dir -NewName ((Split-Path $dir -Leaf) + '.old-' + (Stamp)) }
}

# --- Dalamud config -----------------------------------------------------------
function Set-HudRegistration($astra, [bool]$register) {
    $configDir = Join-Path $env:LOCALAPPDATA "astra\dalamud\$($astra.Account)"
    $configPath = Join-Path $configDir 'dalamud-config.json'
    $hudPath = Join-Path $Data "hud\$HudName"
    if (Test-Path -LiteralPath $configPath) {
        Copy-Item -LiteralPath $configPath -Destination "$configPath.before-feast-$(Stamp)"
        $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
    } elseif ($register) {
        New-Item -ItemType Directory -Force $configDir | Out-Null
        $config = [pscustomobject]@{}
    } else { return }

    # The list is either a plain array or Newtonsoft's {"$type", "$values"}.
    $locations = $config.DevPluginLoadLocations
    $wrapped = $locations -and $locations.PSObject.Properties['$values']
    $entries = if ($wrapped) { @($locations.'$values') } elseif ($locations) { @($locations) } else { @() }
    $entries = @($entries | Where-Object { $_ -and -not ("$($_.Path)" -like "*\$HudName") })
    if ($register) { $entries += [pscustomobject]@{ Path = $hudPath; IsEnabled = $true; Nickname = 'Feast HUD' } }
    if ($wrapped) { $locations.'$values' = $entries }
    else { $config | Add-Member -NotePropertyName DevPluginLoadLocations -NotePropertyValue $entries -Force }

    if (-not $config.DevPluginSettings) { $config | Add-Member -NotePropertyName DevPluginSettings -NotePropertyValue ([pscustomobject]@{}) -Force }
    foreach ($p in @($config.DevPluginSettings.PSObject.Properties | Where-Object { $_.Name -like "*\$HudName" })) {
        $config.DevPluginSettings.PSObject.Properties.Remove($p.Name)
    }
    if ($register) {
        $config.DevPluginSettings | Add-Member -NotePropertyName $hudPath -NotePropertyValue ([pscustomobject]@{
            StartOnBoot = $true; AutomaticReloading = $false; NotifyForErrors = $true }) -Force
    }
    $json = $config | ConvertTo-Json -Depth 64
    [IO.File]::WriteAllText($configPath, $json, [Text.UTF8Encoding]::new($false))
}

# Turns Dalamud on for the profile, on Astra's normal (stable) channel, which
# downloads the Dalamud build matching the current game.
function Enable-Dalamud($astra) {
    $text = [IO.File]::ReadAllText($AstraState)
    $pattern = '(?ms)^' + [regex]::Escape("[$($astra.Group)]") + '\r?\n.*?(?=^\[|\z)'
    $match = [regex]::Match($text, $pattern)
    if (!$match.Success) { Fail 'Could not find the Astra profile again; nothing changed.' }
    Copy-Item -LiteralPath $AstraState -Destination "$AstraState.before-feast-$(Stamp)"
    $group = $match.Value
    foreach ($pair in @(@('DalamudEnabled', 'true'), @('DalamudChannel', 'stable'))) {
        $group = [regex]::Replace($group, "(?m)^$($pair[0])=.*\r?\n?", '')
        $group = $group.TrimEnd() + "`r`n$($pair[0])=$($pair[1])`r`n"
    }
    $text = $text.Substring(0, $match.Index) + $group + "`r`n" + $text.Substring($match.Index + $match.Length).TrimStart()
    [IO.File]::WriteAllText($AstraState, $text, [Text.UTF8Encoding]::new($false))
}

# --- Main -----------------------------------------------------------------------
try {
    foreach ($process in 'ffxiv_dx11', 'astra') {
        if (Get-Process $process -ErrorAction SilentlyContinue) { Fail "Close $process first, then run this again." }
    }
    $profiles = @(Read-Astra)
    if ($profiles.Count -eq 0) { Fail 'Astra has no profiles yet. Open Astra once and add your account (README, step 3).' }
    $astra = Select-Profile $profiles
    $game = Resolve-Game $astra
    Say "Astra account: $($astra.AccountName)"
    Say "Game: $game"

    # The game is usually under Program Files: patching it needs administrator
    # rights. Ask once, for the whole run.
    $probe = Join-Path $game ".feast-write-test-$PID"
    $writable = $true
    try { [IO.File]::WriteAllText($probe, ''); Remove-Item -LiteralPath $probe } catch { $writable = $false }
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (!$writable -and !$admin) {
        Say 'Patching the game needs administrator rights; Windows will ask you.'
        $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Elevated', '-GamePath', "`"$game`"", '-ProfileNumber', [array]::IndexOf($profiles, $astra))
        if ($Restore) { $arguments += '-Restore' }
        $child = Start-Process powershell.exe -Verb RunAs -ArgumentList $arguments -Wait -PassThru
        exit $child.ExitCode
    }

    $python = @(Find-Python)
    New-Item -ItemType Directory -Force (Join-Path $Data 'backups') | Out-Null
    $mapDir = Join-Path $Data 'backups\map'
    $dutyDir = Join-Path $Data 'backups\duty'

    if ($Restore) {
        Say 'Restoring the original game data...'
        if (Test-Path -LiteralPath (Join-Path $dutyDir 'manifest.json')) {
            $r = Invoke-Python $python @((Patch-Tool 'install_feast_duty.py'), '--restore', '--output', $dutyDir)
            if ($r.Code -ne 0) { Fail "Restoring the duty rows failed:`n$($r.Text)" }
            Done 'Duty rows restored.'
        }
        if (Test-Path -LiteralPath (Join-Path $mapDir 'patch.json')) {
            $r = Invoke-Python $python @((Patch-Tool 'feast_map.py'), 'restore', '--output', $mapDir)
            if ($r.Code -ne 0) { Fail "Restoring the territory row failed:`n$($r.Text)" }
            Done 'Territory row restored.'
        }
        Set-HudRegistration $astra $false
        Done 'Feast HUD unregistered from Dalamud.'
        Say 'Done. Your game data is back to normal.'
    } else {
        Say 'Checking the Feast data patches...'
        $status = Invoke-Python $python @((Patch-Tool 'feast_status.py'), '--game', $game)
        if ($status.Code -ne 0) { Fail "Could not read the game data:`n$($status.Text)" }
        if ($status.Answer -notin 'none', 'map', 'duty') { Fail "Unexpected patch status:`n$($status.Text)" }
        if ($status.Answer -eq 'none') {
            Move-Aside $mapDir
            $r = Invoke-Python $python @((Patch-Tool 'feast_map.py'), 'prepare', '--game', $game, '--output', $mapDir)
            if ($r.Code -ne 0) { Fail "Preparing the territory patch failed:`n$($r.Text)" }
            $r = Invoke-Python $python @((Patch-Tool 'feast_map.py'), 'install', '--output', $mapDir)
            if ($r.Code -ne 0) { Fail "Installing the territory patch failed:`n$($r.Text)" }
            Done 'Territory row patched.'
        } else { Done 'Territory row already patched.' }
        if ($status.Answer -ne 'duty') {
            Move-Aside $dutyDir
            $r = Invoke-Python $python @((Patch-Tool 'prepare_feast_duty.py'), '--game', $game, '--output', $dutyDir)
            if ($r.Code -ne 0) { Fail "Preparing the duty patch failed:`n$($r.Text)" }
            if (!(Test-Path -LiteralPath (Join-Path $dutyDir 'manifest.json'))) { Fail "The duty patch tool prepared nothing:`n$($r.Text)" }
            $r = Invoke-Python $python @((Patch-Tool 'install_feast_duty.py'), '--output', $dutyDir)
            if ($r.Code -ne 0) { Fail "Installing the duty patch failed:`n$($r.Text)" }
            Done 'Duty rows patched.'
        } else { Done 'Duty rows already patched.' }

        $hudDir = Join-Path $Data 'hud'
        New-Item -ItemType Directory -Force $hudDir | Out-Null
        Copy-Item -Path (Join-Path $Kit 'hud\*') -Destination $hudDir -Recurse -Force
        Done "Feast HUD copied to $hudDir"
        Set-HudRegistration $astra $true
        Done 'Feast HUD registered with Dalamud.'
        Enable-Dalamud $astra
        Done 'Dalamud turned on in Astra (stable channel).'
        Write-Host ''
        Say 'All set. Open Astra and log in. The first launch downloads Dalamud, which can take a minute.'
    }
    $exitCode = 0
} catch {
    Write-Host ''
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
    $exitCode = 1
}
if ($Elevated) { Read-Host 'Press Enter to close this window' | Out-Null }
exit $exitCode
