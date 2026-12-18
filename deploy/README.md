# Deploying

`deploy.sh` deploys the web app and the CS 1.6 server to a Linux server with Docker
Compose, straight from your working tree. The server needs Docker, rsync, openssl and
sudo, and your ssh user must be in the `docker` group.

```sh
cp deploy/deploy.env.example deploy/deploy.env   # set DEPLOY_HOST
deploy/deploy.sh            # both
deploy/deploy.sh web        # web app only  -> /srv/beercs
deploy/deploy.sh cs         # CS server only -> /srv/cs (recompiles nobel.sma)
deploy/deploy.sh console    # CS server console; Ctrl-C detaches, the server keeps running
```

Deploying restarts the app, so don't do it mid-game. The first CS deploy downloads HLDS
(~600 MB) and takes a while; after that it takes seconds.

## Files on the server

Created on the first deploy, then never touched by `deploy.sh`:

| Path | What |
| --- | --- |
| `/srv/beercs/.env` | Web app settings: ports, `VITE_WEBSOCKET_URI` (rebuild after changing it) |
| `/srv/beercs/tls/` | `cert.pem`/`key.pem`; a self-signed one is made if missing |
| `/srv/beercs/history/` | Game history, seeded once from `server/history` |
| `/srv/cs/.env` | `MAXPLAYERS`, `SV_LAN`, `MAP`, `RCON_PASSWORD` (random by default) |
| `/srv/cs/local/` | Overrides for the repo's `cstrike/`: `users.ini` (admins), any `.cfg` |

Example admin in `/srv/cs/local/users.ini`:

```
"STEAM_0:1:12345678" "" "abcdefghijklmnopqrstuv" "ce"
```

## Ports

- UDP 27015: the game (forward it for internet play)
- TCP 27016: the web app (HTTPS and WebSocket)
- UDP/TCP 1337: events from the plugin to the web app. Keep it closed to the internet,
  or anyone can send fake game events.

To put the web app online behind nginx, see `nginx/beercs.conf.example`.
