# Server setup (OptiPlex Micro, Debian 13)

Everything here runs on the Micro. Nothing secret is in the repo: the
Discord webhook URL goes in `server/.env`, which git ignores.

## 0. Before the Micro arrives (on your PC)
Everything in Discord can be set up now (step 4 below), and the `.env` can
be filled in ahead of time:
1. Copy `.env.example` to a private folder on your PC (not inside the repo
   or anything synced to GitHub), rename it to `.env`, and fill it in.
2. Check it: `powershell -ExecutionPolicy Bypass -File test-discord.ps1 -EnvFile "C:\path\to\.env"`
   It posts a test message to each webhook and to the console channel, and
   checks the bot token, Message Content Intent, channel and user IDs.
3. On setup day, copy it over:
   `scp "C:\path\to\.env" USER@MICRO:/opt/micro-modpack/server/.env`

## 1. Install Docker, git and Tailscale
```
sudo apt update && sudo apt install -y git curl
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER     # log out and back in after this
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up                 # sign in with the hampterlegod@gmail.com tailnet
```
Don't tag the Micro in Tailscale: tagged machines can't be shared.

The compose file binds the game ports to the Micro's Tailscale IP
(100.116.159.59). Let Docker bind it even before Tailscale is up at boot:
```
echo 'net.ipv4.ip_nonlocal_bind = 1' | sudo tee /etc/sysctl.d/90-nonlocal-bind.conf
sudo sysctl --system
```
If the Micro is ever re-added to Tailscale and gets a new IP, change it in
docker-compose.yml (`tailscale ip -4`).

## 2. Get the files
```
sudo git clone https://github.com/Ronisens/micro-modpack /opt/micro-modpack
sudo chown -R $USER: /opt/micro-modpack
cd /opt/micro-modpack/server
cp .env.example .env && nano .env   # or copy the .env you made in step 0
```

## 3. Start the server
```
docker compose up -d --build        # --build the first time (and after bot changes)
docker compose logs -f mc           # first start downloads NeoForge + mods; Ctrl+C to stop watching
```
Pack changes are picked up on the next restart: `docker compose restart mc`.

## 4. Discord

**Status and logs (webhooks).** In each channel: Edit Channel > Integrations >
Webhooks > New Webhook > Copy Webhook URL. Put the status channel's URL in
`DISCORD_WEBHOOK_URL` and, if you want joins/leaves in a separate logs
channel, that one in `DISCORD_LOG_WEBHOOK_URL`. Then:
```
python3 mc-status.py --dry-run      # prints what it would post, changes nothing
crontab -e                          # add this line:
* * * * * /usr/bin/python3 /opt/micro-modpack/server/mc-status.py
```
It posts only when something changes: starting, online, offline, or a
player joining/leaving.

**Console bot.** Lets the people in `CONSOLE_USER_IDS` run server commands
from one private channel (type `list`, `time set day`, `say hi`...; the
slash is optional). Anyone else who writes there gets a ⛔ reaction.
1. https://discord.com/developers/applications > New Application.
   **Bot** tab: Reset Token, paste it into `DISCORD_BOT_TOKEN`, and turn on
   **Message Content Intent**.
2. **OAuth2 > URL Generator**: scope `bot`; permissions View Channels,
   Send Messages, Read Message History, Add Reactions. Open the link and
   add the bot to your server.
3. Make a private channel for the console; give access to you, the editor
   and the bot.
4. Discord settings > Advanced > Developer Mode on. Right-click the channel
   > Copy Channel ID into `CONSOLE_CHANNEL_ID`; right-click each of you >
   Copy User ID into `CONSOLE_USER_IDS` (comma-separated).
5. `RCON_PASSWORD`: any long random string, e.g. the output of
   `openssl rand -hex 16`.
6. `docker compose up -d --build`

`stop` in the console channel shuts the server down and Docker starts it
again right away, which also pulls the latest pack from GitHub.

## 5. Share with friends
Tailscale admin console > Machines > the Micro > Share > invite each friend.
The tailnet policy only lets shared friends reach TCP 25565 (Minecraft) and
UDP 24454 (Simple Voice Chat). Friends connect to the Micro's Tailscale name.

There's no whitelist: anyone the Micro is shared with can join, and nobody
else can reach the ports. To keep someone out, `ban <name>` in the console
(and unshare the Micro in Tailscale). Don't forward 25565 on the router.
