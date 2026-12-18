#!/usr/bin/env bash
# Deploys the web app (/srv/beercs) and/or the CS server (/srv/cs) to a server
# with Docker Compose, from this working tree.
#
#   deploy/deploy.sh [web|cs|all]       (default: all)
#   deploy/deploy.sh console            CS server console (Ctrl-C detaches, the server keeps running)
#
# The server is set in deploy/deploy.env (see deploy.env.example) or with DEPLOY_HOST=...
#
# The first run creates each app's .env (and a self-signed certificate for the web app);
# later runs leave them, the game history and /srv/cs/local alone.
# Deploying restarts the app: don't run it mid-game.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
if [ -z "${DEPLOY_HOST:-}" ] && [ -f "$REPO/deploy/deploy.env" ]; then
    set -a; . "$REPO/deploy/deploy.env"; set +a
fi
HOST=${DEPLOY_HOST:?Set DEPLOY_HOST in deploy/deploy.env (see deploy.env.example)}
WS_URI=${VITE_WEBSOCKET_URI:-wss://$HOST:27016}

# Creates /srv/<app> owned by the deploy user
make_dir() {
    ssh "$HOST" "sudo install -d -o \$(id -u) -g \$(id -g) /srv/$1"
}

deploy_web() {
    echo "==> Web app -> $HOST:/srv/beercs"
    make_dir beercs
    ssh "$HOST" 'mkdir -p /srv/beercs/app /srv/beercs/tls /srv/beercs/history'
    rsync -a --delete \
        --exclude /node_modules/ --exclude /dist/ --exclude /history/ --exclude /tls/ \
        --exclude /.env --exclude '*.log' \
        "$REPO/server/" "$HOST:/srv/beercs/app/"
    rsync -a "$REPO/deploy/beercs/compose.yaml" "$HOST:/srv/beercs/"

    # Seed the game history once, from the repo
    if [ -z "$(ssh "$HOST" 'ls -A /srv/beercs/history')" ]; then
        echo "==> Seeding game history"
        rsync -a "$REPO/server/history/" "$HOST:/srv/beercs/history/"
    fi

    ssh "$HOST" HOST="$HOST" WS_URI="$WS_URI" bash -s <<'EOF'
set -e
cd /srv/beercs
if [ ! -f .env ]; then
    echo "==> Creating /srv/beercs/.env"
    cat > .env <<ENV
PORT_HTTP=27016
PORT_TCP=1337
VITE_WEBSOCKET_URI=$WS_URI
ENV
fi
if [ ! -f tls/cert.pem ]; then
    echo "==> Creating a self-signed certificate for $HOST"
    openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$HOST" \
        -addext "subjectAltName=DNS:$HOST,DNS:${HOST%%.*}" \
        -keyout tls/key.pem -out tls/cert.pem 2>/dev/null
fi
docker compose up -d --build
docker image prune -f >/dev/null
EOF
}

deploy_cs() {
    echo "==> CS server -> $HOST:/srv/cs"
    make_dir cs
    ssh "$HOST" 'mkdir -p /srv/cs/build /srv/cs/cstrike /srv/cs/local'
    rsync -a --delete "$REPO/deploy/cs/build/" "$HOST:/srv/cs/build/"
    rsync -a --delete "$REPO/cstrike/" "$HOST:/srv/cs/cstrike/"
    rsync -a "$REPO/deploy/cs/compose.yaml" "$HOST:/srv/cs/"

    ssh "$HOST" bash -s <<'EOF'
set -e
cd /srv/cs
if [ ! -f .env ]; then
    echo "==> Creating /srv/cs/.env"
    cat > .env <<ENV
MAXPLAYERS=32
SV_LAN=0
MAP=de_dust2
NOBEL_SERVER_HOST=127.0.0.1
RCON_PASSWORD=$(openssl rand -hex 12)
ENV
fi
# Recreate, so the plugin is recompiled and the configs reinstalled
docker compose up -d --build --force-recreate
docker image prune -f >/dev/null
EOF
}

case "${1:-all}" in
    web) deploy_web ;;
    cs)  deploy_cs ;;
    all) deploy_web; deploy_cs ;;
    # Ctrl-C detaches instead of stopping the server
    console) exec ssh -t "$HOST" docker attach --detach-keys=ctrl-c beercs-hlds ;;
    *)   echo "Usage: $0 [web|cs|all|console]" >&2; exit 1 ;;
esac
