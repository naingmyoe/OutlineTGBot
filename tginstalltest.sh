cat << 'INSTALLER' > /root/installtest.sh
#!/bin/bash

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}=== VPN Shop Full Backend Installer (Outline + Dynamic ssconf + Dynamic Hiddify /sub/:token + Inline Mini Web Switch Server + Auth + Reseller + Backup/Restore) ===${NC}"

if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}Please run as root${NC}"
  exit 1
fi


# ============ VPN SHOP MAIN SETUP (Domain / Port / Nginx / SSL) ============
CONF_DIR=/etc/vpnshop
CONF_FILE=$CONF_DIR/vpnshop.env
die() { echo -e "${RED}ERROR: $1${NC}"; exit 1; }

# Re-run: reuse saved answers. Delete $CONF_FILE to be asked again.
if [ -f "$CONF_FILE" ]; then
    . "$CONF_FILE"
    echo -e "${YELLOW}Using saved settings from $CONF_FILE${NC}"
fi

UPDATE=0
if [ -f "$CONF_FILE" ] && [ -x /usr/local/bin/vpnshop-nginx ] && command -v pm2 >/dev/null \
   && [ -f "/etc/letsencrypt/live/$MAIN_DOMAIN/fullchain.pem" ] \
   && [ -f "/etc/letsencrypt/live/$KEY_DOMAIN/fullchain.pem" ] \
   && [ -f "/etc/letsencrypt/live/$API_DOMAIN/fullchain.pem" ] \
   && [ -f /root/vpn-shop/config.json ]; then
    UPDATE=1
    echo -e "${GREEN}Install ပြီးသားဖြစ်၍ Update သာ လုပ်ပါမည်${NC}"
fi

ask_domain() { # VAR "label"
    local val="${!1}"
    while ! [[ "$val" =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]]; do
        read -r -p "$2: " val < /dev/tty || die "No terminal for input"
        val=$(echo "$val" | tr 'A-Z' 'a-z' | sed -E 's#^https?://##; s#/.*$##; s#[[:space:]]##g')
    done
    printf -v "$1" '%s' "$val"
}
valid_port() { [[ "$1" =~ ^[1-9][0-9]{0,4}$ ]] && [ "$1" -le 65535 ]; }

ask_domain MAIN_DOMAIN "1) Main Website Domain (e.g. example.com)"
ask_domain KEY_DOMAIN  "2) Mini Web + Outline Key Domain (e.g. key.example.com)"
ask_domain API_DOMAIN  "3) Backend API Domain (e.g. api.example.com)"
[ "$MAIN_DOMAIN" != "$KEY_DOMAIN" ] && [ "$MAIN_DOMAIN" != "$API_DOMAIN" ] && [ "$KEY_DOMAIN" != "$API_DOMAIN" ] \
    || die "Domain 3 ခုလုံး မတူရပါ"

APP_PORT=${APP_PORT:-3000}
SSH_PORTS=$( (sshd -T 2>/dev/null | awk '$1=="port"{print $2}'; echo "${SSH_CONNECTION:-}" | awk '{print $4}') | grep -E '^[0-9]+$' | sort -u | tr '\n' ' ')
SSH_PORTS=${SSH_PORTS:-22}

port_reserved() { # port
    [ "$1" = 80 ] && return 0
    [ "$1" = "$APP_PORT" ] && return 0
    [[ " $SSH_PORTS " == *" $1 "* ]] && return 0
    return 1
}
while ! valid_port "$HTTPS_PORT" || port_reserved "$HTTPS_PORT"; do
    read -r -p "4) Nginx HTTPS Port (443 / 8443 / 9443 / custom): " HTTPS_PORT < /dev/tty || die "No terminal for input"
done

# Outline ports are only used to open the firewall. Nginx never listens on them.
ask_outline() { # VAR "label"
    [ -n "${!1+x}" ] && return
    local val
    while true; do
        read -r -p "$2 (Enter = ကျော်မည်): " val < /dev/tty || die "No terminal for input"
        [ -z "$val" ] && break
        valid_port "$val" && [ "$val" != "$HTTPS_PORT" ] && ! port_reserved "$val" && break
        echo "Port မှားနေသည် သို့မဟုတ် Nginx/SSH/App Port နှင့် တိုက်နေသည်"
    done
    printf -v "$1" '%s' "$val"
}
ask_outline OUTLINE_KEY_PORT "5) Outline Access Key Port (ဤ VPS တွင် Outline ရှိမှ)"
ask_outline OUTLINE_API_PORT "6) Outline Management API Port (ဤ VPS တွင် Outline ရှိမှ)"
if [ -z "${LE_EMAIL+x}" ]; then read -r -p "7) Let's Encrypt Email (Enter = ကျော်မည်): " LE_EMAIL < /dev/tty; fi

if [ "$UPDATE" = 0 ]; then
echo -e "${YELLOW}Installing packages...${NC}"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y || die "apt update failed"
apt-get install -y curl ca-certificates gnupg nginx certbot ufw || die "apt install failed"
if ! command -v node >/dev/null || [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 18 ]; then
    curl -fsSL https://deb.nodesource.com/setup_22.x | bash - || die "NodeSource setup failed"
    apt-get install -y nodejs || die "Node.js install failed"
fi
command -v pm2 >/dev/null || npm install -g pm2 || die "pm2 install failed"

if ss -lntpH "( sport = :$HTTPS_PORT )" | grep -v nginx | grep -q .; then
    die "Port $HTTPS_PORT ကို အခြား Program သုံးနေပါသည်"
fi

SERVER_IP=$(curl -4 -s --max-time 10 ifconfig.me)
for d in "$MAIN_DOMAIN" "$KEY_DOMAIN" "$API_DOMAIN"; do
    ips=$(getent ahostsv4 "$d" | awk '{print $1}' | sort -u | tr '\n' ' ')
    if [[ " $ips " != *" $SERVER_IP "* ]]; then
        echo -e "${YELLOW}WARNING: $d -> ${ips:-DNS မရှိ} (VPS IP: $SERVER_IP)${NC}"
        read -r -p "ဆက်လုပ်မလား? (y/N): " yn < /dev/tty
        [[ "$yn" =~ ^[Yy]$ ]] || die "DNS A record ကို ပြင်ပြီး ပြန် run ပါ"
    fi
done

fi

mkdir -p $CONF_DIR /var/www/html/admin /var/www/html/mini /var/www/letsencrypt
cat > $CONF_FILE <<CONF
MAIN_DOMAIN="$MAIN_DOMAIN"
KEY_DOMAIN="$KEY_DOMAIN"
API_DOMAIN="$API_DOMAIN"
HTTPS_PORT="$HTTPS_PORT"
APP_PORT="$APP_PORT"
SSH_PORTS="$SSH_PORTS"
OUTLINE_KEY_PORT="$OUTLINE_KEY_PORT"
OUTLINE_API_PORT="$OUTLINE_API_PORT"
LE_EMAIL="$LE_EMAIL"
SERVER_IP="$SERVER_IP"
CONF
chmod 600 $CONF_FILE

if [ "$UPDATE" = 0 ]; then
echo -e "${YELLOW}Firewall...${NC}"
for p in $SSH_PORTS; do ufw allow $p/tcp || die "ufw failed"; done
ufw allow 80/tcp
ufw allow $HTTPS_PORT/tcp
[ -n "$OUTLINE_KEY_PORT" ] && { ufw allow $OUTLINE_KEY_PORT/tcp; ufw allow $OUTLINE_KEY_PORT/udp; }
[ -n "$OUTLINE_API_PORT" ] && ufw allow $OUTLINE_API_PORT/tcp
ufw --force enable || die "ufw enable failed"
fi

# ---------- Nginx generator (also used by Web/Mini installers and Panel port change) ----------
cat > /usr/local/bin/vpnshop-nginx <<'NGXGEN'
#!/bin/bash
# usage: vpnshop-nginx [--http-only] [--port N]
CONF_FILE=/etc/vpnshop/vpnshop.env
. $CONF_FILE || exit 1
HTTP_ONLY=0; NEW_PORT=""
while [ $# -gt 0 ]; do
    case "$1" in
        --http-only) HTTP_ONLY=1 ;;
        --port) NEW_PORT="$2"; shift ;;
    esac
    shift
done
OLD_PORT=$HTTPS_PORT
if [ -n "$NEW_PORT" ]; then
    [[ "$NEW_PORT" =~ ^[1-9][0-9]{0,4}$ ]] && [ "$NEW_PORT" -le 65535 ] || { echo "Invalid port" >&2; exit 2; }
    for p in 80 $APP_PORT $SSH_PORTS $OUTLINE_KEY_PORT $OUTLINE_API_PORT; do
        [ "$NEW_PORT" = "$p" ] && { echo "Port $p is reserved" >&2; exit 2; }
    done
    if ss -lntpH "( sport = :$NEW_PORT )" | grep -v nginx | grep -q .; then echo "Port in use" >&2; exit 2; fi
    HTTPS_PORT=$NEW_PORT
fi
SUFFIX=""; [ "$HTTPS_PORT" != 443 ] && SUFFIX=":$HTTPS_PORT"
V6=0; [ -s /proc/net/if_inet6 ] && V6=1
SITES=/etc/nginx/sites-available
BACKUP=$(mktemp -d)
cp $SITES/vpnshop-* $BACKUP/ 2>/dev/null

proxy() { # location
    cat <<VHOST
    location $1 {
        proxy_pass http://127.0.0.1:$APP_PORT$1;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$remote_addr;
        proxy_set_header X-Forwarded-Proto https;
    }
VHOST
}
body() { # main|key|api
    echo "    client_max_body_size 20m;"
    proxy /api/
    case "$1" in
        main)
            echo "    root /var/www/html;"
            echo "    index index.html;"
            echo "    location = / { return 302 /admin/; }"
            echo "    location /admin/ { try_files \$uri \$uri/ /admin/index.html; }"
            echo "    location / { return 404; }" ;;
        key)
            proxy /sub/
            proxy /ssconf/
            echo "    root /var/www/html;"
            echo "    index index.html;"
            echo "    location /mini/ { add_header Cache-Control no-cache; try_files \$uri \$uri/ /mini/index.html; }"
            echo "    location / { return 404; }" ;;
        api)
            proxy /sub/
            proxy /ssconf/
            echo "    location / { return 404; }" ;;
    esac
}
vhost() { # name domain
    {
        echo "server {"
        echo "    listen 80;"
        [ $V6 = 1 ] && echo "    listen [::]:80;"
        echo "    server_name $2;"
        echo "    location ^~ /.well-known/acme-challenge/ { root /var/www/letsencrypt; }"
        echo "    location / { return 301 https://$2$SUFFIX\$request_uri; }"
        echo "}"
        if [ $HTTP_ONLY = 0 ]; then
            echo "server {"
            echo "    listen $HTTPS_PORT ssl;"
            [ $V6 = 1 ] && echo "    listen [::]:$HTTPS_PORT ssl;"
            echo "    server_name $2;"
            echo "    add_header Strict-Transport-Security \"max-age=31536000\" always;"
            echo "    add_header X-Content-Type-Options \"nosniff\" always;"
            echo "    add_header Referrer-Policy \"no-referrer\" always;"
            echo "    add_header X-Frame-Options \"SAMEORIGIN\" always;"
            echo "    ssl_certificate /etc/letsencrypt/live/$2/fullchain.pem;"
            echo "    ssl_certificate_key /etc/letsencrypt/live/$2/privkey.pem;"
            echo "    ssl_protocols TLSv1.2 TLSv1.3;"
            echo "    error_page 497 https://$2$SUFFIX\$request_uri;"
            body $1
            echo "}"
        fi
    } > $SITES/vpnshop-$1
    ln -sf $SITES/vpnshop-$1 /etc/nginx/sites-enabled/vpnshop-$1
}

rm -f /etc/nginx/sites-enabled/default
vhost main $MAIN_DOMAIN
vhost key $KEY_DOMAIN
vhost api $API_DOMAIN

if ! nginx -t; then
    cp $BACKUP/vpnshop-* $SITES/ 2>/dev/null
    rm -rf $BACKUP
    echo "Nginx config test failed, restored previous config" >&2
    exit 1
fi
rm -rf $BACKUP
[ "$HTTPS_PORT" != "$OLD_PORT" ] && ufw allow $HTTPS_PORT/tcp
systemctl reload nginx || systemctl restart nginx || exit 1
if [ "$HTTPS_PORT" != "$OLD_PORT" ]; then
    sed -i "s/^HTTPS_PORT=.*/HTTPS_PORT=\"$HTTPS_PORT\"/" $CONF_FILE
    ufw delete allow $OLD_PORT/tcp
fi
NGXGEN
chmod 755 /usr/local/bin/vpnshop-nginx

if [ "$UPDATE" = 1 ]; then
/usr/local/bin/vpnshop-nginx || die "nginx config failed"
else
echo -e "${YELLOW}Nginx + SSL...${NC}"
systemctl enable --now nginx || die "nginx start failed"
NEED_CERT=0
for d in "$MAIN_DOMAIN" "$KEY_DOMAIN" "$API_DOMAIN"; do [ -f /etc/letsencrypt/live/$d/fullchain.pem ] || NEED_CERT=1; done
[ $NEED_CERT = 1 ] && { /usr/local/bin/vpnshop-nginx --http-only || die "nginx HTTP config failed"; }
if [ -n "$LE_EMAIL" ]; then LE_ACC=(-m "$LE_EMAIL"); else LE_ACC=(--register-unsafely-without-email); fi
for d in "$MAIN_DOMAIN" "$KEY_DOMAIN" "$API_DOMAIN"; do
    certbot certonly --webroot -w /var/www/letsencrypt -d "$d" --cert-name "$d" \
        --non-interactive --agree-tos --keep-until-expiring "${LE_ACC[@]}" \
        || die "SSL failed: $d (DNS နှင့် Port 80 ကို စစ်ပါ)"
done
/usr/local/bin/vpnshop-nginx || die "nginx HTTPS config failed"

mkdir -p /etc/letsencrypt/renewal-hooks/deploy
printf '#!/bin/sh\nsystemctl reload nginx\n' > /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
chmod 755 /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh
systemctl enable --now certbot.timer || die "certbot.timer enable failed"
certbot renew --dry-run || echo -e "${RED}WARNING: Renewal test failed. 'certbot renew --dry-run' ကို ပြန်စစ်ပါ${NC}"
fi

# ============ BACKEND APPLICATION ============
mkdir -p /root/vpn-shop
cd /root/vpn-shop || die "cannot enter /root/vpn-shop"
[ -f package.json ] || npm init -y >/dev/null
npm ls express cors body-parser node-telegram-bot-api axios moment-timezone >/dev/null 2>&1 || npm install express@4 cors body-parser@1 node-telegram-bot-api@0.66 axios@1 moment-timezone || die "npm install failed"

if [ "$UPDATE" = 0 ]; then
# Seed config.json with the shared domains/port (other saved settings are kept)
node - "$KEY_DOMAIN" "$HTTPS_PORT" <<'SEED' || die "config.json setup failed"
const fs = require('fs');
const [domain, port] = process.argv.slice(2);
const file = '/root/vpn-shop/config.json';
const c = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : {};
const host = port === '443' ? domain : `${domain}:${port}`;
c.sub_domain = host;
c.mini_app_url = `https://${host}/mini/`;
c.panel_port = Number(port);
fs.writeFileSync(file, JSON.stringify(c, null, 4), { mode: 0o600 });
SEED
fi
SERVER_PUBLIC_IP=${SERVER_IP:-$(curl -s ifconfig.me)}

