#!/bin/bash

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}=== VPN Shop Full Backend Installer (Outline + Hiddify Dual Key + Auth + Reseller) ===${NC}"

if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}Please run as root${NC}"
  exit 1
fi

mkdir -p /root/vpn-shop
SERVER_PUBLIC_IP=$(curl -4 -s ifconfig.me || curl -s ifconfig.me)

if command -v pm2 &> /dev/null; then
    pm2 stop vpn-shop 2>/dev/null
    pm2 delete vpn-shop 2>/dev/null
fi

# Kill any stray duplicate bot.js processes to prevent 409 Conflict
pkill -f "/root/vpn-shop/bot.js" 2>/dev/null || true
pkill -f "node bot.js" 2>/dev/null || true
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
const moment = require('moment-timezone');
const { exec } = require('child_process');

const app = express();
app.use(cors());
app.use(bodyParser.json());

const CONFIG_FILE = path.join(__dirname, 'config.json');
const CLAIM_FILE = path.join(__dirname, 'claimed_users.json');
const BLOCKED_FILE = path.join(__dirname, 'blocked_registry.json');
const RESELLER_FILE = path.join(__dirname, 'resellers.json');
const ALL_USERS_FILE = path.join(__dirname, 'all_users.json');
const OFFSET_FILE = path.join(__dirname, 'usage_offsets.json');

let config = {};
let bot = null;
let claimedUsers = [];
let blockedRegistry = {}; 
let userStates = {};
let resellers = [];
let resellerSessions = {}; 
let allUsers = []; 
let usageOffsets = {};
let isGuardianRunning = false;
let isStartingBot = false;
let guardianInterval = null;

const agent = new https.Agent({ rejectUnauthorized: false, family: 4 });
const axiosClient = axios.create({ httpsAgent: agent, timeout: 10000, headers: { 'Content-Type': 'application/json' } });

function loadConfig() {
    try { if(fs.existsSync(CONFIG_FILE)) config = JSON.parse(fs.readFileSync(CONFIG_FILE)); } catch (e) {}
    try { if(fs.existsSync(CLAIM_FILE)) claimedUsers = JSON.parse(fs.readFileSync(CLAIM_FILE)); } catch(e) {}
    try { if(fs.existsSync(BLOCKED_FILE)) blockedRegistry = JSON.parse(fs.readFileSync(BLOCKED_FILE)); } catch(e) {}
    try { if(fs.existsSync(RESELLER_FILE)) resellers = JSON.parse(fs.readFileSync(RESELLER_FILE)); } catch(e) {}
    try { if(fs.existsSync(ALL_USERS_FILE)) allUsers = JSON.parse(fs.readFileSync(ALL_USERS_FILE)); } catch(e) {}
    try { if(fs.existsSync(OFFSET_FILE)) usageOffsets = JSON.parse(fs.readFileSync(OFFSET_FILE)); } catch(e) {}
}
loadConfig();

function saveOffsets() {
    try { fs.writeFileSync(OFFSET_FILE, JSON.stringify(usageOffsets, null, 4)); } catch(e) {}
}

function saveResellers() {
    try { fs.writeFileSync(RESELLER_FILE, JSON.stringify(resellers, null, 4)); } catch(e) {}
}

function getServers() {
    if (!config.api_urls) return [];
    return config.api_urls.map(s => {
        if (typeof s === 'string') return { name: "Server", url: s };
        return s;
    });
}

function getDisplayData(keyId, rawUsage, rawLimit) {
    let offset = usageOffsets[keyId] || 0;
    if (rawUsage < offset) {
        offset = 0;
        usageOffsets[keyId] = 0;
        saveOffsets();
    }
    const displayUsed = Math.max(0, rawUsage - offset);
    let displayLimit = 0;
    if (rawLimit > 0) {
        displayLimit = Math.max(0, rawLimit - offset);
    }
    return { displayUsed, displayLimit, offset };
}

function getHiddifySubUrl(serverUrl, keyId) {
    const servers = getServers();
    const srvIdx = servers.findIndex(s => s.url === serverUrl);
    const host = (config.sub_domain && config.sub_domain.trim()) ? config.sub_domain.trim() : (process.env.SERVER_IP || '');
    if (srvIdx === -1 || !host) return '';
    const proto = host.startsWith('http') ? '' : 'http://';
    const portSuffix = (config.panel_port && parseInt(config.panel_port) !== 80 && !host.includes(':')) ? `:${config.panel_port}` : '';
    return `${proto}${host}${portSuffix}/sub/${srvIdx}/${keyId}`;
}

// --- HIDDIFY SUBSCRIPTION ENDPOINT ---
app.get('/sub/:srvIdx/:keyId', async (req, res) => {
    loadConfig();
    const srvIdx = parseInt(req.params.srvIdx);
    const keyId = String(req.params.keyId);
    const servers = getServers();
    const srv = servers[srvIdx];

    if (!srv) return res.status(404).send("Server not found");

    try {
        const [kRes, mRes] = await Promise.all([
            axiosClient.get(`${srv.url}/access-keys`),
            axiosClient.get(`${srv.url}/metrics/transfer`)
        ]);
        const key = kRes.data.accessKeys.find(k => String(k.id) === keyId);
        if (!key) return res.status(404).send("Key not found");

        const rawUsage = mRes.data.bytesTransferredByUserId[key.id] || 0;
        const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0;
        const { displayUsed, displayLimit } = getDisplayData(key.id, rawUsage, rawLimit);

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
        } catch(e) {}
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
});

// --- PANEL AUTHENTICATION (CROSS-BROWSER VPS SYNCED) ---
app.get('/api/auth-status', (req, res) => {
    loadConfig();
    const hasAccount = !!(config.panel_user && config.panel_pass);
    const hasLockedApi = !!config.locked_api_url;
    res.json({ hasAccount, hasLockedApi });
});

app.post('/api/verify-initial-api', async (req, res) => {
    loadConfig();
    const { apiUrl } = req.body;
    if (!apiUrl) return res.status(400).json({ error: "API URL is required" });

    if (config.locked_api_url && config.locked_api_url !== apiUrl.trim()) {
        return res.status(403).json({ error: "Access Denied! Only the first registered API Key is allowed." });
    }

    try {
        const cleanUrl = apiUrl.trim().replace(/\/$/, '') + '/server';
        await axiosClient.get(cleanUrl);
        if (!config.locked_api_url) {
            config.locked_api_url = apiUrl.trim();
            fs.writeFileSync(CONFIG_FILE, JSON.stringify(config, null, 4));
        }
        res.json({ success: true, hasAccount: !!(config.panel_user && config.panel_pass) });
    } catch (e) {
        res.status(400).json({ error: "Invalid Outline API URL or Server Unreachable" });
    }
});

app.post('/api/setup-credentials', (req, res) => {
    loadConfig();
    const { username, password } = req.body;
    if (!username || !password) return res.status(400).json({ error: "Username and Password required" });
    if (config.panel_user && config.panel_pass) {
        return res.status(403).json({ error: "Account already exists. Please login." });
    }
    config.panel_user = username.trim();
    config.panel_pass = password.trim();
    fs.writeFileSync(CONFIG_FILE, JSON.stringify(config, null, 4));
    res.json({ success: true });
});

app.post('/api/panel-login', (req, res) => {
    loadConfig();
    const { username, password } = req.body;
    if (!config.panel_user || !config.panel_pass) {
        return res.status(400).json({ error: "Account not set up yet" });
    }
    if (username.trim() === config.panel_user && password.trim() === config.panel_pass) {
        res.json({ success: true });
    } else {
        res.status(401).json({ error: "Invalid Username or Password!" });
    }
});

app.post('/api/change-credentials', (req, res) => {
    loadConfig();
    const { currentPassword, newUsername, newPassword } = req.body;
    if (!newUsername || !newPassword) return res.status(400).json({ error: "New username & password required" });
    if (config.panel_pass && currentPassword !== config.panel_pass) {
        return res.status(401).json({ error: "Current Password is incorrect!" });
    }
    config.panel_user = newUsername.trim();
    config.panel_pass = newPassword.trim();
    fs.writeFileSync(CONFIG_FILE, JSON.stringify(config, null, 4));
    res.json({ success: true });
});

