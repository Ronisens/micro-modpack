# Checks the Discord settings in a .env file before the Micro exists.
# Run:  powershell -ExecutionPolicy Bypass -File test-discord.ps1 -EnvFile "C:\path\to\.env"
# Posts one test message to each webhook and to the console channel.
param([string]$EnvFile = (Join-Path $PSScriptRoot '.env'))

$ErrorActionPreference = 'Stop'
$script:failed = $false
function Ok($m)   { Write-Host "[ OK ] $m" -ForegroundColor Green }
function Bad($m)  { Write-Host "[FAIL] $m" -ForegroundColor Red; $script:failed = $true }
function Note($m) { Write-Host "[ -- ] $m" -ForegroundColor Yellow }

if (-not (Test-Path $EnvFile)) { Bad "No .env file at $EnvFile"; exit 1 }
$cfg = @{}
foreach ($line in Get-Content $EnvFile) {
    $l = $line.Trim()
    if ($l -and -not $l.StartsWith('#') -and $l.Contains('=')) {
        $k, $v = $l.Split('=', 2)
        $cfg[$k.Trim()] = $v.Trim().Trim('"').Trim("'")
    }
}
Write-Host "Checking $EnvFile`n"

# --- Webhooks ---
foreach ($name in 'DISCORD_WEBHOOK_URL', 'DISCORD_LOG_WEBHOOK_URL') {
    $url = $cfg[$name]
    if (-not $url) {
        if ($name -eq 'DISCORD_WEBHOOK_URL') { Bad "$name is empty" }
        else { Note "$name is empty (joins/leaves will go to the status channel)" }
        continue
    }
    try {
        $body = @{ username = 'Micro Server'; content = "Test from test-discord.ps1 ($name): this webhook works." } | ConvertTo-Json
        Invoke-RestMethod -Method Post -Uri $url -ContentType 'application/json' -Body $body | Out-Null
        Ok "$name posted a test message"
    } catch { Bad "$name didn't work: $($_.Exception.Message)" }
}

# --- Console bot ---
$token = $cfg['DISCORD_BOT_TOKEN']
if (-not $token) { Bad 'DISCORD_BOT_TOKEN is empty' }
else {
    $api = 'https://discord.com/api/v10'
    $h = @{ Authorization = "Bot $token"; 'User-Agent' = 'DiscordBot (https://github.com/Ronisens/micro-modpack, 1.0)' }
    $me = $null
    try { $me = Invoke-RestMethod -Uri "$api/users/@me" -Headers $h; Ok "Bot token works (bot: $($me.username))" }
    catch { Bad "Bot token rejected: $($_.Exception.Message)" }

    if ($me) {
        try {
            $app = Invoke-RestMethod -Uri "$api/applications/@me" -Headers $h
            # GATEWAY_MESSAGE_CONTENT (1<<18) or _LIMITED (1<<19)
            if ($app.flags -band 786432) { Ok 'Message Content Intent is on' }
            else { Bad 'Message Content Intent is OFF (Developer Portal > Bot > Message Content Intent)' }
        } catch { Bad "Couldn't read the bot's settings: $($_.Exception.Message)" }

        $channel = $cfg['CONSOLE_CHANNEL_ID']
        if (-not $channel) { Bad 'CONSOLE_CHANNEL_ID is empty' }
        else {
            try {
                $c = Invoke-RestMethod -Uri "$api/channels/$channel" -Headers $h
                Ok "Bot can see the console channel (#$($c.name))"
                $msg = @{ content = 'Test from test-discord.ps1: the console bot can post here. Commands will work once the server runs on the Micro.' } | ConvertTo-Json
                Invoke-RestMethod -Method Post -Uri "$api/channels/$channel/messages" -Headers $h -ContentType 'application/json' -Body $msg | Out-Null
                Ok 'Bot posted a test message in the console channel'
            } catch { Bad "Bot can't use channel $channel (wrong ID, or the bot isn't invited / allowed in it): $($_.Exception.Message)" }
        }

        $ids = @(($cfg['CONSOLE_USER_IDS'] -split '[,\s]+') | Where-Object { $_ })
        if ($ids.Count -eq 0) { Bad 'CONSOLE_USER_IDS is empty' }
        foreach ($id in $ids) {
            try { $u = Invoke-RestMethod -Uri "$api/users/$id" -Headers $h; Ok "Allowed user $id = $($u.username)" }
            catch { Bad "User ID $id not found" }
        }
    }
}

# --- RCON password ---
$pw = $cfg['RCON_PASSWORD']
if (-not $pw) {
    $suggest = -join ((1..32) | ForEach-Object { '{0:x}' -f (Get-Random -Maximum 16) })
    Bad "RCON_PASSWORD is empty. You can use this one: $suggest"
} elseif ($pw.Length -lt 12) { Bad 'RCON_PASSWORD is short; use at least 12 characters' }
else { Ok 'RCON_PASSWORD is set' }

Write-Host ''
if ($script:failed) { Write-Host 'Some checks failed (see above).' -ForegroundColor Red; exit 1 }
Write-Host 'Everything checks out. Copy this .env to the Micro on setup day.' -ForegroundColor Green