# ============ .env (secrets) + Admin Web account ============
umask 077
touch /root/vpn-shop/.env
chmod 700 /root/vpn-shop
chmod 600 /root/vpn-shop/.env /root/vpn-shop/*.json
has_account() {
    grep -qE '^PANEL_PASS(_HASH)?=' /root/vpn-shop/.env && return 0
    node -e 'const c=JSON.parse(require("fs").readFileSync("/root/vpn-shop/config.json","utf8"));process.exit(c.panel_user&&c.panel_pass?0:1)' 2>/dev/null
}
NEW_PANEL_PASS=""
if ! has_account; then
    read -r -p "Admin Web Username (Enter = admin): " PANEL_USER_IN < /dev/tty || die "No terminal for input"
    PANEL_USER_IN=${PANEL_USER_IN:-admin}
    while true; do
        read -r -s -p "Admin Web Password (အနည်းဆုံး ၈ လုံး၊ Enter = အလိုအလျောက်ထုတ်): " PANEL_PASS_IN < /dev/tty || die "No terminal for input"
        echo
        [ -z "$PANEL_PASS_IN" ] && { NEW_PANEL_PASS=$(node -p 'require("crypto").randomBytes(12).toString("base64url")'); PANEL_PASS_IN=$NEW_PANEL_PASS; }
        [ ${#PANEL_PASS_IN} -ge 8 ] && break
    done
    U="$PANEL_USER_IN" P="$PANEL_PASS_IN" node -e 'require("fs").appendFileSync("/root/vpn-shop/.env",`PANEL_USER=${JSON.stringify(process.env.U.trim())}\nPANEL_PASS=${JSON.stringify(process.env.P.trim())}\n`)' || die ".env setup failed"
    unset PANEL_PASS_IN
    [ -n "$NEW_PANEL_PASS" ] && echo -e "${GREEN}Admin Web Password: ${NEW_PANEL_PASS}${NC}  (ယခုပဲ မှတ်ထားပါ)"
fi

if command -v pm2 &> /dev/null; then
    pm2 stop vpn-shop 2>/dev/null || true
    pm2 delete vpn-shop 2>/dev/null || true
    pm2 delete bot 2>/dev/null || true
fi

# Kill any stray duplicate bot.js processes & stale lockfile to prevent 409 Conflict
pkill -9 -f "/root/vpn-shop/bot.js" 2>/dev/null || true
pkill -9 -f "node bot.js" 2>/dev/null || true
rm -f /root/vpn-shop/bot.lock
sleep 1

echo -e "${YELLOW}Writing /root/vpn-shop/bot.js...${NC}"
cat << 'EOF' > /root/vpn-shop/bot.js
const dns = require('dns');
if (dns.setDefaultResultOrder) {
    dns.setDefaultResultOrder('ipv4first');
}

const express = require('express');
const cors = require('cors');
const bodyParser = require('body-parser');
const TelegramBot = require('node-telegram-bot-api');
const axios = require('axios');
const https = require('https');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const moment = require('moment-timezone');
const { execFile } = require('child_process');

// --- SINGLE INSTANCE PID LOCK (PREVENTS DUPLICATE BOT POLLING / 409 CONFLICT) ---
const LOCK_FILE = path.join(__dirname, 'bot.lock');
function acquireLock() {
    try {
        if (fs.existsSync(LOCK_FILE)) {
            const oldPid = parseInt(fs.readFileSync(LOCK_FILE, 'utf8').trim(), 10);
            if (oldPid && oldPid !== process.pid) {
                try {
                    process.kill(oldPid, 0);
                    console.error(`⚠️ Another bot.js instance (PID ${oldPid}) is already running. Exiting to prevent 409 Conflict.`);
                    process.exit(1);
                } catch (e) {
                    // Old PID no longer alive, safe to take over lock
                }
            }
        }
        fs.writeFileSync(LOCK_FILE, String(process.pid));
    } catch (e) {}
}
function cleanupLock() {
    try {
        if (fs.existsSync(LOCK_FILE)) {
            const lockedPid = parseInt(fs.readFileSync(LOCK_FILE, 'utf8').trim(), 10);
            if (lockedPid === process.pid) fs.unlinkSync(LOCK_FILE);
        }
    } catch (e) {}
}
acquireLock();
process.on('exit', cleanupLock);
process.on('SIGINT', () => { cleanupLock(); process.exit(0); });
process.on('SIGTERM', () => { cleanupLock(); process.exit(0); });

const app = express();
app.disable('x-powered-by');
// Global API request ceiling; login routes have a stricter dedicated lockout below.
const apiRateBuckets = new Map();
app.use((req, res, next) => {
    if (!req.path.startsWith('/api/')) return next();
    const ip = getClientIp(req);
    const now = Date.now();
    let bucket = apiRateBuckets.get(ip);
    if (!bucket || now - bucket.startedAt >= 60_000) {
        bucket = { startedAt: now, count: 0 };
        apiRateBuckets.set(ip, bucket);
    }
    bucket.count++;
    if (bucket.count > 300) return res.status(429).json({ error: 'Too many requests. Try again shortly.' });
    if (apiRateBuckets.size > 5000) {
        for (const [key, value] of apiRateBuckets) if (now - value.startedAt > 120_000) apiRateBuckets.delete(key);
    }
    next();
});
// CORS မဖွင့်ပါ - Web နှင့် Mini App သည် မိမိ domain မှသာ /api ကို ခေါ်သည်
const jsonParser = bodyParser.json({ limit: '5mb' });
// Restore route က login စစ်ပြီးမှ ဖိုင်ကြီးကို ဖတ်ပါမည်
app.use((req, res, next) => req.path === '/api/backup/restore' ? next() : jsonParser(req, res, next));

// Basic Security Headers
app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('X-Frame-Options', 'SAMEORIGIN');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
    res.setHeader('Cache-Control', 'no-store');
    next();
});

const CONFIG_FILE = path.join(__dirname, 'config.json');
const CLAIM_FILE = path.join(__dirname, 'claimed_users.json');
const BLOCKED_FILE = path.join(__dirname, 'blocked_registry.json');
const RESELLER_FILE = path.join(__dirname, 'resellers.json');
const ALL_USERS_FILE = path.join(__dirname, 'all_users.json');
const OFFSET_FILE = path.join(__dirname, 'usage_offsets.json');
const STATES_FILE = path.join(__dirname, 'user_states.json');
const RESELLER_SESSIONS_FILE = path.join(__dirname, 'reseller_sessions.json');
const PANEL_SESSIONS_FILE = path.join(__dirname, 'panel_sessions.json');
const SSCONF_MAP_FILE = path.join(__dirname, 'ssconf_map.json');

let config = {};
let bot = null;
let claimedUsers = [];
let blockedRegistry = {};
let userStates = {};
let resellers = [];
let resellerSessions = {};
let allUsers = [];
let usageOffsets = {};
let panelSessions = {};
let ssconfMap = {};
const REDEEM_FILE = path.join(__dirname, 'redeem_codes.json');
let redeemCodes = {};
const renewingKeys = new Set();
const renewedAt = new Map();
let loginAttempts = {};

let isGuardianRunning = false;
let isStartingBot = false;
let guardianInterval = null;
const processingApprovals = new Set();
const processingTrials = new Set();

const agent = new https.Agent({ rejectUnauthorized: false, family: 4 });
const axiosClient = axios.create({ httpsAgent: agent, timeout: 10000, headers: { 'Content-Type': 'application/json' } });

// --- SECRETS (.env, chmod 600) ---
const ENV_FILE = path.join(__dirname, '.env');
const SECRET_KEYS = {
    BOT_TOKEN: 'bot_token', ADMIN_ID: 'admin_id', PANEL_USER: 'panel_user', PANEL_PASS_HASH: 'panel_pass_hash',
    PANEL_PASS: 'panel_pass', API_URLS: 'api_urls', LOCKED_API_URL: 'locked_api_url'
};
function readEnv() {
    const out = {};
    let text = '';
    try { text = fs.readFileSync(ENV_FILE, 'utf8'); } catch (e) { if (e.code !== 'ENOENT') throw e; }
    for (const line of text.split('\n')) {
        const m = line.trim().match(/^([A-Z_]+)=(.*)$/);
        if (!m) continue;
        let value = m[2];
        try { value = JSON.parse(value); } catch (e) {}
        out[m[1]] = typeof value === 'number' ? m[2] : value;
    }
    return out;
}
function writePrivate(file, text) {
    fs.writeFileSync(file + '.tmp', text, { mode: 0o600 });
    fs.renameSync(file + '.tmp', file);
}
function hashPassword(password) {
    const salt = crypto.randomBytes(16).toString('hex');
    return `scrypt:${salt}:${crypto.scryptSync(String(password), salt, 32).toString('hex')}`;
}
function verifyPassword(password) {
    const [, salt, hash] = String(config.panel_pass_hash || '').split(':');
    if (!salt || !hash) return false;
    const given = crypto.scryptSync(String(password), salt, 32);
    const stored = Buffer.from(hash, 'hex');
    return stored.length === given.length && crypto.timingSafeEqual(given, stored);
}
// Secret များကို .env ထဲ၊ ကျန် setting များကို config.json ထဲ သိမ်းသည်
function saveConfig() {
    if (config.panel_pass) {
        config.panel_pass_hash = hashPassword(String(config.panel_pass).trim());
        delete config.panel_pass;
    }
    const env = readEnv();
    const publicConfig = { ...config };
    for (const [envKey, field] of Object.entries(SECRET_KEYS)) {
        delete publicConfig[field];
        if (config[field] !== undefined && config[field] !== '') env[envKey] = config[field];
        else delete env[envKey];
    }
    writePrivate(ENV_FILE, Object.entries(env).map(([k, v]) => `${k}=${JSON.stringify(v)}`).join('\n') + '\n');
    writePrivate(CONFIG_FILE, JSON.stringify(publicConfig, null, 4));
}

function loadConfig() {
    try {
        const next = fs.existsSync(CONFIG_FILE) ? JSON.parse(fs.readFileSync(CONFIG_FILE, 'utf8')) : {};
        const env = readEnv();
        for (const [envKey, field] of Object.entries(SECRET_KEYS)) if (env[envKey] !== undefined) next[field] = env[envKey];
        config = next;
    } catch (e) {}
    try { if (fs.existsSync(CLAIM_FILE)) claimedUsers = JSON.parse(fs.readFileSync(CLAIM_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(BLOCKED_FILE)) blockedRegistry = JSON.parse(fs.readFileSync(BLOCKED_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(RESELLER_FILE)) resellers = JSON.parse(fs.readFileSync(RESELLER_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(ALL_USERS_FILE)) allUsers = JSON.parse(fs.readFileSync(ALL_USERS_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(OFFSET_FILE)) usageOffsets = JSON.parse(fs.readFileSync(OFFSET_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(STATES_FILE)) userStates = JSON.parse(fs.readFileSync(STATES_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(RESELLER_SESSIONS_FILE)) resellerSessions = JSON.parse(fs.readFileSync(RESELLER_SESSIONS_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(PANEL_SESSIONS_FILE)) panelSessions = JSON.parse(fs.readFileSync(PANEL_SESSIONS_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(SSCONF_MAP_FILE)) ssconfMap = JSON.parse(fs.readFileSync(SSCONF_MAP_FILE, 'utf8')); } catch (e) {}
    try { if (fs.existsSync(REDEEM_FILE)) redeemCodes = JSON.parse(fs.readFileSync(REDEEM_FILE, 'utf8')); } catch (e) {}
}
loadConfig();
migrateResellerPasswords();
// config.json အဟောင်းထဲက secret များကို .env သို့ ရွှေ့သည်
if (Object.keys(config).length) saveConfig();

function saveOffsets() {
    try { fs.writeFileSync(OFFSET_FILE, JSON.stringify(usageOffsets, null, 4)); } catch (e) {}
}

function saveResellers() {
    try {
        // Normalize any legacy plaintext records before every persistence operation.
        for (const r of resellers) {
            if (r && typeof r.password === 'string' && r.password) {
                r.password_hash = hashResellerPassword(r.password);
                delete r.password;
            }
        }
        const tmp = RESELLER_FILE + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify(resellers, null, 4), { mode: 0o600 });
        fs.renameSync(tmp, RESELLER_FILE);
        fs.chmodSync(RESELLER_FILE, 0o600);
    } catch (e) { console.error('[SECURITY] Could not save reseller database:', e.message); }
}

// Reseller passwords are stored as salted scrypt hashes, never plaintext.
function hashResellerPassword(password) {
    const salt = crypto.randomBytes(16).toString('hex');
    const hash = crypto.scryptSync(String(password), salt, 32).toString('hex');
    return `scrypt:${salt}:${hash}`;
}
function verifyResellerPassword(password, encoded) {
    try {
        const [scheme, salt, hash] = String(encoded || '').split(':');
        if (scheme !== 'scrypt' || !salt || !/^[a-f0-9]{64}$/i.test(hash || '')) return false;
        const actual = crypto.scryptSync(String(password), salt, 32);
        const expected = Buffer.from(hash, 'hex');
        return actual.length === expected.length && crypto.timingSafeEqual(actual, expected);
    } catch (_) { return false; }
}
function migrateResellerPasswords() {
    let changed = false;
    for (const r of resellers) {
        if (r && typeof r.password === 'string' && r.password) {
            r.password_hash = hashResellerPassword(r.password);
            delete r.password;
            changed = true;
        }
    }
    if (changed) saveResellers();
}

function saveUserStates() {
    try { fs.writeFileSync(STATES_FILE, JSON.stringify(userStates, null, 2)); } catch (e) {}
}

function saveResellerSessions() {
    try { fs.writeFileSync(RESELLER_SESSIONS_FILE, JSON.stringify(resellerSessions, null, 2)); } catch (e) {}
}

function savePanelSessions() {
    try { fs.writeFileSync(PANEL_SESSIONS_FILE, JSON.stringify(panelSessions, null, 2)); } catch (e) {}
}

function saveBlockedRegistry() {
    try { fs.writeFileSync(BLOCKED_FILE, JSON.stringify(blockedRegistry, null, 2)); } catch (e) {}
}

function saveSsconfMap() {
    try { fs.writeFileSync(SSCONF_MAP_FILE, JSON.stringify(ssconfMap, null, 2)); } catch (e) {}
}

function getServers() {
    if (!config.api_urls) return [];
    return config.api_urls.map(s => {
        if (typeof s === 'string') return { name: "Server", url: s };
        return s;
    });
}

// --- SALES SWITCH (per server, controlled from web panel) ---
function isServerEnabled(srv) { return !!srv && srv.enabled !== false; }
function isAdminChat(chatId) {
    const ids = config.admin_id ? String(config.admin_id).split(',').map(i => i.trim()) : [];
    return ids.includes(String(chatId));
}
function canSellOn(srv, chatId) { return !!srv && (isServerEnabled(srv) || isAdminChat(chatId)); }
function hasSellableServer(chatId) { return getServers().some(srv => canSellOn(srv, chatId)); }
// --- WEB မှ ပြင်နိုင်သော စာများ ---
const BOT_TEXTS = {
    buy_title: ['ဝယ်ယူရန် - Plan ရွေးခိုင်းစာ', '📅 Choose Plan:'],
    payment_note: ['ငွေလွှဲရန် မှတ်ချက်', '⚠️ ငွေလွှဲပြီးပါက ပြေစာ (Screenshot) ပို့ပေးပါ။'],
    slip_received: ['ပြေစာ ရရှိကြောင်း', '📩 Slip Received. Please wait.'],
    purchase_success: ['ဝယ်ယူမှု အောင်မြင်ကြောင်း', '🎉 Purchase Success!'],
    renew_success: ['သက်တမ်းတိုး အောင်မြင်ကြောင်း', '✅ သက်တမ်းတိုးပြီးပါပြီ'],
    sales_closed: ['ရောင်းချမှု ပိတ်ထားကြောင်း', '🚫 Purchases are temporarily closed. Please try again later.\n🚫 ယခု ဝယ်ယူခွင့် ယာယီပိတ်ထားပါသည်။ ခဏနေမှ ပြန်ကြိုးစားပါ။'],
    no_plans: ['Plan မရှိကြောင်း', '❌ No plans available.'],
    key_not_found: ['Key မတွေ့ကြောင်း', '❌ Key Not Found! (ဝယ်ယူထားသော Key မတွေ့ပါ)'],
    account_not_found: ['Account မတွေ့ကြောင်း', '❌ Account Not Found (Package မတွေ့ပါ)'],
    switch_prompt: ['Server ပြောင်းရန် ညွှန်ကြားစာ', '🔄 Server ပြောင်းလဲရန် အောက်ပါ Mini Web ခလုတ်ကို နှိပ်ပါ:'],
    trial_server: ['Trial - Server ရွေးခိုင်းစာ', '🖥️ Select Server for Trial:'],
    trial_claimed: ['Trial ယူပြီးသားဖြစ်ကြောင်း', '⚠️ You have already claimed a trial key.'],
    support_title: ['Support - Admin ရွေးခိုင်းစာ', '🆘 Select an Admin:'],
    no_contact: ['Support မသတ်မှတ်ရသေးကြောင်း', '⚠️ Contact not configured.'],
    button_off: ['ပိတ်ထားသော ခလုတ်ကို နှိပ်လျှင်', '⚠️ ဤလုပ်ဆောင်ချက်ကို ယခု ပိတ်ထားပါသည်။'],
    // Admin Panel menu texts (Web မှ ပြင်နိုင်သည်)
    admin_title: ['Admin Panel ခေါင်းစဉ်', '🎛 <b>Admin Control Panel</b>'],
    admin_prompt: ['Admin Panel ညွှန်ကြားစာ', 'Select an option to manage:'],
    admin_broadcast_button: ['Broadcast ခလုတ်စာသား', '📢 Broadcast Message'],
    admin_database_button: ['Database ခလုတ်စာသား', '📊 DATABASE (Total Sales)'],
    admin_servers_button: ['All Servers ခလုတ်စာသား', '📂 ALL SERVERS'],
    admin_reseller_button: ['Reseller ခလုတ်စာသား', '👥 RESELLER'],
    admin_servers_title: ['All Servers ခေါင်းစဉ်', '📂 <b>ALL SERVERS</b>'],
    admin_servers_prompt: ['All Servers ညွှန်ကြားစာ', 'နိုင်ငံအလိုက် Server ကိုရွေးချယ်ပါ:'],
    admin_database_title: ['Database ခေါင်းစဉ်', '📊 <b>DATABASE</b>'],
    admin_database_prompt: ['Database ညွှန်ကြားစာ', 'Database လုပ်ဆောင်ချက်ကို ရွေးချယ်ပါ:'],
    admin_reseller_title: ['Reseller Menu ခေါင်းစဉ်', '👥 <b>RESELLER MANAGEMENT</b>'],
    admin_reseller_prompt: ['Reseller Menu ညွှန်ကြားစာ', 'လုပ်ဆောင်ချက်ကို ရွေးချယ်ပါ:'],
    admin_back: ['Admin Back ခလုတ်စာသား', '🔙 Back to Admin Panel'],
    // Reseller flow texts
    reseller_login_title: ['Reseller Login ခေါင်းစဉ်', '🔐 <b>Reseller Login</b>'],
    reseller_login_username: ['Reseller Username တောင်းစာ', 'Please enter your <b>Username</b>:'],
    reseller_login_password: ['Reseller Password တောင်းစာ', 'Please enter your <b>Password</b>:'],
    reseller_login_failed: ['Reseller Login မအောင်မြင်စာ', '❌ Username သို့မဟုတ် Password မှားယွင်းနေပါသည်။'],
    reseller_welcome: ['Reseller ကြိုဆိုစာ', '🤝 Reseller Dashboard'],
    reseller_no_users: ['Reseller User မရှိသေးစာ', "❌ You haven't created any keys yet."],
    reseller_checking_users: ['Reseller User စစ်ဆေးနေစာ', '🔎 Checking your users...'],
    reseller_select_user: ['Reseller User ရွေးရန်စာ', '👥 User တစ်ယောက်ကို ရွေးချယ်ပါ:'],
    reseller_server_error: ['Reseller Server Error စာ', '⚠️ Server Error'],
    reseller_back: ['Reseller Back ခလုတ်စာသား', '🔙 Back to Reseller Menu'],
    reseller_logout_success: ['Reseller Logout အောင်မြင်စာ', '✅ Reseller Logout ပြီးပါပြီ။']
};
function botText(key) {
    const custom = String((config.texts || {})[key] || '').trim();
    return custom || BOT_TEXTS[key][1];
}
function buttonOff(key) { return Array.isArray(config.buttons_off) && config.buttons_off.includes(key); }

// --- PANEL SESSION & AUTH HELPERS ---
const SESSION_TTL_MS = 24 * 60 * 60 * 1000; // 1 day

function parseCookies(req) {
    const list = {};
    const rc = req.headers.cookie;
    if (rc) {
        rc.split(';').forEach(cookie => {
            const parts = cookie.split('=');
            const key = parts.shift().trim();
            if (key) list[key] = decodeURIComponent(parts.join('='));
        });
    }
    return list;
}

function getSessionToken(req) {
    const cookies = parseCookies(req);
    if (cookies.vpn_panel_session) return cookies.vpn_panel_session;
    const authHeader = req.headers.authorization || '';
    if (authHeader.startsWith('Bearer ')) return authHeader.slice(7).trim();
    if (req.headers['x-panel-token']) return String(req.headers['x-panel-token']).trim();
    return null;
}

function isValidPanelSession(req) {
    const token = getSessionToken(req);
    if (!token || !panelSessions[token]) return false;
    if (Date.now() > panelSessions[token].expiresAt) {
        delete panelSessions[token];
        savePanelSessions();
        return false;
    }
    return true;
}

function issuePanelSession(res) {
    const now = Date.now();
    for (const [k, v] of Object.entries(panelSessions)) {
        if (!v || now > v.expiresAt) delete panelSessions[k];
    }
    const token = crypto.randomBytes(32).toString('hex');
    panelSessions[token] = { createdAt: now, expiresAt: now + SESSION_TTL_MS };
    savePanelSessions();
    res.setHeader('Set-Cookie', `vpn_panel_session=${token}; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=${Math.floor(SESSION_TTL_MS / 1000)}`);
    return token;
}

function requirePanelAuth(req, res, next) {
    loadConfig();
    if (isValidPanelSession(req)) {
        return next();
    }
    return res.status(401).json({ error: "Unauthorized. Please login first." });
}

function getClientIp(req) {
    return req.headers['x-forwarded-for'] ? req.headers['x-forwarded-for'].split(',')[0].trim() : (req.socket.remoteAddress || 'unknown');
}

function isRateLimited(ip) {
    const entry = loginAttempts[ip];
    if (!entry) return false;
    if (Date.now() > entry.resetAt) {
        delete loginAttempts[ip];
        return false;
    }
    return entry.count >= 10;
}

function recordFailedLogin(ip) {
    const now = Date.now();
    if (!loginAttempts[ip] || now > loginAttempts[ip].resetAt) {
        loginAttempts[ip] = { count: 1, resetAt: now + 15 * 60 * 1000 };
    } else {
        loginAttempts[ip].count += 1;
    }
}

function clearFailedLogin(ip) {
    delete loginAttempts[ip];
}

// Key ID သည် server တိုင်းတွင် ထပ်နေနိုင်သဖြင့် offset ကို server + id ဖြင့် သိမ်းသည် (id သီးသန့်က အဟောင်း data)
const offsetKey = (serverUrl, keyId) => `${String(serverUrl).replace(/\/$/, '')}|${keyId}`;
function getOffset(serverUrl, keyId) {
    const v = usageOffsets[offsetKey(serverUrl, keyId)];
    return (v !== undefined ? v : usageOffsets[keyId]) || 0;
}
function getDisplayData(serverUrl, keyId, rawUsage, rawLimit) {
    let offset = getOffset(serverUrl, keyId);
    if (rawUsage < offset) {
        offset = 0;
        usageOffsets[offsetKey(serverUrl, keyId)] = 0;
        saveOffsets();
    }
    const displayUsed = Math.max(0, rawUsage - offset);
    let displayLimit = 0;
    if (rawLimit > 0) {
        displayLimit = Math.max(0, rawLimit - offset);
    }
    return { displayUsed, displayLimit, offset };
}

// --- SUB TOKEN (hash instead of plain key id) ---
const SUB_SECRET_FILE = path.join(__dirname, 'sub_secret.txt');
let SUB_SECRET = '';
try { SUB_SECRET = fs.readFileSync(SUB_SECRET_FILE, 'utf8').trim(); } catch (e) {}
if (!SUB_SECRET) {
    SUB_SECRET = crypto.randomBytes(32).toString('hex');
    try { fs.writeFileSync(SUB_SECRET_FILE, SUB_SECRET, { mode: 0o600 }); } catch (e) {}
}
function makeSubToken(serverUrl, keyId) {
    return crypto.createHmac('sha256', SUB_SECRET).update(`${String(serverUrl).replace(/\/$/, '')}|${keyId}`).digest('hex').slice(0, 12);
}

// --- DYNAMIC SSCONF & HIDDIFY TOKEN MAP (AUTO-FOLLOWS SERVER SWITCH) ---
function getOrCreateSsconfToken(serverUrl, keyId) {
    const cleanUrl = String(serverUrl).replace(/\/$/, '');
    const kId = String(keyId);
    for (const [tok, val] of Object.entries(ssconfMap)) {
        if (val && String(val.serverUrl).replace(/\/$/, '') === cleanUrl && String(val.keyId) === kId) {
            return tok;
        }
    }
    const token = makeSubToken(cleanUrl, kId);
    ssconfMap[token] = { serverUrl: cleanUrl, keyId: kId };
    saveSsconfMap();
    return token;
}

function getSsconfUrl(serverUrl, keyId, label = '') {
    const host = (config.sub_domain && config.sub_domain.trim()) ? config.sub_domain.trim() : '';
    if (!host) return '';
    const token = getOrCreateSsconfToken(serverUrl, keyId);
    const cleanHost = host.replace(/^https?:\/\//, '').replace(/\/$/, '');
    const tag = label ? '#' + encodeURIComponent(label) : '';
    return `ssconf://${cleanHost}/ssconf/${token}.json${tag}`;
}

function getHiddifySubUrl(serverUrl, keyId) {
    let host = (config.sub_domain && config.sub_domain.trim()) ? config.sub_domain.trim() : (process.env.SERVER_IP || '');
    if (!host) return '';
    const token = getOrCreateSsconfToken(serverUrl, keyId);
    const hasProto = host.startsWith('http://') || host.startsWith('https://');
    const proto = hasProto ? '' : 'https://';
    const cleanHost = host.replace(/\/$/, '');
    return `${proto}${cleanHost}/sub/${token}`;
}

app.get('/ssconf/:token.json', async (req, res) => {
    loadConfig();
    const token = String(req.params.token);
    const mapping = ssconfMap[token];
    if (!mapping) return res.status(404).json({ error: 'Not found' });

    try {
        const kRes = await axiosClient.get(`${mapping.serverUrl}/access-keys`);
        const key = (kRes.data.accessKeys || []).find(k => String(k.id) === String(mapping.keyId));
        if (!key) return res.status(404).json({ error: 'Key not found' });

        const rawUrl = key.accessUrl.split('#')[0];
        const parsed = new URL(rawUrl);
        const userInfo = Buffer.from(decodeURIComponent(parsed.username), 'base64').toString('utf8');
        const colonIdx = userInfo.indexOf(':');
        const method = userInfo.slice(0, colonIdx);
        const password = userInfo.slice(colonIdx + 1);

        let host = parsed.hostname;
        if (config.domain_map && config.domain_map.length > 0) {
            const dm = config.domain_map.find(m => m.ip === host);
            if (dm && dm.domain) host = dm.domain;
        }

        res.json({
            server: host,
            server_port: parseInt(parsed.port, 10),
            password: password,
            method: method
        });
    } catch (e) {
        res.status(500).json({ error: 'Failed to load dynamic key' });
    }
});

// Shared helper to build Hiddify subscription response
async function sendHiddifySubResponse(res, serverUrl, key) {
    try {
        const mRes = await axiosClient.get(`${serverUrl}/metrics/transfer`);
        const rawUsage = (mRes.data.bytesTransferredByUserId || {})[key.id] || 0;
        const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0;
        const { displayUsed, displayLimit } = getDisplayData(serverUrl, key.id, rawUsage, rawLimit);

        let expireTimestamp = 0;
        let cleanName = key.name || "VPN User";
        if (cleanName.includes('|')) {
            const parts = cleanName.split('|');
            const dateStr = parts[parts.length - 1].trim();
            if (/^\d{4}-\d{2}-\d{2}$/.test(dateStr)) {
                expireTimestamp = Math.floor(moment.tz(dateStr + " 23:59:59", "YYYY-MM-DD HH:mm:ss", "Asia/Yangon").valueOf() / 1000);
            }
            cleanName = parts[0].replace(/\[ID:\d+\]/g, '').replace(/\(R-[^)]+\)/g, '').trim();
        } else {
            cleanName = cleanName.replace(/\[ID:\d+\]/g, '').replace(/\(R-[^)]+\)/g, '').trim();
        }

        let finalUrl = key.accessUrl;
        try {
            const urlObj = new URL(finalUrl);
            const originalIp = urlObj.hostname;
            if (config.domain_map && config.domain_map.length > 0) {
                const mapping = config.domain_map.find(m => m.ip === originalIp);
                if (mapping && mapping.domain) finalUrl = finalUrl.replace(originalIp, mapping.domain);
            }
        } catch (e) {}
        finalUrl = `${finalUrl.split('#')[0]}#${encodeURIComponent(cleanName)}`;

        const shopTitle = (config.shop_title && config.shop_title.trim()) ? config.shop_title.trim() : "UK OUTLINE VPN";
        const profileTitle = Buffer.from(`${shopTitle} | ${cleanName}`).toString('base64');
        const userInfo = `upload=0; download=${displayUsed}; total=${displayLimit}; expire=${expireTimestamp}`;

        res.setHeader('Content-Type', 'text/plain; charset=utf-8');
        res.setHeader('Profile-Title', `base64:${profileTitle}`);
        res.setHeader('Subscription-Userinfo', userInfo);
        res.setHeader('Profile-Update-Interval', '1');
        res.send(Buffer.from(finalUrl).toString('base64'));
    } catch (e) {
        res.status(500).send("Error generating subscription");
    }
}

// --- NEW DYNAMIC HIDDIFY SUBSCRIPTION ENDPOINT (AUTO-FOLLOWS SERVER SWITCH) ---
app.get('/sub/:token', async (req, res) => {
    loadConfig();
    const token = String(req.params.token);
    const mapping = ssconfMap[token];
    if (!mapping) return res.status(404).send("Subscription not found");

    try {
        const kRes = await axiosClient.get(`${mapping.serverUrl}/access-keys`);
        const key = (kRes.data.accessKeys || []).find(k => String(k.id) === String(mapping.keyId));
        if (!key) return res.status(404).send("Key not found");
        return sendHiddifySubResponse(res, mapping.serverUrl, key);
    } catch (e) {
        res.status(500).send("Error loading dynamic subscription");
    }
});

// --- LEGACY HIDDIFY SUBSCRIPTION ENDPOINT (BACKWARD COMPATIBLE) ---
app.get('/sub/:srvIdx/:keyId', async (req, res) => {
    loadConfig();
    const srvIdx = parseInt(req.params.srvIdx, 10);
    const subToken = String(req.params.keyId);
    const servers = getServers();
    const srv = servers[srvIdx];

    if (!srv) return res.status(404).send("Server not found");

    try {
        const kRes = await axiosClient.get(`${srv.url}/access-keys`);
        const moved = ssconfMap[subToken];
        let key = (kRes.data.accessKeys || []).find(k => moved && String(moved.serverUrl).replace(/\/$/, '') === String(srv.url).replace(/\/$/, '')
            ? String(k.id) === String(moved.keyId) : makeSubToken(srv.url, k.id) === subToken);
        if (!key && config.sub_legacy_numeric === true && /^\d+$/.test(subToken)) {
            key = (kRes.data.accessKeys || []).find(k => String(k.id) === subToken);
        }
        if (!key) return res.status(404).send("Key not found");
        return sendHiddifySubResponse(res, srv.url, key);
    } catch (e) {
        res.status(500).send("Error generating subscription");
    }
});

async function switchKeyServer(token, targetServerIndex) {
    const m = ssconfMap[token];
    const lock = m ? `${String(m.serverUrl).replace(/\/$/, '')}|${m.keyId}` : '';
    if (renewingKeys.has(lock)) throw new Error('ဤ Key ကို ပြင်ဆင်နေဆဲ ဖြစ်ပါသည်');
    renewingKeys.add(lock);
    try { return await moveKeyToServer(token, targetServerIndex); }
    finally { renewingKeys.delete(lock); }
}

async function moveKeyToServer(token, targetServerIndex) {
    const mapping = ssconfMap[token];
    if (!mapping) throw new Error('Key mapping not found');

    const servers = getServers();
    const targetSrv = servers[targetServerIndex];
    if (!targetSrv) throw new Error('Target server invalid');

    const oldServerUrl = String(mapping.serverUrl).replace(/\/$/, '');
    const oldKeyId = String(mapping.keyId);
    if (String(targetSrv.url).replace(/\/$/, '') === oldServerUrl) {
        throw new Error('Already on this server');
    }

    const [kRes, mRes] = await Promise.all([
        axiosClient.get(`${oldServerUrl}/access-keys`),
        axiosClient.get(`${oldServerUrl}/metrics/transfer`)
    ]);
    const oldKey = (kRes.data.accessKeys || []).find(k => String(k.id) === oldKeyId);
    if (!oldKey) throw new Error('Old key not found');

    const rawUsage = (mRes.data.bytesTransferredByUserId || {})[oldKey.id] || 0;
    const rawLimit = oldKey.dataLimit ? oldKey.dataLimit.bytes : 0;
    const { displayUsed, displayLimit } = getDisplayData(oldServerUrl, oldKey.id, rawUsage, rawLimit);

    const remainingBytes = displayLimit > 0 ? Math.max(1024, displayLimit - displayUsed) : 0;
    const newKey = await createKeyOnServer(targetServerIndex, oldKey.name, remainingBytes);
    // Used / Limit စုစုပေါင်းကို server အသစ်တွင် ဆက်ပြသည်
    if (displayLimit > 0 && displayUsed > 0) {
        usageOffsets[offsetKey(targetSrv.url, newKey.id)] = -displayUsed;
        saveOffsets();
    }

    // Update the SAME token -> BOTH ssconf:// AND Hiddify /sub/:token automatically follow!
    ssconfMap[token] = { serverUrl: String(targetSrv.url).replace(/\/$/, ''), keyId: String(newKey.id) };
    saveSsconfMap();

    try { await axiosClient.delete(`${oldServerUrl}/access-keys/${oldKeyId}`); } catch (e) {}
    return { newKey, remainingBytes, serverName: targetSrv.name || 'Server', token };
}

// --- RESELLER OWNERSHIP ---
function getResellerOf(chatId) {
    const u = resellerSessions[chatId];
    return u && resellers.some(r => r.username === u) ? u : null;
}
function isResellerKey(name, rUser) { return !!rUser && String(name || '').includes(`(R-${rUser})`); }
function isKeyInactive(key) {
    const name = key.name || '';
    const limit = key.dataLimit ? key.dataLimit.bytes : 0;
    const d = name.includes('|') ? name.split('|').pop().trim() : '';
    return name.startsWith('TEST_') || name.startsWith('🔴') || (limit > 0 && limit <= 5000)
        || (/^\d{4}-\d{2}-\d{2}$/.test(d) && d < moment.tz('Asia/Yangon').format('YYYY-MM-DD'));
}
// Reseller may switch only own, active keys that still have data left
async function resellerCanSwitch(serverUrl, key, rUser) {
    if (!isResellerKey(key.name, rUser) || isKeyInactive(key)) return false;
    const limit = key.dataLimit ? key.dataLimit.bytes : 0;
    if (!limit) return true;
    const mRes = await axiosClient.get(`${serverUrl}/metrics/transfer`);
    return ((mRes.data.bytesTransferredByUserId || {})[key.id] || 0) < limit;
}

function verifyTelegramInitData(initData) {
    if (!initData || !config.bot_token) return null;
    try {
        const params = new URLSearchParams(initData);
        const hash = params.get('hash');
        if (!hash) return null;
        params.delete('hash');
        const dataCheckString = [...params.entries()]
            .sort(([a], [b]) => a.localeCompare(b))
            .map(([k, v]) => `${k}=${v}`)
            .join('\n');
        const secretKey = crypto.createHmac('sha256', 'WebAppData').update(config.bot_token).digest();
        const computed = crypto.createHmac('sha256', secretKey).update(dataCheckString).digest('hex');
        const a = Buffer.from(computed), b = Buffer.from(hash);
        if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;
        const authDate = Number(params.get('auth_date'));
        const age = Date.now() / 1000 - authDate;
        if (!Number.isFinite(authDate) || age < -30 || age > 24 * 60 * 60) return null;
        const userStr = params.get('user');
        return userStr ? JSON.parse(userStr) : null;
    } catch (e) { return null; }
}

function requireMiniAuth(req, res, next) {
    loadConfig();
    const initData = req.headers['x-telegram-init-data'] || '';
    const tgUser = verifyTelegramInitData(initData);
    if (!tgUser || !tgUser.id) {
        return res.status(401).json({ error: 'Invalid Telegram session. Open from Telegram Bot.' });
    }
    req.tgUser = tgUser;
    req.isAdmin = isAdminChat(tgUser.id);
    next();
}

app.get('/api/mini/me', requireMiniAuth, (req, res) => {
    res.json({ id: req.tgUser.id, name: req.tgUser.first_name || '', isAdmin: req.isAdmin, reseller: getResellerOf(req.tgUser.id), balance: (resellers.find(r => r.username === getResellerOf(req.tgUser.id)) || {}).balance });
});

// Mini App theme (public, presentation only)
app.get('/api/mini/theme', (req, res) => {
    loadConfig();
    const pick = (v, re, d) => re.test(String(v || '')) ? String(v) : d;
    res.set('Cache-Control', 'no-store');
    res.json({
        ui: pick(config.mini_ui, /^(bento|night|ticket)$/, 'bento'),
        banner: String(config.mini_banner || '').slice(0, 120),
        theme: pick(config.mini_theme, /^[a-z]{1,20}$/, 'default'),
        accent: pick(config.mini_accent, /^#[0-9a-fA-F]{6}$/, ''),
        bg: pick(config.mini_bg, /^(data:image\/jpeg;base64,[A-Za-z0-9+\/=]+|https:\/\/[^\s"'()\\]+)$/, ''),
        opacity: Math.min(100, Math.max(40, Number(config.mini_card_opacity) || 88))
    });
});

// Mini App presentation settings: safe, non-secret values only
app.get('/api/mini/settings', requireMiniAuth, (req, res) => {
    loadConfig();
    const symbol = String(config.currency_symbol || 'Ks').trim().slice(0, 8) || 'Ks';
    const position = config.currency_position === 'before' ? 'before' : 'after';
    const defaultLanguage = config.mini_default_language === 'en' ? 'en' : 'my';
    res.set('Cache-Control', 'no-store');
    res.json({ currency_symbol: symbol, currency_position: position, default_language: defaultLanguage });
});

app.get('/api/mini/plans', requireMiniAuth, (req, res) => {
    loadConfig();
    const pick = list => (list || []).map(p => ({ days: p.days, gb: p.gb, price: p.price }));
    const reseller = getResellerOf(req.tgUser.id);
    const resellerPlans = (config.reseller_plans && config.reseller_plans.length) ? config.reseller_plans : config.plans;
    res.json({
        plans: reseller ? [] : pick(config.plans),
        resellerPlans: (reseller || req.isAdmin) ? pick(resellerPlans) : []
    });
});

app.post('/api/mini/buy', requireMiniAuth, async (req, res) => {
    loadConfig();
    const chatId = req.tgUser.id;
    const p = (config.plans || [])[Number(req.body.planIndex)];
    const srv = getServers()[Number(req.body.serverIndex)];
    if (!bot || !p || !srv) return res.status(400).json({ error: 'Package or server not found' });
    if (!canSellOn(srv, chatId)) return res.status(403).json({ error: botText('sales_closed') });
    const sName = srv.name || 'Server';
    const payTxt = (config.payments || []).map(x => `▪️ ${escapeHtml(x.name)}: <code>${escapeHtml(x.num)}</code> (${escapeHtml(x.owner)})`).join('\n');
    try {
        await bot.sendMessage(chatId, `✅ <b>Plan:</b> ${p.days} Days (${p.gb}GB)\n${flagOf(sName)} <b>Server:</b> ${escapeHtml(sName)}\n💰 <b>Price:</b> ${p.price} Ks\n\n💸 <b>Payments:</b>\n${payTxt}\n\n${escapeHtml(botText('payment_note'))}`, { parse_mode: 'HTML' });
    } catch (e) {
        return res.status(502).json({ error: 'Bot could not send the payment message' });
    }
    userStates[chatId] = {
        status: 'WAITING_SLIP', plan: p, type: 'NEW',
        name: [req.tgUser.first_name, req.tgUser.last_name].filter(Boolean).join(' '),
        username: req.tgUser.username,
        targetServerIndex: Number(req.body.serverIndex), targetServerName: sName
    };
    saveUserStates();
    res.json({ success: true });
});

app.get('/api/mini/servers', requireMiniAuth, async (req, res) => {
    const servers = getServers();
    const out = await Promise.all(servers.map(async (s, idx) => {
        if (!req.isAdmin && !isServerEnabled(s)) return null;
        try {
            const started = Date.now();
            const kRes = await axiosClient.get(`${s.url}/access-keys`);
            return { country: codeOf(s), ping: Date.now() - started, index: idx, name: s.name || `Server ${idx + 1}`, online: true, enabled: isServerEnabled(s), keyCount: (kRes.data.accessKeys || []).length };
        } catch (e) {
            return { country: codeOf(s), index: idx, name: s.name || `Server ${idx + 1}`, online: false, enabled: isServerEnabled(s), keyCount: 0 };
        }
    }));
    res.json(out.filter(Boolean));
});

app.get('/api/mini/keys', requireMiniAuth, async (req, res) => {
    const servers = getServers();
    const idTag = `[ID:${req.tgUser.id}]`;
    const rUser = getResellerOf(req.tgUser.id);
    const today = moment.tz('Asia/Yangon').format('YYYY-MM-DD');
    let list = [];
    const seenKeys = new Set();

    for (let idx = 0; idx < servers.length; idx++) {
        const srv = servers[idx];
        try {
            const [kRes, mRes] = await Promise.all([
                axiosClient.get(`${srv.url}/access-keys`),
                axiosClient.get(`${srv.url}/metrics/transfer`)
            ]);
            for (const k of (kRes.data.accessKeys || [])) {
                const name = k.name || '';
                const resold = isResellerKey(name, rUser);
                if (!req.isAdmin && !name.includes(idTag) && !resold) continue;
                if (seenKeys.has(k.accessUrl)) continue;
                seenKeys.add(k.accessUrl);

                const rawUsage = (mRes.data.bytesTransferredByUserId || {})[k.id] || 0;
                const rawLimit = k.dataLimit ? k.dataLimit.bytes : 0;
                const { displayUsed, displayLimit } = getDisplayData(srv.url, k.id, rawUsage, rawLimit);
                const remaining = displayLimit > 0 ? Math.max(0, displayLimit - displayUsed) : 0;
                const isTrial = name.startsWith('TEST_');
                let expireDate = '';
                if (name.includes('|')) {
                    const d = name.split('|').pop().trim();
                    if (/^\d{4}-\d{2}-\d{2}$/.test(d)) expireDate = d;
                }
                const isBlocked = (rawLimit > 0 && rawLimit <= 5000) || name.startsWith('🔴');
                const isExpiredFlag = expireDate && expireDate < today;
                const isFull = displayLimit > 5000 && displayUsed >= displayLimit;
                const token = getOrCreateSsconfToken(srv.url, k.id);
                let cleanName = name.split('|')[0].replace(/\[ID:\d+\]/g, '').replace(/🔴\s*(\[BLOCKED\]\s*)?/g, '').trim();
                if (resold && !req.isAdmin) cleanName = cleanName.replace(`(R-${rUser})`, '').trim();

                list.push({
                    resold,
                    canRename: !req.isAdmin && resold && !isTrial && !isBlocked && !isExpiredFlag,
                    canRenew: !name.includes('TEST_') && (req.isAdmin || resold || name.includes(idTag)),
                    canPayRenew: !name.includes('TEST_') && !rUser && name.includes(idTag),
                    token,
                    id: k.id,
                    serverIndex: idx,
                    serverName: srv.name || `Server ${idx + 1}`,
                    name: cleanName,
                    rawName: name.split('|')[0].trim(),
                    expireDate,
                    usedBytes: displayUsed,
                    limitBytes: displayLimit,
                    remainingBytes: remaining,
                    isTrial,
                    isBlocked,
                    isExpired: !!isExpiredFlag,
                    isFull,
                    canSwitch: req.isAdmin || (!isTrial && !isBlocked && !isExpiredFlag && !isFull),
                    ssconfUrl: getSsconfUrl(srv.url, k.id, cleanName),
                    subUrl: getHiddifySubUrl(srv.url, k.id)
                });
            }
        } catch (e) {}
    }
    res.json(list);
});

app.post('/api/mini/switch-server', requireMiniAuth, async (req, res) => {
    const { token, targetServerIndex } = req.body;
    if (!token || targetServerIndex === undefined) return res.status(400).json({ error: 'Missing parameters' });
    const mapping = ssconfMap[token];
    if (!mapping) return res.status(404).json({ error: 'Key not found' });

    const servers = getServers();
    const targetSrv = servers[parseInt(targetServerIndex, 10)];
    if (!targetSrv) return res.status(400).json({ error: 'Invalid target server' });
    if (!req.isAdmin && !isServerEnabled(targetSrv)) return res.status(403).json({ error: 'Target server is disabled' });

    try {
        if (!req.isAdmin) {
            const kRes = await axiosClient.get(`${mapping.serverUrl}/access-keys`);
            const key = (kRes.data.accessKeys || []).find(k => String(k.id) === String(mapping.keyId));
            if (!key) return res.status(404).json({ error: 'Key not found' });
            const own = !!key.name && key.name.includes(`[ID:${req.tgUser.id}]`);
            if (!own && !(await resellerCanSwitch(mapping.serverUrl, key, getResellerOf(req.tgUser.id)))) {
                return res.status(403).json({ error: 'Access denied' });
            }
            if (key.name.startsWith('TEST_')) {
                return res.status(403).json({ error: 'Free Trial Key များ Server ပြောင်းလို့မရပါ။' });
            }
        }
        const result = await switchKeyServer(token, parseInt(targetServerIndex, 10));
        res.json({ success: true, serverName: result.serverName, remainingBytes: result.remainingBytes });
    } catch (e) {
        res.status(500).json({ error: e.message || 'Switch failed' });
    }
});

app.post('/api/mini/rename-key', requireMiniAuth, async (req, res) => {
    const { token, name } = req.body;
    const rUser = getResellerOf(req.tgUser.id);
    const mapping = ssconfMap[token];
    if (!rUser) return res.status(403).json({ error: 'Reseller only' });
    if (!mapping) return res.status(404).json({ error: 'Key not found' });
    // Only the display name changes: expiry, data limit, owner tags stay as they are
    const clean = String(name || '').replace(/[|()\[\]]|🔴/g, '').replace(/\s+/g, ' ').trim().slice(0, 40).trim();
    if (!clean || clean.startsWith('TEST_')) return res.status(400).json({ error: 'Invalid name' });
    try {
        const kRes = await axiosClient.get(`${mapping.serverUrl}/access-keys`);
        const key = (kRes.data.accessKeys || []).find(k => String(k.id) === String(mapping.keyId));
        if (!key) return res.status(404).json({ error: 'Key not found' });
        if (!isResellerKey(key.name, rUser) || isKeyInactive(key)) return res.status(403).json({ error: 'Access denied' });
        const idTag = (key.name.match(/\[ID:\d+\]/) || [''])[0];
        const date = key.name.includes('|') ? key.name.split('|').pop().trim() : '';
        const finalName = [clean, idTag, `(R-${rUser})`].filter(Boolean).join(' ') + (date ? ` | ${date}` : '');
        await axiosClient.put(`${mapping.serverUrl}/access-keys/${mapping.keyId}/name`, { name: finalName });
        res.json({ success: true });
    } catch (e) {
        res.status(500).json({ error: e.message || 'Rename failed' });
    }
});

app.post('/api/mini/edit-key', requireMiniAuth, async (req, res) => {
    if (!req.isAdmin) return res.status(403).json({ error: 'Admin only' });
    const { token, name, limitGB, expireDate, restartTopup } = req.body;
    const mapping = ssconfMap[token];
    if (!mapping) return res.status(404).json({ error: 'Key not found' });
    try {
        const finalName = expireDate ? `${String(name).trim()} | ${expireDate}` : String(name).trim();
        if (restartTopup === true) {
            await applyRenewal(mapping.serverUrl, mapping.keyId, Number(limitGB), 0, finalName, { actor: 'Admin', via: 'Mini App' });
            return res.json({ success: true });
        }
        await axiosClient.put(`${mapping.serverUrl}/access-keys/${mapping.keyId}/name`, { name: finalName });
        if (limitGB !== undefined && limitGB !== '' && Number(limitGB) > 0) {
            const offset = getOffset(mapping.serverUrl, mapping.keyId);
            const limitBytes = Math.max(1, offset + Math.floor(Number(limitGB) * 1024 * 1024 * 1024));
            await axiosClient.put(`${mapping.serverUrl}/access-keys/${mapping.keyId}/data-limit`, { limit: { bytes: limitBytes } });
        }
        res.json({ success: true });
    } catch (e) {
        res.status(e.status || 500).json({ error: e.message || 'Edit failed' });
    }
});

app.post('/api/mini/delete-key', requireMiniAuth, async (req, res) => {
    if (!req.isAdmin) return res.status(403).json({ error: 'Admin only' });
    const { token } = req.body;
    const mapping = ssconfMap[token];
    if (!mapping) return res.status(404).json({ error: 'Key not found' });
    try {
        await axiosClient.delete(`${mapping.serverUrl}/access-keys/${mapping.keyId}`);
        delete ssconfMap[token];
        saveSsconfMap();
        res.json({ success: true });
    } catch (e) {
        res.status(500).json({ error: e.message || 'Delete failed' });
    }
});

// --- REDEEM CODES (single use) & SELF RENEW ---
const CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const codeFails = new Map();
const yangonToday = () => moment.tz('Asia/Yangon').format('YYYY-MM-DD');
const normalizeCode = v => String(v || '').toUpperCase().replace(/[^A-Z0-9]/g, '').replace(/(.{4})(?=.)/g, '$1-');
const httpError = (status, message) => Object.assign(new Error(message), { status });
const sendError = (res, e) => res.status(e.status || 500).json({ error: e.status ? e.message : 'မအောင်မြင်ပါ။ ခဏနေမှ ပြန်ကြိုးစားပါ' });

function saveRedeemCodes() {
    fs.writeFileSync(REDEEM_FILE + '.tmp', JSON.stringify(redeemCodes, null, 2), { mode: 0o600 });
    fs.renameSync(REDEEM_FILE + '.tmp', REDEEM_FILE);
}

function findCode(userId, input) {
    let f = codeFails.get(userId);
    if (!f || Date.now() - f.since > 15 * 60 * 1000) f = { count: 0, since: Date.now() };
    if (f.count >= 5) throw httpError(429, 'Code အမှားများနေပါသည်။ ၁၅ မိနစ်အကြာမှ ပြန်ကြိုးစားပါ');
    const code = normalizeCode(input);
    const c = Object.prototype.hasOwnProperty.call(redeemCodes, code) ? redeemCodes[code] : null;
    const problem = !c ? 'Code မမှန်ပါ' : c.usedAt ? 'Code ကို အသုံးပြုပြီးပါပြီ' : c.expiresAt < yangonToday() ? 'Code သက်တမ်းကုန်သွားပါပြီ' : '';
    if (problem) {
        f.count++;
        codeFails.set(userId, f);
        throw httpError(400, problem);
    }
    return { code, gb: c.gb, days: c.days };
}

// Code is marked used BEFORE any await, so two requests can never both use it
function claimCode(userId, input, purpose) {
    const found = findCode(userId, input);
    Object.assign(redeemCodes[found.code], { usedAt: moment.tz('Asia/Yangon').format('YYYY-MM-DD HH:mm'), usedBy: userId, usedFor: purpose });
    try { saveRedeemCodes(); } catch (e) { releaseCode(found.code); throw e; }
    return found;
}

function releaseCode(code) {
    const c = redeemCodes[code];
    if (!c) return;
    delete c.usedAt; delete c.usedBy; delete c.usedFor;
    try { saveRedeemCodes(); } catch (e) {}
}

async function getRenewableKey(token, userId, isAdmin) {
    const mapping = ssconfMap[token];
    if (!mapping) throw httpError(404, 'Key မတွေ့ပါ');
    const kRes = await axiosClient.get(`${mapping.serverUrl}/access-keys`);
    const key = (kRes.data.accessKeys || []).find(k => String(k.id) === String(mapping.keyId));
    if (!key) throw httpError(404, 'Key မတွေ့ပါ');
    const name = key.name || '';
    const own = name.includes(`[ID:${userId}]`);
    if (!isAdmin && !own && !isResellerKey(name, getResellerOf(userId))) throw httpError(403, 'ဤ Key ကို သက်တမ်းတိုးခွင့် မရှိပါ');
    if (name.includes('TEST_')) throw httpError(403, 'Trial Key ကို သက်တမ်းတိုး၍ မရပါ');
    return { key, own, serverUrl: mapping.serverUrl };
}

// ============ TOPUP HISTORY / ALERTS ============
const HISTORY_FILE = path.join(__dirname, 'history.json');
const REMIND_FILE = path.join(__dirname, 'reminders.json');
let history = [], reminded = {};
try { history = JSON.parse(fs.readFileSync(HISTORY_FILE, 'utf8')); } catch (e) {}
try { reminded = JSON.parse(fs.readFileSync(REMIND_FILE, 'utf8')); } catch (e) {}

function addHistory(entry) {
    try {
        history.push({ time: moment.tz('Asia/Yangon').format('YYYY-MM-DD HH:mm:ss'), ...entry });
        if (history.length > 5000) history = history.slice(-5000);
        writePrivate(HISTORY_FILE, JSON.stringify(history));
    } catch (e) { console.error('[HISTORY]', e.message); }
}
function addBalanceHistory(reseller, amount, balance, actor, via) {
    if (Number(amount)) addHistory({ type: 'balance', reseller, amount: Number(amount), balance: Number(balance), actor, via });
}

function ownerChats(name) {
    const id = String(name).match(/\[ID:(\d+)\]/);
    if (id) return [id[1]];
    const r = String(name).match(/\(R-([^)]+)\)/);
    return r ? Object.keys(resellerSessions).filter(c => resellerSessions[c] === r[1]) : [];
}
function saveReminded() {
    try { writePrivate(REMIND_FILE, JSON.stringify(reminded)); } catch (e) {}
}
// တစ်ကြိမ်သာ ပို့သည်။ ပို့မရလျှင်လည်း ထပ်ခါထပ်ခါ မကြိုးစားပါ
function sendOnce(flag, chats, text) {
    if (reminded[flag] || !chats.length) return;
    reminded[flag] = Date.now();
    saveReminded();
    chats.forEach(c => bot.sendMessage(c, text, { parse_mode: 'HTML' }).catch(() => {}));
}
// သက်တမ်း ၃ ရက်အလို နှင့် Data 80% သတိပေးစာ
function remindOwner(key, serverUrl, usage, limit, expireDate) {
    const chats = ownerChats(key.name);
    const id = crypto.createHash('sha256').update(`${serverUrl}|${key.password}`).digest('hex').slice(0, 20);
    const title = escapeHtml(String(key.name).split('|')[0].replace(/\[ID:\d+\]/, '').trim());
    if (/^\d{4}-\d{2}-\d{2}$/.test(expireDate || '')) {
        const left = moment.tz(expireDate, 'YYYY-MM-DD', 'Asia/Yangon').diff(moment.tz('Asia/Yangon').startOf('day'), 'days');
        if (left >= 0 && left <= 3) sendOnce(`exp|${id}|${expireDate}`, chats, `⏰ <b>သက်တမ်းကုန်ခါနီးပါပြီ</b>\n\n👤 ${title}\n📅 ကုန်ဆုံးရက်: ${expireDate} (${left === 0 ? 'ဒီနေ့' : left + ' ရက်လို'})\n\nဆက်သုံးလိုပါက သက်တမ်းတိုးပါ။`);
    }
    if (limit > 5000) {
        const { displayUsed, displayLimit } = getDisplayData(serverUrl, key.id, usage, limit);
        if (!displayLimit) return;
        const percent = displayUsed / displayLimit * 100;
        if (percent < 80) {
            if (reminded[`data|${id}`]) { delete reminded[`data|${id}`]; saveReminded(); }
        } else if (percent < 100) {
            sendOnce(`data|${id}`, chats, `📊 <b>Data ${Math.floor(percent)}% သုံးပြီးပါပြီ</b>\n\n👤 ${title}\n⬇️ ${(displayUsed / 1073741824).toFixed(2)} GB / ${(displayLimit / 1073741824).toFixed(2)} GB\n\nData ကုန်လျှင် Key ပိတ်သွားပါမည်။`);
        }
    }
}

// Server ချိတ်မရ ၃ ကြိမ်ဆက်ဖြစ်လျှင် Admin ကို အကြောင်းကြားသည်
const serverHealth = {};
let checkingServers = false;
async function checkServers() {
    if (checkingServers || !bot) return;
    checkingServers = true;
    try {
        await Promise.all(getServers().filter(isServerEnabled).map(async (srv) => {
            const h = serverHealth[srv.url] || (serverHealth[srv.url] = { fails: 0, down: false });
            const tell = text => adminChatIds().forEach(a => bot.sendMessage(a, text, { parse_mode: 'HTML' }).catch(() => {}));
            const label = escapeHtml(srv.name || 'Server');
            try {
                await axiosClient.get(`${String(srv.url).replace(/\/$/, '')}/server`, { timeout: 10000 });
                if (h.down) tell(`✅ <b>SERVER ပြန်တက်ပါပြီ</b>\n\n🖥️ ${label}`);
                h.fails = 0; h.down = false;
            } catch (e) {
                if (++h.fails >= 3 && !h.down) {
                    h.down = true;
                    tell(`🔴 <b>SERVER ချိတ်မရပါ</b>\n\n🖥️ ${label}\n🕒 ${moment.tz('Asia/Yangon').format('YYYY-MM-DD HH:mm')}`);
                }
            }
        }));
    } finally { checkingServers = false; }
}
setInterval(checkServers, 60 * 1000);

app.get('/api/history', requirePanelAuth, (req, res) => res.json(history.slice().reverse()));

// ============ RESTART & TOPUP ============
// Outline ၏ used data ကို reset လုပ်၍မရသဖြင့် password / port / method တူသော key အသစ်ဖြင့် အစားထိုးသည်
// (User ၏ Key လင့်ခ် မပြောင်းပါ၊ used = 0 B၊ limit = ထည့်လိုက်သော GB)
async function restartKey(serverUrl, keyId, gb, name) {
    const base = String(serverUrl).replace(/\/$/, '');
    const bytes = Math.floor(Number(gb) * 1024 * 1024 * 1024);
    if (!(bytes > 0)) throw httpError(400, 'GB ကို မှန်အောင်ထည့်ပါ');
    const list = async () => (await axiosClient.get(`${base}/access-keys`)).data.accessKeys || [];
    const old = (await list()).find(k => String(k.id) === String(keyId));
    if (!old) throw httpError(404, 'Key မတွေ့ပါ');
    const finalName = String(name === undefined ? old.name || '' : name).replace(/[<>"'`\\]/g, '');

    // Server က password သတ်မှတ်ခွင့် ပေးမပေး အရင်စမ်းသည် (မပေးလျှင် key ဟောင်းကို မထိပါ)
    const probePass = crypto.randomBytes(16).toString('hex');
    const probe = (await axiosClient.post(`${base}/access-keys`, { password: probePass })).data;
    await axiosClient.delete(`${base}/access-keys/${probe.id}`);
    if (probe.password !== probePass) throw httpError(400, 'Outline Server ဗားရှင်း ဟောင်းနေပါသည်။ v1.8 အထက်သို့ update လုပ်ပါ');

    const body = { name: finalName, password: old.password, port: old.port, method: old.method, limit: { bytes } };
    // မဖျက်ခင် မှတ်ထားသည်၊ ကြားဖြတ်ပျက်လျှင် recoverPendingKeys က ယခင်အတိုင်း ပြန်ဖန်တီးပေးမည်
    const usage = (await axiosClient.get(`${base}/metrics/transfer`)).data.bytesTransferredByUserId || {};
    const oldLimit = old.dataLimit ? old.dataLimit.bytes : -1;
    const before = { name: old.name || '', password: old.password, port: old.port, method: old.method };
    if (oldLimit >= 0) before.limit = { bytes: oldLimit > 5000 ? Math.max(1, oldLimit - (usage[keyId] || 0)) : oldLimit };
    const pending = readPending();
    pending[offsetKey(base, keyId)] = { base, oldId: String(keyId), before, used: getDisplayData(base, keyId, usage[keyId] || 0, Math.max(0, oldLimit)).displayUsed };
    writePrivate(PENDING_FILE, JSON.stringify(pending, null, 2));

    await axiosClient.delete(`${base}/access-keys/${keyId}`);
    let fresh = null, lastError = null;
    for (let i = 0; i < 3 && !fresh; i++) {
        try { fresh = (await axiosClient.post(`${base}/access-keys`, body)).data; }
        catch (e) {
            lastError = e;
            await new Promise(r => setTimeout(r, 1500));
            try { fresh = (await list()).find(k => k.password === old.password && k.port === old.port) || null; } catch (x) {}
        }
    }
    if (!fresh) {
        console.error('[RENEW] Key re-create failed, will retry automatically:', lastError && lastError.message);
        throw httpError(500, 'Server ချိတ်မရပါ။ Key ကို ယခင်အတိုင်း အလိုအလျောက် ပြန်ဖန်တီးပေးပါမည်');
    }
    adoptKey(base, keyId, fresh.id);
    clearPending(base, keyId);
    return fresh;
}

const PENDING_FILE = path.join(__dirname, 'pending_renewals.json');
function readPending() {
    try { return JSON.parse(fs.readFileSync(PENDING_FILE, 'utf8')); } catch (e) { return {}; }
}
function clearPending(base, keyId) {
    const pending = readPending();
    delete pending[offsetKey(base, keyId)];
    writePrivate(PENDING_FILE, JSON.stringify(pending, null, 2));
}

// Key ID အသစ်ကို link / session အားလုံးတွင် လိုက်ပြောင်းသည်
function adoptKey(base, oldId, newId, carried = 0) {
    for (const val of Object.values(ssconfMap)) {
        if (val && String(val.serverUrl).replace(/\/$/, '') === base && String(val.keyId) === String(oldId)) val.keyId = String(newId);
    }
    saveSsconfMap();
    usageOffsets[offsetKey(base, newId)] = carried ? -carried : 0;
    usageOffsets[`since|${offsetKey(base, newId)}`] = Date.now();
    delete usageOffsets[offsetKey(base, oldId)];
    delete usageOffsets[`since|${offsetKey(base, oldId)}`];
    saveOffsets();
    delete blockedRegistry[offsetKey(base, oldId)];
    delete blockedRegistry[oldId];
    saveBlockedRegistry();
    for (const st of Object.values(userStates)) {
        if (st && st.renewServerUrl && String(st.renewServerUrl).replace(/\/$/, '') === base && String(st.renewKeyId) === String(oldId)) st.renewKeyId = newId;
    }
    saveUserStates();
}

async function recoverPendingKeys() {
    for (const { base, oldId, before, used } of Object.values(readPending())) {
        const lock = `${base}|${oldId}`;
        if (renewingKeys.has(lock)) continue;
        renewingKeys.add(lock);
        try {
            loadConfig();
            const keys = (await axiosClient.get(`${base}/access-keys`)).data.accessKeys || [];
            if (!keys.some(k => String(k.id) === oldId)) {
                const made = keys.find(k => k.password === before.password && k.port === before.port);
                if (made) adoptKey(base, oldId, made.id);
                else adoptKey(base, oldId, (await axiosClient.post(`${base}/access-keys`, before)).data.id, used);
                console.log(`[RENEW] Recovered key ${oldId}`);
            }
            clearPending(base, oldId);
        } catch (e) {
        } finally {
            renewingKeys.delete(lock);
        }
    }
}
setInterval(recoverPendingKeys, 2 * 60 * 1000);
setTimeout(recoverPendingKeys, 15 * 1000);

// ရက်ကို လက်ကျန်ရက်ပေါ် ထပ်ပေါင်း၊ Data ကို အသစ်ပြန်စသည်။ name ပေးလျှင် ထိုအမည်/ရက်ကို တိုက်ရိုက်သုံးသည်
async function applyRenewal(serverUrl, keyId, gb, days, name, by = {}) {
    const lock = `${String(serverUrl).replace(/\/$/, '')}|${keyId}`;
    if (renewingKeys.has(lock)) throw httpError(409, 'ဤ Key ကို သက်တမ်းတိုးနေဆဲ ဖြစ်ပါသည်');
    renewingKeys.add(lock);
    try {
        const kRes = await axiosClient.get(`${serverUrl}/access-keys`);
        const key = (kRes.data.accessKeys || []).find(k => String(k.id) === String(keyId));
        if (!key) throw httpError(404, 'Key မတွေ့ပါ');
        const newDate = name === undefined ? calculateExtendedDate(key.name, days) : (String(name).includes('|') ? String(name).split('|').pop().trim() : '');
        if (name !== undefined && newDate && newDate < yangonToday()) throw httpError(400, 'ကုန်ဆုံးရက်က ကျော်နေပါသည်။ ရက်အသစ် ရွေးပါ');
        const cleanName = String(name === undefined ? key.name || '' : name).split('|')[0].replace(/🔴\s*(\[BLOCKED\]\s*)?/g, '').trim();
        const fresh = await restartKey(serverUrl, keyId, gb, name === undefined ? `${cleanName} | ${newDate}` : String(name).replace(/🔴\s*(\[BLOCKED\]\s*)?/g, '').trim());
        const srv = getServers().find(x => String(x.url).replace(/\/$/, '') === String(serverUrl).replace(/\/$/, ''));
        addHistory({ type: 'renew', key: cleanName, keyId: fresh.id, server: (srv && srv.name) || 'Server', gb: Number(gb), expire: newDate, ...by });
        return { newDate, name: cleanName, keyId: fresh.id };
    } finally {
        renewingKeys.delete(lock);
    }
}

// Reseller: balance ကို အရင်နှုတ်ပြီး မအောင်မြင်လျှင် ပြန်ထည့်ပေးသည်
async function resellerRenew(rUser, serverUrl, keyId, plan, via) {
    const price = parseInt(plan && plan.price, 10);
    if (!plan || !Number.isFinite(price)) throw httpError(400, 'Package မတွေ့ပါ');
    const kRes = await axiosClient.get(`${serverUrl}/access-keys`);
    const key = (kRes.data.accessKeys || []).find(k => String(k.id) === String(keyId));
    if (!key) throw httpError(404, 'Key မတွေ့ပါ');
    if (!isResellerKey(key.name, rUser) || String(key.name).includes('TEST_')) throw httpError(403, 'ဤ Key ကို သက်တမ်းတိုးခွင့် မရှိပါ');
    const r = resellers.find(x => x.username === rUser); // await ပြီးမှ ယူရသည်
    if (!r) throw httpError(403, 'Reseller မတွေ့ပါ');
    if (parseInt(r.balance, 10) < price) throw httpError(400, 'Balance မလုံလောက်ပါ');
    r.balance = parseInt(r.balance, 10) - price;
    saveResellers();
    try {
        const out = await applyRenewal(serverUrl, keyId, plan.gb, plan.days, undefined, { actor: `Reseller ${rUser}`, reseller: rUser, amount: -price, balance: r.balance, via });
        return { ...out, balance: r.balance };
    } catch (e) {
        const cur = resellers.find(x => x.username === rUser);
        if (cur) { cur.balance = parseInt(cur.balance, 10) + price; saveResellers(); }
        throw e;
    }
}

// ============ 30 ရက်ကျော် Plan အတွက် Data ကန့်သတ်ချက် ============
// Outline က နောက်ဆုံး ၃၀ ရက်စာ usage ကိုသာ ရေတွက်သဖြင့် ၂၉ ရက်ပြည့်တိုင်း ကျန် GB ဖြင့် key ကို လဲပေးသည်။
// သုံးပြီးသား GB ကို အနှုတ် offset အဖြစ် သိမ်းသဖြင့် Used / Limit က plan အတိုင်း ဆက်ပြသည်
const CYCLE_MS = 29 * 24 * 60 * 60 * 1000;
let cycleRunning = false;
async function rotateLongPlanKeys() {
    if (cycleRunning || restoreRunning) return;
    cycleRunning = true;
    try {
        loadConfig();
        for (const srv of getServers()) {
            try {
                const base = String(srv.url).replace(/\/$/, '');
                const keys = (await axiosClient.get(`${base}/access-keys`)).data.accessKeys || [];
                const usage = (await axiosClient.get(`${base}/metrics/transfer`)).data.bytesTransferredByUserId || {};
                for (const key of keys) {
                    const name = key.name || '';
                    const limit = key.dataLimit ? key.dataLimit.bytes : 0;
                    const date = name.includes('|') ? name.split('|').pop().trim() : '';
                    if (limit <= 5000 || name.startsWith('🔴') || name.startsWith('TEST_') || !/^\d{4}-\d{2}-\d{2}$/.test(date)) continue;
                    const stamp = `since|${offsetKey(base, key.id)}`;
                    const since = usageOffsets[stamp];
                    if (!since) { usageOffsets[stamp] = Date.now(); saveOffsets(); continue; }
                    if (Date.now() - since < CYCLE_MS) continue;
                    // ၃၀ ရက်အတွင်း ကုန်မည့် plan ကို လဲရန်မလို
                    if (date <= moment(since).tz('Asia/Yangon').add(30, 'days').format('YYYY-MM-DD')) continue;
                    const raw = usage[key.id] || 0;
                    const remaining = limit - raw;
                    const lock = `${base}|${key.id}`;
                    if (remaining <= 5000 || renewingKeys.has(lock)) continue; // ပြည့်ပြီးသားကို Guardian က ပိတ်မည်
                    const { displayUsed } = getDisplayData(base, key.id, raw, limit);
                    renewingKeys.add(lock);
                    try {
                        const fresh = await restartKey(base, key.id, remaining / (1024 * 1024 * 1024));
                        usageOffsets[offsetKey(base, fresh.id)] = -displayUsed;
                        saveOffsets();
                    } catch (e) { console.error(`[CYCLE] key ${key.id}:`, e.message); }
                    finally { renewingKeys.delete(lock); }
                }
            } catch (e) {}
        }
    } finally { cycleRunning = false; }
}
setInterval(rotateLongPlanKeys, 60 * 60 * 1000);
setTimeout(rotateLongPlanKeys, 60 * 1000);

// Mini Web: Reseller က Package ရွေးပြီး Balance ဖြင့် သက်တမ်းတိုးသည် (Restart & Topup)
app.post('/api/mini/reseller-renew', requireMiniAuth, async (req, res) => {
    try {
        const rUser = getResellerOf(req.tgUser.id);
        if (!rUser) throw httpError(403, 'Reseller Login ဝင်ပါ');
        const mapping = ssconfMap[req.body.token];
        if (!mapping) throw httpError(404, 'Key မတွေ့ပါ');
        const plans = (config.reseller_plans && config.reseller_plans.length) ? config.reseller_plans : config.plans;
        const out = await resellerRenew(rUser, mapping.serverUrl, mapping.keyId, (plans || [])[Number(req.body.planIndex)], 'Mini App');
        res.json({ success: true, expireDate: out.newDate, balance: out.balance });
    } catch (e) { sendError(res, e); }
});

// Web Panel: on/off ခလုတ် — ပိတ်ချိန်က limit ကို မှတ်ထားပြီး ပြန်ဖွင့်လျှင် ထိုအတိုင်း ပြန်ထားသည်
app.post('/api/toggle-key', requirePanelAuth, async (req, res) => {
    loadConfig();
    try {
        const { serverUrl, keyId, enable } = req.body;
        const srv = getServers().find(x => String(x.url).replace(/\/$/, '') === String(serverUrl || '').replace(/\/$/, ''));
        if (!srv) throw httpError(403, 'Server URL is not registered in panel config.');
        const base = String(srv.url).replace(/\/$/, '');
        const key = ((await axiosClient.get(`${base}/access-keys`)).data.accessKeys || []).find(k => String(k.id) === String(keyId));
        if (!key) throw httpError(404, 'Key မတွေ့ပါ');
        const hold = `hold|${offsetKey(base, key.id)}`;
        const limitUrl = `${base}/access-keys/${key.id}/data-limit`;
        const current = key.dataLimit ? key.dataLimit.bytes : -1; // -1 = အကန့်အသတ်မရှိ
        if (!enable) {
            if (current === -1 || current > 5000) { usageOffsets[hold] = current; saveOffsets(); }
            await axiosClient.put(limitUrl, { limit: { bytes: 1 } });
        } else {
            if (String(key.name || '').startsWith('🔴')) throw httpError(400, 'Data ကုန် / ရက်ကုန်၍ ပိတ်ထားသော Key ဖြစ်ပါသည်။ Restart & Top Up လုပ်ပါ');
            const saved = usageOffsets[hold];
            if (saved === undefined) throw httpError(400, 'မူလ limit မှတ်တမ်း မရှိပါ။ Edit ထဲမှ GB ထည့်ပြီး Save လုပ်ပါ');
            if (saved === -1) await axiosClient.delete(limitUrl);
            else await axiosClient.put(limitUrl, { limit: { bytes: saved } });
            delete usageOffsets[hold];
            saveOffsets();
        }
        res.json({ success: true });
    } catch (e) { sendError(res, e); }
});

// Web Panel: Restart & Top Up
app.post('/api/renew-key', requirePanelAuth, async (req, res) => {
    loadConfig();
    try {
        const { serverUrl, keyId, gb, name } = req.body;
        const srv = getServers().find(x => String(x.url).replace(/\/$/, '') === String(serverUrl || '').replace(/\/$/, ''));
        if (!srv) throw httpError(403, 'Server URL is not registered in panel config.');
        const out = await applyRenewal(srv.url, keyId, gb, 0, String(name || ''), { actor: 'Admin', via: 'Web' });
        res.json({ success: true, keyId: out.keyId });
    } catch (e) { sendError(res, e); }
});

function tellUserAndAdmins(userId, userText, adminText) {
    if (!bot) return;
    bot.sendMessage(userId, userText, { parse_mode: 'HTML' }).catch(() => {});
    String(config.admin_id || '').split(',').map(i => i.trim()).filter(i => i && i !== String(userId))
        .forEach(id => bot.sendMessage(id, adminText, { parse_mode: 'HTML' }).catch(() => {}));
}

app.post('/api/mini/redeem-check', requireMiniAuth, (req, res) => {
    try {
        const { gb, days } = findCode(req.tgUser.id, req.body.code);
        res.json({ gb, days });
    } catch (e) { sendError(res, e); }
});

app.post('/api/mini/redeem-new', requireMiniAuth, async (req, res) => {
    const userId = req.tgUser.id;
    const serverIndex = Number(req.body.serverIndex);
    const srv = getServers()[serverIndex];
    if (!srv) return res.status(400).json({ error: 'Server မတွေ့ပါ' });
    if (!canSellOn(srv, userId)) return res.status(403).json({ error: botText('sales_closed') });
    let used;
    try {
        used = claimCode(userId, req.body.code, `New key (${srv.name || 'Server'})`);
        const expireDate = moment.tz('Asia/Yangon').add(used.days, 'days').format('YYYY-MM-DD');
        const person = [req.tgUser.first_name, req.tgUser.last_name].filter(Boolean).join(' ').replace(/[|\[\]]|🔴|TEST_/g, '').trim() || 'User';
        const name = `${person}${req.tgUser.username ? ' @' + req.tgUser.username : ''} [ID:${userId}] | ${expireDate}`;
        await createKeyOnServer(serverIndex, name, Math.floor(used.gb * 1024 * 1024 * 1024));
        const info = `📦 ${used.gb} GB\n📅 Expire: ${expireDate}\n🖥️ ${escapeHtml(srv.name || 'Server')}`;
        tellUserAndAdmins(userId, `🎉 <b>Key အသစ် ရပါပြီ</b>\n${info}\n\nMini App ထဲတွင် Key ကို Copy ယူပါ`, `🎟️ <b>CODE REDEEMED (New Key)</b>\n👤 ${escapeHtml(person)}\n${info}\n🔑 <code>${used.code}</code>`);
        res.json({ success: true, expireDate });
    } catch (e) {
        if (used) releaseCode(used.code);
        sendError(res, e);
    }
});

app.post('/api/mini/renew-code', requireMiniAuth, async (req, res) => {
    const userId = req.tgUser.id;
    let used;
    try {
        const { key, serverUrl } = await getRenewableKey(req.body.token, userId, req.isAdmin);
        used = claimCode(userId, req.body.code, `Renew key #${key.id}`);
        const r = await applyRenewal(serverUrl, key.id, used.gb, used.days, undefined, { actor: `User ${userId}`, via: 'Redeem Code', code: used.code });
        const info = `👤 ${escapeHtml(r.name)}\n📅 New Expire: ${r.newDate}\n📦 Data: ${used.gb} GB`;
        tellUserAndAdmins(userId, `<b>${escapeHtml(botText('renew_success'))}</b>\n${info}`, `🎟️ <b>CODE REDEEMED (Renew)</b>\n${info}\n🔑 <code>${used.code}</code>`);
        res.json({ success: true, expireDate: r.newDate });
    } catch (e) {
        if (used) releaseCode(used.code);
        sendError(res, e);
    }
});

app.post('/api/mini/renew-pay', requireMiniAuth, async (req, res) => {
    loadConfig();
    const chatId = req.tgUser.id;
    const p = (config.plans || [])[Number(req.body.planIndex)];
    if (!bot || !p) return res.status(400).json({ error: 'Package မတွေ့ပါ' });
    try {
        const { key, own, serverUrl } = await getRenewableKey(req.body.token, chatId, req.isAdmin);
        if (!own || getResellerOf(chatId)) throw httpError(403, 'ကိုယ်ပိုင် Key အတွက်သာ ရပါသည်');
        const keyName = (key.name || '').split('|')[0].replace(/🔴\s*(\[BLOCKED\]\s*)?|\[ID:\d+\]/g, '').trim();
        const payTxt = (config.payments || []).map(x => `▪️ ${escapeHtml(x.name)}: <code>${escapeHtml(x.num)}</code> (${escapeHtml(x.owner)})`).join('\n');
        await bot.sendMessage(chatId, `🔄 <b>သက်တမ်းတိုး:</b> ${escapeHtml(keyName)}\n✅ <b>Plan:</b> ${p.days} Days (${p.gb}GB)\n💰 <b>Price:</b> ${p.price} Ks\n\n💸 <b>Payments:</b>\n${payTxt}\n\n${escapeHtml(botText('payment_note'))}`, { parse_mode: 'HTML' });
        const server = getServers().find(x => x.url === serverUrl);
        userStates[chatId] = {
            status: 'WAITING_SLIP', plan: p, type: 'RENEW', name: keyName, username: req.tgUser.username,
            renewKeyId: key.id, renewServerUrl: serverUrl, targetServerName: (server && server.name) || 'Server'
        };
        saveUserStates();
        res.json({ success: true });
    } catch (e) { sendError(res, e); }
});

app.get('/api/redeem-codes', requirePanelAuth, (req, res) => {
    loadConfig();
    const today = yangonToday();
    res.json(Object.entries(redeemCodes).map(([code, c]) => ({ code, ...c, status: c.usedAt ? 'used' : c.expiresAt < today ? 'expired' : 'unused' })).reverse());
});

app.post('/api/redeem-codes', requirePanelAuth, (req, res) => {
    loadConfig();
    const gb = Number(req.body.gb), days = Number(req.body.days), count = Number(req.body.count || 1);
    const expiresAt = String(req.body.expiresAt || '');
    if (!(gb > 0 && gb <= 100000) || !Number.isInteger(days) || days < 1 || days > 3650) return res.status(400).json({ error: 'GB နှင့် ရက်ကို မှန်အောင်ထည့်ပါ' });
    if (!moment(expiresAt, 'YYYY-MM-DD', true).isValid() || expiresAt < yangonToday()) return res.status(400).json({ error: 'Code သက်တမ်းကုန်ရက် မှားနေပါသည်' });
    if (!Number.isInteger(count) || count < 1 || count > 100) return res.status(400).json({ error: 'အရေအတွက် 1 မှ 100 အထိ' });
    const created = [];
    while (created.length < count) {
        const code = normalizeCode(Array.from({ length: 12 }, () => CODE_CHARS[crypto.randomInt(CODE_CHARS.length)]).join(''));
        if (redeemCodes[code]) continue;
        redeemCodes[code] = { gb, days, expiresAt, createdAt: yangonToday() };
        created.push(code);
    }
    try { saveRedeemCodes(); } catch (e) { return res.status(500).json({ error: 'Code သိမ်းမရပါ' }); }
    res.json({ success: true, codes: created });
});

app.post('/api/redeem-codes/delete', requirePanelAuth, (req, res) => {
    loadConfig();
    delete redeemCodes[String(req.body.code || '')];
    try { saveRedeemCodes(); } catch (e) { return res.status(500).json({ error: 'ဖျက်မရပါ' }); }
    res.json({ success: true });
});

app.get('/api/bot-texts', requirePanelAuth, (req, res) => {
    loadConfig();
    res.json(Object.entries(BOT_TEXTS).map(([key, [label, def]]) => ({ key, label, def, value: (config.texts || {})[key] || '' })));
});

app.post('/api/restart-bot', requirePanelAuth, (req, res) => {
    loadConfig();
    if (!config.bot_token) return res.status(400).json({ error: 'Bot Token မထည့်ရသေးပါ' });
    res.json({ success: true });
    scheduleBotRestart(500);
});

// --- PANEL AUTHENTICATION (CROSS-BROWSER VPS SYNCED) ---
// Admin account ကို installer (.env) မှသာ ဖန်တီးသည်၊ Web မှ အသစ်ဖွင့်ခွင့် မရှိပါ
app.get('/api/auth-status', (req, res) => {
    loadConfig();
    res.json({ hasAccount: true, hasLockedApi: true, authenticated: isValidPanelSession(req) });
});

app.post('/api/panel-login', (req, res) => {
    loadConfig();
    const ip = getClientIp(req);
    if (isRateLimited(ip)) {
        return res.status(429).json({ error: "Too many failed login attempts. Try again in 15 minutes." });
    }
    const { username, password } = req.body;
    if (!username || !password) {
        return res.status(400).json({ error: "Username and Password required" });
    }
    if (!config.panel_user || !config.panel_pass_hash) {
        return res.status(400).json({ error: "Account not set up yet" });
    }
    if (String(username).trim() === config.panel_user && verifyPassword(String(password).trim())) {
        clearFailedLogin(ip);
        const token = issuePanelSession(res);
        res.json({ success: true, token });
    } else {
        recordFailedLogin(ip);
        res.status(401).json({ error: "Invalid Username or Password!" });
    }
});

app.post('/api/panel-logout', (req, res) => {
    const token = getSessionToken(req);
    if (token && panelSessions[token]) {
        delete panelSessions[token];
        savePanelSessions();
    }
    res.setHeader('Set-Cookie', 'vpn_panel_session=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0');
    res.json({ success: true });
});

app.post('/api/change-credentials', requirePanelAuth, (req, res) => {
    loadConfig();
    const { currentPassword, newUsername, newPassword } = req.body;
    if (!newUsername || !newPassword) return res.status(400).json({ error: "New username & password required" });
    if (isRateLimited(getClientIp(req)) || !verifyPassword(String(currentPassword || '').trim())) {
        recordFailedLogin(getClientIp(req));
        return res.status(401).json({ error: "Current Password is incorrect!" });
    }
    config.panel_user = newUsername.trim();
    if (newPassword.trim().length < 8) return res.status(400).json({ error: 'Password အနည်းဆုံး ၈ လုံး ထားပါ' });
    config.panel_pass = newPassword.trim();
    saveConfig();
    panelSessions = {};
    const token = issuePanelSession(res);
    res.json({ success: true, token });
});

// --- PROTECTED API ROUTES FOR SYNC & PROXY ---
app.post('/api/outline-proxy', requirePanelAuth, async (req, res) => {
    const { serverUrl, endpoint, method = 'GET', data = null } = req.body;
    if (!serverUrl || !endpoint) return res.status(400).json({ error: "Missing serverUrl or endpoint" });

    const allowedUrls = getServers().map(s => s.url.replace(/\/$/, ''));
    if (config.locked_api_url) allowedUrls.push(config.locked_api_url.replace(/\/$/, ''));
    const normalizedTarget = serverUrl.trim().replace(/\/$/, '');
    if (!allowedUrls.includes(normalizedTarget)) {
        return res.status(403).json({ error: "Server URL is not registered in panel config." });
    }

    const allowedMethods = ['GET', 'POST', 'PUT', 'DELETE'];
    const safeMethod = String(method).toUpperCase();
    if (!allowedMethods.includes(safeMethod)) {
        return res.status(400).json({ error: "Invalid HTTP method" });
    }

    try {
        const cleanUrl = normalizedTarget + '/' + String(endpoint).replace(/^\//, '');
        const limitEdit = safeMethod === 'PUT' && String(endpoint).match(/^\/?access-keys\/([^/]+)\/data-limit$/);
        let oldKey = null;
        if (limitEdit) {
            try { oldKey = ((await axiosClient.get(`${normalizedTarget}/access-keys`)).data.accessKeys || []).find(k => String(k.id) === limitEdit[1]); } catch (e) {}
        }
        const response = await axiosClient({ method: safeMethod, url: cleanUrl, data });
        const bytes = data && data.limit && Number(data.limit.bytes);
        if (oldKey && bytes > 5000 && Math.abs(bytes - (oldKey.dataLimit ? oldKey.dataLimit.bytes : 0)) > 20 * 1024 * 1024) {
            const srv = getServers().find(x => String(x.url).replace(/\/$/, '') === normalizedTarget);
            const [keyName, expire] = String(oldKey.name || '').split('|').map(x => x.trim());
            addHistory({ type: 'edit', key: keyName, keyId: oldKey.id, server: (srv && srv.name) || 'Server', gb: Math.round((bytes - getOffset(normalizedTarget, oldKey.id)) / 1073741824 * 100) / 100, expire: expire || '', actor: 'Admin', via: 'Web' });
        }
        res.json(response.data);
    } catch (error) {
        res.status(500).json({ error: error.message || "Failed to connect to Outline Server" });
    }
});

// --- KEY ACTIVITY TRACKER (Online / Offline / Last Online) ---
const ACTIVITY_FILE = path.join(__dirname, 'key_activity.json');
const ONLINE_WINDOW_MS = 60 * 1000;
let keyActivity = {};
let lastUsageSnapshot = {};
try { if (fs.existsSync(ACTIVITY_FILE)) keyActivity = JSON.parse(fs.readFileSync(ACTIVITY_FILE, 'utf8')); } catch (e) {}
function saveActivity() {
    try { fs.writeFileSync(ACTIVITY_FILE, JSON.stringify(keyActivity)); } catch (e) {}
}
function updateActivity(srvUrl, metrics, expKeys) {
    const now = Date.now();
    let changed = false;
    for (const [kid, bytes] of Object.entries(metrics || {})) {
        const ck = `${srvUrl}::${kid}`;
        const prev = lastUsageSnapshot[ck];
        if (prev !== undefined && bytes > prev) { keyActivity[ck] = now; changed = true; }
        lastUsageSnapshot[ck] = bytes;
    }
    (expKeys || []).forEach(k => {
        let t = k && k.connection && k.connection.lastTrafficSeen;
        if (!t) return;
        t = t < 1e12 ? t * 1000 : t;
        const ck = `${srvUrl}::${k.accessKeyId}`;
        if (!keyActivity[ck] || t > keyActivity[ck]) { keyActivity[ck] = t; changed = true; }
    });
    if (changed) saveActivity();
}
async function fetchExpMetrics(srvUrl) {
    try {
        const r = await axiosClient.get(`${srvUrl}/experimental/server/metrics?since=24h`, { timeout: 5000 });
        return r.data.accessKeys || [];
    } catch (e) { return []; }
}
async function pollActivity() {
    loadConfig();
    for (const srv of getServers()) {
        try {
            const mRes = await axiosClient.get(`${srv.url}/metrics/transfer`);
            const exp = await fetchExpMetrics(srv.url);
            updateActivity(srv.url, mRes.data.bytesTransferredByUserId || {}, exp);
        } catch (e) {}
    }
}
setInterval(pollActivity, 10000);
setTimeout(pollActivity, 3000);

app.get('/api/servers-status', requirePanelAuth, async (req, res) => {
    loadConfig();
    const servers = getServers();
    const results = await Promise.all(servers.map(async (srv, idx) => {
        try {
            const [kRes, mRes] = await Promise.all([
                axiosClient.get(`${srv.url}/access-keys`),
                axiosClient.get(`${srv.url}/metrics/transfer`)
            ]);
            updateActivity(srv.url, mRes.data.bytesTransferredByUserId || {}, []);
            const nowTs = Date.now();
            const keysWithSub = (kRes.data.accessKeys || []).map(k => {
                const ls = keyActivity[`${srv.url}::${k.id}`] || 0;
                const kName = k.name || '';
                const kLimit = k.dataLimit ? k.dataLimit.bytes : 0;
                const kUsage = (mRes.data.bytesTransferredByUserId || {})[k.id] || 0;
                const kBlocked = (kLimit > 0 && kLimit <= 5000) || kName.includes('[BLOCKED]') || kName.startsWith('🔴');
                let kExpired = false;
                if (kName.includes('|')) {
                    const dStr = kName.split('|').pop().trim();
                    if (/^\d{4}-\d{2}-\d{2}$/.test(dStr)) kExpired = dStr < moment.tz('Asia/Yangon').format('YYYY-MM-DD');
                }
                const kFull = kLimit > 5000 && kUsage >= kLimit;
                const kEnded = kBlocked || kExpired || kFull;
                return {
                    ...k,
                    _subUrl: getHiddifySubUrl(srv.url, k.id),
                    _ssconfUrl: getSsconfUrl(srv.url, k.id, kName.split('|')[0].replace(/\[ID:\d+\]/g, '').trim()),
                    _lastSeen: ls,
                    _ended: kEnded,
                    _online: !kEnded && ls > 0 && (nowTs - ls) <= ONLINE_WINDOW_MS
                };
            });
            return {
                index: idx,
                name: srv.name,
                url: srv.url,
                online: true,
                keys: keysWithSub,
                metrics: mRes.data.bytesTransferredByUserId || {}
            };
        } catch (e) {
            return { index: idx, name: srv.name, url: srv.url, online: false, keys: [], metrics: {} };
        }
    }));
    res.json(results);
});

app.get('/api/offsets', requirePanelAuth, (req, res) => {
    try { if (fs.existsSync(OFFSET_FILE)) usageOffsets = JSON.parse(fs.readFileSync(OFFSET_FILE, 'utf8')); } catch (e) {}
    res.json(usageOffsets);
});

app.post('/api/set-offset', requirePanelAuth, (req, res) => {
    const { keyId, offset, serverUrl } = req.body;
    if (keyId) {
        usageOffsets[serverUrl ? offsetKey(serverUrl, keyId) : keyId] = parseInt(offset, 10) || 0;
        saveOffsets();
        res.json({ success: true });
    } else {
        res.status(400).json({ error: "Missing keyId" });
    }
});

// Password hash နှင့် Bot Token အပြည့်ကို browser သို့ မပို့ပါ
function publicView() {
    const { panel_pass, panel_pass_hash, locked_api_url, ...out } = config;
    if (out.bot_token) out.bot_token = String(out.bot_token).split(':')[0] + ':••••••••';
    return out;
}

app.get('/api/config', requirePanelAuth, (req, res) => {
    loadConfig();
    res.json({ ...publicView(), resellers: resellers.map(({ username, balance, password_hash }) => ({ username, balance, password: '', password_set: !!password_hash })), server_ip: process.env.SERVER_IP || '' });
});

// --- SHARED INSTALLER CONFIG (/etc/vpnshop/vpnshop.env) ---
function readShared() {
    const out = {};
    try {
        fs.readFileSync('/etc/vpnshop/vpnshop.env', 'utf8').split('\n').forEach(line => {
            const m = line.match(/^([A-Z_]+)="(.*)"$/);
            if (m) out[m[1]] = m[2];
        });
    } catch (e) {}
    return out;
}
// Keep panel_port and links on the key domain in step with the live Nginx port
function syncSharedPort() {
    const shared = readShared();
    if (!shared.HTTPS_PORT || !shared.KEY_DOMAIN) return;
    const host = shared.HTTPS_PORT === '443' ? shared.KEY_DOMAIN : `${shared.KEY_DOMAIN}:${shared.HTTPS_PORT}`;
    const pattern = new RegExp(`^(https?://)?${shared.KEY_DOMAIN.replace(/\./g, '\\.')}(:\\d+)?(?=/|$)`, 'i');
    for (const field of ['sub_domain', 'mini_app_url']) {
        if (config[field]) config[field] = String(config[field]).trim().replace(pattern, (m, proto) => (proto || '') + host);
    }
    config.panel_port = Number(shared.HTTPS_PORT);
}

function botStartSignature(c) {
    return JSON.stringify([c.bot_token, c.admin_id, c.welcome_msg, c.trial_enabled, c.trial_days, c.trial_gb, c.buttons, c.mini_app_url]);
}
// Web မှာ တကယ်ပြင်ထားသော အချက်ကိုသာ ထည့်ပြီး Telegram က ပြောင်းထားသော Balance များကို မဖျက်ပါ
function mergeResellers(current, base, incoming) {
    const result = current.map(r => ({ ...r }));
    const kept = new Set(incoming.map(r => r.orig).filter(Boolean));
    for (const old of base) {
        if (kept.has(old.username)) continue;
        const i = result.findIndex(r => r.username === old.username);
        if (i !== -1) result.splice(i, 1);
    }
    incoming.forEach(r => {
        const orig = r.orig || '';
        const target = orig ? result.find(c => c.username === orig) : null;
        const data = { username: String(r.username || '').trim(), balance: Number(r.balance) };
        const newPassword = String(r.password || '');
        if (!data.username || !Number.isSafeInteger(data.balance) || data.balance < 0) return;
        if (!orig) {
            if (!newPassword || newPassword.length < 8 || result.some(c => c.username === data.username)) return;
            result.push({ ...data, password_hash: hashResellerPassword(newPassword) });
            return;
        }
        if (!target || !base.some(x => x.username === orig)) return;
        target.username = data.username;
        target.balance = data.balance;
        if (newPassword) {
            if (newPassword.length < 8) return;
            target.password_hash = hashResellerPassword(newPassword);
        }
        delete target.password;
    });
    return result;
}

app.post('/api/update-config', requirePanelAuth, (req, res) => {
    try {
        const { resellers: newResellers, reseller_base: resellerBase, ...newConfig } = req.body;
        const sigBefore = botStartSignature(config);
        for (const f of ['panel_user', 'panel_pass', 'panel_pass_hash', 'locked_api_url']) delete newConfig[f];
        if (String(newConfig.bot_token || '').includes('•')) delete newConfig.bot_token;
        loadConfig();
        config = { ...config, ...newConfig };
        syncSharedPort();
        const needBotRestart = (sigBefore !== botStartSignature(config)) || !bot;
        saveConfig();
        if (Array.isArray(newResellers) && Array.isArray(resellerBase)) {
            const before = resellers.map(r => ({ username: r.username, balance: Number(r.balance) || 0 }));
            resellers = mergeResellers(resellers, resellerBase, newResellers);
            saveResellers();
            for (const r of newResellers) {
                const prev = before.find(x => x.username === r.orig);
                const now = resellers.find(x => x.username === String(r.username || '').trim());
                if (now && (prev || !r.orig)) addBalanceHistory(now.username, now.balance - (prev ? prev.balance : 0), now.balance, 'Admin', 'Web');
            }
        }
        res.json({ success: true, config: publicView() });
        if (needBotRestart) {
            setTimeout(async () => {
                if (process.env.pm_id !== undefined) {
                    try {
                        if (bot) await bot.stopPolling({ cancel: true });
                    } catch (e) {}
                    cleanupLock();
                    process.exit(0);
                } else {
                    loadConfig();
                    startBot();
                }
            }, 800);
        }
    } catch (error) { res.status(500).json({ success: false }); }
});

app.post('/api/change-port', requirePanelAuth, (req, res) => {
    const newPort = parseInt(req.body.port, 10);
    if (isNaN(newPort) || newPort < 1 || newPort > 65535) {
        return res.status(400).json({ error: "Invalid Port (must be 1-65535)" });
    }
    execFile('/usr/local/bin/vpnshop-nginx', ['--port', String(newPort)], (error, stdout, stderr) => {
        if (error) {
            const reason = String(stderr || '').trim().split('\n').pop();
            return res.status(error.code === 2 ? 400 : 500).json({ error: reason || "Failed to update Nginx" });
        }
        try {
            loadConfig();
            syncSharedPort();
            saveConfig();
            res.json({ success: true, message: `Port changed to ${newPort}` });
        } catch (err) { res.status(500).json({ error: "Failed to write config" }); }
    });
});

// ============ BACKUP / RESTORE (Telegram + Web + Auto) ============
const BACKUP_STATE_FILE = path.join(__dirname, 'backup_state.json');
const AUTO_BACKUP_HOUR = 2; // Asia/Yangon
let backupState = {};
try { backupState = JSON.parse(fs.readFileSync(BACKUP_STATE_FILE, 'utf8')); } catch (e) {}
let autoBackupRunning = false;
let restoreRunning = false;

// Version အဟောင်းက disk ပေါ်ချန်ခဲ့သော snapshot ကို ဖျက်ပါ
try { fs.unlinkSync(path.join(__dirname, 'pre_restore_backup.json')); } catch (e) {}

function saveBackupState() {
    try { fs.writeFileSync(BACKUP_STATE_FILE, JSON.stringify(backupState, null, 2)); } catch (e) {}
}
function backupEnabled() { return config.backup_enabled !== false; }
function backupDays() { return Math.min(365, Math.max(1, parseInt(config.backup_days, 10) || 1)); }

// Backup ကို memory ထဲမှာပဲ ဆောက်ပါသည် (VPS disk ပေါ် ဖိုင်မရေးပါ)
function buildBackup() {
    loadConfig();
    const now = moment().tz('Asia/Yangon');
    const payload = {
        app: 'vpn-shop',
        version: 1,
        created_at: now.format('YYYY-MM-DD HH:mm:ss'),
        files: {
            config,
            resellers,
            claimed_users: claimedUsers,
            blocked_registry: blockedRegistry,
            all_users: allUsers,
            usage_offsets: usageOffsets,
            key_activity: keyActivity,
            sub_secret: SUB_SECRET,
            ssconf_map: ssconfMap,
            redeem_codes: redeemCodes,
            history
        }
    };
    return {
        payload,
        filename: `vpn-shop-backup-${now.format('YYYY-MM-DD_HH-mm-ss')}.json`,
        buffer: Buffer.from(JSON.stringify(payload, null, 2), 'utf8')
    };
}

function backupCaption(title, createdAt) {
    return `💾 <b>${title}</b>\n` +
        `📅 <b>Date:</b> ${createdAt}\n` +
        `🖥️ <b>Servers:</b> ${getServers().length} | 📦 <b>Plans:</b> ${(config.plans || []).length}\n` +
        `🤝 <b>Resellers:</b> ${resellers.length} | 👥 <b>Bot Users:</b> ${allUsers.length}\n` +
        `🆓 <b>Trial Claimed:</b> ${claimedUsers.length}\n\n` +
        `⚠️ <i>ဤ .json ဖိုင်ကို သိမ်းဆည်းထားပါ။ Telegram Admin Panel သို့မဟုတ် Web Panel မှ Restore လုပ်နိုင်ပါသည်။</i>`;
}

async function sendBackupToTelegram(chatIds, title) {
    if (!bot) throw new Error('Bot မစတင်ရသေးပါ (Bot Token / Server ကို စစ်ပါ)');
    if (!chatIds.length) throw new Error('Admin Chat ID မသတ်မှတ်ရသေးပါ');
    const { payload, filename, buffer } = buildBackup();
    let sent = 0;
    let lastError = null;
    for (const id of chatIds) {
        try {
            await bot.sendDocument(id, buffer,
                { caption: backupCaption(title, payload.created_at), parse_mode: 'HTML' },
                { filename, contentType: 'application/json' });
            sent++;
        } catch (e) { lastError = e; }
    }
    if (!sent) throw lastError || new Error('Backup ပို့မရပါ');
    return sent;
}

function adminChatIds() {
    return String(config.admin_id || '').split(',').map(i => i.trim()).filter(Boolean);
}

async function runAutoBackup() {
    if (autoBackupRunning || restoreRunning) return;
    loadConfig();
    if (!backupEnabled()) return;
    const now = moment().tz('Asia/Yangon');
    if (now.hour() !== AUTO_BACKUP_HOUR) return; // 02:00 - 02:59 အတွင်းသာ (မအောင်မြင်ရင် ပြန်ကြိုးစားမည်)
    const today = now.format('YYYY-MM-DD');
    if (backupState.lastRunDate) {
        const passed = moment.utc(today).diff(moment.utc(backupState.lastRunDate), 'days');
        if (passed < backupDays()) return;
    }
    autoBackupRunning = true;
    try {
        await sendBackupToTelegram(adminChatIds(), 'VPN Shop Auto Backup');
        backupState.lastRunDate = today;
        backupState.lastSuccessAt = now.format('YYYY-MM-DD HH:mm:ss');
        backupState.lastError = '';
    } catch (e) {
        backupState.lastError = `${now.format('YYYY-MM-DD HH:mm')} - ${e.message || 'Backup failed'}`;
        console.error('Auto Backup Error:', e.message || e);
    } finally {
        saveBackupState();
        autoBackupRunning = false;
    }
}
setInterval(runAutoBackup, 60 * 1000);
setTimeout(runAutoBackup, 30 * 1000);

function isPlainObject(v) { return !!v && typeof v === 'object' && !Array.isArray(v); }

// Telegram နှင့် Web နှစ်ခုလုံး ဤ function တစ်ခုတည်းဖြင့် Restore လုပ်ပါသည်
function applyBackup(parsed) {
    let files = null;
    if (isPlainObject(parsed) && isPlainObject(parsed.files)) files = parsed.files;
    else if (isPlainObject(parsed) && (parsed.api_urls || parsed.bot_token || parsed.plans)) files = { config: parsed };
    if (!files || !isPlainObject(files.config)) throw new Error('Backup ဖိုင်ပုံစံ မှားယွင်းနေပါသည်');

    loadConfig();
    const restored = { ...files.config };
    // Backup ထဲမှာ မပါရင် လက်ရှိ login / bot အချက်အလက်ကို ဆက်ထားပါ
    for (const f of ['bot_token', 'admin_id', 'panel_user', 'locked_api_url']) {
        if (!restored[f] && config[f]) restored[f] = config[f];
    }

    if (!restored.panel_pass && !restored.panel_pass_hash) restored.panel_pass_hash = config.panel_pass_hash;
    const writes = [];
    const add = (ok, file, data) => { if (ok) writes.push([file, data]); };
    add(Array.isArray(files.resellers), RESELLER_FILE, files.resellers);
    add(Array.isArray(files.claimed_users), CLAIM_FILE, files.claimed_users);
    add(isPlainObject(files.blocked_registry), BLOCKED_FILE, files.blocked_registry);
    add(Array.isArray(files.all_users), ALL_USERS_FILE, files.all_users);
    add(isPlainObject(files.usage_offsets), OFFSET_FILE, files.usage_offsets);
    add(isPlainObject(files.key_activity), ACTIVITY_FILE, files.key_activity);
    add(isPlainObject(files.ssconf_map), SSCONF_MAP_FILE, files.ssconf_map);
    add(Array.isArray(files.history), HISTORY_FILE, files.history);

    // Restore လုပ်လျှင်လည်း သုံးပြီးသား code များ ပြန်သုံးမရစေရ
    if (isPlainObject(files.redeem_codes)) {
        const merged = { ...files.redeem_codes };
        for (const [code, c] of Object.entries(redeemCodes)) if (c.usedAt) merged[code] = c;
        writes.push([REDEEM_FILE, merged]);
    }

    const sigBefore = botStartSignature(config);
    // မအောင်မြင်ရင် ပြန်ထားနိုင်ရန် ယခင်အခြေအနေကို memory ထဲမှာ သိမ်းထားပါ
    const previous = [...writes.map(([file]) => file), CONFIG_FILE, ENV_FILE].map(file => [file, fs.existsSync(file) ? fs.readFileSync(file) : null]);
    try {
        for (const [file, data] of writes) fs.writeFileSync(file, JSON.stringify(data, null, 2), { mode: 0o600 });
        config = { ...restored };
        saveConfig();
        if (typeof files.sub_secret === 'string' && files.sub_secret.trim()) {
            fs.writeFileSync(SUB_SECRET_FILE, files.sub_secret.trim(), { mode: 0o600 });
            SUB_SECRET = files.sub_secret.trim();
        }
    } catch (e) {
        for (const [file, old] of previous) {
            try { if (old === null) fs.unlinkSync(file); else fs.writeFileSync(file, old); } catch (x) {}
        }
        loadConfig();
        throw e;
    }
    loadConfig();
    if (isPlainObject(files.key_activity)) keyActivity = files.key_activity;
    syncSharedPort();
    saveConfig();

    return {
        needRestart: sigBefore !== botStartSignature(config) || !bot,
        servers: getServers().length,
        plans: (config.plans || []).length,
        resellers: resellers.length,
        users: allUsers.length,
        trials: claimedUsers.length
    };
}

function scheduleBotRestart(delay = 1000) {
    setTimeout(async () => {
        if (process.env.pm_id !== undefined) {
            try { if (bot) await bot.stopPolling({ cancel: true }); } catch (e) {}
            cleanupLock();
            process.exit(0);
        } else {
            loadConfig();
            startBot();
        }
    }, delay);
}

// Backup ထဲမှာ token/password များပါသဖြင့် login session မဖြစ်မနေ လိုပါသည်
function requireSession(req, res, next) {
    if (isValidPanelSession(req)) return next();
    return res.status(401).json({ error: 'Unauthorized. Please login first.' });
}

app.get('/api/backup/status', requireSession, (req, res) => {
    loadConfig();
    res.json({
        enabled: backupEnabled(),
        days: backupDays(),
        lastSuccessAt: backupState.lastSuccessAt || '',
        lastError: backupState.lastError || ''
    });
});

app.get('/api/backup/download', requireSession, (req, res) => {
    const { filename, buffer } = buildBackup();
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.setHeader('Content-Disposition', `attachment; filename="${filename}"`);
    res.setHeader('Cache-Control', 'no-store');
    res.send(buffer);
});

app.post('/api/backup/send-telegram', requireSession, async (req, res) => {
    try {
        loadConfig();
        await sendBackupToTelegram(adminChatIds(), 'VPN Shop Full Backup');
        res.json({ success: true });
    } catch (e) {
        res.status(500).json({ error: e.message || 'Backup failed' });
    }
});

app.post('/api/backup/restore', requireSession, bodyParser.json({ limit: '15mb' }), (req, res) => {
    if (restoreRunning) return res.status(409).json({ error: 'Restore လုပ်နေဆဲ ဖြစ်ပါသည်' });
    restoreRunning = true;
    try {
        const summary = applyBackup(req.body);
        res.json({ success: true, ...summary });
        if (summary.needRestart) scheduleBotRestart(1000);
    } catch (e) {
        res.status(400).json({ error: e.message || 'Restore failed' });
    } finally {
        restoreRunning = false;
    }
});

// Bind strictly to 127.0.0.1 so external traffic must go through Nginx
const APP_PORT = Number(process.env.APP_PORT) || 3000;
app.listen(APP_PORT, '127.0.0.1', () => console.log(`✅ Sync, Proxy, Dynamic Hiddify Sub & Mini App Server running on 127.0.0.1:${APP_PORT}`));

// --- BOT HELPER FUNCTIONS ---
function escapeHtml(text) {
    if (text === null || text === undefined) return '';
    return String(text)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;');
}

function calculateExtendedDate(existingName, addDays) {
    let baseMoment = moment().tz("Asia/Yangon").startOf('day');
    if (existingName && existingName.includes('|')) {
        const existingDateStr = existingName.split('|').pop().trim();
        if (/^\d{4}-\d{2}-\d{2}$/.test(existingDateStr)) {
            const existingMoment = moment.tz(existingDateStr, "YYYY-MM-DD", "Asia/Yangon").startOf('day');
            if (existingMoment.isAfter(baseMoment)) {
                baseMoment = existingMoment;
            }
        }
    }
    return baseMoment.add(parseInt(addDays, 10), 'days').format('YYYY-MM-DD');
}

const COUNTRY_LIST = [['SG','Singapore','singapore|စင်ကာပူ'],['TH','Thailand','thai|bangkok|ထိုင်း'],['ID','Indonesia','indonesia|jakarta|jarkata'],['IN','India','india|mumbai'],['AU','Australia','australia|sydney'],['KR','South Korea','korea|seoul'],['JP','Japan','japan|tokyo|ဂျပန်'],['US','United States','united states|america|^US|\\bUSA?\\b'],['GB','United Kingdom','united kingdom|england|london'],['DE','Germany','german|frankfurt'],['NL','Netherlands','netherlands|amsterdam'],['FR','France','france|paris'],['HK','Hong Kong','hong ?kong'],['TW','Taiwan','taiwan'],['MY','Malaysia','malaysia'],['VN','Vietnam','viet ?nam'],['MM','Myanmar','myanmar|yangon'],['CA','Canada','canada'],['AE','UAE','dubai|emirates'],['PH','Philippines','philippines']];
const toFlag = code => code ? String.fromCodePoint(...[...code].map(c => 0x1F1E6 + c.charCodeAt(0) - 65)) : '🌐';
function codeOf(srv) {
    if (srv.country) return srv.country;
    const name = String(srv.name || '');
    const flag = name.match(/[\u{1F1E6}-\u{1F1FF}]{2}/u);
    if (flag) return [...flag[0]].map(c => String.fromCharCode(c.codePointAt(0) - 0x1F1E6 + 65)).join('');
    const hit = COUNTRY_LIST.find(([code, , words]) => new RegExp(words, 'i').test(name) || new RegExp(`\\b${code}\\b`).test(name));
    return hit ? hit[0] : '';
}
const plainName = (srv, i) => String(srv.name || '').replace(/[\u{1F1E6}-\u{1F1FF}]/gu, '').trim() || `Server ${i + 1}`;
const flagOf = name => toFlag(codeOf({ name }));

// code မပေးရင် နိုင်ငံစာရင်း၊ code ပေးရင် အဲဒီနိုင်ငံထဲက server များ
function getServerKeyboard(callbackPrefix, chatId = null, code = null) {
    const list = getServers().map((srv, index) => ({ srv, index, code: codeOf(srv) || 'XX' })).filter(x => canSellOn(x.srv, chatId));
    let buttons;
    if (code === null) {
        buttons = [...new Set(list.map(x => x.code))].map(c => {
            const country = COUNTRY_LIST.find(x => x[0] === c);
            return { text: `${country ? toFlag(c) : '🌐'} ${country ? country[1] : 'Other'} (${list.filter(x => x.code === c).length})`, callback_data: `cty|${c}|${callbackPrefix}` };
        });
    } else {
        buttons = list.filter(x => x.code === code).map(({ srv, index }) => ({
            text: `${code === 'XX' ? '🌐' : toFlag(code)} ${plainName(srv, index)}${isServerEnabled(srv) ? '' : ' 🔒 (OFF)'}`,
            callback_data: `${callbackPrefix}_${index}`
        }));
    }
    const keyboard = [];
    for (let i = 0; i < buttons.length; i += 2) keyboard.push(buttons.slice(i, i + 2));
    if (code !== null) {
        keyboard.push([{ text: '⬅️ Back to Countries', callback_data: `cty||${callbackPrefix}` }]);
    } else if (callbackPrefix === 'admin_srv') {
        keyboard.push([{ text: '🔙 Back to Admin Panel', callback_data: 'admin_home' }]);
    }
    return keyboard;
}

// Admin server browser mirrors the customer key-purchase country -> server flow,
// but deliberately includes every configured server (not only sell-enabled ones).
function getAdminServerKeyboard(code = null) {
    const list = getServers().map((srv, index) => ({ srv, index, code: codeOf(srv) || 'XX' }));
    let buttons;
    if (code === null) {
        buttons = [...new Set(list.map(x => x.code))].map(c => {
            const country = COUNTRY_LIST.find(x => x[0] === c);
            return {
                text: `${country ? toFlag(c) : '🌐'} ${country ? country[1] : 'Other'} (${list.filter(x => x.code === c).length})`,
                callback_data: `cty|${c}|admin_srv`
            };
        });
    } else {
        buttons = list.filter(x => x.code === code).map(({ srv, index }) => ({
            text: `${code === 'XX' ? '🌐' : toFlag(code)} ${plainName(srv, index)}${isServerEnabled(srv) ? '' : ' 🔒 (OFF)'}`,
            callback_data: `admin_srv_${index}`
        }));
    }
    const keyboard = [];
    for (let i = 0; i < buttons.length; i += 2) keyboard.push(buttons.slice(i, i + 2));
    if (code !== null) keyboard.push([{ text: '⬅️ Back to Countries', callback_data: 'cty||admin_srv' }]);
    else keyboard.push([{ text: botText('admin_back').replace(/<[^>]*>/g, ''), callback_data: 'admin_home' }]);
    return keyboard;
}

async function findKeyByTelegramId(telegramId) {
    const servers = getServers();
    const idTag = `[ID:${telegramId}]`;
    let foundKeys = [];
    const seenKeys = new Set();
    for (const srv of servers) {
        try {
            const serverUrl = srv.url;
            const [kRes, mRes] = await Promise.all([
                axiosClient.get(`${serverUrl}/access-keys`),
                axiosClient.get(`${serverUrl}/metrics/transfer`)
            ]);
            const matches = kRes.data.accessKeys.filter(k => k.name && k.name.includes(idTag) && !seenKeys.has(k.accessUrl) && seenKeys.add(k.accessUrl));
            for (const key of matches) {
                foundKeys.push({ key, metrics: mRes.data, serverUrl, serverName: srv.name });
            }
        } catch (e) {}
    }
    return foundKeys;
}

async function findKeyInAllServers(keyId) {
    const servers = getServers();
    for (const srv of servers) {
        try {
            const serverUrl = srv.url;
            const [kRes, mRes] = await Promise.all([
                axiosClient.get(`${serverUrl}/access-keys`),
                axiosClient.get(`${serverUrl}/metrics/transfer`)
            ]);
            const key = kRes.data.accessKeys.find(k => String(k.id) === String(keyId));
            if (key) return { key, metrics: mRes.data, serverUrl, serverName: srv.name };
        } catch (e) {}
    }
    return null;
}

async function getAllKeysFromAllServers(filter = null) {
    const servers = getServers();
    let allKeys = [];
    for (const srv of servers) {
        try {
            const res = await axiosClient.get(`${srv.url}/access-keys`);
            let keys = res.data.accessKeys;
            if (filter) keys = keys.filter(filter);
            keys = keys.map(k => ({ ...k, _serverUrl: srv.url, _serverName: srv.name }));
            allKeys = allKeys.concat(keys);
        } catch (e) {}
    }
    return allKeys;
}

async function getKeysFromSpecificServer(index) {
    const servers = getServers();
    if (!servers[index]) return [];
    const srv = servers[index];
    try {
        const res = await axiosClient.get(`${srv.url}/access-keys`);
        return res.data.accessKeys.map(k => ({ ...k, _serverUrl: srv.url, _serverName: srv.name }));
    } catch (e) { return []; }
}

async function createKeyOnServer(serverIndex, name, limitBytes) {
    const servers = getServers();
    if (!servers[serverIndex]) throw new Error("Invalid Server Index");
    const targetServer = servers[serverIndex];
    name = String(name).replace(/[<>"'`\\]/g, '');
    const safeLimitBytes = Math.max(0, Math.floor(Number(limitBytes) || 0));
    const res = await axiosClient.post(`${targetServer.url}/access-keys`);
    await axiosClient.put(`${targetServer.url}/access-keys/${res.data.id}/name`, { name: name });
    await axiosClient.put(`${targetServer.url}/access-keys/${res.data.id}/data-limit`, { limit: { bytes: safeLimitBytes } });
    usageOffsets[offsetKey(targetServer.url, res.data.id)] = 0;
    usageOffsets[`since|${offsetKey(targetServer.url, res.data.id)}`] = Date.now();
    saveOffsets();
    return { ...res.data, _serverUrl: targetServer.url, _serverName: targetServer.name };
}

if (config.bot_token && config.api_urls && config.api_urls.length > 0) startBot();

async function startBot() {
    if (isStartingBot) return;
    isStartingBot = true;

    try {
        if (guardianInterval) {
            clearInterval(guardianInterval);
            guardianInterval = null;
        }
        if (bot) {
            const oldBot = bot;
            bot = null;
            try {
                oldBot.removeAllListeners();
                oldBot.on('polling_error', () => {});
                oldBot.on('error', () => {});
                await oldBot.stopPolling({ cancel: true });
            } catch (e) {}
            await new Promise(r => setTimeout(r, 11000));
        }
        if (!config.bot_token) return;

        // Clear any stuck webhook over IPv4 without dropping pending updates
        try {
            await axios.get(`https://api.telegram.org/bot${config.bot_token}/deleteWebhook`, {
                timeout: 8000,
                httpsAgent: new https.Agent({ family: 4 })
            });
        } catch (e) {}

        console.log("🚀 Starting Bot (IPv4 Only)...");
        bot = new TelegramBot(config.bot_token, {
            polling: {
                interval: 1000,
                autoStart: false,
                params: { timeout: 10 }
            },
            request: {
                family: 4,
                timeout: 25000,
                agentOptions: {
                    keepAlive: false,
                    family: 4
                }
            }
        });

        bot.on('polling_error', (err) => {
            const code = err.code || '';
            const msg = err.message || '';
            if (msg.includes('409')) {
                console.error("⚠️ 409 Conflict: Another bot instance or VPS is running with the same Bot Token!");
            } else {
                console.error("⚠️ Polling Error:", code, msg);
            }
        });

        bot.on('error', (err) => {
            console.error("⚠️ Bot Error:", err.message || err);
        });

        const ADMIN_IDS = config.admin_id ? config.admin_id.split(',').map(id => id.trim()) : [];
        const WELCOME_MSG = config.welcome_msg || "👋 Welcome to VPN Shop!";
        const TRIAL_ENABLED = config.trial_enabled !== false;
        const TRIAL_DAYS = parseInt(config.trial_days, 10) || 1;
        const TRIAL_GB = parseFloat(config.trial_gb) || 1;

        const BTN = {
            trial: (config.buttons && config.buttons.trial) ? config.buttons.trial : "🆓 Free Trial",
            buy: (config.buttons && config.buttons.buy) ? config.buttons.buy : "🛒 Buy Key",
            mykey: (config.buttons && config.buttons.mykey) ? config.buttons.mykey : "🔑 My Key",
            switch_server: (config.buttons && config.buttons.switch_server) ? config.buttons.switch_server : "🔄 Switch Server",
            info: (config.buttons && config.buttons.info) ? config.buttons.info : "👤 Account Info",
            support: (config.buttons && config.buttons.support) ? config.buttons.support : "🆘 Support",
            reseller: (config.buttons && config.buttons.reseller) ? config.buttons.reseller : "🤝 Reseller Login",
            resell_buy: (config.buttons && config.buttons.resell_buy) ? config.buttons.resell_buy : "🛒 Buy Stock",
            resell_create: (config.buttons && config.buttons.resell_create) ? config.buttons.resell_create : "📦 Create User Key",
            resell_users: (config.buttons && config.buttons.resell_users) ? config.buttons.resell_users : "👥 My Users",
            resell_extend: (config.buttons && config.buttons.resell_extend) ? config.buttons.resell_extend : "⏳ Extend User",
            resell_logout: (config.buttons && config.buttons.resell_logout) ? config.buttons.resell_logout : "🔙 Logout Reseller",
            restart: (config.buttons && config.buttons.restart) ? config.buttons.restart : "🔄 Restart Bot"
        };

        function formatAccessUrl(url) {
            if (!url) return url;
            try {
                const urlObj = new URL(url);
                const originalIp = urlObj.hostname;
                if (config.domain_map && config.domain_map.length > 0) {
                    const mapping = config.domain_map.find(m => m.ip === originalIp);
                    if (mapping && mapping.domain) return url.replace(originalIp, mapping.domain);
                }
                if (config.domain) return url.replace(originalIp, config.domain);
                return url;
            } catch (e) { return url; }
        }

        function formatDualKeyMessage(headerHtml, outlineUrl, subUrl, ssconfUrl = "") {
            const finalOutline = ssconfUrl || outlineUrl;
            let msg = `${headerHtml}\n\n`;
            msg += `🔵 <b>Outline App အတွက် Key:</b>\n<code>${escapeHtml(finalOutline)}</code>`;
            if (subUrl) {
                msg += `\n\n🟣 <b>Hiddify App အတွက် Key (Auto Switch &amp; Data ပြရန်):</b>\n<code>${escapeHtml(subUrl)}</code>`;
            }
            return msg;
        }

        function isAdmin(chatId) { return ADMIN_IDS.includes(String(chatId)); }
        function hideMessages(chatId, ids) {
            (ids || []).filter(Boolean).forEach(id => bot.deleteMessage(chatId, id).catch(() => {}));
        }
        function formatBytes(bytes) { if (!bytes || bytes === 0) return '0 B'; const i = Math.floor(Math.log(bytes) / Math.log(1024)); return (bytes / Math.pow(1024, i)).toFixed(2) + ' ' + ['B', 'KB', 'MB', 'GB', 'TB'][i]; }
        function getMyanmarDate(offsetDays = 0) { return moment().tz("Asia/Yangon").add(offsetDays, 'days').format('YYYY-MM-DD'); }
        function isExpired(dateString) { if (!/^\d{4}-\d{2}-\d{2}$/.test(dateString)) return false; const today = moment().tz("Asia/Yangon").startOf('day'); const expire = moment.tz(dateString, "YYYY-MM-DD", "Asia/Yangon").startOf('day'); return expire.isBefore(today); }
        function getDaysRemaining(dateString) { if (!/^\d{4}-\d{2}-\d{2}$/.test(dateString)) return "Unknown"; const today = moment().tz("Asia/Yangon").startOf('day'); const expire = moment.tz(dateString, "YYYY-MM-DD", "Asia/Yangon").startOf('day'); const diff = expire.diff(today, 'days'); return diff >= 0 ? `${diff} Days` : "Expired"; }
        function cleanDisplayName(rawName) {
            return rawName.split('|')[0].replace(/\[ID:\d+\]/g, '').replace(/\(R-[^)]+\)/g, '').trim();
        }

        function getMiniAppUrl() {
            if (config.mini_app_url && config.mini_app_url.trim()) {
                return config.mini_app_url.trim();
            }
            const host = (config.sub_domain && config.sub_domain.trim()) ? config.sub_domain.trim() : "";
            if (!host) return "";
            const hasProto = host.startsWith("http://") || host.startsWith("https://");
            const proto = hasProto ? "" : "https://";
            const cleanHost = host.replace(/\/$/, "");
            return `${proto}${cleanHost}/mini/`;
        }

        // --- Reply Keyboard sends plain button so clicking it triggers Inline web_app button (passes tg.initData!) ---
        function menuRows(rows) {
            return rows.map(row => row.filter(b => !buttonOff(b.key)).map(b => ({ text: b.text }))).filter(row => row.length);
        }
        const btn = key => ({ key, text: BTN[key] });

        function getMainMenu(userId) {
            const rows = [
                TRIAL_ENABLED ? [btn('trial'), btn('buy')] : [btn('buy')],
                [btn('mykey'), btn('info')],
                [btn('switch_server')],
                [btn('reseller'), btn('support')],
                [btn('restart')]
            ];
            const kb = menuRows(rows);
            if (isAdmin(userId)) kb.unshift([{ text: "👮‍♂️ Admin Panel" }]);
            return kb.length ? kb : [[{ text: '/start' }]];
        }

        function getResellerMenu(username, balance) {
            return menuRows([
                [{ key: 'resell_buy', text: `${BTN.resell_buy} (${balance} Ks)` }],
                [btn('resell_create'), btn('resell_extend')],
                [btn('switch_server')],
                [btn('resell_users'), { key: 'resell_logout', text: BTN.resell_logout }],
                [btn('restart')]
            ]);
        }

        // ဖုန်းထဲက keyboard အဟောင်းမှ ပိတ်ထားသော ခလုတ်ကို နှိပ်လျှင်
        function pressedOffButton(text, isReseller) {
            const keys = isReseller ? ['resell_buy', 'resell_create', 'resell_extend', 'resell_users', 'switch_server']
                : ['trial', 'buy', 'mykey', 'info', 'switch_server', 'reseller', 'support'];
            return keys.some(k => buttonOff(k) && (k === 'resell_buy' ? text.startsWith(BTN[k]) : text === BTN[k]));
        }

        bot.onText(/\/start/, (msg) => {
            const userId = msg.chat.id;
            if (!allUsers.includes(userId)) {
                allUsers.push(userId);
                try { fs.writeFileSync(ALL_USERS_FILE, JSON.stringify(allUsers)); } catch (e) {}
            }
            delete userStates[userId];
            saveUserStates();
            delete resellerSessions[userId];
            saveResellerSessions();
            bot.sendMessage(userId, WELCOME_MSG, { reply_markup: { keyboard: getMainMenu(userId), resize_keyboard: true } });
        });

        bot.on('message', async (msg) => {
            const chatId = msg.chat.id;
            const text = msg.text;
            if (!text) return;

            // Restart ခလုတ်: /start ရိုက်စရာမလိုဘဲ menu ကို အသစ်ပြန်ခေါ်သည် (Reseller login နှင့် ပြေစာစောင့်နေသော order မပျက်ပါ)
            if (text === BTN.restart && !buttonOff('restart')) {
                if (userStates[chatId] && userStates[chatId].status !== 'WAITING_SLIP') {
                    delete userStates[chatId];
                    saveUserStates();
                }
                const rUser = getResellerOf(chatId);
                const reseller = rUser && resellers.find(r => r.username === rUser);
                const keyboard = reseller ? getResellerMenu(rUser, reseller.balance) : getMainMenu(chatId);
                return bot.sendMessage(chatId, WELCOME_MSG, { reply_markup: { keyboard, resize_keyboard: true } });
            }

            if (userStates[chatId] && userStates[chatId].status !== 'WAITING_SLIP') {
                const state = userStates[chatId];
                const isResellerEdit = String(state.status).startsWith('ADMIN_EDIT_RESELLER_');
                if (isResellerEdit) {
                    state.cleanup = [...(state.cleanup || []), msg.message_id];
                    saveUserStates();
                }
                const retryReply = async (textMsg) => {
                    const sent = await bot.sendMessage(chatId, textMsg);
                    if (isResellerEdit) {
                        state.cleanup.push(sent.message_id);
                        saveUserStates();
                    }
                };

                // --- ADMIN WAITING RESTORE FILE ---
                if (state.status === 'ADMIN_WAITING_RESTORE_FILE') {
                    if (text === "👮‍♂️ Admin Panel") {
                        delete userStates[chatId];
                        saveUserStates();
                    } else if (text.trim().toLowerCase() === 'cancel') {
                        delete userStates[chatId];
                        saveUserStates();
                        return bot.sendMessage(chatId, "❌ Restore လုပ်ငန်းစဉ်ကို ပယ်ဖျက်လိုက်ပါပြီ။", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    } else {
                        return bot.sendMessage(chatId, "📎 Backup လုပ်ထားသော <b>.json</b> ဖိုင်ကိုသာ ပေးပို့ပါ (သို့မဟုတ်) Cancel နှိပ်ပါ။", { parse_mode: 'HTML' });
                    }
                }

                // --- ADMIN ADD NEW RESELLER ---
                if (state.status === 'ADMIN_ADD_RESELLER_USER') {
                    if (!isAdmin(chatId)) return;
                    const newUsername = text.trim();
                    if (resellers.some(r => r.username.toLowerCase() === newUsername.toLowerCase())) {
                        return bot.sendMessage(chatId, "❌ ဒီ Username ရှိပြီးသားဖြစ်နေပါတယ်။ တခြား Username ရိုက်ထည့်ပါ:");
                    }
                    userStates[chatId] = { status: 'ADMIN_ADD_RESELLER_PASS', username: newUsername };
                    saveUserStates();
                    return bot.sendMessage(chatId, `🔑 <b>${escapeHtml(newUsername)}</b> အတွက် <b>Password</b> ရိုက်ထည့်ပါ:`, { parse_mode: 'HTML' });
                }

                if (state.status === 'ADMIN_ADD_RESELLER_PASS') {
                    if (!isAdmin(chatId)) return;
                    userStates[chatId].password = text.trim();
                    userStates[chatId].status = 'ADMIN_ADD_RESELLER_BALANCE';
                    saveUserStates();
                    return bot.sendMessage(chatId, `💰 <b>${escapeHtml(state.username)}</b> အတွက် စတင်ထည့်ပေးမည့် <b>Balance / Price (Ks)</b> ကို ဂဏန်းသီးသန့် ရိုက်ထည့်ပါ:`, { parse_mode: 'HTML' });
                }

                if (state.status === 'ADMIN_ADD_RESELLER_BALANCE') {
                    if (!isAdmin(chatId)) return;
                    const initBalance = parseInt(text.trim(), 10);
                    if (isNaN(initBalance)) return bot.sendMessage(chatId, "❌ ဂဏန်းသီးသန့်သာ ရိုက်ထည့်ပါ:");
                    const newReseller = { username: state.username, password_hash: hashResellerPassword(state.password), balance: initBalance };
                    resellers.push(newReseller);
                    saveResellers();
                    addBalanceHistory(newReseller.username, initBalance, initBalance, 'Admin', 'Bot');
                    delete userStates[chatId];
                    saveUserStates();
                    return bot.sendMessage(chatId, `✅ <b>Reseller အသစ်ဖွင့်ခြင်း အောင်မြင်ပါသည်!</b>\n\n👤 <b>Username:</b> <code>${escapeHtml(newReseller.username)}</code>\n🔑 <b>Password:</b> <code>${escapeHtml(state.password)}</code>\n💰 <b>Balance:</b> ${newReseller.balance} Ks`, {
                        parse_mode: 'HTML',
                        reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                    });
                }

                // --- ADMIN EDIT RESELLER ---
                if (state.status === 'ADMIN_EDIT_RESELLER_USER') {
                    if (!isAdmin(chatId)) return;
                    const oldUsername = state.targetReseller;
                    const newUsername = text.trim();
                    const rIndex = resellers.findIndex(r => r.username === oldUsername);
                    if (rIndex === -1) {
                        delete userStates[chatId];
                        saveUserStates();
                        return bot.sendMessage(chatId, "❌ Reseller ရှာမတွေ့ပါ။", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    if (oldUsername !== newUsername && resellers.some(r => r.username.toLowerCase() === newUsername.toLowerCase())) {
                        return retryReply("❌ ဒီ Username ရှိပြီးသားဖြစ်နေပါတယ်။ တခြား Username ရိုက်ထည့်ပါ:");
                    }
                    resellers[rIndex].username = newUsername;
                    saveResellers();
                    try {
                        const keys = await getAllKeysFromAllServers(k => k.name && k.name.includes(`(R-${oldUsername})`));
                        for (const k of keys) {
                            const updatedKeyName = k.name.replace(`(R-${oldUsername})`, `(R-${newUsername})`);
                            await axiosClient.put(`${k._serverUrl}/access-keys/${k.id}/name`, { name: updatedKeyName });
                        }
                    } catch (e) {}
                    hideMessages(chatId, state.cleanup);
                    delete userStates[chatId];
                    saveUserStates();
                    return bot.sendMessage(chatId, `✅ <b>Username ပြောင်းလဲခြင်း အောင်မြင်ပါသည်!</b>\n\n👤 Old: <code>${escapeHtml(oldUsername)}</code>\n👤 New: <code>${escapeHtml(newUsername)}</code>`, {
                        parse_mode: 'HTML',
                        reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                    });
                }

                if (state.status === 'ADMIN_EDIT_RESELLER_PASS') {
                    if (!isAdmin(chatId)) return;
                    const targetReseller = state.targetReseller;
                    const newPass = text.trim();
                    const rIndex = resellers.findIndex(r => r.username === targetReseller);
                    if (rIndex !== -1) {
                        resellers[rIndex].password_hash = hashResellerPassword(newPass); delete resellers[rIndex].password;
                        saveResellers();
                        bot.sendMessage(chatId, `✅ <b>Password ပြောင်းလဲခြင်း အောင်မြင်ပါသည်!</b>\n\n👤 Reseller: <code>${escapeHtml(targetReseller)}</code>\n🔑 New Password: <tg-spoiler>${escapeHtml(newPass)}</tg-spoiler>`, {
                            parse_mode: 'HTML',
                            reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                        });
                    } else {
                        bot.sendMessage(chatId, "❌ Reseller ရှာမတွေ့ပါ။", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    hideMessages(chatId, state.cleanup);
                    delete userStates[chatId];
                    saveUserStates();
                    return;
                }

                if (state.status === 'ADMIN_EDIT_RESELLER_BAL') {
                    if (!isAdmin(chatId)) return;
                    const targetReseller = state.targetReseller;
                    const newBal = parseInt(text.trim(), 10);
                    if (isNaN(newBal)) return retryReply("❌ ဂဏန်းသီးသန့်သာ ရိုက်ထည့်ပါ:");
                    const rIndex = resellers.findIndex(r => r.username === targetReseller);
                    if (rIndex !== -1) {
                        const oldBal = Number(resellers[rIndex].balance) || 0;
                        resellers[rIndex].balance = newBal;
                        saveResellers();
                        addBalanceHistory(targetReseller, newBal - oldBal, newBal, 'Admin', 'Bot');
                        bot.sendMessage(chatId, `✅ <b>Balance ပြင်ဆင်ခြင်း အောင်မြင်ပါသည်!</b>\n\n👤 Reseller: <code>${escapeHtml(targetReseller)}</code>\n💰 Current Balance: ${newBal} Ks`, {
                            parse_mode: 'HTML',
                            reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                        });
                    } else {
                        bot.sendMessage(chatId, "❌ Reseller ရှာမတွေ့ပါ။", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    hideMessages(chatId, state.cleanup);
                    delete userStates[chatId];
                    saveUserStates();
                    return;
                }

                if (state.status === 'ADMIN_BROADCAST_MSG') {
                    if (!isAdmin(chatId)) return;
                    const safeMsg = escapeHtml(text);
                    bot.sendMessage(chatId, `🚀 <b>Broadcasting to ${allUsers.length} users...</b>`, { parse_mode: 'HTML' });
                    let successCount = 0; let failCount = 0;
                    for (const uid of allUsers) {
                        try {
                            await bot.sendMessage(uid, `📢 <b>ANNOUNCEMENT</b>\n\n${safeMsg}`, { parse_mode: 'HTML' });
                            successCount++;
                        } catch (e) { failCount++; }
                        await new Promise(r => setTimeout(r, 50));
                    }
                    bot.sendMessage(chatId, `✅ <b>Broadcast Completed</b>\n\n✅ Success: ${successCount}\n❌ Failed/Blocked: ${failCount}`, {
                        parse_mode: 'HTML',
                        reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                    });
                    delete userStates[chatId];
                    saveUserStates();
                    return;
                }

                if (state.status === 'RESELLER_LOGIN_USER') {
                    hideMessages(chatId, [msg.message_id]);
                    state.username = text.trim();
                    state.status = 'RESELLER_LOGIN_PASS';
                    saveUserStates();
                    const ask = await bot.sendMessage(chatId, "🔑 Enter <b>Password</b>:", { parse_mode: 'HTML' });
                    state.cleanup = [...(state.cleanup || []), ask.message_id];
                    saveUserStates();
                    return;
                }
                if (state.status === 'RESELLER_LOGIN_PASS') {
                    const username = userStates[chatId].username;
                    const password = text.trim();
                    hideMessages(chatId, [msg.message_id, ...(state.cleanup || [])]);
                    // Drop the stored username as soon as credentials are consumed.
                    delete userStates[chatId].username;
                    if (isRateLimited(`tg:${chatId}`)) {
                        delete userStates[chatId];
                        saveUserStates();
                        return bot.sendMessage(chatId, "⛔ Login အမှားများနေပါသည်။ ၁၅ မိနစ်အကြာမှ ပြန်ကြိုးစားပါ", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    const reseller = resellers.find(r => r.username === username && verifyResellerPassword(password, r.password_hash));
                    if (reseller) {
                        clearFailedLogin(`tg:${chatId}`);
                        resellerSessions[chatId] = reseller.username;
                        saveResellerSessions();
                        delete userStates[chatId];
                        saveUserStates();
                        bot.sendMessage(chatId, `✅ <b>Login Success!</b>\n💰 Balance: ${reseller.balance} Ks`, { parse_mode: 'HTML', reply_markup: { keyboard: getResellerMenu(reseller.username, reseller.balance), resize_keyboard: true } });
                    } else {
                        recordFailedLogin(`tg:${chatId}`);
                        delete userStates[chatId];
                        saveUserStates();
                        bot.sendMessage(chatId, "❌ <b>Login Failed!</b>", { parse_mode: 'HTML', reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    return;
                }

                // --- RESELLER CREATE KEY (OUTPUTS BOTH OUTLINE & DYNAMIC HIDDIFY KEYS) ---
                if (state.status === 'RESELLER_ENTER_NAME') {
                    const { plan, reseller: rUsername, serverIndex } = userStates[chatId];
                    if (!canSellOn(getServers()[serverIndex], chatId)) {
                        delete userStates[chatId];
                        saveUserStates();
                        return bot.sendMessage(chatId, botText('sales_closed'));
                    }
                    const customerName = text.trim().replace(/\|/g, '');
                    delete userStates[chatId];
                    saveUserStates();

                    bot.sendMessage(chatId, "⏳ Generating Keys...");
                    try {
                        const rIndex = resellers.findIndex(r => r.username === rUsername);
                        if (rIndex === -1 || resellers[rIndex].balance < parseInt(plan.price, 10)) {
                            bot.sendMessage(chatId, "❌ Insufficient Balance or Error.", { reply_markup: { keyboard: getResellerMenu(rUsername, resellers[rIndex] ? resellers[rIndex].balance : 0), resize_keyboard: true } });
                        } else {
                            const expireDate = getMyanmarDate(plan.days);
                            const limitBytes = Math.floor(parseFloat(plan.gb) * 1024 * 1024 * 1024);
                            const finalName = `${customerName} (R-${rUsername}) | ${expireDate}`;
                            const data = await createKeyOnServer(serverIndex, finalName, limitBytes);

                            resellers[rIndex].balance -= parseInt(plan.price, 10);
                            saveResellers();
                            addHistory({ type: 'new', key: customerName, keyId: data.id, server: data._serverName, gb: Number(plan.gb), expire: expireDate, actor: `Reseller ${rUsername}`, reseller: rUsername, amount: -parseInt(plan.price, 10), balance: resellers[rIndex].balance, via: 'Bot' });

                            let outlineUrl = `${formatAccessUrl(data.accessUrl)}#${encodeURIComponent(customerName)}`;
                            let ssconfUrl = getSsconfUrl(data._serverUrl, data.id, customerName);
                            let subUrl = getHiddifySubUrl(data._serverUrl, data.id);

                            const header = `✅ <b>Key Created!</b>\n\n👤 Customer: ${escapeHtml(customerName)}\n🖥️ Server: ${escapeHtml(data._serverName)}\n📅 Expire: ${expireDate}\n💰 Cost: ${plan.price} Ks\n💰 Remaining: ${resellers[rIndex].balance} Ks`;
                            bot.sendMessage(chatId, formatDualKeyMessage(header, outlineUrl, subUrl, ssconfUrl), {
                                parse_mode: 'HTML',
                                reply_markup: { keyboard: getResellerMenu(rUsername, resellers[rIndex].balance), resize_keyboard: true }
                            });
                        }
                    } catch (e) {
                        const curBal = resellers.find(r => r.username === rUsername)?.balance || 0;
                        bot.sendMessage(chatId, "❌ Error connecting to servers.", { reply_markup: { keyboard: getResellerMenu(rUsername, curBal), resize_keyboard: true } });
                    }
                    return;
                }

                if (state.status === 'ADMIN_TOPUP_AMOUNT') {
                    if (!isAdmin(chatId)) return;
                    const amount = parseInt(text.trim(), 10);
                    if (isNaN(amount)) return bot.sendMessage(chatId, "❌ Invalid Amount. Enter number only.");
                    const targetReseller = state.targetReseller;
                    const rIndex = resellers.findIndex(r => r.username === targetReseller);
                    if (rIndex !== -1) {
                        resellers[rIndex].balance = parseInt(resellers[rIndex].balance, 10) + amount;
                        saveResellers();
                        addBalanceHistory(targetReseller, amount, resellers[rIndex].balance, 'Admin', 'Bot');
                        bot.sendMessage(chatId, `✅ <b>Topup Success!</b>\n👤 Reseller: ${escapeHtml(targetReseller)}\n💰 Added: ${amount} Ks\n💰 New Balance: ${resellers[rIndex].balance} Ks`, {
                            parse_mode: 'HTML',
                            reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                        });
                    } else {
                        bot.sendMessage(chatId, "❌ Reseller not found.", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    delete userStates[chatId];
                    saveUserStates();
                    return;
                }
                if (userStates[chatId]) return;
            }

            if (resellerSessions[chatId]) {
                const rUser = resellerSessions[chatId];
                const reseller = resellers.find(r => r.username === rUser);
                if (!reseller) {
                    delete resellerSessions[chatId];
                    saveResellerSessions();
                    return bot.sendMessage(chatId, "⚠️ Reseller account no longer exists.", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                }

                if (pressedOffButton(text, true)) {
                    return bot.sendMessage(chatId, botText('button_off'), { reply_markup: { keyboard: getResellerMenu(rUser, reseller.balance), resize_keyboard: true } });
                }
                if (text === BTN.resell_logout) {
                    delete resellerSessions[chatId];
                    saveResellerSessions();
                    return bot.sendMessage(chatId, "👋 Logged out.", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                }
                if (text.startsWith(BTN.resell_buy.split('(')[0].trim())) {
                    return bot.sendMessage(chatId, `💰 <b>Your Balance:</b> ${reseller.balance} Ks\n\nTo topup, contact Admin.`, { parse_mode: 'HTML' });
                }
                if (text === BTN.resell_create) {
                    const plansToUse = (config.reseller_plans && config.reseller_plans.length > 0) ? config.reseller_plans : config.plans;
                    if (!plansToUse || plansToUse.length === 0) return bot.sendMessage(chatId, "❌ No reseller plans available.");
                    const keyboard = plansToUse.map((p, i) => [{ text: `${p.days} Days - ${p.gb}GB - ${p.price}Ks`, callback_data: `resell_buy_${i}` }]);
                    return bot.sendMessage(chatId, "📅 <b>Choose Reseller Plan:</b>", { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                }
                if (text === BTN.resell_extend) {
                    bot.sendMessage(chatId, "🔎 Loading your users for extension...");
                    try {
                        const myKeys = await getAllKeysFromAllServers(k => k.name.includes(`(R-${rUser})`));
                        if (myKeys.length === 0) return bot.sendMessage(chatId, "❌ You have no users.");
                        let allButtons = [];
                        const servers = getServers();
                        myKeys.forEach(k => {
                            let cleanName = k.name.split('|')[0].replace(`(R-${rUser})`, '').trim();
                            const srvIdx = servers.findIndex(s => s.url === k._serverUrl);
                            if (srvIdx !== -1) {
                                allButtons.push([{ text: `👤 ${cleanName} (${k._serverName || 'Srv'})`, callback_data: `rchk_${srvIdx}_${k.id}` }]);
                            }
                        });
                        const chunkSize = 10;
                        for (let i = 0; i < allButtons.length; i += chunkSize) {
                            const chunk = allButtons.slice(i, i + chunkSize);
                            await bot.sendMessage(chatId, `⚙️ <b>Select User to Extend (Set ${Math.floor(i / chunkSize) + 1})</b>`, { parse_mode: 'HTML', reply_markup: { inline_keyboard: chunk } });
                        }
                    } catch (e) { bot.sendMessage(chatId, botText('reseller_server_error')); }
                    return;
                }
                if (text === BTN.switch_server) {
                    try {
                        const myKeys = (await getAllKeysFromAllServers(k => isResellerKey(k.name, rUser))).filter(k => !isKeyInactive(k));
                        if (myKeys.length === 0) return bot.sendMessage(chatId, "❌ Server ပြောင်းနိုင်သော User မရှိသေးပါ။");
                        const buttons = myKeys.map(k => [{ text: `🔄 ${k.name.split('|')[0].replace(`(R-${rUser})`, '').trim()} (${k._serverName || 'Srv'})`, callback_data: `swk_${getOrCreateSsconfToken(k._serverUrl, k.id)}` }]);
                        for (let i = 0; i < buttons.length; i += 10) {
                            await bot.sendMessage(chatId, "🔄 <b>Server ပြောင်းလိုသော User ကို ရွေးပါ:</b>", { parse_mode: 'HTML', reply_markup: { inline_keyboard: buttons.slice(i, i + 10) } });
                        }
                        const miniUrl = getMiniAppUrl();
                        if (miniUrl) await bot.sendMessage(chatId, "✏️ Name ပြောင်းရန် / User ရှာရန် Mini Web ကို သုံးပါ:", { reply_markup: { inline_keyboard: [[{ text: "🚀 Open Mini Web", web_app: { url: miniUrl } }]] } });
                    } catch (e) { bot.sendMessage(chatId, botText('reseller_server_error')); }
                    return;
                }
                if (text === BTN.resell_users) {
                    bot.sendMessage(chatId, botText('reseller_checking_users'));
                    try {
                        const myKeys = await getAllKeysFromAllServers(k => k.name.includes(`(R-${rUser})`));
                        if (myKeys.length === 0) return bot.sendMessage(chatId, botText('reseller_no_users'));
                        const chunkSize = 5;
                        for (let i = 0; i < myKeys.length; i += chunkSize) {
                            const chunk = myKeys.slice(i, i + chunkSize);
                            let txt = `👥 <b>User List (Part ${Math.floor(i / chunkSize) + 1})</b>\n\n`;
                            chunk.forEach(k => {
                                let cleanName = k.name.split('|')[0].replace(`(R-${rUser})`, '').trim();
                                let expireDate = k.name.includes('|') ? k.name.split('|').pop().trim() : "Unknown";
                                let outlineUrl = `${formatAccessUrl(k.accessUrl)}#${encodeURIComponent(cleanName)}`;
                                let ssconfUrl = getSsconfUrl(k._serverUrl, k.id, cleanName);
                                let finalOutline = ssconfUrl || outlineUrl;
                                let subUrl = getHiddifySubUrl(k._serverUrl, k.id);
                                txt += `👤 <b>${escapeHtml(cleanName)}</b> (${escapeHtml(k._serverName || 'Server')}) | 📅 ${escapeHtml(expireDate)}\n🔵 Outline: <code>${escapeHtml(finalOutline)}</code>\n${subUrl ? `🟣 Hiddify: <code>${escapeHtml(subUrl)}</code>\n` : ''}\n`;
                            });
                            await bot.sendMessage(chatId, txt, { parse_mode: 'HTML', disable_web_page_preview: true });
                        }
                    } catch (e) { bot.sendMessage(chatId, "⚠️ Error fetching users."); }
                    return;
                }
                return;
            }

            if (!resellerSessions[chatId] && pressedOffButton(text, false)) {
                return bot.sendMessage(chatId, botText('button_off'), { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
            }

            if (text === BTN.reseller) {
                const state = userStates[chatId] = { status: 'RESELLER_LOGIN_USER' };
                saveUserStates();
                const ask = await bot.sendMessage(chatId, `${botText('reseller_login_title')}\n\n${botText('reseller_login_username')}`, { parse_mode: 'HTML', reply_markup: { remove_keyboard: true } });
                state.cleanup = [msg.message_id, ask.message_id];
                saveUserStates();
                return;
            }

            if (text === BTN.trial) {
                if (!TRIAL_ENABLED) return bot.sendMessage(chatId, "⚠️ Free Trial is currently disabled.");
                if (claimedUsers.includes(chatId)) return bot.sendMessage(chatId, botText('trial_claimed'));
                const srvKb = getServerKeyboard('trial_srv', chatId);
                if (srvKb.length === 0) return bot.sendMessage(chatId, getServers().length > 0 ? botText('sales_closed') : "❌ No servers configured.");
                bot.sendMessage(chatId, `<b>${escapeHtml(botText('trial_server'))}</b>`, {
                    parse_mode: 'HTML',
                    reply_markup: { inline_keyboard: srvKb }
                });
                return;
            }

            if (text === BTN.buy) {
                if (!config.plans || config.plans.length === 0) return bot.sendMessage(chatId, botText('no_plans'));
                if (getServers().length > 0 && !hasSellableServer(chatId)) return bot.sendMessage(chatId, botText('sales_closed'));
                const keyboard = config.plans.map((p, i) => [{ text: `${p.days} Days - ${p.gb}GB - ${p.price}Ks`, callback_data: `buy_${i}` }]);
                bot.sendMessage(chatId, `<b>${escapeHtml(botText('buy_title'))}</b>`, { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                return;
            }

            // --- SWITCH SERVER BUTTON (SENDS INLINE web_app BUTTON SO tg.initData IS ALWAYS PASSED) ---
            if (text === BTN.switch_server) {
                const miniUrl = getMiniAppUrl();
                if (miniUrl) {
                    return bot.sendMessage(chatId, `<b>${escapeHtml(botText('switch_prompt'))}</b>`, {
                        parse_mode: 'HTML',
                        reply_markup: { inline_keyboard: [[{ text: "🚀 Open Mini Web", web_app: { url: miniUrl } }]] }
                    });
                }
                bot.sendMessage(chatId, "🔎 ပြောင်းလဲလိုသော Key များကို ရှာနေပါသည်...");
                try {
                    const results = await findKeyByTelegramId(chatId);
                    if (!results || results.length === 0) {
                        return bot.sendMessage(chatId, botText('key_not_found'));
                    }
                    let kb = [];
                    results.forEach(({ key, serverUrl, serverName }) => {
                        const isTrial = (key.name || '').startsWith('TEST_');
                        if (!isAdmin(chatId) && isTrial) return;
                        const cleanName = cleanDisplayName(key.name || 'Key');
                        const tok = getOrCreateSsconfToken(serverUrl, key.id);
                        kb.push([{ text: `🔄 ${cleanName} (${serverName})`, callback_data: `swk_${tok}` }]);
                    });
                    if (kb.length === 0) {
                        return bot.sendMessage(chatId, "⚠️ Free Trial Key များသည် Server ပြောင်းလို့မရပါ။");
                    }
                    bot.sendMessage(chatId, "🔄 <b>Server ပြောင်းလဲလိုသော Key ကို ရွေးချယ်ပါ:</b>", {
                        parse_mode: 'HTML',
                        reply_markup: { inline_keyboard: kb }
                    });
                } catch (e) {
                    bot.sendMessage(chatId, botText('reseller_server_error'));
                }
                return;
            }

            // --- MY KEY BUTTON (OUTPUTS BOTH OUTLINE & DYNAMIC HIDDIFY KEYS) ---
            if (text === BTN.mykey) {
                bot.sendMessage(chatId, "🔎 Searching your key...");
                try {
                    const results = await findKeyByTelegramId(chatId);
                    if (!results || results.length === 0) return bot.sendMessage(chatId, botText('key_not_found'));

                    for (const res of results) {
                        const { key, serverUrl, serverName } = res;
                        let cleanName = cleanDisplayName(key.name);
                        let outlineUrl = `${formatAccessUrl(key.accessUrl)}#${encodeURIComponent(cleanName)}`;
                        let ssconfUrl = getSsconfUrl(serverUrl, key.id, cleanName);
                        let subUrl = getHiddifySubUrl(serverUrl, key.id);

                        const header = `🔑 <b>My Key (${escapeHtml(serverName)})</b>\n👤 Name: ${escapeHtml(cleanName)}`;
                        await bot.sendMessage(chatId, formatDualKeyMessage(header, outlineUrl, subUrl, ssconfUrl), { parse_mode: 'HTML' });
                    }
                } catch (e) { bot.sendMessage(chatId, botText('reseller_server_error')); }
                return;
            }

            // --- ACCOUNT INFO / PACKAGE CHECK BUTTON ---
            if (text === BTN.info) {
                bot.sendMessage(chatId, "🔎 Checking Package Status...");
                try {
                    const results = await findKeyByTelegramId(chatId);
                    if (!results || results.length === 0) return bot.sendMessage(chatId, botText('account_not_found'));

                    for (const res of results) {
                        const { key, metrics, serverName, serverUrl } = res;
                        const rawUsage = metrics.bytesTransferredByUserId[key.id] || 0;
                        const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0;

                        const { displayUsed, displayLimit } = getDisplayData(serverUrl, key.id, rawUsage, rawLimit);
                        const remaining = displayLimit > 0 ? displayLimit - displayUsed : 0;

                        let cleanName = cleanDisplayName(key.name);
                        let expireDate = "Unknown";
                        if (key.name.includes('|')) { const parts = key.name.split('|'); expireDate = parts[parts.length - 1].trim(); }

                        let statusIcon = "🟢"; let statusText = "Active";
                        if (rawLimit === 0 || cleanName.startsWith("🔴")) { statusIcon = "🔴"; statusText = "Blocked/Switch OFF"; }
                        else if (isExpired(expireDate)) { statusIcon = "🔴"; statusText = "Expired"; }
                        else if (displayLimit > 0 && remaining <= 0) { statusIcon = "🔴"; statusText = "Data Depleted"; }

                        let percent = displayLimit > 0 ? Math.min((displayUsed / displayLimit) * 100, 100) : 0;
                        const barLength = 10; const fill = Math.round((percent / 100) * barLength);
                        const bar = "█".repeat(fill) + "░".repeat(barLength - fill);

                        const msgTxt = `👤 <b>Name:</b> ${escapeHtml(cleanName)}\n🆔 <b>TG ID:</b> <code>${chatId}</code>\n🖥️ <b>Server:</b> ${escapeHtml(serverName)}\n📡 <b>Status:</b> ${statusIcon} ${statusText}\n⏳ <b>Day:</b> ${getDaysRemaining(expireDate)}\n⬇️ <b>Used:</b> ${formatBytes(displayUsed)}\n🎁 <b>Free:</b> ${formatBytes(remaining > 0 ? remaining : 0)}\n📅 <b>Exp:</b> ${escapeHtml(expireDate)}\n\n[${bar}] ${percent.toFixed(1)}%`;
                        await bot.sendMessage(chatId, msgTxt, { parse_mode: 'HTML' });
                    }
                } catch (e) { bot.sendMessage(chatId, botText('reseller_server_error')); }
                return;
            }

            if (text === BTN.support) {
                const adminUsers = config.admin_username ? config.admin_username.split(',') : [];
                const keyboard = [];
                adminUsers.forEach(u => { let cleanUser = u.trim().replace('@', ''); if (cleanUser) keyboard.push([{ text: `💬 Chat with ${cleanUser}`, url: `https://t.me/${cleanUser}` }]); });
                if (keyboard.length > 0) bot.sendMessage(chatId, `<b>${escapeHtml(botText('support_title'))}</b>`, { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                else bot.sendMessage(chatId, botText('no_contact'));
                return;
            }

            // --- ADMIN PANEL ---
            if (text === "👮‍♂️ Admin Panel" && isAdmin(chatId)) {
                const keyboard = [
                    [{ text: botText('admin_broadcast_button'), callback_data: "admin_broadcast" }],
                    [{ text: botText('admin_database_button'), callback_data: "admin_database_menu" }],
                    [{ text: botText('admin_servers_button'), callback_data: "admin_servers" }],
                    [{ text: botText('admin_reseller_button'), callback_data: "admin_reseller_menu" }]
                ];
                bot.sendMessage(chatId, `${botText('admin_title')}\n\n${botText('admin_prompt')}`, { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                return;
            }
        });

        // --- ADMIN RESTORE DOCUMENT HANDLER ---
        bot.on('document', async (msg) => {
            if (!msg || !msg.document) return;
            const chatId = msg.chat.id;
            if (!isAdmin(chatId)) return;
            if (!userStates[chatId] || userStates[chatId].status !== 'ADMIN_WAITING_RESTORE_FILE') return;

            const fileName = msg.document.file_name || '';
            if (!fileName.toLowerCase().endsWith('.json')) {
                return bot.sendMessage(chatId, "❌ <b>.json</b> ဖိုင်ကိုသာ ပေးပို့ပါ။ (ဥပမာ: <code>vpn-shop-backup-xxxx.json</code>)", { parse_mode: 'HTML' });
            }
            if (msg.document.file_size && msg.document.file_size > 15 * 1024 * 1024) {
                return bot.sendMessage(chatId, "❌ ဖိုင်အရွယ်အစား ကြီးလွန်းပါသည် (15MB ထက် မကျော်ရပါ)။");
            }

            bot.sendMessage(chatId, "⏳ Backup ဖိုင်ကို စစ်ဆေးပြီး Restore ပြုလုပ်နေပါသည်...");
            try {
                const fileLink = await bot.getFileLink(msg.document.file_id);
                const response = await axios.get(fileLink, {
                    responseType: 'text',
                    timeout: 20000,
                    httpsAgent: new https.Agent({ family: 4 })
                });

                const parsed = typeof response.data === 'string' ? JSON.parse(response.data.replace(/^\uFEFF/, '')) : response.data;
                const r = applyBackup(parsed);

                delete userStates[chatId];
                saveUserStates();

                await bot.sendMessage(
                    chatId,
                    `✅ <b>Data Restore အောင်မြင်ပါသည်!</b>\n\n` +
                    `🖥️ <b>Servers:</b> ${r.servers}\n` +
                    `📦 <b>Plans:</b> ${r.plans}\n` +
                    `🤝 <b>Resellers:</b> ${r.resellers}\n` +
                    `👥 <b>Bot Users:</b> ${r.users}\n` +
                    `🆓 <b>Trial Claimed:</b> ${r.trials}\n` +
                    (r.needRestart ? `\n🔄 <i>Bot Settings ပြောင်းလဲမှုရှိသဖြင့် Bot ကို Auto Restart ပြုလုပ်နေပါသည်...</i>` : ``),
                    { parse_mode: 'HTML', reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } }
                );

                if (r.needRestart) scheduleBotRestart(1000);
            } catch (err) {
                console.error("Restore Error:", err);
                bot.sendMessage(chatId, `❌ Restore မအောင်မြင်ပါ: ${escapeHtml(err.message || 'Invalid JSON File')}`, { parse_mode: 'HTML' });
            }
        });

        bot.on('callback_query', async (q) => {
            if (!q || !q.message) return;
            const chatId = q.message.chat.id;
            const data = q.data;
            const userFullName = `${q.from.first_name || 'User'}`.trim();
            const adminName = q.from.first_name || 'Admin';
            let answered = false;

            const ack = (opts = {}) => {
                if (!answered) {
                    answered = true;
                    bot.answerCallbackQuery(q.id, opts).catch(() => {});
                }
            };

            if (data.startsWith('cty|')) {
                ack();
                const [, code, prefix] = data.split('|');
                const keyboard = prefix === 'admin_srv'
                    ? getAdminServerKeyboard(code || null)
                    : getServerKeyboard(prefix, chatId, code || null);
                bot.editMessageReplyMarkup({ inline_keyboard: keyboard }, { chat_id: chatId, message_id: q.message.message_id }).catch(() => {});
                return;
            }

            try {
                // --- SWITCH SERVER: SELECT TARGET SERVER ---
                if (data.startsWith('swk_')) {
                    ack();
                    const tok = data.slice(4);
                    const mapping = ssconfMap[tok];
                    if (!mapping) return bot.sendMessage(chatId, "❌ Key mapping မတွေ့ပါ။");
                    const servers = getServers();
                    const curUrl = String(mapping.serverUrl).replace(/\/$/, '');
                    let kb = [];
                    let row = [];
                    servers.forEach((srv, idx) => {
                        if (!canSellOn(srv, chatId)) return;
                        if (String(srv.url).replace(/\/$/, '') === curUrl) return;
                        row.push({ text: `${toFlag(codeOf(srv))} ${plainName(srv, idx)}`, callback_data: `swto_${tok}_${idx}` });
                        if (row.length === 2) { kb.push(row); row = []; }
                    });
                    if (row.length > 0) kb.push(row);
                    if (kb.length === 0) return bot.sendMessage(chatId, "⚠️ ပြောင်းလဲနိုင်သော အခြား Server မရှိသေးပါ။");
                    bot.editMessageText("🖥️ <b>ပြောင်းလဲလိုသော Server အသစ်ကို ရွေးချယ်ပါ:</b>", {
                        chat_id: chatId,
                        message_id: q.message.message_id,
                        parse_mode: 'HTML',
                        reply_markup: { inline_keyboard: kb }
                    }).catch(() => {
                        bot.sendMessage(chatId, "🖥️ <b>ပြောင်းလဲလိုသော Server အသစ်ကို ရွေးချယ်ပါ:</b>", {
                            parse_mode: 'HTML',
                            reply_markup: { inline_keyboard: kb }
                        });
                    });
                    return;
                }

                // --- SWITCH SERVER: EXECUTE ---
                if (data.startsWith('swto_')) {
                    const lastIdx = data.lastIndexOf('_');
                    const tok = data.slice(5, lastIdx);
                    const targetIdx = parseInt(data.slice(lastIdx + 1), 10);
                    ack({ text: "Switching Server..." });
                    bot.editMessageText("⏳ Server ပြောင်းလဲနေပါသည်... ခဏစောင့်ပါ။", {
                        chat_id: chatId,
                        message_id: q.message.message_id
                    }).catch(() => {});
                    try {
                        const mapping = ssconfMap[tok];
                        if (!mapping) throw new Error("Key mapping မတွေ့ပါ။");
                        if (!isAdmin(chatId)) {
                            const kRes = await axiosClient.get(`${mapping.serverUrl}/access-keys`);
                            const key = (kRes.data.accessKeys || []).find(k => String(k.id) === String(mapping.keyId));
                            const own = !!key && !!key.name && key.name.includes(`[ID:${chatId}]`);
                            if (!own && !(key && await resellerCanSwitch(mapping.serverUrl, key, getResellerOf(chatId)))) {
                                throw new Error("Access Denied");
                            }
                            if (key.name.startsWith('TEST_')) {
                                throw new Error("Free Trial Key များ Server ပြောင်းလို့မရပါ။");
                            }
                        }
                        const result = await switchKeyServer(tok, targetIdx);
                        const ssconfUrl = getSsconfUrl(result.newKey._serverUrl, result.newKey.id, cleanDisplayName(result.newKey.name || ''));
                        const subUrl = getHiddifySubUrl(result.newKey._serverUrl, result.newKey.id);
                        const outlineUrl = `${formatAccessUrl(result.newKey.accessUrl)}#${encodeURIComponent(cleanDisplayName(result.newKey.name || ''))}`;
                        const header = `✅ <b>Server ပြောင်းလဲခြင်း အောင်မြင်ပါသည်!</b>\n\n🖥️ New Server: <b>${escapeHtml(result.serverName)}</b>\n📦 Remaining Data: ${result.remainingBytes > 0 ? formatBytes(result.remainingBytes) : 'Unlimited'}`;
                        bot.sendMessage(chatId, formatDualKeyMessage(header, outlineUrl, subUrl, ssconfUrl), { parse_mode: 'HTML' });
                    } catch (e) {
                        bot.sendMessage(chatId, `❌ Server ပြောင်းလဲ၍ မရပါ: ${escapeHtml(e.message || 'Error')}`, { parse_mode: 'HTML' });
                    }
                    return;
                }

                if (data.startsWith('trial_srv_')) {
                    if (!TRIAL_ENABLED) { ack({ text: "Trial Disabled.", show_alert: true }); return; }
                    if (claimedUsers.includes(chatId) || processingTrials.has(chatId)) {
                        ack({ text: "Already claimed or processing.", show_alert: true });
                        return;
                    }
                    if (!canSellOn(getServers()[parseInt(data.split('_')[2], 10)], chatId)) {
                        ack({ text: "🚫 Purchases are temporarily closed.", show_alert: true });
                        return;
                    }
                    processingTrials.add(chatId);
                    ack();

                    const serverIndex = parseInt(data.split('_')[2], 10);
                    bot.sendMessage(chatId, "⏳ Creating Test Key...");
                    try {
                        const expireDate = getMyanmarDate(TRIAL_DAYS);
                        const username = q.from.username ? `@${q.from.username}` : '';
                        const name = `TEST_${userFullName.replace(/\|/g, '').trim()} ${username} [ID:${chatId}] | ${expireDate}`;
                        const limitBytes = Math.floor(TRIAL_GB * 1024 * 1024 * 1024);

                        const createdData = await createKeyOnServer(serverIndex, name, limitBytes);
                        claimedUsers.push(chatId);
                        fs.writeFileSync(CLAIM_FILE, JSON.stringify(claimedUsers));

                        let cleanN = cleanDisplayName(name);
                        let outlineUrl = `${formatAccessUrl(createdData.accessUrl)}#${encodeURIComponent(cleanN)}`;
                        let ssconfUrl = getSsconfUrl(createdData._serverUrl, createdData.id, cleanN);
                        let subUrl = getHiddifySubUrl(createdData._serverUrl, createdData.id);

                        bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                        const header = `🎉 <b>Free Trial Created!</b>\n\n👤 Name: ${escapeHtml(userFullName)}\n🖥️ Server: ${escapeHtml(createdData._serverName)}\n📅 Duration: ${TRIAL_DAYS} Days\n📦 Data: ${TRIAL_GB} GB\n📅 Expire: ${expireDate}`;
                        bot.sendMessage(chatId, formatDualKeyMessage(header, outlineUrl, subUrl, ssconfUrl), { parse_mode: 'HTML' });
                    } catch (e) {
                        bot.sendMessage(chatId, "❌ Error creating test key.");
                    } finally {
                        processingTrials.delete(chatId);
                    }
                    return;
                }

                if (data.startsWith('resell_buy_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired. Login again.", show_alert: true }); return; }
                    const planIdx = parseInt(data.split('_')[2], 10);
                    const plansToUse = (config.reseller_plans && config.reseller_plans.length > 0) ? config.reseller_plans : config.plans;
                    const p = plansToUse[planIdx];
                    const reseller = resellers.find(r => r.username === rUser);
                    if (!p || !reseller || parseInt(reseller.balance, 10) < parseInt(p.price, 10)) {
                        ack({ text: `⚠️ Insufficient Balance!\nNeed: ${p ? p.price : 0} Ks`, show_alert: true });
                        return;
                    }
                    if (!hasSellableServer(chatId)) {
                        ack({ text: "🚫 Purchases are temporarily closed.", show_alert: true });
                        return;
                    }
                    ack();
                    userStates[chatId] = { status: 'RESELLER_SELECT_SERVER', plan: p, reseller: rUser };
                    saveUserStates();
                    bot.sendMessage(chatId, "🖥️ <b>Select Server:</b>", {
                        parse_mode: 'HTML',
                        reply_markup: { inline_keyboard: getServerKeyboard('rsrv', chatId) }
                    });
                    return;
                }

                if (data.startsWith('rsrv_')) {
                    ack();
                    const rUser = resellerSessions[chatId];
                    if (!rUser) return bot.sendMessage(chatId, "❌ Session Expired.");
                    const serverIndex = parseInt(data.split('_')[1], 10);
                    if (!canSellOn(getServers()[serverIndex], chatId)) return bot.sendMessage(chatId, botText('sales_closed'));
                    if (!userStates[chatId] || userStates[chatId].status !== 'RESELLER_SELECT_SERVER') {
                        return bot.sendMessage(chatId, "❌ Flow Error. Please start over.");
                    }
                    userStates[chatId].serverIndex = serverIndex;
                    userStates[chatId].status = 'RESELLER_ENTER_NAME';
                    saveUserStates();
                    const p = userStates[chatId].plan;
                    bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                    bot.sendMessage(chatId, `👤 <b>Enter Customer Name:</b>\n(Plan: ${p.days} Days / ${p.gb} GB)`, { parse_mode: 'HTML', reply_markup: { force_reply: true } });
                    return;
                }

                if (data.startsWith('buy_') && !data.startsWith('buy_srv_')) {
                    ack();
                    const planIdx = parseInt(data.split('_')[1], 10);
                    const srvKb = getServerKeyboard(`buy_srv_${planIdx}`, chatId);
                    if (srvKb.length === 0) {
                        return bot.sendMessage(chatId, getServers().length > 0 ? botText('sales_closed') : "❌ No servers configured yet.");
                    }
                    bot.sendMessage(chatId, "🖥️ <b>Select Server:</b>", {
                        parse_mode: 'HTML',
                        reply_markup: { inline_keyboard: srvKb }
                    });
                    return;
                }

                if (data.startsWith('buy_srv_')) {
                    ack();
                    const parts = data.split('_');
                    const planIdx = parseInt(parts[2], 10);
                    const serverIdx = parseInt(parts[3], 10);
                    const p = config.plans ? config.plans[planIdx] : null;
                    const servers = getServers();
                    if (!p || !servers[serverIdx]) {
                        return bot.sendMessage(chatId, "❌ Plan or Server not found.");
                    }
                    if (!canSellOn(servers[serverIdx], chatId)) return bot.sendMessage(chatId, botText('sales_closed'));
                    const sName = servers[serverIdx].name || "Server";

                    let payTxt = "";
                    if (config.payments) config.payments.forEach(pay => payTxt += `▪️ ${escapeHtml(pay.name)}: <code>${escapeHtml(pay.num)}</code> (${escapeHtml(pay.owner)})\n`);

                    userStates[chatId] = {
                        status: 'WAITING_SLIP',
                        plan: p,
                        name: userFullName,
                        type: 'NEW',
                        username: q.from.username,
                        targetServerIndex: serverIdx,
                        targetServerName: sName
                    };
                    saveUserStates();
                    bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                    bot.sendMessage(chatId, `✅ <b>Plan:</b> ${p.days} Days (${p.gb}GB)\n🖥️ <b>Server:</b> ${escapeHtml(sName)}\n💰 <b>Price:</b> ${p.price} Ks\n\n💸 <b>Payments:</b>\n${payTxt}\n${escapeHtml(botText('payment_note'))}`, { parse_mode: 'HTML' });
                    return;
                }

                if (isAdmin(chatId)) {
                    if (data === 'admin_home') {
                        ack();
                        hideMessages(chatId, [q.message.message_id]);
                        const keyboard = [
                            [{ text: botText('admin_broadcast_button'), callback_data: "admin_broadcast" }],
                            [{ text: botText('admin_database_button'), callback_data: "admin_database_menu" }],
                            [{ text: botText('admin_servers_button'), callback_data: "admin_servers" }],
                            [{ text: botText('admin_reseller_button'), callback_data: "admin_reseller_menu" }]
                        ];
                        bot.sendMessage(chatId, `${botText('admin_title')}\n\n${botText('admin_prompt')}`, { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }

                    if (data === 'admin_servers') {
                        ack();
                        hideMessages(chatId, [q.message.message_id]);
                        const keyboard = getAdminServerKeyboard();
                        bot.sendMessage(chatId, `${botText('admin_servers_title')}\n\n${botText('admin_servers_prompt')}`, { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }

                    if (data === 'admin_database_menu') {
                        ack();
                        hideMessages(chatId, [q.message.message_id]);
                        const keyboard = [
                            [{ text: "📊 Total Sales / Statistics", callback_data: "admin_db" }],
                            [{ text: "💾 Backup Data", callback_data: "admin_backup" }, { text: "♻️ Restore Data", callback_data: "admin_restore" }],
                            [{ text: "🔙 Back to Admin Panel", callback_data: "admin_home" }]
                        ];
                        bot.sendMessage(chatId, `${botText('admin_database_title')}\n\n${botText('admin_database_prompt')}`, { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }

                    if (data === 'admin_reseller_menu') {
                        ack();
                        hideMessages(chatId, [q.message.message_id]);
                        const keyboard = [
                            [{ text: "👥 Reseller Users", callback_data: "admin_resellers" }],
                            [{ text: "➕ Add New Reseller", callback_data: "admin_add_reseller" }],
                            [{ text: "💰 Reseller Topup", callback_data: "admin_topup" }],
                            [{ text: "🔙 Back to Admin Panel", callback_data: "admin_home" }]
                        ];
                        bot.sendMessage(chatId, `${botText('admin_reseller_title')}\n\n${botText('admin_reseller_prompt')}`, { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }

                    if (data === 'admin_backup') {
                        ack({ text: "Creating Backup..." });
                        try {
                            await sendBackupToTelegram([chatId], 'VPN Shop Full Backup');
                        } catch (e) {
                            bot.sendMessage(chatId, `❌ Backup မအောင်မြင်ပါ: ${escapeHtml(e.message || 'Error')}`, { parse_mode: 'HTML' });
                        }
                        return;
                    }

                    if (data === 'admin_restore') {
                        ack();
                        userStates[chatId] = { status: 'ADMIN_WAITING_RESTORE_FILE' };
                        saveUserStates();
                        bot.sendMessage(
                            chatId,
                            "♻️ <b>Restore Data from Backup</b>\n\n" +
                            "ယခင် Backup လုပ်ထားသော <b>.json</b> ဖိုင်ကို ဤနေရာသို့ ပေးပို့ (Upload / Forward) လုပ်ပါ။\n\n" +
                            "⚠️ <i>သတိပြုရန်: Restore လုပ်လိုက်ပါက လက်ရှိ Settings, Resellers နှင့် User Data များကို Backup ဖိုင်ထဲက အတိုင်း အစားထိုးသွားပါမည်။</i>",
                            {
                                parse_mode: 'HTML',
                                reply_markup: {
                                    inline_keyboard: [[{ text: "❌ Cancel Restore", callback_data: "admin_restore_cancel" }]]
                                }
                            }
                        );
                        return;
                    }

                    if (data === 'admin_restore_cancel') {
                        ack();
                        delete userStates[chatId];
                        saveUserStates();
                        bot.editMessageText("❌ Restore လုပ်ငန်းစဉ်ကို ပယ်ဖျက်လိုက်ပါပြီ။", { chat_id: chatId, message_id: q.message.message_id }).catch(() => {});
                        return;
                    }

                    if (data === 'admin_add_reseller') {
                        ack();
                        userStates[chatId] = { status: 'ADMIN_ADD_RESELLER_USER' };
                        saveUserStates();
                        bot.sendMessage(chatId, "➕ <b>Create New Reseller</b>\n\nReseller အသစ်အတွက် <b>Username</b> ရိုက်ထည့်ပါ:", { parse_mode: 'HTML', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data === 'admin_broadcast') {
                        ack();
                        userStates[chatId] = { status: 'ADMIN_BROADCAST_MSG' };
                        saveUserStates();
                        bot.sendMessage(chatId, `📢 <b>Broadcast Message</b>\n\nTotal Users: ${allUsers.length}\n\nPlease enter the message you want to send to ALL users:`, { parse_mode: 'HTML', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data === 'admin_topup') {
                        ack();
                        if (!resellers || resellers.length === 0) {
                            return bot.sendMessage(chatId, "❌ No resellers found.", {
                                reply_markup: { inline_keyboard: [[{ text: botText('reseller_back').replace(/<[^>]*>/g, ''), callback_data: "admin_reseller_menu" }]] }
                            });
                        }
                        let keyboard = [];
                        resellers.forEach(r => {
                            keyboard.push([{ text: `💰 ${r.username} (Bal: ${r.balance})`, callback_data: `rtop_${r.username}` }]);
                        });
                        keyboard.push([{ text: botText('reseller_back').replace(/<[^>]*>/g, ''), callback_data: "admin_reseller_menu" }]);
                        bot.sendMessage(chatId, "💰 <b>Select Reseller to Topup:</b>", { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }

                    if (data.startsWith('rtop_')) {
                        ack();
                        const targetReseller = data.replace('rtop_', '');
                        userStates[chatId] = { status: 'ADMIN_TOPUP_AMOUNT', targetReseller: targetReseller };
                        saveUserStates();
                        bot.sendMessage(chatId, `💰 <b>Enter Topup Amount for ${escapeHtml(targetReseller)}:</b>\n(Enter negative amount to deduct, e.g., -1000)`, { parse_mode: 'HTML', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data === 'admin_resellers' || data === 'admin_rback') {
                        ack();
                        hideMessages(chatId, [q.message.message_id]);
                        let keyboard = [];
                        (resellers || []).forEach(r => {
                            keyboard.push([{ text: `👤 ${r.username} (${r.balance} Ks)`, callback_data: `admin_rmenu_${r.username}` }]);
                        });
                        keyboard.push([{ text: botText('reseller_back').replace(/<[^>]*>/g, ''), callback_data: "admin_reseller_menu" }]);
                        bot.sendMessage(chatId, (resellers && resellers.length ? "👥 <b>Select a Reseller to Manage:</b>" : "❌ Reseller မရှိသေးပါ။\n\nReseller အသစ်ထည့်နိုင်ပါတယ်။"), { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }

                    if (data.startsWith('admin_rmenu_')) {
                        ack();
                        const targetReseller = data.replace('admin_rmenu_', '');
                        const reseller = resellers.find(r => r.username === targetReseller);
                        if (!reseller) return bot.sendMessage(chatId, "❌ Reseller မတွေ့ပါ။");

                        const msg = `👤 <b>Reseller Details &amp; Management</b>\n--------------------------------\n🆔 <b>Username:</b> <code>${escapeHtml(reseller.username)}</code>\n🔑 <b>Password:</b> <code>••••••••</code>\n💰 <b>Balance:</b> ${reseller.balance} Ks\n\nပြုလုပ်လိုသည့် လုပ်ဆောင်ချက်ကို ရွေးချယ်ပါ-`;
                        const kb = [
                            [{ text: "✏️ Edit Username", callback_data: `red_user_${reseller.username}` }, { text: "🔑 Edit Password", callback_data: `red_pass_${reseller.username}` }],
                            [{ text: "💰 Set / Edit Balance", callback_data: `red_bal_${reseller.username}` }, { text: "👥 View Created Keys", callback_data: `admin_rlist_${reseller.username}` }],
                            [{ text: "🗑️ Delete Reseller", callback_data: `red_del_confirm_${reseller.username}` }],
                            [{ text: "🔙 Back to Resellers", callback_data: "admin_rback" }]
                        ];
                        await bot.sendMessage(chatId, msg, { parse_mode: 'HTML', reply_markup: { inline_keyboard: kb } });
                        hideMessages(chatId, [q.message.message_id]);
                        return;
                    }

                    if (data.startsWith('red_user_')) {
                        ack();
                        const targetReseller = data.replace('red_user_', '');
                        userStates[chatId] = { status: 'ADMIN_EDIT_RESELLER_USER', targetReseller };
                        saveUserStates();
                        const prompt = await bot.sendMessage(chatId, `✏️ <b>Edit Username (${escapeHtml(targetReseller)})</b>\n\nပြောင်းလဲလိုသည့် <b>Username အသစ်</b> ကို ရိုက်ထည့်ပါ:`, { parse_mode: 'HTML', reply_markup: { force_reply: true } });
                        if (userStates[chatId]) {
                            userStates[chatId].cleanup = [q.message.message_id, prompt.message_id];
                            saveUserStates();
                        }
                        return;
                    }

                    if (data.startsWith('red_pass_')) {
                        ack();
                        const targetReseller = data.replace('red_pass_', '');
                        userStates[chatId] = { status: 'ADMIN_EDIT_RESELLER_PASS', targetReseller };
                        saveUserStates();
                        const prompt = await bot.sendMessage(chatId, `🔑 <b>Edit Password (${escapeHtml(targetReseller)})</b>\n\nပြောင်းလဲလိုသည့် <b>Password အသစ်</b> ကို ရိုက်ထည့်ပါ:`, { parse_mode: 'HTML', reply_markup: { force_reply: true } });
                        if (userStates[chatId]) {
                            userStates[chatId].cleanup = [q.message.message_id, prompt.message_id];
                            saveUserStates();
                        }
                        return;
                    }

                    if (data.startsWith('red_bal_')) {
                        ack();
                        const targetReseller = data.replace('red_bal_', '');
                        userStates[chatId] = { status: 'ADMIN_EDIT_RESELLER_BAL', targetReseller };
                        saveUserStates();
                        const prompt = await bot.sendMessage(chatId, `💰 <b>Set Balance (${escapeHtml(targetReseller)})</b>\n\nထားရှိလိုသည့် <b>Balance (Ks)</b> ပမာဏအသစ်ကို ဂဏန်းသီးသန့် ရိုက်ထည့်ပါ:`, { parse_mode: 'HTML', reply_markup: { force_reply: true } });
                        if (userStates[chatId]) {
                            userStates[chatId].cleanup = [q.message.message_id, prompt.message_id];
                            saveUserStates();
                        }
                        return;
                    }

                    if (data.startsWith('red_del_confirm_')) {
                        ack();
                        const targetReseller = data.replace('red_del_confirm_', '');
                        bot.sendMessage(chatId, `⚠️ <b>သတိပေးချက်!</b>\n\nReseller <b><code>${escapeHtml(targetReseller)}</code></b> ကို အပြီးတိုင် ဖျက်ပစ်ရန် သေချာပါသလား?`, {
                            parse_mode: 'HTML',
                            reply_markup: { inline_keyboard: [[{ text: "✅ Yes, Delete", callback_data: `red_del_exec_${targetReseller}` }, { text: "❌ Cancel", callback_data: `admin_rmenu_${targetReseller}` }]] }
                        });
                        hideMessages(chatId, [q.message.message_id]);
                        return;
                    }

                    if (data.startsWith('red_del_exec_')) {
                        ack();
                        const targetReseller = data.replace('red_del_exec_', '');
                        const rIndex = resellers.findIndex(r => r.username === targetReseller);
                        if (rIndex !== -1) {
                            resellers.splice(rIndex, 1);
                            saveResellers();
                            bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                            bot.sendMessage(chatId, `🗑️ Reseller <b><code>${escapeHtml(targetReseller)}</code></b> ကို အောင်မြင်စွာ ဖျက်ပြီးပါပြီ။`, { parse_mode: 'HTML' });
                        } else {
                            bot.sendMessage(chatId, "❌ Reseller ရှာမတွေ့ပါ။");
                        }
                        return;
                    }

                    if (data.startsWith('admin_rlist_')) {
                        ack();
                        const targetReseller = data.replace('admin_rlist_', '');
                        hideMessages(chatId, [q.message.message_id]);
                        bot.sendMessage(chatId, `🔎 Finding users for <b>${escapeHtml(targetReseller)}</b>...`, { parse_mode: 'HTML' });
                        try {
                            const keys = await getAllKeysFromAllServers(k => k.name.includes(`(R-${targetReseller})`));
                            keys.sort((a, b) => parseInt(a.id, 10) - parseInt(b.id, 10));
                            if (keys.length === 0) {
                                return bot.sendMessage(chatId, "❌ No users found for this reseller.", {
                                    reply_markup: { inline_keyboard: [[{ text: "🔙 Back to Reseller Users", callback_data: "admin_resellers" }]] }
                                });
                            }
                            const chunkSize = 10;
                            const servers = getServers();
                            for (let i = 0; i < keys.length; i += chunkSize) {
                                const chunk = keys.slice(i, i + chunkSize);
                                let txt = `👤 <b>${escapeHtml(targetReseller)}'s Users (Part ${Math.floor(i / chunkSize) + 1})</b>\n\n`;
                                let kb = [];
                                chunk.forEach(k => {
                                    let name = k.name || "No Name";
                                    let sName = k._serverName || "Srv";
                                    txt += `🆔 ${k.id} (${escapeHtml(sName)}) : ${escapeHtml(name)}\n`;
                                    let btnName = `[${sName}] ${name}`;
                                    if (btnName.length > 25) btnName = btnName.substring(0, 25) + "..";
                                    const srvIdx = servers.findIndex(s => s.url === k._serverUrl);
                                    if (srvIdx !== -1) kb.push([{ text: btnName, callback_data: `chk_${srvIdx}_${k.id}` }]);
                                });
                                if (i + chunkSize >= keys.length) kb.push([{ text: "🔙 Back to Reseller Users", callback_data: "admin_resellers" }]);
                                await bot.sendMessage(chatId, txt, { parse_mode: 'HTML', reply_markup: { inline_keyboard: kb } });
                            }
                        } catch (e) {
                            bot.sendMessage(chatId, "Error fetching reseller keys.", {
                                reply_markup: { inline_keyboard: [[{ text: "🔙 Back to Reseller Users", callback_data: "admin_resellers" }]] }
                            });
                        }
                        return;
                    }

                    if (data === 'admin_db') {
                        ack({ text: "Calculating Stats..." });
                        const servers = getServers();
                        let totalKeys = 0; let totalBytes = 0;
                        try {
                            const promises = servers.map(async (srv) => {
                                try {
                                    const [kRes, mRes] = await Promise.all([
                                        axiosClient.get(`${srv.url}/access-keys`),
                                        axiosClient.get(`${srv.url}/metrics/transfer`)
                                    ]);
                                    return { keys: kRes.data.accessKeys.length, metrics: mRes.data.bytesTransferredByUserId };
                                } catch (e) { return { keys: 0, metrics: {} }; }
                            });
                            const results = await Promise.all(promises);
                            results.forEach(res => {
                                totalKeys += res.keys;
                                Object.values(res.metrics).forEach(bytes => totalBytes += bytes);
                            });
                            bot.sendMessage(chatId, `📊 <b>DATABASE STATISTICS</b>\n\n💾 <b>Total Servers:</b> ${servers.length}\n🔑 <b>Total Keys:</b> ${totalKeys}\n📡 <b>Total Traffic:</b> ${formatBytes(totalBytes)}\n👥 <b>Total Bot Users:</b> ${allUsers.length}`, { parse_mode: 'HTML' });
                        } catch (e) { bot.sendMessage(chatId, "❌ Error fetching stats."); }
                        return;
                    }

                    if (data === 'admin_all') {
                        ack();
                        bot.sendMessage(chatId, "⌛ Loading ALL Users...");
                        try {
                            const keys = await getAllKeysFromAllServers();
                            keys.sort((a, b) => parseInt(a.id, 10) - parseInt(b.id, 10));
                            const chunkSize = 10;
                            const servers = getServers();
                            for (let i = 0; i < keys.length; i += chunkSize) {
                                const chunk = keys.slice(i, i + chunkSize);
                                let txt = `👥 <b>ALL USERS (Part ${Math.floor(i / chunkSize) + 1})</b>\n\n`;
                                let kb = [];
                                chunk.forEach(k => {
                                    let name = k.name || "No Name";
                                    txt += `🆔 ${k.id} : ${escapeHtml(name)}\n`;
                                    let btnName = `[${k._serverName}] ${name}`;
                                    if (btnName.length > 25) btnName = btnName.substring(0, 25) + "..";
                                    const srvIdx = servers.findIndex(s => s.url === k._serverUrl);
                                    if (srvIdx !== -1) kb.push([{ text: btnName, callback_data: `chk_${srvIdx}_${k.id}` }]);
                                });
                                await bot.sendMessage(chatId, txt, { parse_mode: 'HTML', reply_markup: { inline_keyboard: kb } });
                            }
                        } catch (e) { bot.sendMessage(chatId, "Error fetching list"); }
                        return;
                    }

                    if (data.startsWith('admin_srv_')) {
                        ack();
                        const srvIdx = parseInt(data.split('_')[2], 10);
                        const servers = getServers();
                        const targetSrv = servers[srvIdx];
                        if (!targetSrv) return bot.sendMessage(chatId, "Server not found.");
                        bot.sendMessage(chatId, `⌛ Loading users from <b>${escapeHtml(targetSrv.name || 'Server')}</b>...`, { parse_mode: 'HTML' });
                        try {
                            const keys = await getKeysFromSpecificServer(srvIdx);
                            keys.sort((a, b) => parseInt(a.id, 10) - parseInt(b.id, 10));
                            if (keys.length === 0) {
                                return bot.sendMessage(chatId, `📭 <b>${escapeHtml(targetSrv.name || 'Server')}</b> တွင် Key မရှိသေးပါ။`, {
                                    parse_mode: 'HTML',
                                    reply_markup: { inline_keyboard: [[{ text: "🔙 Back to All Servers", callback_data: "admin_servers" }]] }
                                });
                            }
                            const chunkSize = 10;
                            for (let i = 0; i < keys.length; i += chunkSize) {
                                const chunk = keys.slice(i, i + chunkSize);
                                let txt = `🖥️ <b>${escapeHtml(targetSrv.name || 'Server')} (Part ${Math.floor(i / chunkSize) + 1})</b>\n\n`;
                                let kb = [];
                                chunk.forEach(k => {
                                    let name = k.name || "No Name";
                                    txt += `🆔 ${k.id} : ${escapeHtml(name)}\n`;
                                    let btnName = `[${k.id}] ${name}`;
                                    if (btnName.length > 20) btnName = btnName.substring(0, 20) + "..";
                                    kb.push([{ text: btnName, callback_data: `chk_${srvIdx}_${k.id}` }]);
                                });
                                if (i + chunkSize >= keys.length) {
                                    kb.push([{ text: "🔙 Back to All Servers", callback_data: "admin_servers" }]);
                                }
                                await bot.sendMessage(chatId, txt, { parse_mode: 'HTML', reply_markup: { inline_keyboard: kb } });
                            }
                        } catch (e) { bot.sendMessage(chatId, "Error fetching keys from server."); }
                        return;
                    }

                    if (data.startsWith('chk_')) {
                        ack();
                        const parts = data.split('_');
                        let serverIndex = -1; let kid = parts[1];
                        if (parts.length === 3) { serverIndex = parseInt(parts[1], 10); kid = parts[2]; }

                        try {
                            let result = null;
                            if (serverIndex !== -1) {
                                const servers = getServers();
                                if (servers[serverIndex]) {
                                    const srv = servers[serverIndex];
                                    try {
                                        const [kRes, mRes] = await Promise.all([
                                            axiosClient.get(`${srv.url}/access-keys`),
                                            axiosClient.get(`${srv.url}/metrics/transfer`)
                                        ]);
                                        const key = kRes.data.accessKeys.find(k => String(k.id) === String(kid));
                                        if (key) result = { key, metrics: mRes.data, serverUrl: srv.url, serverName: srv.name };
                                    } catch (e) {}
                                }
                            } else { return bot.sendMessage(chatId, "⚠️ ခလုတ်ဟောင်းဖြစ်နေပါသည်။ User ကို ပြန်ရွေးပါ။"); }

                            if (!result) return bot.sendMessage(chatId, "Key not found or Server Error");
                            const { key, metrics, serverName, serverUrl } = result;
                            const rawUsage = metrics.bytesTransferredByUserId[key.id] || 0;
                            const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0;
                            const { displayUsed, displayLimit } = getDisplayData(serverUrl, key.id, rawUsage, rawLimit);
                            const remaining = displayLimit > 0 ? displayLimit - displayUsed : 0;

                            let cleanName = key.name; let expireDate = "N/A";
                            if (key.name.includes('|')) { const nParts = key.name.split('|'); cleanName = nParts[0].trim(); expireDate = nParts[nParts.length - 1].trim(); }
                            let statusIcon = "🟢"; let statusText = "Active";
                            if (rawLimit === 0 || cleanName.startsWith("🔴")) { statusIcon = "🔴"; statusText = "Blocked/OFF"; }
                            else if (isExpired(expireDate)) { statusIcon = "🔴"; statusText = "Expired"; }

                            let percent = displayLimit > 0 ? Math.min((displayUsed / displayLimit) * 100, 100) : 0;
                            const barLength = 10; const fill = Math.round((percent / 100) * barLength);
                            const bar = "░".repeat(barLength).split('').map((c, i) => i < fill ? "█" : c).join('');

                            const subUrl = getHiddifySubUrl(serverUrl, key.id);
                            const msg = `👮 User Management\n---------------------\n👤 Name: ${cleanName}\n🖥️ Server: ${serverName}\n📡 Status: ${statusIcon} ${statusText}\n⏳ Remaining: ${getDaysRemaining(expireDate)}\n⬇️ Used: ${formatBytes(displayUsed)}\n🎁 Free: ${displayLimit ? formatBytes(remaining) : 'Unl'}\n📅 Expire: ${expireDate}\n\n${bar} ${percent.toFixed(1)}%\n${subUrl ? `\n🟣 Hiddify Link:\n${subUrl}` : ''}`;
                            bot.sendMessage(chatId, msg, { reply_markup: { inline_keyboard: [[{ text: "⏳ RENEW / EXTEND", callback_data: `adm_ext_${getServers().findIndex(x => x.url === serverUrl)}_${key.id}` }], [{ text: "🗑️ DELETE", callback_data: `del_${getServers().findIndex(x => x.url === serverUrl)}_${key.id}` }]] } });
                        } catch (e) {}
                        return;
                    }

                    if (data.startsWith('adm_ext_')) {
                        ack();
                        const [, , srvIdx, kid] = data.split('_');
                        if (kid === undefined) return bot.sendMessage(chatId, "⚠️ ခလုတ်ဟောင်းဖြစ်နေပါသည်။ User ကို ပြန်ရွေးပါ။");
                        if (!config.plans || config.plans.length === 0) return bot.sendMessage(chatId, "❌ No public plans configured.");
                        const keyboard = config.plans.map((p, i) => [{ text: `+${p.days} Days (${p.gb}GB)`, callback_data: `adm_renew_${srvIdx}_${kid}_${i}` }]);
                        bot.sendMessage(chatId, "👮‍♂️ <b>Restart &amp; Topup: Select Plan</b>", { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }
                    if (data.startsWith('adm_renew_')) {
                        ack();
                        const [, , srvIdx, keyId, planIdx] = data.split('_');
                        const srv = getServers()[Number(srvIdx)];
                        const p = (config.plans || [])[Number(planIdx)];
                        if (planIdx === undefined || !srv || !p) return bot.sendMessage(chatId, "⚠️ ခလုတ်ဟောင်းဖြစ်နေပါသည်။ User ကို ပြန်ရွေးပါ။");
                        bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                        try {
                            const r = await applyRenewal(srv.url, keyId, p.gb, p.days, undefined, { actor: 'Admin', via: 'Bot' });
                            bot.sendMessage(chatId, `✅ <b>Restart &amp; Topup Success!</b>\n\n👤 User: ${escapeHtml(r.name)}\n📅 New Expire: ${r.newDate}\n⬇️ Used: 0 B\n📦 Limit: ${p.gb} GB`, { parse_mode: 'HTML' });
                        } catch (e) { bot.sendMessage(chatId, `❌ ${e.status ? e.message : 'Error extending key.'}`); }
                        return;
                    }
                    if (data.startsWith('del_')) {
                        ack();
                        const [, srvIdx, kid] = data.split('_');
                        const srv = getServers()[Number(srvIdx)];
                        if (kid === undefined || !srv) return bot.sendMessage(chatId, "⚠️ ခလုတ်ဟောင်းဖြစ်နေပါသည်။ User ကို ပြန်ရွေးပါ။");
                        try {
                            await axiosClient.delete(`${srv.url}/access-keys/${kid}`);
                            bot.sendMessage(chatId, "✅ User Deleted.");
                            bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                        } catch (e) { bot.sendMessage(chatId, "Key not found"); }
                        return;
                    }

                    if (data.startsWith('approve_')) {
                        const buyerId = data.split('_')[1];
                        if (processingApprovals.has(buyerId) || !userStates[buyerId]) {
                            ack({ text: "⚠️ Already Processed or Processing!", show_alert: true });
                            return;
                        }
                        processingApprovals.add(buyerId);
                        ack();

                        const orderSnapshot = { ...userStates[buyerId] };
                        delete userStates[buyerId];
                        saveUserStates();

                        const { plan, name, username, targetServerIndex } = orderSnapshot;
                        bot.editMessageCaption(`✅ Approved by ${adminName}`, { chat_id: chatId, message_id: q.message.message_id }).catch(() => {});
                        ADMIN_IDS.forEach(aid => {
                            if (String(aid) !== String(chatId)) {
                                bot.sendMessage(aid, `🔔 <b>ORDER APPROVED</b>\n\n👤 Customer: ${escapeHtml(name)}\n📦 Plan: ${plan.days}D / ${plan.gb}GB\n👮‍♂️ Action: <b>${escapeHtml(adminName)}</b>`, { parse_mode: 'HTML' }).catch(() => {});
                            }
                        });
                        if (orderSnapshot.type === 'RENEW') {
                            try {
                                const r = await applyRenewal(orderSnapshot.renewServerUrl, orderSnapshot.renewKeyId, plan.gb, plan.days, undefined, { actor: `User ${buyerId} (Approve: ${adminName})`, via: 'Slip' });
                                bot.sendMessage(buyerId, `<b>${escapeHtml(botText('renew_success'))}</b>\n\n👤 ${escapeHtml(r.name)}\n📅 New Expire: ${r.newDate}\n📦 Data: ${plan.gb} GB`, { parse_mode: 'HTML' });
                            } catch (e) {
                                userStates[buyerId] = orderSnapshot;
                                saveUserStates();
                                bot.sendMessage(chatId, "❌ Renew မအောင်မြင်ပါ။ Server ကိုစစ်ပြီး Approve ပြန်နှိပ်ပါ (Server ပြောင်းထားပါက Reject လုပ်ပြီး ပြန်မှာခိုင်းပါ)");
                            } finally {
                                processingApprovals.delete(buyerId);
                            }
                            return;
                        }
                        try {
                            const expireDate = getMyanmarDate(plan.days);
                            const limit = Math.floor(parseFloat(plan.gb) * 1024 * 1024 * 1024);
                            let finalName = `${name.replace(/\|/g, '').trim()} ${username ? '@' + username : ''} [ID:${buyerId}] | ${expireDate}`;

                            const createdData = await createKeyOnServer(targetServerIndex, finalName, limit);
                            let cleanN = cleanDisplayName(finalName);
                            let outlineUrl = `${formatAccessUrl(createdData.accessUrl)}#${encodeURIComponent(cleanN)}`;
                            let ssconfUrl = getSsconfUrl(createdData._serverUrl, createdData.id, cleanN);
                            let subUrl = getHiddifySubUrl(createdData._serverUrl, createdData.id);

                            const header = `<b>${escapeHtml(botText('purchase_success'))}</b>\n\n👤 Name: ${escapeHtml(name)}\n🖥️ Server: ${escapeHtml(createdData._serverName)}\n📅 Expire: ${expireDate}`;
                            bot.sendMessage(buyerId, formatDualKeyMessage(header, outlineUrl, subUrl, ssconfUrl), { parse_mode: 'HTML' });
                        } catch (e) {
                            userStates[buyerId] = orderSnapshot;
                            saveUserStates();
                            bot.sendMessage(chatId, "❌ Error creating key on selected server. Please try again.");
                        } finally {
                            processingApprovals.delete(buyerId);
                        }
                        return;
                    }
                    if (data.startsWith('reject_')) {
                        const buyerId = data.split('_')[1];
                        if (processingApprovals.has(buyerId) || !userStates[buyerId]) {
                            ack({ text: "⚠️ Processed!", show_alert: true });
                            return;
                        }
                        ack();
                        const { name, plan } = userStates[buyerId];
                        delete userStates[buyerId];
                        saveUserStates();

                        bot.sendMessage(buyerId, "❌ Your order was rejected.");
                        bot.editMessageCaption(`❌ Rejected by ${adminName}`, { chat_id: chatId, message_id: q.message.message_id }).catch(() => {});
                        ADMIN_IDS.forEach(aid => {
                            if (String(aid) !== String(chatId)) {
                                bot.sendMessage(aid, `🚫 <b>ORDER REJECTED</b>\n\n👤 Customer: ${escapeHtml(name)}\n📦 Plan: ${plan.days} Days\n👮‍♂️ Action: <b>${escapeHtml(adminName)}</b>`, { parse_mode: 'HTML' }).catch(() => {});
                            }
                        });
                        return;
                    }
                }

                if (data.startsWith('rchk_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired.", show_alert: true }); return; }
                    ack();
                    const parts = data.split('_');
                    const srvIdx = parseInt(parts[1], 10); const keyId = parts[2];
                    const servers = getServers(); const targetServer = servers[srvIdx];
                    if (!targetServer) return bot.sendMessage(chatId, "⚠️ Server Error.");
                    try {
                        const [kRes, mRes] = await Promise.all([
                            axiosClient.get(`${targetServer.url}/access-keys`),
                            axiosClient.get(`${targetServer.url}/metrics/transfer`)
                        ]);
                        const key = kRes.data.accessKeys.find(k => String(k.id) === String(keyId));
                        if (!key) return bot.sendMessage(chatId, "⚠️ Key not found.");
                        if (!key.name.includes(`(R-${rUser})`)) return bot.sendMessage(chatId, "⚠️ Access Denied. Not your user.");
                        const rawUsage = mRes.data.bytesTransferredByUserId[key.id] || 0;
                        const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0;
                        const { displayUsed, displayLimit } = getDisplayData(targetServer.url, key.id, rawUsage, rawLimit);

                        let cleanName = key.name; let expireDate = "N/A";
                        if (key.name.includes('|')) {
                            const nParts = key.name.split('|');
                            cleanName = nParts[0].replace(`(R-${rUser})`, '').trim();
                            expireDate = nParts[nParts.length - 1].trim();
                        }
                        let statusIcon = "🟢"; let statusText = "Active";
                        if (rawLimit === 0 || cleanName.startsWith("🔴")) { statusIcon = "🔴"; statusText = "Blocked/OFF"; }
                        else if (isExpired(expireDate)) { statusIcon = "🔴"; statusText = "Expired"; }
                        let percent = displayLimit > 0 ? Math.min((displayUsed / displayLimit) * 100, 100) : 0;
                        const barLength = 10; const fill = Math.round((percent / 100) * barLength);
                        const bar = "█".repeat(fill) + "░".repeat(barLength - fill);
                        const msg = `⚙️ <b>User Management System</b>\n--------------------------------\n👤 <b>Name:</b> ${escapeHtml(cleanName)}\n🖥️ <b>Server:</b> ${escapeHtml(targetServer.name || 'Server')}\n📡 <b>Status:</b> ${statusIcon} ${statusText}\n⏳ <b>Remaining:</b> ${getDaysRemaining(expireDate)}\n⬇️ <b>Used:</b> ${formatBytes(displayUsed)}\n🎁 <b>Limit:</b> ${displayLimit ? formatBytes(displayLimit) : 'Unlimited'}\n📅 <b>Expire:</b> ${escapeHtml(expireDate)}\n\n[${bar}] ${percent.toFixed(1)}%`;
                        bot.sendMessage(chatId, msg, { parse_mode: 'HTML', reply_markup: { inline_keyboard: [
                            [{ text: "⏳ Extend / Renew", callback_data: `rext_${srvIdx}_${key.id}` }],
                            [{ text: "🔄 Switch Server", callback_data: `swk_${getOrCreateSsconfToken(targetServer.url, key.id)}` }],
                            [{ text: "🗑️ Delete User", callback_data: `rdel_${srvIdx}_${key.id}` }]
                        ] } });
                    } catch (e) { bot.sendMessage(chatId, "Error fetching details"); }
                    return;
                }

                if (data.startsWith('rdel_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired.", show_alert: true }); return; }
                    ack();
                    const parts = data.split('_');
                    const srvIdx = parseInt(parts[1], 10); const keyId = parts[2];
                    const servers = getServers(); const targetServer = servers[srvIdx];
                    try {
                        const kRes = await axiosClient.get(`${targetServer.url}/access-keys`);
                        const key = kRes.data.accessKeys.find(k => String(k.id) === String(keyId));
                        if (key && key.name.includes(`(R-${rUser})`)) {
                            await axiosClient.delete(`${targetServer.url}/access-keys/${keyId}`);
                            bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                            bot.sendMessage(chatId, "✅ User Deleted.");
                        } else {
                            bot.sendMessage(chatId, "❌ Delete Failed: Key not found or Access Denied.");
                        }
                    } catch (e) { bot.sendMessage(chatId, "Delete Failed."); }
                    return;
                }

                if (data.startsWith('rext_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired.", show_alert: true }); return; }
                    ack();
                    const parts = data.split('_');
                    const srvIdx = parts[1]; const keyId = parts[2];
                    const plansToUse = (config.reseller_plans && config.reseller_plans.length > 0) ? config.reseller_plans : config.plans;
                    const keyboard = plansToUse.map((p, i) => [{ text: `+${p.days} Days (${p.gb}GB) - ${p.price}Ks`, callback_data: `rxp_${srvIdx}_${keyId}_${i}` }]);
                    bot.sendMessage(chatId, "📅 <b>Choose Extension Plan:</b>", { parse_mode: 'HTML', reply_markup: { inline_keyboard: keyboard } });
                    return;
                }

                if (data.startsWith('rxp_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired.", show_alert: true }); return; }
                    const parts = data.split('_');
                    const srvIdx = parseInt(parts[1], 10); const keyId = parts[2]; const planIdx = parseInt(parts[3], 10);
                    const targetServer = getServers()[srvIdx];
                    const plansToUse = (config.reseller_plans && config.reseller_plans.length > 0) ? config.reseller_plans : config.plans;
                    const p = (plansToUse || [])[planIdx];
                    const reseller = resellers.find(r => r.username === rUser);
                    if (!targetServer || !p || !reseller || parseInt(reseller.balance, 10) < parseInt(p.price, 10)) {
                        ack({ text: "⚠️ Insufficient Balance!", show_alert: true });
                        return;
                    }
                    ack();
                    bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                    try {
                        const r = await resellerRenew(rUser, targetServer.url, keyId, p, 'Bot');
                        bot.sendMessage(chatId, `✅ <b>Restart &amp; Topup Successful!</b>\n\n👤 User: ${escapeHtml(r.name)}\n📅 New Expire: ${r.newDate}\n⬇️ Used: 0 B\n📦 Limit: ${p.gb} GB\n💰 Balance: ${r.balance} Ks`, { parse_mode: 'HTML', reply_markup: { keyboard: getResellerMenu(rUser, r.balance), resize_keyboard: true } });
                    } catch (e) { bot.sendMessage(chatId, `❌ ${e.status ? e.message : 'Error extending key.'}`); }
                    return;
                }
            } catch (err) {
                console.error("Callback Query Error:", err);
            } finally {
                ack();
            }
        });

        bot.on('photo', (msg) => {
            const chatId = msg.chat.id;
            if (userStates[chatId] && userStates[chatId].status === 'WAITING_SLIP') {
                const { plan, name, type, targetServerName } = userStates[chatId];
                bot.sendMessage(chatId, botText('slip_received'));
                ADMIN_IDS.forEach(adminId => {
                    bot.sendPhoto(adminId, msg.photo[msg.photo.length - 1].file_id, {
                        caption: `💰 Order: ${name} (ID: ${chatId})\n📦 ${plan.days}D / ${plan.gb}GB\n🖥️ Server: ${targetServerName}\nType: ${type}`,
                        reply_markup: { inline_keyboard: [[{ text: "✅ Approve", callback_data: `approve_${chatId}` }, { text: "❌ Reject", callback_data: `reject_${chatId}` }]] }
                    }).catch(e => {});
                });
            }
        });

        async function runGuardian() {
            if (isGuardianRunning || !bot) return;
            isGuardianRunning = true;
            try {
                const runStart = Date.now();
                const keys = await getAllKeysFromAllServers();
                const now = Date.now();
                const today = moment().tz("Asia/Yangon").startOf('day');

                for (const key of keys) {
                    try {
                        const serverUrl = key._serverUrl;
                        if ((renewedAt.get(`${serverUrl}|${key.id}`) || 0) > runStart - 5000) continue;
                        let mRes;
                        try { mRes = await axiosClient.get(`${serverUrl}/metrics/transfer`); }
                        catch (err) { continue; }
                        const usage = mRes.data.bytesTransferredByUserId[key.id] || 0;
                        const limit = key.dataLimit ? key.dataLimit.bytes : 0;
                        let expireDateStr = null;
                        if (key.name.includes('|')) expireDateStr = key.name.split('|').pop().trim();
                        const isTrial = key.name.startsWith("TEST_");
                        const expiredStatus = isExpired(expireDateStr);
                        if (!isTrial && !expiredStatus && !key.name.startsWith("🔴")) {
                            try { remindOwner(key, serverUrl, usage, limit, expireDateStr); } catch (e) { console.error('[REMIND]', e.message); }
                        }

                        if (key.name.startsWith("🔴")) {
                            if (limit !== 0) { await axiosClient.put(`${serverUrl}/access-keys/${key.id}/data-limit`, { limit: { bytes: 0 } }); }
                            continue;
                        }
                        if (isTrial && (expiredStatus || (limit > 0 && usage >= limit))) {
                            await axiosClient.delete(`${serverUrl}/access-keys/${key.id}`);
                            const reason = expiredStatus ? "Trial Expired" : "Trial Data Limit";
                            ADMIN_IDS.forEach(aid => bot.sendMessage(aid, `🗑️ <b>TRIAL DELETED</b>\n\n👤 Name: ${escapeHtml(key.name)}\n⚠️ Reason: ${reason}`, { parse_mode: 'HTML' }).catch(() => {}));
                            continue;
                        }
                        if (!isTrial) {
                            if (expiredStatus) {
                                const expireMoment = moment.tz(expireDateStr, "YYYY-MM-DD", "Asia/Yangon").startOf('day');
                                const daysPast = today.diff(expireMoment, 'days');
                                if (daysPast >= 20) {
                                    await axiosClient.delete(`${serverUrl}/access-keys/${key.id}`);
                                    ADMIN_IDS.forEach(aid => bot.sendMessage(aid, `🗑️ <b>AUTO DELETED (&gt;20 Days)</b>\n\n👤 Name: ${escapeHtml(key.name)}\n📅 Expired: ${escapeHtml(expireDateStr)}`, { parse_mode: 'HTML' }).catch(() => {}));
                                    continue;
                                }
                                const newName = `🔴 [BLOCKED] ${key.name}`;
                                await axiosClient.put(`${serverUrl}/access-keys/${key.id}/name`, { name: newName });
                                await axiosClient.put(`${serverUrl}/access-keys/${key.id}/data-limit`, { limit: { bytes: 0 } });
                                ADMIN_IDS.forEach(aid => bot.sendMessage(aid, `🚫 <b>AUTO BLOCKED (Expired)</b>\n\n👤 Name: ${escapeHtml(key.name)}\n📉 Limit: 0 Bytes`, { parse_mode: 'HTML' }).catch(() => {}));
                                continue;
                            }
                            if (limit > 5000 && usage >= limit) {
                                const newName = `🔴 [BLOCKED] ${key.name}`;
                                await axiosClient.put(`${serverUrl}/access-keys/${key.id}/name`, { name: newName });
                                await axiosClient.put(`${serverUrl}/access-keys/${key.id}/data-limit`, { limit: { bytes: 0 } });
                                if (!blockedRegistry[offsetKey(serverUrl, key.id)]) {
                                    blockedRegistry[offsetKey(serverUrl, key.id)] = now;
                                    saveBlockedRegistry();
                                    const { displayUsed } = getDisplayData(serverUrl, key.id, usage, limit);
                                    const msg = `🚫 <b>AUTO BLOCKED (Data Full)</b>\n\n👤 Name: ${escapeHtml(key.name)}\n⬇️ Used: ${formatBytes(displayUsed)}`;
                                    ADMIN_IDS.forEach(aid => bot.sendMessage(aid, msg, { parse_mode: 'HTML' }).catch(() => {}));
                                }
                            }
                        }
                    } catch (innerError) { continue; }
                }
            } catch (e) {}
            finally { isGuardianRunning = false; }
        }

        bot.setMyCommands([{ command: 'start', description: 'Bot ပြန်စရန်' }]).catch(() => {});
        await bot.startPolling();
        guardianInterval = setInterval(runGuardian, 20000);
    } finally {
        isStartingBot = false;
    }
}
EOF

cd /root/vpn-shop
NODE_OPTIONS="--dns-result-order=ipv4first" APP_PORT="$APP_PORT" SERVER_IP="$SERVER_PUBLIC_IP" pm2 start bot.js --name "vpn-shop" --update-env
pm2 save
pm2 startup systemd -u root --hp /root >/dev/null

SUFFIX=""; [ "$HTTPS_PORT" != 443 ] && SUFFIX=":$HTTPS_PORT"
echo -e "Main: https://$MAIN_DOMAIN$SUFFIX\nMini/Key: https://$KEY_DOMAIN$SUFFIX\nAPI: https://$API_DOMAIN$SUFFIX/api/"

echo -e "${GREEN}=== STEP 1 COMPLETE (Full Code: Switch Server Name + Mini Web URL + Dynamic ssconf:// + Dynamic Hiddify /sub/:token + Auth + Reseller + Backup/Restore + Guardian) ===${NC}"
INSTALLER
chmod +x /root/installtest.sh
/root/installtest.sh
