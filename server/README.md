# Server setup (OptiPlex Micro, Debian 13)

Everything here runs on the Micro. Nothing secret is in the repo: the
Discord webhook URL goes in `server/.env`, which git ignores.

## 1. Install Docker, git and Tailscale
```
sudo apt update && sudo apt install -y git curl
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER     # log out and back in after this
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up                 # sign in with the hampterlegod@gmail.com tailnet
```
Don't tag the Micro in Tailscale: tagged machines can't be shared.

## 2. Get the files
```
sudo git clone https://github.com/Ronisens/micro-modpack /opt/micro-modpack
sudo chown -R $USER: /opt/micro-modpack
cd /opt/micro-modpack/server
cp .env.example .env && nano .env   # paste the Discord webhook URL
```

## 3. Start the server
```
docker compose up -d
docker compose logs -f mc           # first start downloads NeoForge + mods; Ctrl+C to stop watching
```
Pack changes are picked up on the next restart: `docker compose restart mc`.

## 4. Discord status
```
python3 mc-status.py --dry-run      # prints what it would post, changes nothing
crontab -e                          # add this line:
* * * * * /usr/bin/python3 /opt/micro-modpack/server/mc-status.py
```
It posts only when something changes: starting, online, offline, or a
player joining/leaving.

## 5. Share with friends
Tailscale admin console > Machines > the Micro > Share > invite each friend.
The tailnet policy only lets shared friends reach TCP 25565 (Minecraft) and
UDP 24454 (Simple Voice Chat). Friends connect to the Micro's Tailscale name.
