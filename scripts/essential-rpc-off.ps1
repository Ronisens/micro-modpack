# Micro Modpack: turn off Essential's own Discord status, once.
# Essential's Rich Presence replaces the pack's Simple Discord RPC status
# ("Playing Mechanical Mayhem Season 4"), so post-sync.bat runs this before
# each launch. It edits only the one setting in essential\config.toml and
# keeps every other Essential setting. essential-rpc-off.txt marks it done,
# so a player who turns Essential's status back on keeps their choice.
# Exit code is ignored by post-sync.bat; output goes to sync.log.
$ErrorActionPreference = 'Stop'
$stamp = 'essential-rpc-off.txt'
if (Test-Path $stamp) {
  '[post-sync] Essential Discord status: already turned off once - leaving it'
  exit 0
}
$cfg = 'essential\config.toml'
$table = '[quality_of_life.discord_integration]'
$setting = 'discord_rich_presence = false'
$enc = New-Object System.Text.UTF8Encoding($false)   # no BOM: TOML readers choke on it

$lines = New-Object System.Collections.Generic.List[string]
if (Test-Path $cfg) {
  foreach ($l in [IO.File]::ReadAllLines((Resolve-Path $cfg), $enc)) { $lines.Add($l) }
} else {
  New-Item -ItemType Directory -Force 'essential' | Out-Null
}

$start = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
  if ($lines[$i].Trim() -eq $table) { $start = $i; break }
}
if ($start -lt 0) {
  $lines.Add('')
  $lines.Add($table)
  $lines.Add($setting)
} else {
  $done = $false
  for ($i = $start + 1; $i -lt $lines.Count; $i++) {
    $t = $lines[$i].Trim()
    if ($t.StartsWith('[')) { break }
    if ($t -match '^discord_rich_presence\s*=') {
      $indent = $lines[$i] -replace '^(\s*).*$', '$1'
      $lines[$i] = $indent + $setting
      $done = $true
      break
    }
  }
  if (-not $done) { $lines.Insert($start + 1, $setting) }
}

[IO.File]::WriteAllLines((Join-Path (Get-Location) $cfg), $lines, $enc)
[IO.File]::WriteAllText((Join-Path (Get-Location) $stamp), "done`r`n", $enc)
'[post-sync] Essential Discord status turned off (Simple Discord RPC shows the MMS4 status)'
