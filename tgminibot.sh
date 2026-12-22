cat << 'EOF' > /root/minitest.sh
#!/bin/bash

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${GREEN}=== Installing VPN Shop Telegram Mini App (/mini/) ===${NC}"

if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}Please run as root${NC}"
  exit 1
fi

mkdir -p /var/www/html/mini

cat << 'HTML' > /var/www/html/mini/index.html
<!DOCTYPE html>
<html lang="my">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
    <title>VPN Server Switcher</title>
    <script src="https://telegram.org/js/telegram-web-app.js"></script>
    <script src="https://cdn.tailwindcss.com"></script>
    <script src="https://unpkg.com/lucide@latest"></script>
    <style>
        @import url('https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700&display=swap');
        body {
            font-family: 'Plus Jakarta Sans', sans-serif;
            background-color: #f8fafc;
            color: #0f172a;
            -webkit-tap-highlight-color: transparent;
        }
        .tab-btn.active {
            background-color: #4f46e5;
            color: #ffffff;
            box-shadow: 0 4px 12px rgba(79, 70, 229, 0.25);
        }
        .tab-btn:not(.active) {
            color: #64748b;
            background-color: transparent;
        }
    </style>
</head>
<body class="min-h-screen pb-28 antialiased">

    <!-- HEADER -->
    <header class="sticky top-0 z-30 bg-white/90 backdrop-blur-md border-b border-slate-200 px-4 py-3.5 flex items-center justify-between">
        <div class="flex items-center gap-2.5">
            <div class="w-9 h-9 bg-indigo-600 rounded-xl flex items-center justify-center shadow-sm shadow-indigo-500/30">
                <i data-lucide="arrow-left-right" class="w-5 h-5 text-white"></i>
            </div>
            <div>
                <h1 class="text-sm font-bold leading-tight text-slate-900">VPN Manager</h1>
                <p id="user-badge" class="text-[11px] font-semibold text-indigo-600">Connecting...</p>
            </div>
        </div>
        <button onclick="loadAllData(true)" class="p-2 bg-slate-100 hover:bg-indigo-50 text-slate-600 hover:text-indigo-600 rounded-xl transition">
            <i data-lucide="refresh-cw" id="refresh-icon" class="w-4 h-4"></i>
        </button>
    </header>

    <!-- ERROR / AUTH BANNER -->
    <div id="error-box" class="hidden m-4 p-4 bg-red-50 border border-red-200 rounded-2xl text-red-700 text-xs font-medium flex items-start gap-2.5">
        <i data-lucide="alert-circle" class="w-4 h-4 shrink-0 mt-0.5"></i>
        <span id="error-text">Error loading data</span>
    </div>

    <!-- LOADING -->
    <div id="loading-box" class="p-10 text-center">
        <div class="inline-block w-8 h-8 border-4 border-indigo-200 border-t-indigo-600 rounded-full animate-spin mb-3"></div>
        <p class="text-xs font-medium text-slate-500">Loading your VPN data...</p>
    </div>

    <!-- MAIN CONTENT -->
    <main id="app-content" class="hidden p-4 max-w-lg mx-auto space-y-4">

        <!-- TAB 1: MAIN (USER LIST / MY KEY) -->
        <section id="tab-main" class="space-y-3">
            <!-- Admin Search & Filter -->
            <div id="admin-filters" class="hidden bg-white p-3 rounded-2xl border border-slate-200/80 shadow-xs space-y-2">
                <div class="relative">
                    <i data-lucide="search" class="w-4 h-4 text-slate-400 absolute left-3 top-2.5"></i>
                    <input type="text" id="search-input" oninput="renderKeys()" placeholder="Search user name or ID..." class="w-full pl-9 pr-3 py-2 bg-slate-50 border border-slate-200 rounded-xl text-xs outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500">
                </div>
                <select id="server-filter" onchange="renderKeys()" class="w-full p-2 bg-slate-50 border border-slate-200 rounded-xl text-xs font-semibold text-slate-700 outline-none focus:ring-2 focus:ring-indigo-500">
                    <option value="all">All Servers</option>
                </select>
            </div>

            <div id="keys-container" class="space-y-3"></div>
        </section>

        <!-- TAB 2: SERVERS -->
        <section id="tab-servers" class="hidden space-y-3">
            <div class="bg-indigo-50 border border-indigo-100 rounded-2xl p-3.5 text-xs text-indigo-800">
                <p class="font-bold flex items-center gap-1.5">
                    <i data-lucide="info" class="w-4 h-4"></i> Available Servers & Switch
                </p>
                <p class="mt-1 text-[11px] text-indigo-700/90">Server ပြောင်းလိုပါက ဤနေရာမှ Switch နှိပ်ပါ။ လက်ကျန် GB နှင့် လက်ကျန်ရက်အတိုင်း အလိုအလျောက် ပြောင်းပေးပါမည်။</p>
            </div>
            <div id="servers-container" class="space-y-2.5"></div>
        </section>

        <!-- PLAY STORE DOWNLOAD LINKS -->
        <section class="bg-white rounded-2xl p-4 border border-slate-200/80 shadow-xs space-y-2.5">
            <p class="text-[11px] font-bold uppercase tracking-wider text-slate-400">App Downloads (Google Play)</p>
            <div class="grid grid-cols-2 gap-2">
                <a href="https://play.google.com/store/apps/details?id=org.outline.android.client" target="_blank" rel="noopener noreferrer"
                   class="py-2.5 px-3 bg-slate-900 hover:bg-slate-800 text-white rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                    <i data-lucide="download" class="w-3.5 h-3.5"></i>
                    <span>Download Outline</span>
                </a>
                <a href="https://play.google.com/store/apps/details?id=app.hiddify.com" target="_blank" rel="noopener noreferrer"
                   class="py-2.5 px-3 bg-purple-600 hover:bg-purple-700 text-white rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                    <i data-lucide="download" class="w-3.5 h-3.5"></i>
                    <span>Download Hiddify</span>
                </a>
            </div>
        </section>

    </main>

    <!-- BOTTOM TAB BAR -->
    <nav class="fixed bottom-0 inset-x-0 bg-white/95 backdrop-blur-md border-t border-slate-200 px-4 py-2.5 z-30">
        <div class="max-w-lg mx-auto grid grid-cols-2 gap-2 bg-slate-100 p-1 rounded-2xl">
            <button onclick="switchTab('main')" id="btn-tab-main" class="tab-btn active py-2.5 rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                <i data-lucide="users" class="w-4 h-4"></i>
                <span id="label-tab-main">My Keys</span>
            </button>
            <button onclick="switchTab('servers')" id="btn-tab-servers" class="tab-btn py-2.5 rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                <i data-lucide="server" class="w-4 h-4"></i>
                <span>Servers</span>
            </button>
        </div>
    </nav>

    <!-- SWITCH SERVER MODAL -->
    <div id="switch-modal" class="fixed inset-0 bg-slate-900/60 backdrop-blur-xs z-50 hidden flex items-end sm:items-center justify-center p-0 sm:p-4">
        <div class="bg-white w-full sm:max-w-sm rounded-t-3xl sm:rounded-3xl p-5 shadow-2xl space-y-4">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3">
                <div>
                    <h3 class="text-sm font-bold text-slate-900">Switch Server</h3>
                    <p id="switch-key-name" class="text-xs text-slate-500 mt-0.5 truncate max-w-[230px]"></p>
                </div>
                <button onclick="closeSwitchModal()" class="p-1.5 text-slate-400 hover:bg-slate-100 rounded-lg">
                    <i data-lucide="x" class="w-5 h-5"></i>
                </button>
            </div>
            <div class="text-xs bg-slate-50 p-3 rounded-xl border border-slate-200 flex justify-between">
                <span class="text-slate-500">Current: <b id="switch-current-srv" class="text-slate-800"></b></span>
                <span class="text-slate-500">Free: <b id="switch-remaining-gb" class="text-emerald-600"></b></span>
            </div>
            <div id="switch-targets" class="space-y-2 max-h-60 overflow-y-auto"></div>
        </div>
    </div>

    <!-- ADMIN EDIT MODAL -->
    <div id="edit-modal" class="fixed inset-0 bg-slate-900/60 backdrop-blur-xs z-50 hidden flex items-end sm:items-center justify-center p-0 sm:p-4">
        <div class="bg-white w-full sm:max-w-sm rounded-t-3xl sm:rounded-3xl p-5 shadow-2xl space-y-4">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3">
                <h3 class="text-sm font-bold text-slate-900">Edit User Key (Admin)</h3>
                <button onclick="closeEditModal()" class="p-1.5 text-slate-400 hover:bg-slate-100 rounded-lg">
                    <i data-lucide="x" class="w-5 h-5"></i>
                </button>
            </div>
            <form onsubmit="submitEditKey(event)" class="space-y-3">
                <input type="hidden" id="edit-token">
                <div>
                    <label class="block text-[11px] font-bold text-slate-500 uppercase mb-1">Key Name</label>
                    <input type="text" id="edit-name" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:ring-2 focus:ring-indigo-500" required>
                </div>
                <div class="grid grid-cols-2 gap-3">
                    <div>
                        <label class="block text-[11px] font-bold text-slate-500 uppercase mb-1">Limit (GB)</label>
                        <input type="number" step="0.1" id="edit-gb" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:ring-2 focus:ring-indigo-500" placeholder="Keep current">
                    </div>
                    <div>
                        <label class="block text-[11px] font-bold text-slate-500 uppercase mb-1">Expire Date</label>
                        <input type="date" id="edit-expire" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:ring-2 focus:ring-indigo-500">
                    </div>
                </div>
                <button type="submit" id="btn-save-edit" class="w-full py-3 bg-indigo-600 hover:bg-indigo-700 text-white rounded-xl text-sm font-bold shadow-md transition">
                    Save Changes
                </button>
            </form>
        </div>
    </div>

    <!-- TOAST -->
    <div id="toast" class="fixed top-16 left-1/2 -translate-x-1/2 bg-slate-900 text-white px-4 py-2.5 rounded-xl text-xs font-semibold shadow-xl hidden z-[60] max-w-[90vw] text-center"></div>

    <script>
        const tg = window.Telegram ? window.Telegram.WebApp : null;
        if (tg) {
            tg.ready();
            tg.expand();
        }
        const initData = (tg && tg.initData) ? tg.initData : '';

        let me = null;
        let allKeys = [];
        let allServers = [];
        let activeSwitchToken = null;

        function showToast(msg, isError = false) {
            const el = document.getElementById('toast');
            el.textContent = msg;
            el.className = `fixed top-16 left-1/2 -translate-x-1/2 px-4 py-2.5 rounded-xl text-xs font-semibold shadow-xl z-[60] max-w-[90vw] text-center ${isError ? 'bg-red-600 text-white' : 'bg-slate-900 text-white'}`;
            setTimeout(() => el.classList.add('hidden'), 3000);
        }

        function formatBytes(bytes) {
            if (!bytes || bytes <= 0) return '0 B';
            const k = 1024;
            const sizes = ['B', 'KB', 'MB', 'GB', 'TB'];
            const i = Math.floor(Math.log(bytes) / Math.log(k));
            return (bytes / Math.pow(k, i)).toFixed(2) + ' ' + sizes[i];
        }

        function getHiddifyUrl(k) {
            if (k.subUrl) return k.subUrl;
            return `${window.location.origin}/sub/${k.serverIndex}/${k.id}`;
        }

        function openExternalScheme(url, fallbackLabel) {
            if (!url) return showToast('Link not available', true);
            if (tg && typeof tg.openLink === 'function') {
                tg.openLink(url);
            } else {
                window.location.href = url;
            }
            showToast(fallbackLabel || 'Opening app...');
        }

        async function apiFetch(path, options = {}) {
            const res = await fetch(path, {
                ...options,
                headers: {
                    'Content-Type': 'application/json',
                    'X-Telegram-Init-Data': initData,
                    ...(options.headers || {})
                }
            });
            const data = await res.json().catch(() => ({}));
            if (!res.ok) throw new Error(data.error || 'Request failed');
            return data;
        }

        function switchTab(tab) {
            document.getElementById('tab-main').classList.toggle('hidden', tab !== 'main');
            document.getElementById('tab-servers').classList.toggle('hidden', tab !== 'servers');
            document.getElementById('btn-tab-main').classList.toggle('active', tab === 'main');
            document.getElementById('btn-tab-servers').classList.toggle('active', tab === 'servers');
            lucide.createIcons();
        }

        async function loadAllData(manual = false) {
            const icon = document.getElementById('refresh-icon');
            if (manual && icon) icon.classList.add('animate-spin');
            try {
                me = await apiFetch('/api/mini/me');
                document.getElementById('user-badge').textContent = me.isAdmin ? `👑 Admin · ${me.name}` : `👤 ${me.name}`;
                document.getElementById('label-tab-main').textContent = me.isAdmin ? 'User List' : 'My Keys';
                if (me.isAdmin) document.getElementById('admin-filters').classList.remove('hidden');

                const [keys, servers] = await Promise.all([
                    apiFetch('/api/mini/keys'),
                    apiFetch('/api/mini/servers')
                ]);
                allKeys = keys;
                allServers = servers;

                const filterSel = document.getElementById('server-filter');
                const prevVal = filterSel.value;
                filterSel.innerHTML = '<option value="all">All Servers</option>' +
                    allServers.map(s => `<option value="${s.index}">${s.name}</option>`).join('');
                if ([...filterSel.options].some(o => o.value === prevVal)) filterSel.value = prevVal;

                renderKeys();
                renderServers();

                document.getElementById('error-box').classList.add('hidden');
                document.getElementById('loading-box').classList.add('hidden');
                document.getElementById('app-content').classList.remove('hidden');
            } catch (err) {
                document.getElementById('loading-box').classList.add('hidden');
                document.getElementById('error-text').textContent = err.message || 'Open this Mini App from Telegram Bot.';
                document.getElementById('error-box').classList.remove('hidden');
            } finally {
                if (manual && icon) setTimeout(() => icon.classList.remove('animate-spin'), 400);
                lucide.createIcons();
            }
        }

        function renderKeys() {
            const box = document.getElementById('keys-container');
            const search = (document.getElementById('search-input')?.value || '').toLowerCase().trim();
            const srvFilter = document.getElementById('server-filter')?.value || 'all';

            let filtered = allKeys;
            if (srvFilter !== 'all') filtered = filtered.filter(k => String(k.serverIndex) === String(srvFilter));
            if (search) filtered = filtered.filter(k => (k.name || '').toLowerCase().includes(search) || String(k.id).includes(search) || (k.rawName || '').toLowerCase().includes(search));

            if (filtered.length === 0) {
                box.innerHTML = `<div class="bg-white border border-dashed border-slate-300 rounded-2xl p-8 text-center text-xs text-slate-400">No VPN keys found.</div>`;
                return;
            }

            box.innerHTML = filtered.map(k => {
                const limitStr = k.limitBytes > 0 ? formatBytes(k.limitBytes) : 'Unlimited';
                const pct = k.limitBytes > 0 ? Math.min(100, (k.usedBytes / k.limitBytes) * 100) : 10;
                const hiddifyUrl = getHiddifyUrl(k);
                const hiddifyScheme = `hiddify://install-sub?url=${encodeURIComponent(hiddifyUrl)}`;
                const outlineScheme = k.ssconfUrl || '';

                const statusBadge = k.isBlocked
                    ? `<span class="px-2 py-0.5 rounded-md text-[10px] font-bold bg-red-100 text-red-700">Blocked</span>`
                    : k.isExpired
                    ? `<span class="px-2 py-0.5 rounded-md text-[10px] font-bold bg-amber-100 text-amber-700">Expired</span>`
                    : k.isFull
                    ? `<span class="px-2 py-0.5 rounded-md text-[10px] font-bold bg-red-100 text-red-700">Data Full</span>`
                    : k.isTrial
                    ? `<span class="px-2 py-0.5 rounded-md text-[10px] font-bold bg-sky-100 text-sky-700">Trial</span>`
                    : `<span class="px-2 py-0.5 rounded-md text-[10px] font-bold bg-emerald-100 text-emerald-700">Active</span>`;

                const userActionRow = !me.isAdmin ? `
                    <div class="grid grid-cols-2 gap-1.5 pt-1">
                        <button onclick="openExternalScheme('${outlineScheme.replace(/'/g, "\\'")}', 'Opening Outline...')" class="py-2 px-2.5 bg-slate-900 hover:bg-slate-800 text-white rounded-xl text-[11px] font-bold flex items-center justify-center gap-1.5 transition">
                            <i data-lucide="shield-plus" class="w-3.5 h-3.5"></i> Add to Outline
                        </button>
                        <button onclick="openExternalScheme('${hiddifyScheme.replace(/'/g, "\\'")}', 'Opening Hiddify...')" class="py-2 px-2.5 bg-purple-600 hover:bg-purple-700 text-white rounded-xl text-[11px] font-bold flex items-center justify-center gap-1.5 transition">
                            <i data-lucide="smartphone" class="w-3.5 h-3.5"></i> Add to Hiddify
                        </button>
                    </div>
                ` : '';

                const adminActionRow = me.isAdmin ? `
                    <div class="flex items-center gap-1.5 pt-1">
                        <button onclick="copyText('${outlineScheme.replace(/'/g, "\\'")}', '📋 Copied Outline Key!')" class="flex-1 py-2 px-2.5 bg-slate-900 hover:bg-slate-800 text-white rounded-xl text-[11px] font-bold flex items-center justify-center gap-1 transition">
                            <i data-lucide="copy" class="w-3.5 h-3.5"></i> Copy Outline
                        </button>
                        <button onclick="copyText('${hiddifyUrl.replace(/'/g, "\\'")}', '📋 Copied Hiddify Link!')" class="flex-1 py-2 px-2.5 bg-purple-600 hover:bg-purple-700 text-white rounded-xl text-[11px] font-bold flex items-center justify-center gap-1 transition">
                            <i data-lucide="link" class="w-3.5 h-3.5"></i> Copy Hiddify
                        </button>
                        <button onclick="openEditModal('${k.token}')" class="p-2 bg-slate-100 hover:bg-indigo-50 text-slate-600 hover:text-indigo-600 rounded-xl transition" title="Edit">
                            <i data-lucide="pencil" class="w-4 h-4"></i>
                        </button>
                        <button onclick="deleteKey('${k.token}')" class="p-2 bg-slate-100 hover:bg-red-50 text-slate-600 hover:text-red-600 rounded-xl transition" title="Delete">
                            <i data-lucide="trash-2" class="w-4 h-4"></i>
                        </button>
                    </div>
                ` : '';

                return `
                <div class="bg-white rounded-2xl p-4 border border-slate-200/80 shadow-xs space-y-3">
                    <div class="flex items-start justify-between gap-2">
                        <div class="min-w-0">
                            <h3 class="text-sm font-bold text-slate-900 truncate">${k.name || 'VPN User'}</h3>
                            <div class="flex flex-wrap items-center gap-1.5 mt-1">
                                ${statusBadge}
                                <span class="px-2 py-0.5 rounded-md text-[10px] font-bold bg-slate-100 text-slate-600">🖥️ ${k.serverName}</span>
                                ${k.expireDate ? `<span class="text-[10px] font-medium text-slate-500">📅 ${k.expireDate}</span>` : ''}
                            </div>
                        </div>
                        <span class="text-[10px] font-mono text-slate-400 shrink-0">#${k.id}</span>
                    </div>

                    <div>
                        <div class="flex justify-between text-[11px] font-semibold text-slate-500 mb-1">
                            <span>Used: ${formatBytes(k.usedBytes)}</span>
                            <span>Limit: ${limitStr}</span>
                        </div>
                        <div class="w-full h-2 bg-slate-100 rounded-full overflow-hidden">
                            <div class="h-full ${pct > 90 ? 'bg-amber-500' : 'bg-indigo-600'} rounded-full" style="width:${pct}%"></div>
                        </div>
                    </div>

                    ${userActionRow}
                    ${adminActionRow}
                </div>`;
            }).join('');
            lucide.createIcons();
        }

        function renderServers() {
            const box = document.getElementById('servers-container');
            if (allServers.length === 0) {
                box.innerHTML = `<div class="bg-white border border-dashed border-slate-300 rounded-2xl p-8 text-center text-xs text-slate-400">No servers available.</div>`;
                return;
            }

            const switchableKeys = allKeys.filter(k => k.canSwitch);

            box.innerHTML = allServers.map(s => {
                const canSwitchToThis = s.online && switchableKeys.some(k => k.serverIndex !== s.index);
                const switchBtn = canSwitchToThis
                    ? `<button onclick="openSwitchModalForServer(${s.index}, '${s.name.replace(/'/g, "\\'")}')" class="px-3 py-1.5 bg-indigo-600 hover:bg-indigo-700 text-white rounded-xl text-[11px] font-bold transition">Switch</button>`
                    : '';

                return `
                <div class="bg-white rounded-2xl p-4 border border-slate-200/80 shadow-xs flex items-center justify-between gap-2">
                    <div class="flex items-center gap-3 min-w-0">
                        <div class="w-10 h-10 rounded-xl shrink-0 ${s.online ? 'bg-emerald-50 text-emerald-600' : 'bg-red-50 text-red-500'} flex items-center justify-center">
                            <i data-lucide="server" class="w-5 h-5"></i>
                        </div>
                        <div class="min-w-0">
                            <h4 class="text-sm font-bold text-slate-900 truncate">${s.name}</h4>
                            <p class="text-[11px] font-semibold ${s.online ? 'text-emerald-600' : 'text-red-500'}">
                                ${s.online ? '● Online' : '● Offline'} ${me.isAdmin ? `· ${s.keyCount} keys` : ''}
                            </p>
                        </div>
                    </div>
                    <div class="flex items-center gap-1.5 shrink-0">
                        ${me.isAdmin ? `<span class="px-2 py-1 rounded-lg text-[10px] font-bold ${s.enabled ? 'bg-emerald-50 text-emerald-700' : 'bg-slate-100 text-slate-500'}">${s.enabled ? 'SALES ON' : 'OFF'}</span>` : ''}
                        ${switchBtn}
                    </div>
                </div>`;
            }).join('');
            lucide.createIcons();
        }

        function openSwitchModalForServer(targetIndex, targetName) {
            const candidates = allKeys.filter(k => k.canSwitch && k.serverIndex !== targetIndex);
            if (candidates.length === 0) return showToast('No switchable key for this server', true);

            const k = candidates[0];
            activeSwitchToken = k.token;
            document.getElementById('switch-key-name').textContent = k.name;
            document.getElementById('switch-current-srv').textContent = k.serverName;
            document.getElementById('switch-remaining-gb').textContent = k.limitBytes > 0 ? formatBytes(k.remainingBytes) : 'Unlimited';

            const box = document.getElementById('switch-targets');
            box.innerHTML = candidates.map(item => `
                <button onclick="executeSwitchToTarget('${item.token}', ${targetIndex}, '${targetName.replace(/'/g, "\\'")}')" class="w-full p-3 bg-slate-50 hover:bg-indigo-50 border border-slate-200 hover:border-indigo-300 rounded-xl flex items-center justify-between transition">
                    <span class="text-xs font-bold text-slate-800 truncate">${item.name} (${item.serverName})</span>
                    <span class="text-xs font-bold text-indigo-600 shrink-0">→ ${targetName}</span>
                </button>
            `).join('');

            document.getElementById('switch-modal').classList.remove('hidden');
            lucide.createIcons();
        }

        function closeSwitchModal() {
            document.getElementById('switch-modal').classList.add('hidden');
            activeSwitchToken = null;
        }

        async function executeSwitchToTarget(token, targetIndex, targetName) {
            if (!token) return;
            if (!confirm(`Switch this key to ${targetName}?\nလက်ကျန် GB နှင့် လက်ကျန်ရက်အတိုင်း ပြောင်းပေးပါမည်။`)) return;
            try {
                showToast('Switching server...');
                const res = await apiFetch('/api/mini/switch-server', {
                    method: 'POST',
                    body: JSON.stringify({ token, targetServerIndex: targetIndex })
                });
                closeSwitchModal();
                showToast(`✅ Switched to ${res.serverName}!`);
                await loadAllData();
            } catch (err) {
                showToast(err.message || 'Switch failed', true);
            }
        }

        function openEditModal(token) {
            const k = allKeys.find(x => x.token === token);
            if (!k) return;
            document.getElementById('edit-token').value = token;
            document.getElementById('edit-name').value = k.rawName || k.name;
            document.getElementById('edit-gb').value = k.limitBytes > 0 ? (k.limitBytes / (1024 * 1024 * 1024)).toFixed(2) : '';
            document.getElementById('edit-expire').value = k.expireDate || '';
            document.getElementById('edit-modal').classList.remove('hidden');
        }

        function closeEditModal() {
            document.getElementById('edit-modal').classList.add('hidden');
        }

        async function submitEditKey(e) {
            e.preventDefault();
            const btn = document.getElementById('btn-save-edit');
            btn.disabled = true; btn.textContent = 'Saving...';
            try {
                await apiFetch('/api/mini/edit-key', {
                    method: 'POST',
                    body: JSON.stringify({
                        token: document.getElementById('edit-token').value,
                        name: document.getElementById('edit-name').value.trim(),
                        limitGB: document.getElementById('edit-gb').value,
                        expireDate: document.getElementById('edit-expire').value
                    })
                });
                closeEditModal();
                showToast('✅ Key updated!');
                await loadAllData();
            } catch (err) {
                showToast(err.message || 'Update failed', true);
            } finally {
                btn.disabled = false; btn.textContent = 'Save Changes';
            }
        }

        async function deleteKey(token) {
            if (!confirm('Delete this key permanently?')) return;
            try {
                await apiFetch('/api/mini/delete-key', {
                    method: 'POST',
                    body: JSON.stringify({ token })
                });
                showToast('🗑️ Key deleted');
                await loadAllData();
            } catch (err) {
                showToast(err.message || 'Delete failed', true);
            }
        }

        function copyText(txt, msg = '📋 Copied!') {
            if (!txt) return showToast('Link not available', true);
            if (navigator.clipboard && window.isSecureContext) {
                navigator.clipboard.writeText(txt).then(() => showToast(msg));
            } else {
                const ta = document.createElement('textarea');
                ta.value = txt; document.body.appendChild(ta); ta.select();
                document.execCommand('copy'); document.body.removeChild(ta);
                showToast(msg);
            }
        }

        loadAllData();
    </script>
</body>
</html>
HTML

echo -e "${GREEN}=== MINI APP INSTALLED! ===${NC}"
echo -e "Mini App URL: https://key.outlinevpn.dpdns.org:8443/mini/"
EOF
chmod +x /root/minitest.sh
/root/minitest.sh