// --- API ROUTES FOR SYNC & PROXY ---
app.post('/api/outline-proxy', async (req, res) => {
    const { serverUrl, endpoint, method = 'GET', data = null } = req.body;
    if (!serverUrl || !endpoint) return res.status(400).json({ error: "Missing serverUrl or endpoint" });
    try {
        const cleanUrl = serverUrl.replace(/\/$/, '') + '/' + endpoint.replace(/^\//, '');
        const response = await axiosClient({ method, url: cleanUrl, data });
        res.json(response.data);
    } catch (error) {
        res.status(500).json({ error: error.message || "Failed to connect to Outline Server" });
    }
});

app.get('/api/servers-status', async (req, res) => {
    loadConfig();
    const servers = getServers();
    const results = await Promise.all(servers.map(async (srv, idx) => {
        try {
            const [kRes, mRes] = await Promise.all([
                axiosClient.get(`${srv.url}/access-keys`),
                axiosClient.get(`${srv.url}/metrics/transfer`)
            ]);
            const keysWithSub = (kRes.data.accessKeys || []).map(k => ({
                ...k,
                _subUrl: getHiddifySubUrl(srv.url, k.id)
            }));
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

app.get('/api/offsets', (req, res) => {
    try { if(fs.existsSync(OFFSET_FILE)) usageOffsets = JSON.parse(fs.readFileSync(OFFSET_FILE)); } catch(e) {}
    res.json(usageOffsets);
});

app.post('/api/set-offset', (req, res) => {
    const { keyId, offset } = req.body;
    if (keyId) {
        usageOffsets[keyId] = parseInt(offset) || 0;
        saveOffsets();
        res.json({ success: true });
    } else {
        res.status(400).json({ error: "Missing keyId" });
    }
});

app.get('/api/config', (req, res) => {
    loadConfig();
    res.json({ ...config, resellers, server_ip: process.env.SERVER_IP || '' });
});

app.post('/api/update-config', (req, res) => {
    try {
        const { resellers: newResellers, ...newConfig } = req.body;
        config = { ...config, ...newConfig };
        fs.writeFileSync(CONFIG_FILE, JSON.stringify(config, null, 4));
        if(newResellers) { resellers = newResellers; saveResellers(); }
        res.json({ success: true, config: config });
        setTimeout(() => { loadConfig(); startBot(); }, 1000);
    } catch (error) { res.status(500).json({ success: false }); }
});

app.post('/api/change-port', (req, res) => {
    const newPort = req.body.port;
    if(!newPort || isNaN(newPort)) return res.status(400).json({error: "Invalid Port"});
    const nginxConfig = `server { listen ${newPort}; server_name _; root /var/www/html; index index.html; location /api/ { proxy_pass http://localhost:3000/api/; proxy_http_version 1.1; proxy_set_header Upgrade $http_upgrade; proxy_set_header Connection 'upgrade'; proxy_set_header Host $host; proxy_cache_bypass $http_upgrade; } location /sub/ { proxy_pass http://localhost:3000/sub/; proxy_http_version 1.1; proxy_set_header Host $host; } location / { try_files $uri $uri/ =404; } }`;
    try {
        fs.writeFileSync('/etc/nginx/sites-available/default', nginxConfig);
        config.panel_port = parseInt(newPort);
        fs.writeFileSync(CONFIG_FILE, JSON.stringify(config, null, 4));
        exec('systemctl reload nginx', (error) => {
            if (error) return res.status(500).json({error: "Failed to reload Nginx"});
            res.json({ success: true, message: `Port changed to ${newPort}` });
        });
    } catch (err) { res.status(500).json({ error: "Failed to write config" }); }
});
app.listen(3000, () => console.log('✅ Sync, Proxy & Hiddify Sub Server running on Port 3000'));

// --- BOT HELPER FUNCTIONS ---
function getServerKeyboard(callbackPrefix) {
    const servers = getServers();
    let keyboard = [];
    let row = [];
    servers.forEach((srv, index) => {
        let sName = srv.name || `Server ${index + 1}`;
        row.push({ text: `🖥️ ${sName}`, callback_data: `${callbackPrefix}_${index}` });
        if (row.length === 2) { keyboard.push(row); row = []; }
    });
    if (row.length > 0) keyboard.push(row);
    return keyboard;
}

async function findKeyByTelegramId(telegramId) {
    const servers = getServers();
    const idTag = `[ID:${telegramId}]`;
    let foundKeys = [];
    for (const srv of servers) {
        try {
            const serverUrl = srv.url;
            const [kRes, mRes] = await Promise.all([
                axiosClient.get(`${serverUrl}/access-keys`),
                axiosClient.get(`${serverUrl}/metrics/transfer`)
            ]);
            const matches = kRes.data.accessKeys.filter(k => k.name && k.name.includes(idTag));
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
            if(filter) keys = keys.filter(filter);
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
    const res = await axiosClient.post(`${targetServer.url}/access-keys`);
    await axiosClient.put(`${targetServer.url}/access-keys/${res.data.id}/name`, { name: name });
    await axiosClient.put(`${targetServer.url}/access-keys/${res.data.id}/data-limit`, { limit: { bytes: limitBytes } });
    usageOffsets[res.data.id] = 0;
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
            try {
                bot.removeAllListeners();
                await bot.stopPolling({ cancel: true });
            } catch (e) {}
            bot = null;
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
                interval: 300,
                autoStart: true,
                params: { timeout: 10 }
            },
            request: {
                family: 4,
                agentOptions: {
                    keepAlive: true,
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
        const TRIAL_DAYS = parseInt(config.trial_days) || 1;
        const TRIAL_GB = parseFloat(config.trial_gb) || 1;
        
        const BTN = {
            trial: (config.buttons && config.buttons.trial) ? config.buttons.trial : "🆓 Free Trial",
            buy: (config.buttons && config.buttons.buy) ? config.buttons.buy : "🛒 Buy Key",
            mykey: (config.buttons && config.buttons.mykey) ? config.buttons.mykey : "🔑 My Key",
            info: (config.buttons && config.buttons.info) ? config.buttons.info : "👤 Account Info",
            support: (config.buttons && config.buttons.support) ? config.buttons.support : "🆘 Support",
            reseller: (config.buttons && config.buttons.reseller) ? config.buttons.reseller : "🤝 Reseller Login",
            resell_buy: (config.buttons && config.buttons.resell_buy) ? config.buttons.resell_buy : "🛒 Buy Stock",
            resell_create: (config.buttons && config.buttons.resell_create) ? config.buttons.resell_create : "📦 Create User Key",
            resell_users: (config.buttons && config.buttons.resell_users) ? config.buttons.resell_users : "👥 My Users",
            resell_extend: (config.buttons && config.buttons.resell_extend) ? config.buttons.resell_extend : "⏳ Extend User",
            resell_logout: (config.buttons && config.buttons.resell_logout) ? config.buttons.resell_logout : "🔙 Logout Reseller"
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

        function formatDualKeyMessage(headerHtml, outlineUrl, subUrl) {
            let msg = `${headerHtml}\n\n`;
            msg += `🔵 <b>Outline App အတွက် Key:</b>\n<code>${outlineUrl}</code>`;
            if (subUrl) {
                msg += `\n\n🟣 <b>Hiddify App အတွက် Key (Data & Days ပြရန်):</b>\n<code>${subUrl}</code>`;
            }
            return msg;
        }
        
        function isAdmin(chatId) { return ADMIN_IDS.includes(String(chatId)); }
        function formatBytes(bytes) { if (!bytes || bytes === 0) return '0 B'; const i = Math.floor(Math.log(bytes) / Math.log(1024)); return (bytes / Math.pow(1024, i)).toFixed(2) + ' ' + ['B', 'KB', 'MB', 'GB', 'TB'][i]; }
        function getMyanmarDate(offsetDays = 0) { return moment().tz("Asia/Yangon").add(offsetDays, 'days').format('YYYY-MM-DD'); }
        function isExpired(dateString) { if (!/^\d{4}-\d{2}-\d{2}$/.test(dateString)) return false; const today = moment().tz("Asia/Yangon").startOf('day'); const expire = moment.tz(dateString, "YYYY-MM-DD", "Asia/Yangon").startOf('day'); return expire.isBefore(today); }
        function getDaysRemaining(dateString) { if (!/^\d{4}-\d{2}-\d{2}$/.test(dateString)) return "Unknown"; const today = moment().tz("Asia/Yangon").startOf('day'); const expire = moment.tz(dateString, "YYYY-MM-DD", "Asia/Yangon").startOf('day'); const diff = expire.diff(today, 'days'); return diff >= 0 ? `${diff} Days` : "Expired"; }
        function sanitizeText(text) { if (!text) return ''; return text.replace(/([_*\[\]()~`>#+\-=|{}.!])/g, '\\$1'); }
        function cleanDisplayName(rawName) {
            return rawName.split('|')[0].replace(/\[ID:\d+\]/g, '').replace(/\(R-[^)]+\)/g, '').trim();
        }

        function getMainMenu(userId) {
            let kb = []; let row1 = [];
            if (TRIAL_ENABLED) row1.push({ text: BTN.trial });
            row1.push({ text: BTN.buy }); kb.push(row1);
            kb.push([{ text: BTN.mykey }, { text: BTN.info }]); 
            kb.push([{ text: BTN.reseller }, { text: BTN.support }]);
            if (isAdmin(userId)) kb.unshift([{ text: "👮‍♂️ Admin Panel" }]);
            return kb;
        }

        function getResellerMenu(username, balance) {
            return [
                [{ text: `${BTN.resell_buy} (${balance} Ks)` }],
                [{ text: BTN.resell_create }, { text: BTN.resell_extend }],
                [{ text: BTN.resell_users }, { text: BTN.resell_logout }]
            ];
        }

        bot.onText(/\/start/, (msg) => { 
            const userId = msg.chat.id;
            if (!allUsers.includes(userId)) {
                allUsers.push(userId);
                try { fs.writeFileSync(ALL_USERS_FILE, JSON.stringify(allUsers)); } catch(e){}
            }
            delete userStates[userId];
            delete resellerSessions[userId];
            bot.sendMessage(userId, WELCOME_MSG, { reply_markup: { keyboard: getMainMenu(userId), resize_keyboard: true } }); 
        });

        bot.on('message', async (msg) => {
            const chatId = msg.chat.id;
            const text = msg.text;
            if (!text) return; 

            if (userStates[chatId]) {
                const state = userStates[chatId];
                
                // --- ADMIN ADD NEW RESELLER ---
                if (state.status === 'ADMIN_ADD_RESELLER_USER') {
                    if(!isAdmin(chatId)) return;
                    const newUsername = text.trim();
                    if (resellers.some(r => r.username.toLowerCase() === newUsername.toLowerCase())) {
                        return bot.sendMessage(chatId, "❌ ဒီ Username ရှိပြီးသားဖြစ်နေပါတယ်။ တခြား Username ရိုက်ထည့်ပါ:");
                    }
                    userStates[chatId] = { status: 'ADMIN_ADD_RESELLER_PASS', username: newUsername };
                    return bot.sendMessage(chatId, `🔑 **${newUsername}** အတွက် **Password** ရိုက်ထည့်ပါ:`, { parse_mode: 'Markdown' });
                }

                if (state.status === 'ADMIN_ADD_RESELLER_PASS') {
                    if(!isAdmin(chatId)) return;
                    userStates[chatId].password = text.trim();
                    userStates[chatId].status = 'ADMIN_ADD_RESELLER_BALANCE';
                    return bot.sendMessage(chatId, `💰 **${state.username}** အတွက် စတင်ထည့်ပေးမည့် **Balance / Price (Ks)** ကို ဂဏန်းသီးသန့် ရိုက်ထည့်ပါ:`, { parse_mode: 'Markdown' });
                }

                if (state.status === 'ADMIN_ADD_RESELLER_BALANCE') {
                    if(!isAdmin(chatId)) return;
                    const initBalance = parseInt(text.trim());
                    if (isNaN(initBalance)) return bot.sendMessage(chatId, "❌ ဂဏန်းသီးသန့်သာ ရိုက်ထည့်ပါ:");
                    const newReseller = { username: state.username, password: state.password, balance: initBalance };
                    resellers.push(newReseller);
                    saveResellers();
                    delete userStates[chatId];
                    return bot.sendMessage(chatId, `✅ **Reseller အသစ်ဖွင့်ခြင်း အောင်မြင်ပါသည်!**\n\n👤 **Username:** \`${newReseller.username}\`\n🔑 **Password:** \`${newReseller.password}\`\n💰 **Balance:** ${newReseller.balance} Ks`, {
                        parse_mode: 'Markdown',
                        reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                    });
                }

                // --- ADMIN EDIT RESELLER ---
                if (state.status === 'ADMIN_EDIT_RESELLER_USER') {
                    if(!isAdmin(chatId)) return;
                    const oldUsername = state.targetReseller;
                    const newUsername = text.trim();
                    const rIndex = resellers.findIndex(r => r.username === oldUsername);
                    if (rIndex === -1) {
                        delete userStates[chatId];
                        return bot.sendMessage(chatId, "❌ Reseller ရှာမတွေ့ပါ။", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    if (oldUsername !== newUsername && resellers.some(r => r.username.toLowerCase() === newUsername.toLowerCase())) {
                        return bot.sendMessage(chatId, "❌ ဒီ Username ရှိပြီးသားဖြစ်နေပါတယ်။ တခြား Username ရိုက်ထည့်ပါ:");
                    }
                    resellers[rIndex].username = newUsername;
                    saveResellers();
                    try {
                        const keys = await getAllKeysFromAllServers(k => k.name && k.name.includes(`(R-${oldUsername})`));
                        for (const k of keys) {
                            const updatedKeyName = k.name.replace(`(R-${oldUsername})`, `(R-${newUsername})`);
                            await axiosClient.put(`${k._serverUrl}/access-keys/${k.id}/name`, { name: updatedKeyName });
                        }
                    } catch(e) {}
                    delete userStates[chatId];
                    return bot.sendMessage(chatId, `✅ **Username ပြောင်းလဲခြင်း အောင်မြင်ပါသည်!**\n\n👤 Old: \`${oldUsername}\`\n👤 New: \`${newUsername}\``, {
                        parse_mode: 'Markdown',
                        reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                    });
                }

                if (state.status === 'ADMIN_EDIT_RESELLER_PASS') {
                    if(!isAdmin(chatId)) return;
                    const targetReseller = state.targetReseller;
                    const newPass = text.trim();
                    const rIndex = resellers.findIndex(r => r.username === targetReseller);
                    if (rIndex !== -1) {
                        resellers[rIndex].password = newPass;
                        saveResellers();
                        bot.sendMessage(chatId, `✅ **Password ပြောင်းလဲခြင်း အောင်မြင်ပါသည်!**\n\n👤 Reseller: \`${targetReseller}\`\n🔑 New Password: \`${newPass}\``, {
                            parse_mode: 'Markdown',
                            reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                        });
                    } else {
                        bot.sendMessage(chatId, "❌ Reseller ရှာမတွေ့ပါ။", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    delete userStates[chatId];
                    return;
                }

                if (state.status === 'ADMIN_EDIT_RESELLER_BAL') {
                    if(!isAdmin(chatId)) return;
                    const targetReseller = state.targetReseller;
                    const newBal = parseInt(text.trim());
                    if (isNaN(newBal)) return bot.sendMessage(chatId, "❌ ဂဏန်းသီးသန့်သာ ရိုက်ထည့်ပါ:");
                    const rIndex = resellers.findIndex(r => r.username === targetReseller);
                    if (rIndex !== -1) {
                        resellers[rIndex].balance = newBal;
                        saveResellers();
                        bot.sendMessage(chatId, `✅ **Balance ပြင်ဆင်ခြင်း အောင်မြင်ပါသည်!**\n\n👤 Reseller: \`${targetReseller}\`\n💰 Current Balance: ${newBal} Ks`, {
                            parse_mode: 'Markdown',
                            reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                        });
                    } else {
                        bot.sendMessage(chatId, "❌ Reseller ရှာမတွေ့ပါ။", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    delete userStates[chatId];
                    return;
                }

                if (state.status === 'ADMIN_BROADCAST_MSG') {
                    if(!isAdmin(chatId)) return;
                    const msgText = text;
                    bot.sendMessage(chatId, `🚀 **Broadcasting to ${allUsers.length} users...**`, { parse_mode: 'Markdown' });
                    let successCount = 0; let failCount = 0;
                    for (const uid of allUsers) {
                        try {
                            await bot.sendMessage(uid, `📢 **ANNOUNCEMENT**\n\n${msgText}`, { parse_mode: 'Markdown' });
                            successCount++;
                        } catch (e) { failCount++; }
                        await new Promise(r => setTimeout(r, 50)); 
                    }
                    bot.sendMessage(chatId, `✅ **Broadcast Completed**\n\n✅ Success: ${successCount}\n❌ Failed/Blocked: ${failCount}`, { 
                        reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } 
                    });
                    delete userStates[chatId];
                    return;
                }

                if (state.status === 'RESELLER_LOGIN_USER') {
                    userStates[chatId].username = text.trim();
                    userStates[chatId].status = 'RESELLER_LOGIN_PASS';
                    return bot.sendMessage(chatId, "🔑 Enter **Password**:", { parse_mode: 'Markdown' });
                }
                if (state.status === 'RESELLER_LOGIN_PASS') {
                    const username = userStates[chatId].username;
                    const password = text.trim();
                    const reseller = resellers.find(r => r.username === username && r.password === password);
                    if(reseller) {
                        resellerSessions[chatId] = reseller.username;
                        delete userStates[chatId];
                        bot.sendMessage(chatId, `✅ **Login Success!**\n👤 Owner: ${reseller.username}\n💰 Balance: ${reseller.balance} Ks`, { parse_mode: 'Markdown', reply_markup: { keyboard: getResellerMenu(reseller.username, reseller.balance), resize_keyboard: true } });
                    } else {
                        delete userStates[chatId];
                        bot.sendMessage(chatId, "❌ **Login Failed!**", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    return;
                }
                
                // --- RESELLER CREATE KEY (OUTPUTS BOTH OUTLINE & HIDDIFY KEYS) ---
                if (state.status === 'RESELLER_ENTER_NAME') {
                     const { plan, reseller: rUsername, serverIndex } = userStates[chatId];
                     const customerName = text.trim().replace(/\|/g, '');
                     
                     bot.sendMessage(chatId, "⏳ Generating Keys...");
                     try {
                        const rIndex = resellers.findIndex(r => r.username === rUsername);
                        if(rIndex === -1 || resellers[rIndex].balance < plan.price) {
                             bot.sendMessage(chatId, "❌ Insufficient Balance or Error.", { reply_markup: { keyboard: getResellerMenu(rUsername, resellers[rIndex] ? resellers[rIndex].balance : 0), resize_keyboard: true } });
                        } else {
                            resellers[rIndex].balance -= parseInt(plan.price);
                            saveResellers();
                            const expireDate = getMyanmarDate(plan.days);
                            const limitBytes = Math.floor(plan.gb * 1024 * 1024 * 1024);
                            const finalName = `${customerName} (R-${rUsername}) | ${expireDate}`;
                            const data = await createKeyOnServer(serverIndex, finalName, limitBytes);
                            
                            let outlineUrl = `${formatAccessUrl(data.accessUrl)}#${encodeURIComponent(customerName)}`;
                            let subUrl = getHiddifySubUrl(data._serverUrl, data.id);

                            const header = `✅ <b>Key Created!</b>\n\n👤 Customer: ${customerName}\n🖥️ Server: ${data._serverName}\n📅 Expire: ${expireDate}\n💰 Cost: ${plan.price} Ks\n💰 Remaining: ${resellers[rIndex].balance} Ks`;
                            bot.sendMessage(chatId, formatDualKeyMessage(header, outlineUrl, subUrl), { 
                                parse_mode: 'HTML',
                                reply_markup: { keyboard: getResellerMenu(rUsername, resellers[rIndex].balance), resize_keyboard: true }
                            });
                        }
                     } catch(e) { 
                         bot.sendMessage(chatId, "❌ Error connecting to servers.", { reply_markup: { keyboard: getResellerMenu(rUsername, resellers.find(r=>r.username===rUsername).balance), resize_keyboard: true } }); 
                     }
                     delete userStates[chatId];
                     return;
                }

                if (state.status === 'ADMIN_TOPUP_AMOUNT') {
                    if(!isAdmin(chatId)) return;
                    const amount = parseInt(text.trim());
                    if(isNaN(amount)) return bot.sendMessage(chatId, "❌ Invalid Amount. Enter number only.");
                    const targetReseller = state.targetReseller;
                    const rIndex = resellers.findIndex(r => r.username === targetReseller);
                    if(rIndex !== -1) {
                        resellers[rIndex].balance = parseInt(resellers[rIndex].balance) + amount;
                        saveResellers();
                        bot.sendMessage(chatId, `✅ **Topup Success!**\n👤 Reseller: ${targetReseller}\n💰 Added: ${amount} Ks\n💰 New Balance: ${resellers[rIndex].balance} Ks`, { 
                            parse_mode: 'Markdown',
                            reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true }
                        });
                    } else {
                        bot.sendMessage(chatId, "❌ Reseller not found.", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                    }
                    delete userStates[chatId];
                    return;
                }
                return; 
            }

            if (resellerSessions[chatId]) {
                const rUser = resellerSessions[chatId];
                const reseller = resellers.find(r => r.username === rUser);
                
                if (text === BTN.resell_logout) {
                    delete resellerSessions[chatId];
                    return bot.sendMessage(chatId, "👋 Logged out.", { reply_markup: { keyboard: getMainMenu(chatId), resize_keyboard: true } });
                }
                if (text.startsWith(BTN.resell_buy.split('(')[0].trim())) {
                     return bot.sendMessage(chatId, `💰 **Your Balance:** ${reseller.balance} Ks\n\nTo topup, contact Admin.`, { parse_mode: 'Markdown' });
                }
                if (text === BTN.resell_create) {
                    const plansToUse = (config.reseller_plans && config.reseller_plans.length > 0) ? config.reseller_plans : config.plans;
                    if(!plansToUse || plansToUse.length === 0) return bot.sendMessage(chatId, "❌ No reseller plans available.");
                    const keyboard = plansToUse.map((p, i) => [{ text: `${p.days} Days - ${p.gb}GB - ${p.price}Ks`, callback_data: `resell_buy_${i}` }]); 
                    return bot.sendMessage(chatId, "📅 **Choose Reseller Plan:**", { parse_mode: 'Markdown', reply_markup: { inline_keyboard: keyboard } });
                }
                if (text === BTN.resell_extend) {
                    bot.sendMessage(chatId, "🔎 Loading your users for extension...");
                    try {
                        const myKeys = await getAllKeysFromAllServers(k => k.name.includes(`(R-${rUser})`));
                        if(myKeys.length === 0) return bot.sendMessage(chatId, "❌ You have no users.");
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
                            await bot.sendMessage(chatId, `⚙️ **Select User to Extend (Set ${Math.floor(i / chunkSize) + 1})**`, { parse_mode: 'Markdown', reply_markup: { inline_keyboard: chunk } });
                        }
                    } catch(e) { bot.sendMessage(chatId, "⚠️ Server Error"); }
                    return;
                }
                if (text === BTN.resell_users) {
                    bot.sendMessage(chatId, "🔎 Checking your users...");
                    try {
                        const myKeys = await getAllKeysFromAllServers(k => k.name.includes(`(R-${rUser})`));
                        if(myKeys.length === 0) return bot.sendMessage(chatId, "❌ You haven't created any keys yet.");
                        const chunkSize = 5;
                        for (let i = 0; i < myKeys.length; i += chunkSize) {
                            const chunk = myKeys.slice(i, i + chunkSize);
                            let txt = `👥 <b>User List (Part ${Math.floor(i / chunkSize) + 1})</b>\n\n`;
                            chunk.forEach(k => {
                                let cleanName = k.name.split('|')[0].replace(`(R-${rUser})`, '').trim();
                                let expireDate = k.name.includes('|') ? k.name.split('|').pop().trim() : "Unknown";
                                let outlineUrl = `${formatAccessUrl(k.accessUrl)}#${encodeURIComponent(cleanName)}`;
                                let subUrl = getHiddifySubUrl(k._serverUrl, k.id);
                                txt += `👤 <b>${cleanName}</b> (${k._serverName || 'Server'}) | 📅 ${expireDate}\n🔵 Outline: <code>${outlineUrl}</code>\n${subUrl ? `🟣 Hiddify: <code>${subUrl}</code>\n` : ''}\n`;
                            });
                            await bot.sendMessage(chatId, txt, { parse_mode: 'HTML', disable_web_page_preview: true });
                        }
                    } catch(e) { bot.sendMessage(chatId, "⚠️ Error fetching users."); }
                    return;
                }
                return;
            }

            if (text === BTN.reseller) {
                userStates[chatId] = { status: 'RESELLER_LOGIN_USER' };
                return bot.sendMessage(chatId, "🔐 **Reseller Login**\n\nPlease enter your **Username**:", { parse_mode: 'Markdown', reply_markup: { remove_keyboard: true } });
            }

            if (text === BTN.trial) {
                if (!TRIAL_ENABLED) return bot.sendMessage(chatId, "⚠️ Free Trial is currently disabled.");
                if (claimedUsers.includes(chatId)) return bot.sendMessage(chatId, "⚠️ You have already claimed a trial key.");
                const srvKb = getServerKeyboard('trial_srv');
                if (srvKb.length === 0) return bot.sendMessage(chatId, "❌ No servers configured.");
                bot.sendMessage(chatId, "🖥️ **Select Server for Trial:**", {
                    parse_mode: 'Markdown',
                    reply_markup: { inline_keyboard: srvKb }
                });
                return;
            }

            if (text === BTN.buy) {
                if(!config.plans || config.plans.length === 0) return bot.sendMessage(chatId, "❌ No plans available.");
                const keyboard = config.plans.map((p, i) => [{ text: `${p.days} Days - ${p.gb}GB - ${p.price}Ks`, callback_data: `buy_${i}` }]); 
                bot.sendMessage(chatId, "📅 **Choose Plan:**", { parse_mode: 'Markdown', reply_markup: { inline_keyboard: keyboard } });
                return;
            }

            // --- MY KEY BUTTON (OUTPUTS BOTH OUTLINE & HIDDIFY KEYS) ---
            if (text === BTN.mykey) {
                bot.sendMessage(chatId, "🔎 Searching your keys by Telegram ID..."); 
                try { 
                    const results = await findKeyByTelegramId(chatId);
                    if (!results || results.length === 0) return bot.sendMessage(chatId, "❌ **Key Not Found!** (သင်၏ Telegram ID ဖြင့် ဝယ်ယူထားသော Key မတွေ့ပါ)"); 
                    
                    for (const res of results) {
                        const { key, serverUrl, serverName } = res;
                        let cleanName = cleanDisplayName(key.name);
                        let outlineUrl = `${formatAccessUrl(key.accessUrl)}#${encodeURIComponent(cleanName)}`;
                        let subUrl = getHiddifySubUrl(serverUrl, key.id);

                        const header = `🔑 <b>My Key (${serverName})</b>\n👤 Name: ${cleanName}`;
                        await bot.sendMessage(chatId, formatDualKeyMessage(header, outlineUrl, subUrl), { parse_mode: 'HTML' }); 
                    }
                } catch (e) { bot.sendMessage(chatId, "⚠️ Server Error"); }
                return;
            }

            // --- ACCOUNT INFO / PACKAGE CHECK BUTTON ---
            if (text === BTN.info) {
                bot.sendMessage(chatId, "🔎 Checking Package Status..."); 
                try { 
                    const results = await findKeyByTelegramId(chatId);
                    if (!results || results.length === 0) return bot.sendMessage(chatId, "❌ **Account Not Found** (သင်၏ Telegram ID ဖြင့် Package မတွေ့ပါ)"); 
                    
                    for (const res of results) {
                        const { key, metrics, serverName } = res;
                        const rawUsage = metrics.bytesTransferredByUserId[key.id] || 0; 
                        const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0; 
                        
                        const { displayUsed, displayLimit } = getDisplayData(key.id, rawUsage, rawLimit);
                        const remaining = displayLimit > 0 ? displayLimit - displayUsed : 0; 
                        
                        let cleanName = cleanDisplayName(key.name); 
                        let expireDate = "Unknown"; 
                        if (key.name.includes('|')) { const parts = key.name.split('|'); expireDate = parts[parts.length-1].trim(); } 
                        
                        let statusIcon = "🟢"; let statusText = "Active"; 
                        if (rawLimit === 0 || cleanName.startsWith("🔴")) { statusIcon = "🔴"; statusText = "Blocked/Switch OFF"; } 
                        else if (isExpired(expireDate)) { statusIcon = "🔴"; statusText = "Expired"; }
                        else if (displayLimit > 0 && remaining <= 0) { statusIcon = "🔴"; statusText = "Data Depleted"; }
                        
                        let percent = displayLimit > 0 ? Math.min((displayUsed / displayLimit) * 100, 100) : 0; 
                        const barLength = 10; const fill = Math.round((percent / 100) * barLength); 
                        const bar = "█".repeat(fill) + "░".repeat(barLength - fill); 
                        
                        const msgTxt = `👤 **Name:** ${sanitizeText(cleanName)}\n🆔 **TG ID:** \`${chatId}\`\n🖥️ **Server:** ${serverName}\n📡 **Status:** ${statusIcon} ${statusText}\n⏳ **Day:** ${getDaysRemaining(expireDate)}\n⬇️ **Used:** ${formatBytes(displayUsed)}\n🎁 **Free:** ${formatBytes(remaining > 0 ? remaining : 0)}\n📅 **Exp:** ${expireDate}\n\n[${bar}] ${percent.toFixed(1)}%`; 
                        await bot.sendMessage(chatId, msgTxt, { parse_mode: 'Markdown' }); 
                    }
                } catch (e) { bot.sendMessage(chatId, "⚠️ Server Error"); }
                return;
            }

            if (text === BTN.support) {
                const adminUsers = config.admin_username ? config.admin_username.split(',') : []; 
                const keyboard = []; 
                adminUsers.forEach(u => { let cleanUser = u.trim().replace('@', ''); if (cleanUser) keyboard.push([{ text: `💬 Chat with ${cleanUser}`, url: `https://t.me/${cleanUser}` }]); }); 
                if (keyboard.length > 0) bot.sendMessage(chatId, "🆘 **Select an Admin:**", { parse_mode: 'Markdown', reply_markup: { inline_keyboard: keyboard } }); 
                else bot.sendMessage(chatId, "⚠️ Contact not configured.");
                return;
            }

            // --- ADMIN PANEL ---
            if (text === "👮‍♂️ Admin Panel" && isAdmin(chatId)) {
                const servers = getServers();
                let keyboard = [
                    [{ text: "📢 Broadcast Message", callback_data: "admin_broadcast" }], 
                    [{ text: "📊 DATABASE (Total Stats)", callback_data: "admin_db" }],
                    [{ text: "📂 ALL SERVERS (Show Keys)", callback_data: "admin_all" }],
                    [{ text: "➕ Add New Reseller", callback_data: "admin_add_reseller" }],
                    [{ text: "👥 Reseller Users", callback_data: "admin_resellers" }, { text: "💰 Reseller Topup", callback_data: "admin_topup" }]
                ];
                servers.forEach((s, idx) => {
                    let sName = s.name || `Server ${idx + 1}`;
                    keyboard.push([{ text: `🖥️ ${sName}`, callback_data: `admin_srv_${idx}` }]);
                });
                bot.sendMessage(chatId, "🎛 **Admin Control Panel**\n\nSelect an option to manage:", { parse_mode: 'Markdown', reply_markup: { inline_keyboard: keyboard } });
                return;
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

            try {
                // --- TRIAL KEY CREATION (OUTPUTS BOTH OUTLINE & HIDDIFY KEYS) ---
                if (data.startsWith('trial_srv_')) {
                    if (!TRIAL_ENABLED) { ack({ text: "Trial Disabled.", show_alert: true }); return; }
                    if (claimedUsers.includes(chatId)) { ack({ text: "Already claimed.", show_alert: true }); return; }
                    ack();
                    
                    const serverIndex = parseInt(data.split('_')[2]);
                    bot.sendMessage(chatId, "⏳ Creating Test Key...");
                    try {
                        const expireDate = getMyanmarDate(TRIAL_DAYS);
                        const username = q.from.username ? `@${q.from.username}` : '';
                        const name = `TEST_${userFullName.replace(/\|/g, '').trim()} ${username} [ID:${chatId}] | ${expireDate}`; 
                        const limitBytes = Math.floor(TRIAL_GB * 1024 * 1024 * 1024);
                        
                        const createdData = await createKeyOnServer(serverIndex, name, limitBytes);
                        claimedUsers.push(chatId); fs.writeFileSync(CLAIM_FILE, JSON.stringify(claimedUsers));
                        
                        let outlineUrl = `${formatAccessUrl(createdData.accessUrl)}#${encodeURIComponent(cleanDisplayName(name))}`;
                        let subUrl = getHiddifySubUrl(createdData._serverUrl, createdData.id);
                        
                        bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                        const header = `🎉 <b>Free Trial Created!</b>\n\n👤 Name: ${userFullName}\n🖥️ Server: ${createdData._serverName}\n📅 Duration: ${TRIAL_DAYS} Days\n📦 Data: ${TRIAL_GB} GB\n📅 Expire: ${expireDate}`;
                        bot.sendMessage(chatId, formatDualKeyMessage(header, outlineUrl, subUrl), { parse_mode: 'HTML' }); 
                    } catch (e) { bot.sendMessage(chatId, "❌ Error creating test key."); }
                    return;
                }

                if (data.startsWith('resell_buy_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired. Login again.", show_alert: true }); return; }
                    const planIdx = parseInt(data.split('_')[2]);
                    const plansToUse = (config.reseller_plans && config.reseller_plans.length > 0) ? config.reseller_plans : config.plans;
                    const p = plansToUse[planIdx];
                    const reseller = resellers.find(r => r.username === rUser);
                    if(!p || !reseller || parseInt(reseller.balance) < parseInt(p.price)) {
                        ack({ text: `⚠️ Insufficient Balance!\nNeed: ${p ? p.price : 0} Ks`, show_alert: true });
                        return;
                    }
                    ack();
                    userStates[chatId] = { status: 'RESELLER_SELECT_SERVER', plan: p, reseller: rUser };
                    bot.sendMessage(chatId, "🖥️ **Select Server:**", {
                        parse_mode: 'Markdown',
                        reply_markup: { inline_keyboard: getServerKeyboard('rsrv') }
                    });
                    return;
                }

                if (data.startsWith('rsrv_')) {
                    ack();
                    const rUser = resellerSessions[chatId];
                    if (!rUser) return bot.sendMessage(chatId, "❌ Session Expired.");
                    const serverIndex = parseInt(data.split('_')[1]);
                    if (!userStates[chatId] || userStates[chatId].status !== 'RESELLER_SELECT_SERVER') {
                         return bot.sendMessage(chatId, "❌ Flow Error. Please start over.");
                    }
                    userStates[chatId].serverIndex = serverIndex;
                    userStates[chatId].status = 'RESELLER_ENTER_NAME';
                    const p = userStates[chatId].plan;
                    bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                    bot.sendMessage(chatId, `👤 **Enter Customer Name:**\n(Plan: ${p.days} Days / ${p.gb} GB)`, { parse_mode: 'Markdown', reply_markup: { force_reply: true } });
                    return;
                }

                if (data.startsWith('buy_') && !data.startsWith('buy_srv_')) { 
                    ack();
                    const planIdx = parseInt(data.split('_')[1]);
                    const srvKb = getServerKeyboard(`buy_srv_${planIdx}`);
                    if (srvKb.length === 0) {
                        return bot.sendMessage(chatId, "❌ No servers configured yet.");
                    }
                    bot.sendMessage(chatId, "🖥️ **Select Server:**", {
                        parse_mode: 'Markdown',
                        reply_markup: { inline_keyboard: srvKb }
                    });
                    return;
                } 

                if (data.startsWith('buy_srv_')) {
                    ack();
                    const parts = data.split('_');
                    const planIdx = parseInt(parts[2]);
                    const serverIdx = parseInt(parts[3]);
                    const p = config.plans ? config.plans[planIdx] : null;
                    const servers = getServers();
                    if (!p || !servers[serverIdx]) {
                        return bot.sendMessage(chatId, "❌ Plan or Server not found.");
                    }
                    const sName = servers[serverIdx].name || "Server";

                    let payTxt = ""; 
                    if(config.payments) config.payments.forEach(pay => payTxt += `▪️ ${pay.name}: \`${pay.num}\` (${pay.owner})\n`); 
                    
                    userStates[chatId] = { 
                        status: 'WAITING_SLIP', 
                        plan: p, 
                        name: userFullName, 
                        type: 'NEW', 
                        username: q.from.username,
                        targetServerIndex: serverIdx,
                        targetServerName: sName
                    }; 
                    bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                    bot.sendMessage(chatId, `✅ **Plan:** ${p.days} Days (${p.gb}GB)\n🖥️ **Server:** ${sName}\n💰 **Price:** ${p.price} Ks\n\n💸 **Payments:**\n${payTxt}\n⚠️ ငွေလွှဲပြီးပါက ပြေစာ (Screenshot) ပို့ပေးပါ။`, {parse_mode: 'Markdown'}); 
                    return;
                }

                // --- ADMIN CALLBACKS ---
                if (isAdmin(chatId)) {
                    if (data === 'admin_add_reseller') {
                        ack();
                        userStates[chatId] = { status: 'ADMIN_ADD_RESELLER_USER' };
                        bot.sendMessage(chatId, "➕ **Create New Reseller**\n\nReseller အသစ်အတွက် **Username** ရိုက်ထည့်ပါ:", { parse_mode: 'Markdown', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data === 'admin_broadcast') {
                        ack();
                        userStates[chatId] = { status: 'ADMIN_BROADCAST_MSG' };
                        bot.sendMessage(chatId, `📢 **Broadcast Message**\n\nTotal Users: ${allUsers.length}\n\nPlease enter the message you want to send to ALL users:`, { parse_mode: 'Markdown', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data === 'admin_topup') {
                         ack();
                         if (!resellers || resellers.length === 0) return bot.sendMessage(chatId, "❌ No resellers found.");
                         let keyboard = [];
                         resellers.forEach(r => {
                            keyboard.push([{ text: `💰 ${r.username} (Bal: ${r.balance})`, callback_data: `rtop_${r.username}` }]);
                         });
                         bot.sendMessage(chatId, "💰 **Select Reseller to Topup:**", { parse_mode: 'Markdown', reply_markup: { inline_keyboard: keyboard } });
                         return;
                    }

                    if (data.startsWith('rtop_')) {
                        ack();
                        const targetReseller = data.split('_')[1];
                        userStates[chatId] = { status: 'ADMIN_TOPUP_AMOUNT', targetReseller: targetReseller };
                        bot.sendMessage(chatId, `💰 **Enter Topup Amount for ${targetReseller}:**\n(Enter negative amount to deduct, e.g., -1000)`, { parse_mode: 'Markdown', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data === 'admin_resellers') {
                        ack();
                        if (!resellers || resellers.length === 0) return bot.sendMessage(chatId, "❌ No resellers registered.");
                        let keyboard = [];
                        resellers.forEach(r => {
                            keyboard.push([{ text: `👤 ${r.username} (${r.balance} Ks)`, callback_data: `admin_rmenu_${r.username}` }]);
                        });
                        bot.sendMessage(chatId, "👥 **Select a Reseller to Manage:**", { parse_mode: 'Markdown', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }

                    if (data.startsWith('admin_rmenu_')) {
                        ack();
                        const targetReseller = data.replace('admin_rmenu_', '');
                        const reseller = resellers.find(r => r.username === targetReseller);
                        if (!reseller) return bot.sendMessage(chatId, "❌ Reseller မတွေ့ပါ။");

                        const msg = `👤 **Reseller Details & Management**\n--------------------------------\n🆔 **Username:** \`${reseller.username}\`\n🔑 **Password:** \`${reseller.password}\`\n💰 **Balance:** ${reseller.balance} Ks\n\nပြုလုပ်လိုသည့် လုပ်ဆောင်ချက်ကို ရွေးချယ်ပါ-`;
                        const kb = [
                            [{ text: "✏️ Edit Username", callback_data: `red_user_${reseller.username}` }, { text: "🔑 Edit Password", callback_data: `red_pass_${reseller.username}` }],
                            [{ text: "💰 Set / Edit Balance", callback_data: `red_bal_${reseller.username}` }, { text: "👥 View Created Keys", callback_data: `admin_rlist_${reseller.username}` }],
                            [{ text: "🗑️ Delete Reseller", callback_data: `red_del_confirm_${reseller.username}` }],
                            [{ text: "🔙 Back to Resellers", callback_data: "admin_resellers" }]
                        ];
                        bot.sendMessage(chatId, msg, { parse_mode: 'Markdown', reply_markup: { inline_keyboard: kb } });
                        return;
                    }

                    if (data.startsWith('red_user_')) {
                        ack();
                        const targetReseller = data.replace('red_user_', '');
                        userStates[chatId] = { status: 'ADMIN_EDIT_RESELLER_USER', targetReseller };
                        bot.sendMessage(chatId, `✏️ **Edit Username (${targetReseller})**\n\nပြောင်းလဲလိုသည့် **Username အသစ်** ကို ရိုက်ထည့်ပါ:`, { parse_mode: 'Markdown', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data.startsWith('red_pass_')) {
                        ack();
                        const targetReseller = data.replace('red_pass_', '');
                        userStates[chatId] = { status: 'ADMIN_EDIT_RESELLER_PASS', targetReseller };
                        bot.sendMessage(chatId, `🔑 **Edit Password (${targetReseller})**\n\nပြောင်းလဲလိုသည့် **Password အသစ်** ကို ရိုက်ထည့်ပါ:`, { parse_mode: 'Markdown', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data.startsWith('red_bal_')) {
                        ack();
                        const targetReseller = data.replace('red_bal_', '');
                        userStates[chatId] = { status: 'ADMIN_EDIT_RESELLER_BAL', targetReseller };
                        bot.sendMessage(chatId, `💰 **Set Balance (${targetReseller})**\n\nထားရှိလိုသည့် **Balance (Ks)** ပမာဏအသစ်ကို ဂဏန်းသီးသန့် ရိုက်ထည့်ပါ:`, { parse_mode: 'Markdown', reply_markup: { force_reply: true } });
                        return;
                    }

                    if (data.startsWith('red_del_confirm_')) {
                        ack();
                        const targetReseller = data.replace('red_del_confirm_', '');
                        bot.sendMessage(chatId, `⚠️ **သတိပေးချက်!**\n\nReseller **\`${targetReseller}\`** ကို အပြီးတိုင် ဖျက်ပစ်ရန် သေချာပါသလား?`, {
                            parse_mode: 'Markdown',
                            reply_markup: { inline_keyboard: [[{ text: "✅ Yes, Delete", callback_data: `red_del_exec_${targetReseller}` }, { text: "❌ Cancel", callback_data: `admin_rmenu_${targetReseller}` }]] }
                        });
                        return;
                    }

                    if (data.startsWith('red_del_exec_')) {
                        ack();
                        const targetReseller = data.replace('red_del_exec_', '');
                        const rIndex = resellers.findIndex(r => r.username === targetReseller);
                        if (rIndex !== -1) {
                            resellers.splice(rIndex, 1);
                            saveResellers();
                            bot.deleteMessage(chatId, q.message.message_id).catch(()=>{});
                            bot.sendMessage(chatId, `🗑️ Reseller **\`${targetReseller}\`** ကို အောင်မြင်စွာ ဖျက်ပြီးပါပြီ။`, { parse_mode: 'Markdown' });
                        } else {
                            bot.sendMessage(chatId, "❌ Reseller ရှာမတွေ့ပါ။");
                        }
                        return;
                    }

                    if (data.startsWith('admin_rlist_')) {
                        ack();
                        const targetReseller = data.replace('admin_rlist_', '');
                        bot.sendMessage(chatId, `🔎 Finding users for **${targetReseller}**...`, { parse_mode: 'Markdown' });
                        try {
                            const keys = await getAllKeysFromAllServers(k => k.name.includes(`(R-${targetReseller})`));
                            keys.sort((a,b) => parseInt(a.id) - parseInt(b.id)); 
                            if (keys.length === 0) return bot.sendMessage(chatId, "❌ No users found for this reseller.");
                            const chunkSize = 10;
                            const servers = getServers();
                            for (let i = 0; i < keys.length; i += chunkSize) {
                                const chunk = keys.slice(i, i + chunkSize);
                                let txt = `👤 **${targetReseller}'s Users (Part ${Math.floor(i / chunkSize) + 1})**\n\n`;
                                let kb = [];
                                chunk.forEach(k => {
                                    let name = k.name || "No Name";
                                    let sName = k._serverName || "Srv";
                                    txt += `🆔 ${k.id} (${sName}) : ${sanitizeText(name)}\n`;
                                    let btnName = `[${sName}] ${name}`;
                                    if(btnName.length > 25) btnName = btnName.substring(0,25)+"..";
                                    const srvIdx = servers.findIndex(s => s.url === k._serverUrl);
                                    if(srvIdx !== -1) kb.push([{ text: btnName, callback_data: `chk_${srvIdx}_${k.id}` }]);
                                });
                                await bot.sendMessage(chatId, txt, { parse_mode: 'Markdown', reply_markup: { inline_keyboard: kb } });
                            }
                        } catch(e) { bot.sendMessage(chatId, "Error fetching reseller keys."); }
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
                                } catch(e) { return { keys: 0, metrics: {} }; }
                            });
                            const results = await Promise.all(promises);
                            results.forEach(res => {
                                totalKeys += res.keys;
                                Object.values(res.metrics).forEach(bytes => totalBytes += bytes);
                            });
                            bot.sendMessage(chatId, `📊 **DATABASE STATISTICS**\n\n💾 **Total Servers:** ${servers.length}\n🔑 **Total Keys:** ${totalKeys}\n📡 **Total Traffic:** ${formatBytes(totalBytes)}\n👥 **Total Bot Users:** ${allUsers.length}`, { parse_mode: 'Markdown' });
                        } catch(e) { bot.sendMessage(chatId, "❌ Error fetching stats."); }
                        return;
                    }

                    if (data === 'admin_all') {
                        ack();
                        bot.sendMessage(chatId, "⌛ Loading ALL Users..."); 
                        try { 
                            const keys = await getAllKeysFromAllServers();
                            keys.sort((a,b) => parseInt(a.id) - parseInt(b.id)); 
                            const chunkSize = 10;
                            const servers = getServers();
                            for (let i = 0; i < keys.length; i += chunkSize) {
                                const chunk = keys.slice(i, i + chunkSize);
                                let txt = `👥 **ALL USERS (Part ${Math.floor(i / chunkSize) + 1})**\n\n`; 
                                let kb = []; 
                                chunk.forEach(k => { 
                                    let name = k.name || "No Name"; 
                                    txt += `🆔 ${k.id} : ${sanitizeText(name)}\n`; 
                                    let btnName = `[${k._serverName}] ${name}`; 
                                    if(btnName.length > 25) btnName = btnName.substring(0,25)+".."; 
                                    const srvIdx = servers.findIndex(s => s.url === k._serverUrl);
                                    if(srvIdx !== -1) kb.push([{ text: btnName, callback_data: `chk_${srvIdx}_${k.id}` }]);
                                }); 
                                await bot.sendMessage(chatId, txt, { parse_mode: 'Markdown', reply_markup: { inline_keyboard: kb } }); 
                            }
                        } catch(e) { bot.sendMessage(chatId, "Error fetching list"); }
                        return;
                    }

                    if (data.startsWith('admin_srv_')) {
                        ack();
                        const srvIdx = parseInt(data.split('_')[2]);
                        const servers = getServers();
                        const targetSrv = servers[srvIdx];
                        if (!targetSrv) return bot.sendMessage(chatId, "Server not found.");
                        bot.sendMessage(chatId, `⌛ Loading users from **${targetSrv.name || 'Server'}**...`, { parse_mode: 'Markdown' });
                        try {
                            const keys = await getKeysFromSpecificServer(srvIdx);
                            keys.sort((a,b) => parseInt(a.id) - parseInt(b.id));
                            const chunkSize = 10;
                            for (let i = 0; i < keys.length; i += chunkSize) {
                                const chunk = keys.slice(i, i + chunkSize);
                                let txt = `🖥️ **${targetSrv.name} (Part ${Math.floor(i / chunkSize) + 1})**\n\n`;
                                let kb = [];
                                chunk.forEach(k => {
                                    let name = k.name || "No Name"; 
                                    txt += `🆔 ${k.id} : ${sanitizeText(name)}\n`; 
                                    let btnName = `[${k.id}] ${name}`; 
                                    if(btnName.length > 20) btnName = btnName.substring(0,20)+".."; 
                                    kb.push([{ text: btnName, callback_data: `chk_${srvIdx}_${k.id}` }]); 
                                }); 
                                await bot.sendMessage(chatId, txt, { parse_mode: 'Markdown', reply_markup: { inline_keyboard: kb } });
                            }
                        } catch(e) { bot.sendMessage(chatId, "Error fetching keys from server."); }
                        return;
                    }

                     if (data.startsWith('chk_')) { 
                        ack();
                        const parts = data.split('_');
                        let serverIndex = -1; let kid = parts[1];
                        if (parts.length === 3) { serverIndex = parseInt(parts[1]); kid = parts[2]; }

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
                            } else { result = await findKeyInAllServers(kid); }

                            if(!result) return bot.sendMessage(chatId, "Key not found or Server Error"); 
                            const { key, metrics, serverName, serverUrl } = result;
                            const rawUsage = metrics.bytesTransferredByUserId[key.id] || 0; 
                            const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0; 
                            const { displayUsed, displayLimit } = getDisplayData(key.id, rawUsage, rawLimit);
                            const remaining = displayLimit > 0 ? displayLimit - displayUsed : 0;

                            let cleanName = key.name; let expireDate = "N/A"; 
                            if (key.name.includes('|')) { const nParts = key.name.split('|'); cleanName = nParts[0].trim(); expireDate = nParts[nParts.length-1].trim(); } 
                            let statusIcon = "🟢"; let statusText = "Active"; 
                            if (rawLimit === 0 || cleanName.startsWith("🔴")) { statusIcon = "🔴"; statusText = "Blocked/OFF"; } 
                            else if (isExpired(expireDate)) { statusIcon = "🔴"; statusText = "Expired"; } 
                            
                            let percent = displayLimit > 0 ? Math.min((displayUsed / displayLimit) * 100, 100) : 0; 
                            const barLength = 10; const fill = Math.round((percent / 100) * barLength); 
                            const bar = "░".repeat(barLength).split('').map((c, i) => i < fill ? "█" : c).join(''); 
                            
                            const subUrl = getHiddifySubUrl(serverUrl, key.id);
                            const msg = `👮 User Management\n---------------------\n👤 Name: ${cleanName}\n🖥️ Server: ${serverName}\n📡 Status: ${statusIcon} ${statusText}\n⏳ Remaining: ${getDaysRemaining(expireDate)}\n⬇️ Used: ${formatBytes(displayUsed)}\n🎁 Free: ${displayLimit ? formatBytes(remaining) : 'Unl'}\n📅 Expire: ${expireDate}\n\n${bar} ${percent.toFixed(1)}%\n${subUrl ? `\n🟣 Hiddify Link:\n${subUrl}` : ''}`; 
                            bot.sendMessage(chatId, msg, { reply_markup: { inline_keyboard: [[{ text: "⏳ RENEW / EXTEND", callback_data: `adm_ext_${key.id}` }], [{ text: "🗑️ DELETE", callback_data: `del_${key.id}` }]] } }); 
                        } catch(e) {} 
                        return;
                    } 

                    if (data.startsWith('adm_ext_')) {
                        ack();
                        const kid = data.split('_')[2];
                        if (!config.plans || config.plans.length === 0) return bot.sendMessage(chatId, "❌ No public plans configured.");
                        const keyboard = config.plans.map((p, i) => [{ text: `+${p.days} Days (${p.gb}GB)`, callback_data: `adm_renew_${kid}_${i}` }]);
                        bot.sendMessage(chatId, "👮‍♂️ **Admin Renew: Select Plan**", { parse_mode: 'Markdown', reply_markup: { inline_keyboard: keyboard } });
                        return;
                    }
                    if (data.startsWith('adm_renew_')) {
                        ack();
                        const parts = data.split('_'); const keyId = parts[2]; const planIdx = parseInt(parts[3]); const p = config.plans[planIdx];
                        try {
                            const result = await findKeyInAllServers(keyId);
                            if(!result) return bot.sendMessage(chatId, "Key not found");
                            const { key, serverUrl, metrics } = result;

                            const currentRaw = metrics.bytesTransferredByUserId[keyId] || 0;
                            usageOffsets[keyId] = currentRaw;
                            saveOffsets(); 

                            const planBytes = Math.floor(p.gb * 1024 * 1024 * 1024);
                            const finalLimitBytes = currentRaw + planBytes;
                            let newDate = getMyanmarDate(p.days);

                            let cleanName = key.name.split('|')[0].trim().replace(/^🔴\s*\[BLOCKED\]\s*/, '').replace(/^🔴\s*/, '');
                            await axiosClient.put(`${serverUrl}/access-keys/${keyId}/name`, { name: `${cleanName} | ${newDate}` });
                            await axiosClient.put(`${serverUrl}/access-keys/${keyId}/data-limit`, { limit: { bytes: finalLimitBytes } });
                            
                            bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                            bot.sendMessage(chatId, `✅ **Admin Renew Success!**\n\n👤 User: ${cleanName}\n📅 New Expire: ${newDate}\n📦 Data: ${p.gb} GB (Reset & TopUp)`, { parse_mode: 'Markdown' });
                        } catch(e) { bot.sendMessage(chatId, "❌ Error extending key."); }
                        return;
                    }
                    if (data.startsWith('del_')) { 
                        ack();
                        try {
                            const result = await findKeyInAllServers(data.split('_')[1]);
                            if(result) {
                                await axiosClient.delete(`${result.serverUrl}/access-keys/${result.key.id}`); 
                                bot.sendMessage(chatId, "✅ User Deleted."); 
                                bot.deleteMessage(chatId, q.message.message_id).catch(() => {}); 
                            } else { bot.sendMessage(chatId, "Key not found"); }
                        } catch(e){}
                        return;
                    } 

                    // --- ADMIN APPROVE ORDER (OUTPUTS BOTH OUTLINE & HIDDIFY KEYS) ---
                    if (data.startsWith('approve_')) { 
                        const buyerId = data.split('_')[1]; 
                        if (!userStates[buyerId]) { ack({ text: "⚠️ Processed!", show_alert: true }); return; }
                        ack();
                        const { plan, name, username, targetServerIndex } = userStates[buyerId]; 
                        bot.editMessageCaption(`✅ Approved by ${adminName}`, { chat_id: chatId, message_id: q.message.message_id }).catch(() => {}); 
                        ADMIN_IDS.forEach(aid => { if (String(aid) !== String(chatId)) bot.sendMessage(aid, `🔔 **ORDER APPROVED**\n\n👤 Customer: ${name}\n📦 Plan: ${plan.days}D / ${plan.gb}GB\n👮‍♂️ Action: **${adminName}**`, { parse_mode: 'Markdown' }); });
                        try { 
                            const expireDate = getMyanmarDate(plan.days); 
                            const limit = plan.gb * 1024 * 1024 * 1024; 
                            let finalName = `${name.replace(/\|/g,'').trim()} ${username ? '@'+username : ''} [ID:${buyerId}] | ${expireDate}`; 
                            
                            const createdData = await createKeyOnServer(targetServerIndex, finalName, limit);
                            let outlineUrl = `${formatAccessUrl(createdData.accessUrl)}#${encodeURIComponent(cleanDisplayName(finalName))}`;
                            let subUrl = getHiddifySubUrl(createdData._serverUrl, createdData.id);

                            const header = `🎉 <b>Purchase Success!</b>\n\n👤 Name: ${name}\n🖥️ Server: ${createdData._serverName}\n📅 Expire: ${expireDate}`;
                            bot.sendMessage(buyerId, formatDualKeyMessage(header, outlineUrl, subUrl), { parse_mode: 'HTML' }); 
                            delete userStates[buyerId]; 
                        } catch(e) { bot.sendMessage(ADMIN_IDS[0], "❌ Error creating key on selected server."); } 
                        return;
                    } 
                    if (data.startsWith('reject_')) { 
                        const buyerId = data.split('_')[1]; 
                        if (!userStates[buyerId]) { ack({ text: "⚠️ Processed!", show_alert: true }); return; }
                        ack();
                        const { name, plan } = userStates[buyerId];
                        bot.sendMessage(buyerId, "❌ Your order was rejected."); 
                        bot.editMessageCaption(`❌ Rejected by ${adminName}`, { chat_id: chatId, message_id: q.message.message_id }).catch(() => {}); 
                        ADMIN_IDS.forEach(aid => { if (String(aid) !== String(chatId)) bot.sendMessage(aid, `🚫 **ORDER REJECTED**\n\n👤 Customer: ${name}\n📦 Plan: ${plan.days} Days\n👮‍♂️ Action: **${adminName}**`, { parse_mode: 'Markdown' }); });
                        delete userStates[buyerId];
                        return;
                    } 
                } 

                // --- RESELLER ACTIONS ---
                if (data.startsWith('rchk_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired.", show_alert: true }); return; }
                    ack();
                    const parts = data.split('_');
                    const srvIdx = parseInt(parts[1]); const keyId = parts[2];
                    const servers = getServers(); const targetServer = servers[srvIdx];
                    if (!targetServer) return bot.sendMessage(chatId, "⚠️ Server Error.");
                    try { 
                        const [kRes, mRes] = await Promise.all([
                            axiosClient.get(`${targetServer.url}/access-keys`),
                            axiosClient.get(`${targetServer.url}/metrics/transfer`)
                        ]);
                        const key = kRes.data.accessKeys.find(k => String(k.id) === String(keyId));
                        if(!key) return bot.sendMessage(chatId, "⚠️ Key not found.");
                        if(!key.name.includes(`(R-${rUser})`)) return bot.sendMessage(chatId, "⚠️ Access Denied. Not your user.");
                        const rawUsage = mRes.data.bytesTransferredByUserId[key.id] || 0; 
                        const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0; 
                        const { displayUsed, displayLimit } = getDisplayData(key.id, rawUsage, rawLimit);

                        let cleanName = key.name; let expireDate = "N/A"; 
                        if (key.name.includes('|')) { 
                            const nParts = key.name.split('|'); 
                            cleanName = nParts[0].replace(`(R-${rUser})`,'').trim(); 
                            expireDate = nParts[nParts.length-1].trim(); 
                        } 
                        let statusIcon = "🟢"; let statusText = "Active"; 
                        if (rawLimit === 0 || cleanName.startsWith("🔴")) { statusIcon = "🔴"; statusText = "Blocked/OFF"; } 
                        else if (isExpired(expireDate)) { statusIcon = "🔴"; statusText = "Expired"; } 
                        let percent = displayLimit > 0 ? Math.min((displayUsed / displayLimit) * 100, 100) : 0; 
                        const barLength = 10; const fill = Math.round((percent / 100) * barLength); 
                        const bar = "█".repeat(fill) + "░".repeat(barLength - fill); 
                        const msg = `⚙️ **User Management System**\n--------------------------------\n👤 **Name:** ${cleanName}\n🖥️ **Server:** ${targetServer.name}\n📡 **Status:** ${statusIcon} ${statusText}\n⏳ **Remaining:** ${getDaysRemaining(expireDate)}\n⬇️ **Used:** ${formatBytes(displayUsed)}\n🎁 **Limit:** ${displayLimit ? formatBytes(displayLimit) : 'Unlimited'}\n📅 **Expire:** ${expireDate}\n\n[${bar}] ${percent.toFixed(1)}%`;
                        bot.sendMessage(chatId, msg, { parse_mode: 'Markdown', reply_markup: { inline_keyboard: [
                            [{ text: "⏳ Extend / Renew", callback_data: `rext_${srvIdx}_${key.id}` }], 
                            [{ text: "🗑️ Delete User", callback_data: `rdel_${srvIdx}_${key.id}` }]
                        ] } }); 
                    } catch(e) { bot.sendMessage(chatId, "Error fetching details"); }
                    return;
                }

                if (data.startsWith('rdel_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired.", show_alert: true }); return; }
                    ack();
                    const parts = data.split('_');
                    const srvIdx = parseInt(parts[1]); const keyId = parts[2];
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
                    } catch(e) { bot.sendMessage(chatId, "Delete Failed."); }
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
                    bot.sendMessage(chatId, "📅 **Choose Extension Plan:**", { parse_mode: 'Markdown', reply_markup: { inline_keyboard: keyboard } });
                    return;
                }

                if (data.startsWith('rxp_')) {
                    const rUser = resellerSessions[chatId];
                    if (!rUser) { ack({ text: "Session Expired.", show_alert: true }); return; }
                    const parts = data.split('_'); 
                    const srvIdx = parseInt(parts[1]); const keyId = parts[2]; const planIdx = parseInt(parts[3]);
                    const servers = getServers(); const targetServer = servers[srvIdx];
                    const plansToUse = (config.reseller_plans && config.reseller_plans.length > 0) ? config.reseller_plans : config.plans;
                    const p = plansToUse[planIdx];
                    const resellerIdx = resellers.findIndex(r => r.username === rUser);
                    if(resellerIdx === -1 || resellers[resellerIdx].balance < parseInt(p.price)) {
                        ack({ text: "⚠️ Insufficient Balance!", show_alert: true });
                        return;
                    }
                    ack();
                    try {
                        const [kRes, mRes] = await Promise.all([
                            axiosClient.get(`${targetServer.url}/access-keys`),
                            axiosClient.get(`${targetServer.url}/metrics/transfer`)
                        ]);
                        const key = kRes.data.accessKeys.find(k => String(k.id) === String(keyId));
                        if(!key) return bot.sendMessage(chatId, "Key not found");

                        const currentRaw = mRes.data.bytesTransferredByUserId[keyId] || 0;
                        usageOffsets[keyId] = currentRaw;
                        saveOffsets();

                        const planBytes = Math.floor(p.gb * 1024 * 1024 * 1024);
                        const finalLimitBytes = currentRaw + planBytes;
                        let newDate = getMyanmarDate(p.days);

                        resellers[resellerIdx].balance -= parseInt(p.price);
                        saveResellers();

                        let cleanName = key.name.split('|')[0].trim().replace(/^🔴\s*\[BLOCKED\]\s*/, '').replace(/^🔴\s*/, '');
                        await axiosClient.put(`${targetServer.url}/access-keys/${keyId}/name`, { name: `${cleanName} | ${newDate}` });
                        await axiosClient.put(`${targetServer.url}/access-keys/${keyId}/data-limit`, { limit: { bytes: finalLimitBytes } });
                        
                        bot.deleteMessage(chatId, q.message.message_id).catch(() => {});
                        bot.sendMessage(chatId, `✅ **Extension Successful!**\n\n👤 User: ${cleanName}\n📅 New Expire: ${newDate}\n📦 Data: ${p.gb} GB (Reset & TopUp)`, { parse_mode: 'Markdown' });
                    } catch(e) { bot.sendMessage(chatId, "❌ Error extending key."); }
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
                bot.sendMessage(chatId, "📩 Slip Received. Please wait."); 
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
                const keys = await getAllKeysFromAllServers();
                const now = Date.now(); 
                const today = moment().tz("Asia/Yangon").startOf('day');

                for (const key of keys) { 
                    try {
                        const serverUrl = key._serverUrl; 
                        let mRes;
                        try { mRes = await axiosClient.get(`${serverUrl}/metrics/transfer`); } 
                        catch(err) { continue; }
                        const usage = mRes.data.bytesTransferredByUserId[key.id] || 0; 
                        const limit = key.dataLimit ? key.dataLimit.bytes : 0; 
                        let expireDateStr = null; 
                        if (key.name.includes('|')) expireDateStr = key.name.split('|').pop().trim(); 
                        const isTrial = key.name.startsWith("TEST_"); 
                        const expiredStatus = isExpired(expireDateStr); 
                        
                        if (key.name.startsWith("🔴")) {
                            if (limit !== 0) { await axiosClient.put(`${serverUrl}/access-keys/${key.id}/data-limit`, { limit: { bytes: 0 } }); }
                            continue; 
                        }
                        if (isTrial && (expiredStatus || (limit > 0 && usage >= limit))) { 
                            await axiosClient.delete(`${serverUrl}/access-keys/${key.id}`); 
                            const reason = expiredStatus ? "Trial Expired" : "Trial Data Limit"; 
                            ADMIN_IDS.forEach(aid => bot.sendMessage(aid, `🗑️ **TRIAL DELETED**\n\n👤 Name: ${sanitizeText(key.name)}\n⚠️ Reason: ${reason}`, {parse_mode: 'Markdown'}).catch(() => {})); 
                            continue; 
                        } 
                        if (!isTrial) {
                            if (expiredStatus) {
                                const expireMoment = moment.tz(expireDateStr, "YYYY-MM-DD", "Asia/Yangon").startOf('day');
                                const daysPast = today.diff(expireMoment, 'days');
                                if (daysPast >= 20) {
                                    await axiosClient.delete(`${serverUrl}/access-keys/${key.id}`);
                                    ADMIN_IDS.forEach(aid => bot.sendMessage(aid, `🗑️ **AUTO DELETED (>20 Days)**\n\n👤 Name: ${sanitizeText(key.name)}\n📅 Expired: ${expireDateStr}`, {parse_mode: 'Markdown'}).catch(() => {}));
                                    continue;
                                } 
                                const newName = `🔴 [BLOCKED] ${key.name}`;
                                await axiosClient.put(`${serverUrl}/access-keys/${key.id}/name`, { name: newName });
                                await axiosClient.put(`${serverUrl}/access-keys/${key.id}/data-limit`, { limit: { bytes: 0 } });
                                ADMIN_IDS.forEach(aid => bot.sendMessage(aid, `🚫 **AUTO BLOCKED (Expired)**\n\n👤 Name: ${sanitizeText(key.name)}\n📉 Limit: 0 Bytes`, {parse_mode: 'Markdown'}).catch(() => {}));
                                continue;
                            }
                            if (limit > 5000 && usage >= limit) { 
                                const newName = `🔴 [BLOCKED] ${key.name}`;
                                await axiosClient.put(`${serverUrl}/access-keys/${key.id}/name`, { name: newName });
                                await axiosClient.put(`${serverUrl}/access-keys/${key.id}/data-limit`, { limit: { bytes: 0 } });
                                if (!blockedRegistry[key.id]) { 
                                    blockedRegistry[key.id] = now; 
                                    fs.writeFileSync(BLOCKED_FILE, JSON.stringify(blockedRegistry)); 
                                    const { displayUsed } = getDisplayData(key.id, usage, limit);
                                    const msg = `🚫 **AUTO BLOCKED (Data Full)**\n\n👤 Name: ${sanitizeText(key.name)}\n⬇️ Used: ${formatBytes(displayUsed)}`; 
                                    ADMIN_IDS.forEach(aid => bot.sendMessage(aid, msg, {parse_mode: 'Markdown'}).catch(() => {})); 
                                } 
                            } 
                        }
                    } catch (innerError) { continue; }
                } 
            } catch (e) {} 
            finally { isGuardianRunning = false; }
        }
        guardianInterval = setInterval(runGuardian, 20000); 
    } finally {
        isStartingBot = false;
    }
}
EOF

cd /root/vpn-shop
NODE_OPTIONS="--dns-result-order=ipv4first" SERVER_IP="$SERVER_PUBLIC_IP" pm2 start bot.js --name "vpn-shop" --update-env
pm2 save

echo -e "${GREEN}=== STEP 1 COMPLETE (Backend & Hiddify Sub Server Running) ===${NC}"
