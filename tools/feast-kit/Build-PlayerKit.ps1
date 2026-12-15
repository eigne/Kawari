# Builds the player kit: target/feast-player-kit/ and target/feast-player-kit.zip.
# Send the zip to each player. Rebuild it after a HUD or data patch change.
#
# The kit holds the data patch tools, the built Feast HUD and the installer.
# The recovered pre-6.1 header textures are left out: they are game assets and
# are not distributed (players see everything but the match header).
param(
    # The server's address as players reach it (the host's Tailscale IP).
    [Parameter(Mandatory = $true)][string]$HostAddress,
    [switch]$NoBuild
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$out = Join-Path $root 'target\feast-player-kit'
$zip = "$out.zip"

if (!$NoBuild) {
    & dotnet build (Join-Path $root 'tools\feast-hud\Kawari.FeastHud.csproj') -c Release --nologo -v quiet
    if ($LASTEXITCODE -ne 0) { throw 'The HUD build failed.' }
}
$hudBuild = Join-Path $root 'tools\feast-hud\bin\Release\net10.0-windows'

if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Recurse -Force }
New-Item -ItemType Directory -Force (Join-Path $out 'patch'), (Join-Path $out 'hud') | Out-Null

Copy-Item (Join-Path $PSScriptRoot 'player\*') $out -Recurse
$readme = Join-Path $out 'README.md'
[IO.File]::WriteAllText($readme, [IO.File]::ReadAllText($readme).Replace('{{HOST}}', $HostAddress), [Text.UTF8Encoding]::new($false))
foreach ($tool in 'feast_map.py', 'prepare_feast_duty.py', 'install_feast_duty.py', 'feast_status.py') {
    Copy-Item (Join-Path $root "tools\feast-map\$tool") (Join-Path $out 'patch')
}
foreach ($file in 'Kawari.FeastHud.dll', 'Kawari.FeastHud.json', 'Kawari.FeastHud.deps.json', 'Kawari.FeastHud.pdb') {
    Copy-Item (Join-Path $hudBuild $file) (Join-Path $out 'hud')
}

if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path (Join-Path $out '*') -DestinationPath $zip
$size = (Get-Item $zip).Length / 1KB
Write-Output ("Player kit: {0} ({1:N0} KB)" -f $zip, $size)
