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


CONF_FILE=/etc/vpnshop/vpnshop.env
if [ ! -f "$CONF_FILE" ] || [ ! -x /usr/local/bin/vpnshop-nginx ]; then
  echo -e "${RED}Backend Installer ကို အရင် run ပါ${NC}"
  exit 1
fi
. "$CONF_FILE"
SUFFIX=""; [ "$HTTPS_PORT" != 443 ] && SUFFIX=":$HTTPS_PORT"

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
        html.dark body { background:#0f172a; color:#e2e8f0; }
        html.dark :is(.bg-white, header, nav) { background-color:#1e293b !important; }
        html.dark :is(.bg-slate-50, .bg-slate-100, .bg-indigo-50, .bg-purple-50) { background-color:#334155 !important; }
        html.dark :is(.text-slate-900, .text-slate-800, .text-slate-700, .text-slate-600, .text-slate-500) { color:#e2e8f0 !important; }
        html.dark :is(.text-indigo-600, .text-indigo-700, .text-indigo-800, .text-purple-700) { color:#a5b4fc !important; }
        html.dark :is(.border-slate-100, .border-slate-200) { border-color:#475569 !important; }
        html.dark .tab-btn.active { background-color:#4f46e5; }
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
                <h1 class="text-sm font-bold leading-tight text-slate-900" data-en="VPN Manager" data-my="VPN စီမံခန့်ခွဲမှု">VPN Manager</h1>
                <p id="user-badge" class="text-[11px] font-semibold text-indigo-600" data-en="Connecting..." data-my="ချိတ်ဆက်နေသည်...">Connecting...</p>
            </div>
        </div>
        <div class="flex items-center gap-2 ml-auto mr-2">
            <button onclick="toggleTheme()" aria-label="Theme" class="p-2 bg-slate-100 rounded-xl"><i data-lucide="sun-moon" class="w-4 h-4"></i></button>
            <button onclick="toggleLang()" aria-label="Language" class="p-2 bg-slate-100 rounded-xl"><i data-lucide="languages" class="w-4 h-4"></i></button>
            <button id="web-btn" onclick="openPanel()" class="hidden px-3 py-2 bg-indigo-50 text-indigo-700 rounded-xl text-xs font-bold flex items-center gap-1.5">
                <i data-lucide="monitor" class="w-4 h-4"></i> <span data-en="Web" data-my="ဝဘ်">Web</span>
            </button>
        </div>
        <button onclick="loadAllData(true)" class="p-2 bg-slate-100 hover:bg-indigo-50 text-slate-600 hover:text-indigo-600 rounded-xl transition">
            <i data-lucide="refresh-cw" id="refresh-icon" class="w-4 h-4"></i>
        </button>
    </header>

    <!-- ERROR / AUTH BANNER -->
    <div id="error-box" class="hidden m-4 p-4 bg-red-50 border border-red-200 rounded-2xl text-red-700 text-xs font-medium flex items-start gap-2.5">
        <i data-lucide="alert-circle" class="w-4 h-4 shrink-0 mt-0.5"></i>
        <span id="error-text" data-en="Error loading data" data-my="အချက်အလက် ရယူမရပါ">Error loading data</span>
    </div>

    <!-- LOADING -->
    <div id="loading-box" class="p-10 text-center">
        <div class="inline-block w-8 h-8 border-4 border-indigo-200 border-t-indigo-600 rounded-full animate-spin mb-3"></div>
        <p class="text-xs font-medium text-slate-500" data-en="Loading your VPN data..." data-my="VPN အချက်အလက်များ ရယူနေသည်...">Loading your VPN data...</p>
    </div>

    <!-- MAIN CONTENT -->
    <main id="app-content" class="hidden p-4 max-w-lg mx-auto space-y-4">

        <!-- TAB 1: MAIN (USER LIST / MY KEY) -->
        <section id="tab-main" class="space-y-3">
            <!-- Admin Search & Filter -->
            <div id="admin-filters" class="hidden bg-white p-3 rounded-2xl border border-slate-200/80 shadow-xs space-y-2">
                <div class="relative">
                    <i data-lucide="search" class="w-4 h-4 text-slate-400 absolute left-3 top-2.5"></i>
                    <input type="text" id="search-input" oninput="renderKeys()" placeholder="Search user name or ID..." data-en-ph="Search user name or ID..." data-my-ph="အသုံးပြုသူအမည် သို့မဟုတ် ID ရှာရန်..." class="w-full pl-9 pr-3 py-2 bg-slate-50 border border-slate-200 rounded-xl text-xs outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500">
                </div>
                <input type="hidden" id="server-filter" value="all">
                <button onclick="openServerFilter()" class="w-full p-2 bg-slate-50 border border-slate-200 rounded-xl text-xs font-semibold text-slate-700 flex items-center gap-2">
                    <i data-lucide="menu" class="w-4 h-4"></i><span id="server-filter-label" data-en="All Servers" data-my="ဆာဗာအားလုံး">All Servers</span>
                </button>
            </div>

            <div id="keys-container" class="space-y-3"></div>

        <!-- PLAY STORE DOWNLOAD LINKS -->
        <section id="downloads" class="bg-white rounded-2xl p-4 border border-slate-200/80 shadow-xs space-y-2.5">
            <p class="text-[11px] font-bold uppercase tracking-wider text-slate-400" data-en="App Downloads (Google Play)" data-my="App ဒေါင်းလုဒ်များ (Google Play)">App Downloads (Google Play)</p>
            <div class="grid grid-cols-2 gap-2">
                <a href="https://play.google.com/store/apps/details?id=org.outline.android.client" target="_blank" rel="noopener noreferrer"
                   class="py-2.5 px-3 bg-slate-900 hover:bg-slate-800 text-white rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                    <i data-lucide="download" class="w-3.5 h-3.5"></i>
                    <span data-en="Download Outline" data-my="Outline ဒေါင်းလုဒ်">Download Outline</span>
                </a>
                <a href="https://play.google.com/store/apps/details?id=app.hiddify.com" target="_blank" rel="noopener noreferrer"
                   class="py-2.5 px-3 bg-purple-600 hover:bg-purple-700 text-white rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                    <i data-lucide="download" class="w-3.5 h-3.5"></i>
                    <span data-en="Download Hiddify" data-my="Hiddify ဒေါင်းလုဒ်">Download Hiddify</span>
                </a>
            </div>
        </section>

        </section>

        <!-- TAB 2: SERVERS -->
        <section id="tab-servers" class="hidden space-y-3">
            <div class="bg-indigo-50 border border-indigo-100 rounded-2xl p-3.5 text-xs text-indigo-800">
                <p class="font-bold flex items-center gap-1.5">
                    <i data-lucide="info" class="w-4 h-4"></i> <span data-en="Available Servers &amp; Switch" data-my="ရရှိနိုင်သော ဆာဗာများနှင့် ပြောင်းလဲခြင်း">Available Servers & Switch</span>
                </p>
                <p class="mt-1 text-[11px] text-indigo-700/90" data-en="Open a country and tap a server. Your remaining data and days carry over automatically." data-my="Server ပြောင်းလိုပါက နိုင်ငံကိုဖွင့်ပြီး ဆာဗာကိုနှိပ်ပါ။ လက်ကျန် GB နှင့် လက်ကျန်ရက်အတိုင်း အလိုအလျောက် ပြောင်းပေးပါမည်။">Server ပြောင်းလိုပါက နိုင်ငံကိုဖွင့်ပြီး Server ကိုနှိပ်ပါ။ လက်ကျန် GB နှင့် လက်ကျန်ရက်အတိုင်း အလိုအလျောက် ပြောင်းပေးပါမည်။</p>
            </div>
            <div id="servers-container" class="space-y-2.5"></div>
        </section>

        <!-- TAB 3: PACKAGES -->
        <section id="tab-packages" class="hidden space-y-3">
            <div class="bg-white border border-slate-200 rounded-2xl p-4 space-y-2">
                <label for="redeem-code" class="block text-sm font-bold text-slate-900" data-en="Get a new key with a redeem code" data-my="Redeem Code ဖြင့် Key အသစ်ရယူရန်">Redeem Code ဖြင့် Key အသစ်ယူရန်</label>
                <div class="flex gap-2">
                    <input id="redeem-code" autocomplete="off" autocapitalize="characters" maxlength="20" placeholder="XXXX-XXXX-XXXX" class="min-w-0 flex-1 p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm uppercase outline-none">
                    <button onclick="redeemNew()" class="px-4 bg-indigo-600 text-white rounded-xl text-xs font-bold" data-en="Use" data-my="သုံးမည်">သုံးမည်</button>
                </div>
            </div>
            <div id="plans-container" class="space-y-3"></div>
        </section>

    </main>

    <!-- BOTTOM TAB BAR -->
    <nav class="fixed bottom-0 inset-x-0 bg-white/95 backdrop-blur-md border-t border-slate-200 px-4 py-2.5 z-30">
        <div class="max-w-lg mx-auto grid grid-cols-3 gap-2 bg-slate-100 p-1 rounded-2xl">
            <button onclick="switchTab('main')" id="btn-tab-main" class="tab-btn active py-2.5 rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                <i data-lucide="users" class="w-4 h-4"></i>
                <span id="label-tab-main" data-en="My Keys" data-my="ကျွန်ုပ်၏ Key များ">My Keys</span>
            </button>
            <button onclick="switchTab('servers')" id="btn-tab-servers" class="tab-btn py-2.5 rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                <i data-lucide="server" class="w-4 h-4"></i>
                <span data-en="Servers" data-my="ဆာဗာများ">Servers</span>
            </button>
            <button onclick="switchTab('packages')" id="btn-tab-packages" class="tab-btn py-2.5 rounded-xl text-xs font-bold flex items-center justify-center gap-1.5 transition">
                <i data-lucide="package" class="w-4 h-4"></i>
                <span data-en="Packages" data-my="ပက်ကေ့ချ်များ">Packages</span>
            </button>
        </div>
    </nav>

    <!-- SWITCH SERVER MODAL -->
    <div id="switch-modal" class="fixed inset-0 bg-slate-900/60 backdrop-blur-xs z-50 hidden flex items-end sm:items-center justify-center p-0 sm:p-4">
        <div class="bg-white w-full sm:max-w-sm rounded-t-3xl sm:rounded-3xl p-5 shadow-2xl space-y-4">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3">
                <div>
                    <h3 class="text-sm font-bold text-slate-900" data-en="Switch Server" data-my="ဆာဗာပြောင်းရန်">Switch Server</h3>
                    <p id="switch-key-name" class="text-xs text-slate-500 mt-0.5 truncate max-w-[230px]"></p>
                </div>
                <button onclick="closeSwitchModal()" class="p-1.5 text-slate-400 hover:bg-slate-100 rounded-lg">
                    <i data-lucide="x" class="w-5 h-5"></i>
                </button>
            </div>
            <div class="text-xs bg-slate-50 p-3 rounded-xl border border-slate-200 flex justify-between">
                <span class="text-slate-500"><span data-en="Current:" data-my="လက်ရှိ:">Current:</span> <b id="switch-current-srv" class="text-slate-800"></b></span>
                <span class="text-slate-500"><span data-en="Free:" data-my="လက်ကျန်:">Free:</span> <b id="switch-remaining-gb" class="text-emerald-600"></b></span>
            </div>
            <div id="switch-targets" class="space-y-2 max-h-60 overflow-y-auto"></div>
        </div>
    </div>

    <!-- ADMIN EDIT MODAL -->
    <div id="edit-modal" class="fixed inset-0 bg-slate-900/60 backdrop-blur-xs z-50 hidden flex items-end sm:items-center justify-center p-0 sm:p-4">
        <div class="bg-white w-full sm:max-w-sm rounded-t-3xl sm:rounded-3xl p-5 shadow-2xl space-y-4">
            <div class="flex items-center justify-between border-b border-slate-100 pb-3">
                <h3 class="text-sm font-bold text-slate-900" data-en="Edit User Key (Admin)" data-my="အသုံးပြုသူ Key ပြင်ဆင်ရန် (Admin)">Edit User Key (Admin)</h3>
                <button onclick="closeEditModal()" class="p-1.5 text-slate-400 hover:bg-slate-100 rounded-lg">
                    <i data-lucide="x" class="w-5 h-5"></i>
                </button>
            </div>
            <form onsubmit="submitEditKey(event)" class="space-y-3">
                <input type="hidden" id="edit-token">
                <div>
                    <label class="block text-[11px] font-bold text-slate-500 uppercase mb-1" data-en="Key Name" data-my="Key အမည်">Key Name</label>
                    <input type="text" id="edit-name" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:ring-2 focus:ring-indigo-500" required>
                </div>
                <div class="grid grid-cols-2 gap-3">
                    <div>
                        <label class="block text-[11px] font-bold text-slate-500 uppercase mb-1" data-en="Limit (GB)" data-my="ကန့်သတ်ချက် (GB)">Limit (GB)</label>
                        <input type="number" step="0.1" id="edit-gb" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:ring-2 focus:ring-indigo-500" placeholder="Keep current" data-en-ph="Keep current" data-my-ph="မပြောင်းပါ">
                    </div>
                    <div>
                        <label class="block text-[11px] font-bold text-slate-500 uppercase mb-1" data-en="Expire Date" data-my="ကုန်ဆုံးရက်">Expire Date</label>
                        <input type="date" id="edit-expire" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:ring-2 focus:ring-indigo-500">
                    </div>
                </div>
                <label class="flex items-center gap-2 bg-indigo-50 border border-indigo-200 rounded-xl p-3 text-xs font-bold text-indigo-900">
                    <input type="checkbox" id="edit-topup" class="w-5 h-5">
                    <span>Restart &amp; Topup (Used 0 B၊ Limit = အပေါ်က GB)</span>
                </label>
                <button type="submit" id="btn-save-edit" class="w-full py-3 bg-indigo-600 hover:bg-indigo-700 text-white rounded-xl text-sm font-bold shadow-md transition" data-en="Save Changes" data-my="ပြောင်းလဲမှုများ သိမ်းမည်">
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
            el.textContent = trError(msg);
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

        function esc(v) {
            return String(v ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
        }

        // Telegram WebView က ss:// hiddify:// ကို တိုက်ရိုက်မဖွင့်နိုင်လို့ browser မှာ open.html ကနေဖွင့်ပါတယ်
        function openInApp(scheme) {
            const page = `${window.location.origin}/mini/open.html#u=${encodeURIComponent(scheme)}&l=${lang}`;
            if (tg && tg.initData) tg.openLink(page);
            else window.location.href = page;
        }

        function keyAction(i, action) {
            const k = allKeys[i];
            if (!k) return;
            const outline = k.ssconfUrl || '';
            const hiddify = new URL(getHiddifyUrl(k), window.location.origin).href;
            if (action === 'copy-outline') return copyText(outline, T('📋 Copied Outline Key!', '📋 Outline Key ကူးယူပြီးပါပြီ'));
            if (action === 'copy-hiddify') return copyText(hiddify, T('📋 Copied Hiddify Link!', '📋 Hiddify Link ကူးယူပြီးပါပြီ'));
            if (action === 'add-outline') {
                if (!outline) return showToast(T('Link not available', 'Link မရရှိနိုင်ပါ'), true);
                return openInApp(outline);
            }
            openInApp(`hiddify://import/${hiddify}#${encodeURIComponent(k.name || 'VPN')}`);
        }

        function daysLeft(date) {
            const end = new Date(`${date}T23:59:59`);
            if (isNaN(end)) return '';
            const d = Math.floor((end - Date.now()) / 86400000);
            return d < 0 ? T('Expired', 'ကုန်ပြီ') : d === 0 ? T('Expires today', 'ဒီနေ့ကုန်မည်') : T(`${d} days left`, `${d} ရက်ကျန်`);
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
            ['main', 'servers', 'packages'].forEach(t => {
                document.getElementById(`tab-${t}`).classList.toggle('hidden', tab !== t);
                document.getElementById(`btn-tab-${t}`).classList.toggle('active', tab === t);
            });
            lucide.createIcons();
        }

        const PANEL_URL = '__PANEL_URL__';
        function openPanel() {
            if (tg && tg.initData) tg.openLink(PANEL_URL);
            else window.open(PANEL_URL, '_blank');
        }

        function openDrawer(title, items, onPick) {
            const wrap = document.createElement('div');
            wrap.className = 'fixed inset-0 bg-slate-900/60 z-50 flex items-end justify-center';
            wrap.innerHTML = `<div class="bg-white w-full max-w-lg rounded-t-3xl p-4 max-h-[70vh] overflow-y-auto">
                <p class="text-sm font-bold text-slate-900 pb-2">${title}</p>
                ${items.map((x, i) => `<button data-i="${i}" class="w-full py-3 border-t border-slate-100 text-left text-sm text-slate-800">${esc(x.label)}</button>`).join('')}
            </div>`;
            wrap.onclick = e => {
                const b = e.target.closest('[data-i]');
                if (b) onPick(items[b.dataset.i]);
                if (b || e.target === wrap) wrap.remove();
            };
            document.body.appendChild(wrap);
        }

        const flagEmoji = (name, saved) => {
            const code = countryOf(name, saved)[0];
            return code && !/[\u{1F1E6}-\u{1F1FF}]/u.test(name) ? String.fromCodePoint(...[...code].map(c => 0x1F1E6 + c.charCodeAt(0) - 97)) + ' ' : '';
        };
        const serverItems = list => list.map(s => ({ value: s.index, label: flagEmoji(s.name, s.country) + s.name }));

        function openServerFilter() {
            openDrawer(T('Select server', 'ဆာဗာရွေးပါ'), [{ value: 'all', label: T('All Servers', 'ဆာဗာအားလုံး') }, ...serverItems(allServers)], x => {
                document.getElementById('server-filter').value = x.value;
                document.getElementById('server-filter-label').textContent = x.label;

                renderKeys();
            });
        }

        let planData = {}, picked = null;
        function renderPlans(data) {
            planData = data;
            const card = (p, i, canPick) => `
                <button ${canPick ? `onclick="picked = ${i}; renderPlans(planData)"` : 'disabled'} class="${canPick && picked === i ? 'picked ' : ''}w-full text-left bg-white rounded-2xl p-4 border-2 ${canPick && picked === i ? 'border-indigo-600' : 'border-slate-200'} flex items-center justify-between gap-3">
                    <span class="text-sm font-bold text-slate-900">${canPick && picked === i ? '✓ ' : ''}${esc(p.gb)} GB<br><span class="text-[11px] font-normal text-slate-500">${esc(p.days)} ${T('Days', 'ရက်')}</span></span>
                    <span class="text-sm font-bold text-indigo-600">${formatMoney(p.price)}</span>
                </button>`;
            const own = data.plans || [], resale = data.resellerPlans || [];
            let html = own.map((p, i) => card(p, i, true)).join('');
            const sel = own[picked];
            if (own.length) html += `<button onclick="buyPlan()" ${sel ? '' : 'disabled'} class="${sel ? 'buy-picked ' : ''}w-full py-3 bg-indigo-600 disabled:opacity-40 text-white rounded-xl text-sm font-bold">${sel ? `${T('Buy', 'ဝယ်မည်')} · ${esc(sel.gb)} GB · ${esc(sel.days)} ${T('Days', 'ရက်')} · ${formatMoney(sel.price)}` : T('Choose a package', 'Package ရွေးပါ')}</button>`;
            if (resale.length) html += `<h2 class="text-sm font-bold text-slate-900">${T('Reseller packages', 'ကိုယ်စားလှယ် ပက်ကေ့ချ်များ')}</h2>` + resale.map((p, i) => card(p, i, false)).join('');
            document.getElementById('plans-container').innerHTML = html || `<p class="p-8 text-center text-xs text-slate-400">${T('No packages', 'ပက်ကေ့ချ်မရှိသေးပါ')}</p>`;
        }

        function buyPlan() {
            const planIndex = picked;
            const list = allServers.filter(s => s.online && (me.isAdmin || s.enabled));
            if (!list.length) return showToast(T('No server available', 'အသုံးပြုနိုင်သော ဆာဗာမရှိပါ'), true);
            openDrawer(T('Select server', 'ဆာဗာရွေးပါ'), serverItems(list), async x => {
                try {
                    await apiFetch('/api/mini/buy', { method: 'POST', body: JSON.stringify({ planIndex, serverIndex: x.value }) });
                    showToast(T('✅ Continue in the bot chat', '✅ Bot ထဲတွင် ဆက်လုပ်ပါ'));
                    if (tg) tg.close();
                } catch (err) { showToast(err.message, true); }
            });
        }

        const askCode = code => apiFetch('/api/mini/redeem-check', { method: 'POST', body: JSON.stringify({ code }) });
        let redeemBusy = false;

        async function redeemNew() {
            const code = document.getElementById('redeem-code').value.trim();
            if (!code) return showToast(T('Enter a code', 'Code ထည့်ပါ'), true);
            try {
                const c = await askCode(code);
                const list = allServers.filter(s => s.online && (me.isAdmin || s.enabled));
                if (!list.length) return showToast(T('No server available', 'အသုံးပြုနိုင်သော ဆာဗာမရှိပါ'), true);
                openDrawer(T(`${c.gb} GB · ${c.days} days — Select server`, `${c.gb} GB · ${c.days} ရက် — ဆာဗာရွေးပါ`), serverItems(list), async x => {
                    if (redeemBusy || !confirm(T(`Get a new ${c.gb} GB · ${c.days} day key?`, `${c.gb} GB · ${c.days} ရက် Key အသစ်ယူမလား?`))) return;
                    redeemBusy = true;
                    try {
                        await apiFetch('/api/mini/redeem-new', { method: 'POST', body: JSON.stringify({ code, serverIndex: x.value }) });
                        document.getElementById('redeem-code').value = '';
                        showToast(T('✅ New key created', '✅ Key အသစ် ရပါပြီ'));
                        switchTab('main');
                        await loadAllData();
                    } catch (err) { showToast(err.message, true); }
                    finally { redeemBusy = false; }
                });
            } catch (err) { showToast(err.message, true); }
        }

        function closeRenew() { document.getElementById('renew-modal')?.remove(); }

        function openRenew(token) {
            const k = allKeys.find(x => x.token === token);
            if (!k) return;
            closeRenew();
            const plans = k.canPayRenew ? (planData?.plans || []) : [];
            const box = document.createElement('div');
            box.id = 'renew-modal';
            box.className = 'fixed inset-0 z-50 bg-black/50 flex items-end justify-center';
            box.onclick = e => { if (e.target === box) closeRenew(); };
            const resellerPlans = (!me.isAdmin && k.resold) ? (planData?.resellerPlans || []) : [];
            box.innerHTML = `
                <div class="bg-white w-full max-w-lg rounded-t-3xl p-4 space-y-3 max-h-[80vh] overflow-y-auto">
                    <div class="flex items-center justify-between gap-2">
                        <h3 class="text-sm font-bold text-slate-900 truncate">${T('Renew', 'သက်တမ်းတိုး')} — ${esc(k.name)}</h3>
                        <button onclick="closeRenew()" class="px-3 py-1.5 text-xs text-slate-500">${T('Close', 'ပိတ်မည်')}</button>
                    </div>
                    <p class="text-[11px] text-slate-500">${T('Days are added to your remaining days. Data is replaced with the new package GB.', 'ရက်ကို လက်ကျန်ရက်ပေါ် ထပ်ပေါင်းပြီး Data ကို package အသစ်၏ GB ဖြင့် အစားထိုးပါမည်')}</p>
                    ${resellerPlans.length ? `<p class="text-xs font-bold text-slate-700">${T('Your balance', 'သင့် Balance')}: ${formatMoney(me.balance)}</p>` + resellerPlans.map((p, i) => `
                        <button onclick="renewAsReseller('${token}', ${i})" class="w-full flex justify-between p-3 border border-indigo-200 bg-indigo-50 rounded-xl text-xs font-bold text-slate-800">
                            <span>${esc(p.gb)} GB · ${esc(p.days)} ${T('days', 'ရက်')}</span><span class="text-indigo-600">${formatMoney(p.price)}</span>
                        </button>`).join('') : ''}
                    <div class="flex gap-2">
                        <input id="renew-code" autocomplete="off" autocapitalize="characters" maxlength="20" placeholder="Redeem Code" class="min-w-0 flex-1 p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm uppercase outline-none">
                        <button onclick="renewWithCode('${token}')" class="px-4 bg-emerald-600 text-white rounded-xl text-xs font-bold">${T('Use code', 'Code သုံးမည်')}</button>
                    </div>
                    ${plans.length ? `<p class="text-xs font-bold text-slate-700">${T('Or renew by bank transfer', 'သို့မဟုတ် ငွေလွှဲ၍ တိုးမည်')}</p>` + plans.map((p, i) => `
                        <button onclick="renewWithPay('${token}', ${i})" class="w-full flex justify-between p-3 border border-slate-200 rounded-xl text-xs font-bold text-slate-800">
                            <span>${esc(p.gb)} GB · ${esc(p.days)} ${T('days', 'ရက်')}</span><span class="text-indigo-600">${formatMoney(p.price)}</span>
                        </button>`).join('') : ''}
                </div>`;
            document.body.appendChild(box);
        }

        async function renewWithCode(token) {
            const code = document.getElementById('renew-code').value.trim();
            if (!code) return showToast(T('Enter a code', 'Code ထည့်ပါ'), true);
            if (redeemBusy) return;
            redeemBusy = true;
            try {
                const c = await askCode(code);
                if (!confirm(T(`Extend by ${c.gb} GB · ${c.days} days?\nYour remaining data will be replaced with ${c.gb} GB.`, `${c.gb} GB · ${c.days} ရက် တိုးမလား?\nလက်ရှိ လက်ကျန် Data ကို ${c.gb} GB ဖြင့် အစားထိုးပါမည်`))) return;
                const r = await apiFetch('/api/mini/renew-code', { method: 'POST', body: JSON.stringify({ token, code }) });
                closeRenew();
                showToast(T(`✅ Renewed until ${r.expireDate}`, `✅ ${r.expireDate} အထိ တိုးပြီးပါပြီ`));
                await loadAllData();
            } catch (err) { showToast(err.message, true); }
            finally { redeemBusy = false; }
        }

        async function renewAsReseller(token, planIndex) {
            const p = planData?.resellerPlans?.[planIndex];
            if (!p || redeemBusy) return;
            if (!confirm(T(`Renew ${p.gb} GB · ${p.days} days for ${formatMoney(p.price)}?\nUsed resets to 0 B.`, `${p.gb} GB · ${p.days} ရက်ကို ${formatMoney(p.price)} ဖြင့် တိုးမလား?\nUsed 0 B ပြန်ဖြစ်ပါမည်`))) return;
            redeemBusy = true;
            try {
                const r = await apiFetch('/api/mini/reseller-renew', { method: 'POST', body: JSON.stringify({ token, planIndex }) });
                me.balance = r.balance;
                closeRenew();
                showToast(T(`✅ Renewed until ${r.expireDate}`, `✅ ${r.expireDate} အထိ တိုးပြီးပါပြီ`));
                await loadAllData();
            } catch (err) { showToast(err.message, true); }
            finally { redeemBusy = false; }
        }

        async function renewWithPay(token, planIndex) {
            if (redeemBusy) return;
            redeemBusy = true;
            try {
                await apiFetch('/api/mini/renew-pay', { method: 'POST', body: JSON.stringify({ token, planIndex }) });
                closeRenew();
                showToast(T('✅ Continue in the bot chat', '✅ Bot ထဲတွင် ဆက်လုပ်ပါ'));
                if (tg) tg.close();
            } catch (err) { showToast(err.message, true); }
            finally { redeemBusy = false; }
        }

        const store = (k, v) => { try { if (v === undefined) return localStorage.getItem(k); localStorage.setItem(k, v); } catch (e) { return null; } };
        let lang = store('lang') === 'en' ? 'en' : 'my';
        let currencySymbol = 'Ks';
        let currencyPosition = 'after';
        function formatMoney(value) {
            const amount = Number(value || 0).toLocaleString('en-US');
            return currencyPosition === 'before' ? `${currencySymbol} ${amount}` : `${amount} ${currencySymbol}`;
        }
        const T = (en, my) => lang === 'my' ? my : en;
        const COUNTRY_MY = { Singapore: 'စင်ကာပူ', Thailand: 'ထိုင်း', Indonesia: 'အင်ဒိုနီးရှား', India: 'အိန္ဒိယ', Australia: 'ဩစတြေးလျ', 'South Korea': 'တောင်ကိုရီးယား', Japan: 'ဂျပန်', 'United States': 'အမေရိကန်', 'United Kingdom': 'ဗြိတိန်', Germany: 'ဂျာမနီ', Netherlands: 'နယ်သာလန်', France: 'ပြင်သစ်', 'Hong Kong': 'ဟောင်ကောင်', Taiwan: 'ထိုင်ဝမ်', Malaysia: 'မလေးရှား', Vietnam: 'ဗီယက်နမ်', Myanmar: 'မြန်မာ', Canada: 'ကနေဒါ', UAE: 'ယူအေအီး', Philippines: 'ဖိလစ်ပိုင်', Other: 'အခြား' };
        // Backend ကပို့တဲ့ error စာများ [English, မြန်မာ]
        const ERRORS = [
            ['Invalid Telegram session. Open from Telegram Bot.', 'Telegram session မမှန်ပါ။ Telegram Bot ကနေ ဖွင့်ပါ'],
            ['Package or server not found', 'ပက်ကေ့ချ် သို့မဟုတ် ဆာဗာ မတွေ့ပါ'], ['Bot could not send the payment message', 'Bot က ငွေပေးချေမှုစာ မပို့နိုင်ပါ'],
            ['Missing parameters', 'အချက်အလက် မပြည့်စုံပါ'], ['Key not found', 'Key မတွေ့ပါ'], ['Invalid target server', 'ရွေးထားသော ဆာဗာ မမှန်ပါ'],
            ['Target server is disabled', 'ရွေးထားသော ဆာဗာကို ပိတ်ထားပါသည်'], ['Access denied', 'ခွင့်ပြုချက် မရှိပါ'],
            ['Free trial keys cannot switch servers.', 'Free Trial Key များ Server ပြောင်းလို့မရပါ။'], ['Reseller only', 'Reseller သာ အသုံးပြုနိုင်ပါသည်'],
            ['Admin only', 'Admin သာ အသုံးပြုနိုင်ပါသည်'], ['Invalid name', 'အမည် မမှန်ပါ'], ['Switch failed', 'ဆာဗာပြောင်းမအောင်မြင်ပါ'],
            ['Rename failed', 'အမည်ပြောင်းမအောင်မြင်ပါ'], ['Edit failed', 'ပြင်ဆင်မအောင်မြင်ပါ'], ['Delete failed', 'ဖျက်မအောင်မြင်ပါ'],
            ['Failed. Please try again shortly.', 'မအောင်မြင်ပါ။ ခဏနေမှ ပြန်ကြိုးစားပါ'], ['Server not found', 'Server မတွေ့ပါ'],
            ['Package not found', 'Package မတွေ့ပါ'], ['Request failed', 'တောင်းဆိုမှု မအောင်မြင်ပါ']
        ];
        const trError = msg => { const hit = ERRORS.find(p => p.includes(msg)); return hit ? T(...hit) : msg; };
        function applyLang() {
            document.documentElement.lang = lang;
            document.querySelectorAll('[data-en]').forEach(el => { el.textContent = el.dataset[lang]; });
            document.querySelectorAll('[data-en-ph]').forEach(el => { el.placeholder = lang === 'my' ? el.dataset.myPh : el.dataset.enPh; });
            if (document.getElementById('server-filter').value === 'all') document.getElementById('server-filter-label').textContent = T('All Servers', 'ဆာဗာအားလုံး');
            renderHeader();
        }
        function renderHeader() {
            if (!me) return;
            document.getElementById('user-badge').textContent = me.isAdmin ? `👑 ${T('Admin', 'အက်ဒမင်')} · ${me.name}` : me.reseller ? `🤝 ${T('Reseller', 'ကိုယ်စားလှယ်')} · ${me.reseller}` : `👤 ${me.name}`;
            document.getElementById('label-tab-main').textContent = me.isAdmin ? T('User List', 'အသုံးပြုသူစာရင်း') : me.reseller ? T('My Users', 'ကျွန်ုပ်၏ အသုံးပြုသူများ') : T('Home', 'ပင်မ');
        }
        function toggleLang() {
            lang = lang === 'my' ? 'en' : 'my'; store('lang', lang); applyLang();
            if (me) { renderKeys(); renderServers(); renderPlans(planData); }
        }
        applyLang();

        const setTheme = t => document.documentElement.classList.toggle('dark', t === 'dark');
        setTheme(store('theme') || (tg && tg.colorScheme) || 'light');
        function toggleTheme() {
            const t = document.documentElement.classList.contains('dark') ? 'light' : 'dark';
            store('theme', t); setTheme(t);
        }

        async function loadAllData(manual = false) {
            const icon = document.getElementById('refresh-icon');
            if (manual && icon) icon.classList.add('animate-spin');
            try {
                me = await apiFetch('/api/mini/me');
                try {
                    const prefs = await apiFetch('/api/mini/settings');
                    currencySymbol = String(prefs.currency_symbol || 'Ks').slice(0, 8);
                    currencyPosition = prefs.currency_position === 'before' ? 'before' : 'after';
                    if (!store('lang')) lang = prefs.default_language === 'en' ? 'en' : 'my';
                    store('lang', lang);
                    applyLang();
                    if (allKeys.length) renderServers();
                } catch (e) {}
                renderHeader();
                if (!me.isAdmin && !me.reseller) document.querySelector('#btn-tab-main svg, #btn-tab-main i').outerHTML = '<i data-lucide="house" class="w-4 h-4"></i>';
                if (me.isAdmin || me.reseller) document.getElementById('admin-filters').classList.remove('hidden');
                document.getElementById('web-btn').classList.toggle('hidden', !me.isAdmin);
                document.getElementById('downloads').classList.toggle('hidden', !!me.isAdmin);
                apiFetch('/api/mini/plans').then(renderPlans).catch(() => {
                    document.getElementById('plans-container').innerHTML = '<p class="p-8 text-center text-xs text-red-500">' + T('Could not load packages. Run the latest backend installer.', 'Package ယူမရပါ။ Backend installer အသစ်ကို run ပါ') + '</p>';
                });

                const [keys, servers] = await Promise.all([
                    apiFetch('/api/mini/keys'),
                    apiFetch('/api/mini/servers')
                ]);
                allKeys = keys;
                allServers = servers;

                renderKeys();
                renderServers();

                document.getElementById('error-box').classList.add('hidden');
                document.getElementById('loading-box').classList.add('hidden');
                document.getElementById('app-content').classList.remove('hidden');
            } catch (err) {
                document.getElementById('loading-box').classList.add('hidden');
                document.getElementById('error-text').removeAttribute('data-en');
                document.getElementById('error-text').textContent = trError(err.message) || T('Open this Mini App from Telegram Bot.', 'Telegram Bot ကနေ Mini App ကို ဖွင့်ပါ');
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
                box.innerHTML = `<div class="bg-white border border-dashed border-slate-300 rounded-2xl p-8 text-center text-xs text-slate-400">${T('No VPN keys found.', 'VPN Key မရှိသေးပါ')}</div>`;
                return;
            }

            box.innerHTML = filtered.map(k => {
                const i = allKeys.indexOf(k);
                const unlimited = !(k.limitBytes > 0);
                const used = k.usedBytes || 0;
                const pct = unlimited ? 0 : Math.min(100, (used / k.limitBytes) * 100);
                const [status, tone] = k.isBlocked ? [T('Blocked', 'ပိတ်ထားသည်'), 'bg-red-100 text-red-700']
                    : k.isExpired ? [T('Expired', 'သက်တမ်းကုန်ပြီ'), 'bg-amber-100 text-amber-700']
                    : k.isFull ? [T('Data Full', 'ဒေတာပြည့်သွားပြီ'), 'bg-red-100 text-red-700']
                    : k.isTrial ? [T('Trial', 'အစမ်းသုံး'), 'bg-sky-100 text-sky-700']
                    : [T('Active', 'အသုံးပြုနေသည်'), 'bg-emerald-100 text-emerald-700'];
                const bar = pct >= 90 ? 'bg-red-500' : pct >= 70 ? 'bg-amber-500' : 'bg-indigo-600';
                const btn = (action, icon, label, color) => `
                    <button onclick="keyAction(${i}, '${action}')" class="py-2.5 px-2 ${color} rounded-xl text-[11px] font-bold flex items-center justify-center gap-1.5 transition">
                        <i data-lucide="${icon}" class="w-3.5 h-3.5"></i> ${label}
                    </button>`;

                const adminRow = me.isAdmin ? `
                    <div class="grid grid-cols-2 gap-2 border-t border-slate-100 pt-3">
                        <button onclick="openEditModal('${k.token}')" class="py-2 bg-slate-100 text-slate-700 rounded-xl text-[11px] font-bold">${T('Edit', 'ပြင်ဆင်ရန်')}</button>
                        <button onclick="deleteKey('${k.token}')" class="py-2 bg-red-50 text-red-600 rounded-xl text-[11px] font-bold">${T('Delete', 'ဖျက်ရန်')}</button>
                    </div>` : '';

                const resellerRow = (!me.isAdmin && k.resold && (k.canSwitch || k.canRename)) ? `
                    <div class="grid grid-cols-2 gap-2 border-t border-slate-100 pt-3">
                        ${k.canSwitch ? `<button onclick="openSwitchModalForKey('${k.token}')" class="py-2 bg-indigo-600 text-white rounded-xl text-[11px] font-bold">${T('Switch Server', 'ဆာဗာပြောင်းရန်')}</button>` : ''}
                        ${k.canRename ? `<button onclick="openRenameModal('${k.token}')" class="py-2 bg-slate-100 text-slate-700 rounded-xl text-[11px] font-bold">${T('Rename', 'အမည်ပြောင်းရန်')}</button>` : ''}
                    </div>` : '';

                const renewRow = k.canRenew ? `<button onclick="openRenew('${k.token}')" class="w-full py-2.5 bg-emerald-600 text-white rounded-xl text-xs font-bold">${T('Renew', 'သက်တမ်းတိုးမည်')}</button>` : '';

                return `
                <article class="bg-white rounded-2xl p-4 border border-slate-200 space-y-3">
                    <div class="flex items-start justify-between gap-2">
                        <div class="min-w-0">
                            <h3 class="text-sm font-bold text-slate-900 truncate">${esc(k.name || T('VPN User', 'VPN အသုံးပြုသူ'))}</h3>
                            <p class="text-[10px] text-slate-400">#${esc(k.id)}</p>
                        </div>
                        <span class="px-2.5 py-1 rounded-lg text-[10px] font-bold shrink-0 ${tone}">${status}</span>
                    </div>

                    <div class="grid grid-cols-2 gap-2">
                        <div class="bg-slate-50 rounded-xl p-2.5 min-w-0">
                            <p class="text-[10px] text-slate-500">${T('Server', 'ဆာဗာ')}</p>
                            <p class="text-xs font-bold text-slate-800 truncate">${esc(k.serverName)}</p>
                        </div>
                        <div class="bg-slate-50 rounded-xl p-2.5 min-w-0">
                            <p class="text-[10px] text-slate-500">${T('Expires', 'ကုန်ဆုံးရက်')}</p>
                            <p class="text-xs font-bold text-slate-800">${k.expireDate ? esc(k.expireDate) : T('No expiry', 'သက်တမ်းမကုန်')}</p>
                            <p class="text-[10px] text-slate-500">${k.expireDate ? daysLeft(k.expireDate) : ''}</p>
                        </div>
                    </div>

                    <div>
                        <div class="flex justify-between text-[11px] font-semibold mb-1">
                            <span class="text-slate-700">${T('Data', 'ဒေတာ')} ${formatBytes(used)} / ${unlimited ? T('Unlimited', 'အကန့်အသတ်မရှိ') : formatBytes(k.limitBytes)}</span>
                            <span class="text-slate-500">${unlimited ? '∞' : pct.toFixed(0) + '%'}</span>
                        </div>
                        <div class="w-full h-2.5 bg-slate-100 rounded-full overflow-hidden">
                            <div class="h-full ${bar} rounded-full" style="width:${pct}%"></div>
                        </div>
                        ${unlimited ? '' : `<p class="text-[10px] text-slate-500 mt-1">${T('Remaining', 'လက်ကျန်')} ${formatBytes(Math.max(0, k.limitBytes - used))}</p>`}
                    </div>

                    <div class="grid grid-cols-2 gap-2">
                        ${me.isAdmin ? '' : btn('add-outline', 'shield-plus', T('Add to Outline', 'Outline သို့ ထည့်ရန်'), 'bg-slate-900 text-white')}
                        ${me.isAdmin ? '' : btn('add-hiddify', 'smartphone', T('Add to Hiddify', 'Hiddify သို့ ထည့်ရန်'), 'bg-purple-600 text-white')}
                        ${btn('copy-outline', 'copy', T('Copy Outline', 'Outline ကူးယူ'), 'bg-slate-100 text-slate-800')}
                        ${btn('copy-hiddify', 'copy', T('Copy Hiddify', 'Hiddify ကူးယူ'), 'bg-purple-50 text-purple-700')}
                    </div>
                    ${adminRow}
                    ${resellerRow}
                    ${renewRow}
                </article>`;
            }).join('');
            lucide.createIcons();
        }

        // Server name ထဲက အလံ emoji၊ နိုင်ငံ/မြို့ နာမည်၊ code နဲ့ နိုင်ငံခွဲသည်
        const COUNTRIES = [
            ['sg','Singapore','singapore|စင်ကာပူ','SG|SGP'], ['th','Thailand','thai|bangkok|ထိုင်း','TH'],
            ['id','Indonesia','indonesia|jakarta|jarkata','ID'], ['in','India','india|mumbai|bangalore','IN'],
            ['au','Australia','australia|sydney','AU'], ['kr','South Korea','korea|seoul','KR'],
            ['jp','Japan','japan|tokyo|osaka|ဂျပန်','JP'], ['us','United States','united states|america|new york|los angeles','US|USA'],
            ['gb','United Kingdom','united kingdom|england|london','UK|GB'], ['de','Germany','german|frankfurt','DE'],
            ['nl','Netherlands','netherlands|amsterdam','NL'], ['fr','France','france|paris','FR'],
            ['hk','Hong Kong','hong ?kong','HK'], ['tw','Taiwan','taiwan','TW'],
            ['my','Malaysia','malaysia|kuala lumpur','MY'], ['vn','Vietnam','viet ?nam','VN'],
            ['mm','Myanmar','myanmar|yangon|မြန်မာ','MM'], ['ca','Canada','canada|toronto','CA'],
            ['ae','UAE','dubai|emirates','UAE|AE'], ['ph','Philippines','philippines|manila','PH']
        ];
        const openGroups = new Set();
        let groupsReady = false;

        function countryOf(name, code) {
            const saved = code && COUNTRIES.find(c => c[0] === code.toLowerCase());
            if (saved) return saved;
            const flag = name.match(/[\u{1F1E6}-\u{1F1FF}]{2}/u);
            if (flag) {
                const code = [...flag[0]].map(c => String.fromCharCode(c.codePointAt(0) - 0x1F1E6 + 97)).join('');
                const hit = COUNTRIES.find(c => c[0] === code);
                if (hit) return hit;
            }
            return COUNTRIES.find(c => new RegExp(c[2], 'i').test(name))
                || COUNTRIES.find(c => new RegExp(`(^|[^A-Za-z])(${c[3]})($|[^A-Za-z])`).test(name))
                || ['', 'Other'];
        }

        function renderServers() {
            const box = document.getElementById('servers-container');
            if (allServers.length === 0) {
                box.innerHTML = `<div class="bg-white border border-dashed border-slate-300 rounded-2xl p-8 text-center text-xs text-slate-400">${T('No servers available.', 'ဆာဗာ မရှိသေးပါ')}</div>`;
                return;
            }

            const mine = new Set(allKeys.filter(k => (k.rawName || '').includes(`[ID:${me.id}]`)).map(k => k.serverIndex));
            const switchable = allKeys.filter(k => k.canSwitch);
            const groups = new Map();
            allServers.forEach(s => {
                const [code, country] = countryOf(s.name, s.country);
                if (!groups.has(country)) groups.set(country, { code, servers: [] });
                groups.get(country).servers.push(s);
            });
            if (!groupsReady) {
                groups.forEach((g, country) => { if (g.servers.some(s => mine.has(s.index))) openGroups.add(country); });
                groupsReady = true;
            }
            const canUse = s => s.online && switchable.some(k => k.serverIndex !== s.index);
            const lock = '<i data-lucide="lock" class="w-4 h-4 text-slate-400"></i>';

            box.innerHTML = [...groups].map(([country, g]) => {
                const open = openGroups.has(country);
                const current = g.servers.some(s => mine.has(s.index));
                const locked = !me.isAdmin && !current && !g.servers.some(canUse);
                const flag = g.code
                    ? `<img src="https://flagcdn.com/w80/${g.code}.png" alt="" class="w-11 h-11 rounded-full object-cover border border-slate-200">`
                    : '<div class="w-11 h-11 rounded-full bg-slate-100 flex items-center justify-center"><i data-lucide="globe" class="w-5 h-5 text-slate-500"></i></div>';

                const rows = g.servers.map(s => {
                    const color = !s.online ? 'bg-red-500' : s.ping > 600 ? 'bg-amber-500' : 'bg-emerald-600';
                    const label = esc(s.name.replace(/[\u{1F1E6}-\u{1F1FF}]/gu, '').trim() || T(country, COUNTRY_MY[country] || country));
                    const extra = me.isAdmin ? `<p class="text-[10px] text-slate-400">${T(`${s.keyCount} keys, sales ${s.enabled ? 'on' : 'off'}`, `Key ${s.keyCount} ခု၊ အရောင်း ${s.enabled ? 'ဖွင့်' : 'ပိတ်'}`)}</p>` : '';
                    const mark = mine.has(s.index) ? '<i data-lucide="check" class="w-4 h-4 text-blue-600"></i>'
                        : (!me.isAdmin && !canUse(s)) ? lock : '<span class="w-4"></span>';
                    return `
                    <button data-server="${s.index}" class="w-full flex items-center justify-between gap-2 py-3 border-t border-slate-100 text-left">
                        <div class="min-w-0">
                            <p class="text-sm text-slate-900 truncate">${label} <span class="text-slate-400">#${s.index + 1}</span></p>
                            ${extra}
                        </div>
                        <div class="flex items-center gap-2 shrink-0">
                            <span class="w-2 h-2 rounded-full ${color}"></span>
                            <span class="text-xs text-slate-500">${s.online ? (s.ping ?? '-') + ' ms' : T('Offline', 'ချိတ်ဆက်မရ')}</span>
                            ${mark}
                        </div>
                    </button>`;
                }).join('');

                return `
                <div class="bg-white rounded-2xl border border-slate-200">
                    <button data-country="${country}" aria-expanded="${open}" class="w-full flex items-center gap-3 p-4 text-left">
                        ${flag}
                        <div class="flex-1 min-w-0">
                            <p class="text-sm font-bold text-slate-900">${T(country, COUNTRY_MY[country] || country)}</p>
                            <p class="text-[11px] text-slate-400">${T(`${g.servers.length} server${g.servers.length > 1 ? 's' : ''}`, `ဆာဗာ ${g.servers.length} ခု`)}</p>
                        </div>
                        ${current ? `<span class="text-xs font-bold text-blue-600">${T('Current', 'လက်ရှိ')}</span>` : locked ? lock : ''}
                        <i data-lucide="${open ? 'chevron-up' : 'chevron-down'}" class="w-5 h-5 text-slate-400"></i>
                    </button>
                    ${open ? `<div class="pl-[4.5rem] pr-4 pb-1">${rows}</div>` : ''}
                </div>`;
            }).join('');

            box.querySelectorAll('[data-country]').forEach(b => b.onclick = () => {
                const c = b.dataset.country;
                openGroups.has(c) ? openGroups.delete(c) : openGroups.add(c);
                renderServers();
            });
            box.querySelectorAll('[data-server]').forEach(b => b.onclick = () => {
                const s = allServers.find(x => x.index === Number(b.dataset.server));
                if (!s.online) return showToast(T('This server is offline', 'ဆာဗာ Offline ဖြစ်နေပါသည်'), true);
                openSwitchModalForServer(s.index, s.name);
            });
            lucide.createIcons();
        }

        function openSwitchModalForServer(targetIndex, targetName) {
            const candidates = allKeys.filter(k => k.canSwitch && k.serverIndex !== targetIndex);
            if (candidates.length === 0) return showToast(T('No switchable key for this server', 'ဤဆာဗာသို့ ပြောင်းနိုင်သော Key မရှိပါ'), true);

            const k = candidates[0];
            activeSwitchToken = k.token;
            document.getElementById('switch-key-name').textContent = k.name;
            document.getElementById('switch-current-srv').textContent = k.serverName;
            document.getElementById('switch-remaining-gb').textContent = k.limitBytes > 0 ? formatBytes(k.remainingBytes) : T('Unlimited', 'အကန့်အသတ်မရှိ');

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

        function openSwitchModalForKey(token) {
            const k = allKeys.find(x => x.token === token);
            if (!k) return;
            const targets = allServers.filter(s => s.online && s.index !== k.serverIndex);
            if (targets.length === 0) return showToast(T('No other server available', 'ပြောင်းနိုင်သော အခြားဆာဗာ မရှိပါ'), true);
            document.getElementById('switch-key-name').textContent = k.name;
            document.getElementById('switch-current-srv').textContent = k.serverName;
            document.getElementById('switch-remaining-gb').textContent = k.limitBytes > 0 ? formatBytes(k.remainingBytes) : T('Unlimited', 'အကန့်အသတ်မရှိ');
            const box = document.getElementById('switch-targets');
            box.innerHTML = targets.map(s => `<button data-index="${s.index}" class="w-full p-3 bg-slate-50 border border-slate-200 rounded-xl text-xs font-bold text-left">${esc(s.name)}</button>`).join('');
            box.querySelectorAll('button').forEach(b => {
                b.onclick = () => executeSwitchToTarget(token, Number(b.dataset.index), b.textContent);
            });
            document.getElementById('switch-modal').classList.remove('hidden');
        }

        function openRenameModal(token) {
            const k = allKeys.find(x => x.token === token);
            if (!k) return;
            const wrap = document.createElement('div');
            wrap.className = 'fixed inset-0 bg-slate-900/60 z-50 flex items-center justify-center p-4';
            wrap.innerHTML = `<div class="bg-white rounded-2xl p-4 w-full max-w-sm space-y-3">
                <h3 class="text-sm font-bold text-slate-900">${T('Rename user', 'အသုံးပြုသူအမည် ပြောင်းရန်')}</h3>
                <input maxlength="40" class="w-full p-2.5 border border-slate-200 rounded-xl text-sm text-slate-900">
                <div class="grid grid-cols-2 gap-2">
                    <button data-act="cancel" class="py-2 bg-slate-100 text-slate-700 rounded-xl text-xs font-bold">${T('Cancel', 'မလုပ်တော့ပါ')}</button>
                    <button data-act="save" class="py-2 bg-indigo-600 text-white rounded-xl text-xs font-bold">${T('Save', 'သိမ်းမည်')}</button>
                </div></div>`;
            const input = wrap.querySelector('input');
            input.value = k.name;
            wrap.querySelector('[data-act="cancel"]').onclick = () => wrap.remove();
            wrap.querySelector('[data-act="save"]').onclick = async () => {
                try {
                    await apiFetch('/api/mini/rename-key', { method: 'POST', body: JSON.stringify({ token, name: input.value }) });
                    wrap.remove();
                    showToast(T('✅ Name updated!', '✅ အမည် ပြောင်းပြီးပါပြီ'));
                    await loadAllData();
                } catch (err) { showToast(err.message || 'Rename failed', true); }
            };
            document.body.appendChild(wrap);
        }

        function closeSwitchModal() {
            document.getElementById('switch-modal').classList.add('hidden');
            activeSwitchToken = null;
        }

        async function executeSwitchToTarget(token, targetIndex, targetName) {
            if (!token) return;
            if (!confirm(T(`Switch this key to ${targetName}?\nYour remaining data and days carry over.`, `ဤ Key ကို ${targetName} သို့ ပြောင်းမလား?\nလက်ကျန် GB နှင့် လက်ကျန်ရက်အတိုင်း ပြောင်းပေးပါမည်။`))) return;
            try {
                showToast(T('Switching server...', 'ဆာဗာပြောင်းနေသည်...'));
                const res = await apiFetch('/api/mini/switch-server', {
                    method: 'POST',
                    body: JSON.stringify({ token, targetServerIndex: targetIndex })
                });
                closeSwitchModal();
                showToast(T(`✅ Switched to ${res.serverName}!`, `✅ ${res.serverName} သို့ ပြောင်းပြီးပါပြီ`));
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
            document.getElementById('edit-topup').checked = false;
            document.getElementById('edit-modal').classList.remove('hidden');
        }

        function closeEditModal() {
            document.getElementById('edit-modal').classList.add('hidden');
        }

        async function submitEditKey(e) {
            e.preventDefault();
            const restartTopup = document.getElementById('edit-topup').checked;
            if (restartTopup && !(Number(document.getElementById('edit-gb').value) > 0)) return showToast(T('Enter GB', 'GB ထည့်ပါ'), true);
            const btn = document.getElementById('btn-save-edit');
            btn.disabled = true; btn.textContent = T('Saving...', 'သိမ်းနေသည်...');
            try {
                await apiFetch('/api/mini/edit-key', {
                    method: 'POST',
                    body: JSON.stringify({
                        token: document.getElementById('edit-token').value,
                        name: document.getElementById('edit-name').value.trim(),
                        limitGB: document.getElementById('edit-gb').value,
                        expireDate: document.getElementById('edit-expire').value,
                        restartTopup
                    })
                });
                closeEditModal();
                showToast(T('✅ Key updated!', '✅ Key ပြင်ဆင်ပြီးပါပြီ'));
                await loadAllData();
            } catch (err) {
                showToast(err.message || 'Update failed', true);
            } finally {
                btn.disabled = false; btn.textContent = T('Save Changes', 'ပြောင်းလဲမှုများ သိမ်းမည်');
            }
        }

        async function deleteKey(token) {
            if (!confirm(T('Delete this key permanently?', 'ဤ Key ကို အပြီးဖျက်မလား?'))) return;
            try {
                await apiFetch('/api/mini/delete-key', {
                    method: 'POST',
                    body: JSON.stringify({ token })
                });
                showToast(T('🗑️ Key deleted', '🗑️ Key ဖျက်ပြီးပါပြီ'));
                await loadAllData();
            } catch (err) {
                showToast(err.message || 'Delete failed', true);
            }
        }

        function copyText(txt, msg = T('📋 Copied!', '📋 ကူးယူပြီးပါပြီ')) {
            if (!txt) return showToast(T('Link not available', 'Link မရရှိနိုင်ပါ'), true);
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

cat << 'OPEN' > /var/www/html/mini/open.html
<!DOCTYPE html>
<html lang="my">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Open VPN App</title>
<style>
body{font-family:sans-serif;background:#f8fafc;color:#0f172a;text-align:center;padding:48px 20px}
a,button{display:block;width:100%;max-width:320px;margin:12px auto;padding:14px;border:0;border-radius:12px;font-size:15px;font-weight:700;text-decoration:none}
a{background:#4f46e5;color:#fff}
button{background:#e2e8f0;color:#0f172a}
</style>
</head>
<body>
<h3 id="title">VPN App ဖွင့်နေပါသည်...</h3>
<p>အလိုအလျောက်မပွင့်ပါက အောက်ကခလုတ်ကိုနှိပ်ပါ</p>
<a id="open">App ဖွင့်မည်</a>
<button id="copy">Link ကို Copy ကူးမည်</button>
<script>
const q = new URLSearchParams(location.hash.slice(1));
const u = q.get('u') || '';
const en = q.get('l') === 'en';
if (en) {
    document.documentElement.lang = 'en';
    document.getElementById('title').textContent = 'Opening the VPN app...';
    document.querySelector('p').textContent = 'If it does not open automatically, tap the button below';
    document.getElementById('open').textContent = 'Open app';
    document.getElementById('copy').textContent = 'Copy link';
}
if (/^(ss|ssconf|hiddify):\/\//i.test(u)) {
    document.getElementById('open').href = u;
    document.getElementById('copy').onclick = e => {
        const text = u.replace(/^hiddify:\/\/import\//i, '');
        navigator.clipboard.writeText(text).then(() => e.target.textContent = en ? 'Copied' : 'Copy ကူးပြီးပါပြီ');
    };
    setTimeout(() => location.href = u, 300);
} else {
    document.getElementById('title').textContent = en ? 'Invalid link. Tap it again from the Mini App' : 'Link မမှန်ပါ။ Mini App ကနေ ပြန်နှိပ်ပါ';
}
</script>
</body>
</html>
OPEN

cat << 'THEMEJS' > /var/www/html/mini/theme.js
(() => {
  // accent, page gradient (2 colours), falling icons
  const THEMES = {
    default:    ['#4f46e5','#f8fafc','#eef2ff',''],
    ocean:      ['#0284c7','#e0f2fe','#f0fdfa',''],
    rose:       ['#e11d48','#fff1f2','#fdf4ff',''],
    newyear:    ['#7c3aed','#ede9fe','#fef9c3','🎉✨🎊'],
    christmas:  ['#b91c1c','#fee2e2','#dcfce7','❄🎄'],
    thadingyut: ['#d97706','#fef3c7','#ffedd5','🏮🪔✨'],
    thingyan:   ['#0891b2','#cffafe','#fef9c3','💧🌼']
  };
  const auto = () => { const d = new Date(), m = d.getMonth() + 1, n = d.getDate();
    if ((m === 12 && n >= 27) || (m === 1 && n <= 7)) return 'newyear';
    if (m === 12) return 'christmas';
    if (m === 4) return 'thingyan';
    if (m === 10) return 'thadingyut';
    return 'default'; };
  const css = document.head.appendChild(document.createElement('style'));
  const fx = document.createElement('div');
  fx.style.cssText = 'position:fixed;inset:0;overflow:hidden;pointer-events:none;z-index:60';
  // ---- layouts ----
  let cfg = {};
  const baseKeys = window.renderKeys, baseServers = window.renderServers;
  const icons2 = () => window.lucide && lucide.createIcons();
  const card = k => {
    const i = allKeys.indexOf(k), unl = !(k.limitBytes > 0), used = k.usedBytes || 0;
    const left = Math.max(0, (k.limitBytes || 0) - used), p = unl ? 100 : Math.round(left / k.limitBytes * 100);
    const s = allServers.find(x => x.index === k.serverIndex) || {}, code = countryOf(s.name || k.serverName || '', s.country)[0];
    const state = k.isBlocked ? T('Blocked','ပိတ်ထားသည်') : k.isExpired ? T('Expired','သက်တမ်းကုန်ပြီ') : k.isFull ? T('Data Full','ဒေတာပြည့်ပြီ') : T('Active','အသုံးပြုနေသည်');
    const ok = !(k.isBlocked || k.isExpired || k.isFull);
    const b = (a, label, cls) => `<button class="${cls}" onclick="keyAction(${i},'${a}')">${label}</button>`;
    return `<div class="bento" style="--p:${p}">
      <div class="bx wide status"><b style="color:${ok ? '#059669' : '#dc2626'}">● ${state}</b> · ${esc(k.name || 'VPN')} #${esc(k.id)}</div>
      <div class="bx data"><div><small>${T('Data left','လက်ကျန်ဒေတာ')}</small><strong>${unl ? '∞' : formatBytes(left)}</strong><small>${unl ? T('Unlimited','အကန့်အသတ်မရှိ') : formatBytes(k.limitBytes) + T(' total',' ထဲမှ')}</small><small class="used">${formatBytes(used)} ${T('used','သုံးပြီး')}</small></div>
        <div class="g"><span>${unl ? '∞' : p + '%'}</span></div></div>
      <div class="bx srv">${code ? `<img src="https://flagcdn.com/w80/${code}.png" alt="">` : ''}<small>${T('Server','ဆာဗာ')}</small><b>${esc(k.serverName)}</b>${s.ping ? `<small>● ${esc(s.ping)} ms</small>` : ''}</div>
      <div class="bx exp"><small>${T('Expiry','သက်တမ်း')}</small><b>${k.expireDate ? daysLeft(k.expireDate) : T('No expiry','သက်တမ်းမကုန်')}</b><small>${esc(k.expireDate || '')}</small></div>
      <div class="bx imp"><b>Client Import</b><div class="two">${b('add-outline','Outline '+T('Add','ထည့်ရန်'),'o')}${b('add-hiddify','Hiddify '+T('Add','ထည့်ရန်'),'h')}${b('copy-outline','Outline '+T('Copy','ကူးယူ'),'c')}${b('copy-hiddify','Hiddify '+T('Copy','ကူးယူ'),'c')}</div></div>
      <button class="bx renew" onclick="${k.canRenew ? `openRenew('${k.token}')` : "switchTab('packages')"}">${T('Renew','သက်တမ်းတိုးမည်')}</button>
      ${k.canRename ? `<button class="bx wide" onclick="openRenameModal('${k.token}')">${T('Rename','အမည်ပြောင်းရန်')}</button>` : ''}
    </div>`;
  };
  window.renderKeys = () => {
    if (!me || me.isAdmin || me.reseller || !allKeys.length) return baseKeys();
    document.getElementById('keys-container').innerHTML = allKeys.map(card).join('')
      + '<div class="promo"></div>'
      + `<button class="bx redeem" onclick="switchTab('packages')">🎁 Redeem Code · ${T('Enter code','ကုဒ်ထည့်ရန်')}</button>`;
    const pr = document.querySelector('.promo'); pr.textContent = cfg.banner ? '🎉 ' + cfg.banner : ''; pr.hidden = !cfg.banner;
    icons2();
  };
  window.renderServers = () => {
    baseServers();
    for (const c of document.getElementById('servers-container').children)
      if (c.children[1] && !c.children[1].classList.contains('hidden')) c.style.gridColumn = '1/-1';
  };
  const layout = document.head.appendChild(document.createElement('style'));
  layout.textContent = `
    .bento{display:grid;grid-template-columns:1.7fr 1fr;gap:10px}
    .bx{background:#fff;border:1px solid #e2e8f0;border-radius:18px;padding:13px;text-align:left;min-width:0;color:#0f172a}
    .bx small{display:block;font-size:11px;opacity:.7}.bx b{display:block;font-size:13px}.status b{display:inline}
    .wide{grid-column:1/-1;font-size:12px}
    .data{grid-row:span 2;display:flex;justify-content:space-between;gap:8px}
    .data>div:first-child{display:flex;flex-direction:column}.data strong{font-size:27px}.used{margin-top:auto}
    .g{width:64px;min-height:180px;border:3px solid #bfdbfe;border-radius:20px;display:grid;place-items:center;font-weight:700;background:linear-gradient(to top,#4f46e5,#38bdf8) bottom/100% calc(var(--p)*1%) no-repeat #eff6ff;color:#0f172a}
    .srv img{width:34px;height:34px;border-radius:50%;object-fit:cover}.exp{background:#faf5ff}
    .two{display:grid;grid-template-columns:1fr 1fr;gap:6px;margin-top:8px}
    .two button{border-radius:11px;padding:9px 3px;font-size:11px;font-weight:700}
    .o{background:#0f172a;color:#fff}.h{background:#9333ea;color:#fff}.c{border:1px solid #e2e8f0}
    .bx.renew{background:#059669;color:#fff;font-weight:700}
    .promo{background:#fff7ed;color:#0f172a;border-radius:14px;padding:13px;font-size:12px;font-weight:700;margin-top:10px}
    .redeem{width:100%;margin-top:10px;font-size:12px;font-weight:700}
    #servers-container,#plans-container{display:grid;grid-template-columns:1fr 1fr;gap:10px;align-items:start}
    #servers-container>*,#plans-container>*{margin:0!important}
    #plans-container>h2,#plans-container>p,#plans-container>button:not(.text-left),#plans-container>button:nth-child(3){grid-column:1/-1}
    #plans-container>button.text-left{flex-direction:column;align-items:flex-start}
    #plans-container>button.text-left>span:first-child{font-size:22px}

    body[data-ui=night] .bx{background:rgb(17 24 39/.75);border-color:#22d3ee55;color:#e2e8f0;box-shadow:0 0 18px #22d3ee22}
    body[data-ui=night] .bento{grid-template-columns:1fr 1fr}
    body[data-ui=night] .data{grid-column:1/-1;grid-row:auto;align-items:center}
    body[data-ui=night] .g{width:140px;min-height:0;height:140px;border:0;border-radius:50%;background:radial-gradient(#111827 62%,transparent 63%),conic-gradient(#22d3ee calc(var(--p)*1%),#334155 0);color:#fff}
    body[data-ui=night] .bx.renew{background:linear-gradient(120deg,#0891b2,#7c3aed)}

    body[data-ui=ticket] .bento{grid-template-columns:1fr 1fr;gap:12px}
    body[data-ui=ticket] .bx{border-radius:26px}
    body[data-ui=ticket] .data{grid-column:1/-1;grid-row:auto;flex-direction:column;align-items:center;text-align:center;padding:22px}
    body[data-ui=ticket] .data strong{font-size:40px}body[data-ui=ticket] .used{margin-top:4px}
    body[data-ui=ticket] .g{width:100%;min-height:26px;border:0;border-radius:99px;font-size:12px;background:linear-gradient(90deg,#34d399,#38bdf8) left/calc(var(--p)*1%) 100% no-repeat rgb(148 163 184/.3)}
    body[data-ui=ticket] .imp,body[data-ui=ticket] .bx.renew{grid-column:1/-1}
    body[data-ui=ticket] .bx.renew{border-radius:99px;text-align:center}
    .data strong{white-space:nowrap;font-size:clamp(20px,6.2vw,27px)}
    body .bx:not(.renew),body .promo,body main .bg-white,body header,body nav{background-color:var(--card)!important;border-color:var(--line)!important;backdrop-filter:blur(7px);-webkit-backdrop-filter:blur(7px)}
    body .bx:not(.renew),body .promo{color:var(--ink)!important}
    body nav>div,body .two .c{background:var(--card)!important;border-color:var(--line)!important}
    body .two .c{color:var(--ink)!important}
    #plans-container>button.picked{position:relative;border-color:var(--acc,#4f46e5)!important;box-shadow:0 0 0 2px var(--acc,#4f46e5),0 6px 16px rgb(15 23 42/.18)}
    #plans-container>button.buy-picked{position:relative}
    .picked::before,.picked::after,.buy-picked::before,.buy-picked::after{position:absolute;font-size:20px;line-height:1;pointer-events:none}
    .picked::before,.buy-picked::before{content:var(--s1,"");top:-9px;left:-5px;transform:rotate(-15deg)}
    .picked::after,.buy-picked::after{content:var(--s2,"");top:-9px;right:-5px;transform:rotate(15deg)}
    :is(#tab-main,#renew-modal) :is(button,a){position:relative}
    :is(#tab-main,#renew-modal) :is(button,a)::before,:is(#tab-main,#renew-modal) :is(button,a)::after{position:absolute;font-size:15px;line-height:1;pointer-events:none;z-index:1}
    :is(#tab-main,#renew-modal) :is(button,a)::before{content:var(--s1,"");top:-6px;left:-3px;transform:rotate(-15deg)}
    :is(#tab-main,#renew-modal) :is(button,a)::after{content:var(--s2,"");top:-6px;right:-3px;transform:rotate(15deg)}
    html.dark body .g{color:#fff;background-color:rgb(255 255 255/.14)}`;

  // glass cards take their tint from the background
  function glass(c, fallback) {
    const set = (r, g, b) => {
      const dark = c.ui === 'night' || (0.299 * r + 0.587 * g + 0.114 * b) < 125;
      const base = dark ? '#000' : '#fff', st = document.body.style;
      st.setProperty('--card', `color-mix(in srgb,color-mix(in srgb,rgb(${r},${g},${b}) 30%,${base}) ${Math.max(10, c.opacity - 30)}%,transparent)`);
      st.setProperty('--ink', dark ? '#f8fafc' : '#0f172a');
      st.setProperty('--line', dark ? 'rgb(255 255 255/.18)' : 'rgb(255 255 255/.55)');
      document.documentElement.classList.toggle('dark', dark || (!c.bg && store('theme') === 'dark'));
    };
    const flat = () => set(...[1, 3, 5].map(i => parseInt(fallback.slice(i, i + 2), 16)));
    flat();
    if (!c.bg) return;
    const img = new Image(); img.crossOrigin = 'anonymous';
    img.onload = () => { try {
      const x = document.createElement('canvas').getContext('2d'); x.drawImage(img, 0, 0, 1, 1);
      set(...x.getImageData(0, 0, 1, 1).data.slice(0, 3));
    } catch (e) { flat(); } };
    img.src = c.bg;
  }
  function apply(c) {
    cfg = c; document.body.dataset.ui = c.ui;
    if (c.ui === 'night') document.documentElement.classList.add('dark');
    else setTheme(store('theme') || (tg && tg.colorScheme) || 'light');
    setTimeout(() => { if (me) { window.renderKeys(); window.renderServers(); renderPlans(planData); } });
    const [a0, g1, g2, icons] = THEMES[c.theme === 'auto' ? auto() : c.theme] || THEMES.default;
    const a = c.accent || a0;
    const marks = [...icons];
    document.body.style.setProperty('--acc', a);
    document.body.style.setProperty('--s1', `"${marks[0] || ''}"`);
    document.body.style.setProperty('--s2', `"${marks[1] || marks[0] || ''}"`);
    glass(c, g1);
    css.textContent = `
      body{background:linear-gradient(160deg,${g1},${g2}) fixed!important}
      html.dark body{background:#0f172a!important}
      ${c.bg ? `body::before{content:"";position:fixed;inset:0;z-index:-1;background:url("${c.bg}") center/cover}body,html.dark body{background:transparent!important}` : ''}
      main .rounded-2xl{border-radius:20px;box-shadow:0 4px 14px rgb(15 23 42/.07)}
      .bg-indigo-600,.tab-btn.active{background-color:${a}!important}
      .text-indigo-600,.text-indigo-700{color:${a}!important}
      @keyframes fall{to{transform:translateY(110vh) rotate(360deg)}}
      @media (prefers-reduced-motion:reduce){.fx{display:none}}`;
    fx.textContent = '';
    const list = [...icons];
    if (list.length) for (let i = 0; i < 14; i++) {
      const s = fx.appendChild(document.createElement('span'));
      s.className = 'fx'; s.textContent = list[i % list.length];
      s.style.cssText = `position:absolute;top:-30px;left:${(i * 37) % 100}%;opacity:.7;animation:fall ${9 + i % 6}s linear ${-i}s infinite`;
    }
  }
  document.body.appendChild(fx);
  const load = () => fetch('/api/mini/theme').then(r => r.ok ? r.json() : Promise.reject()).then(apply).catch(() => {});
  load();
  document.addEventListener('visibilitychange', () => document.hidden || load());
})();
THEMEJS
sed -i "s|</body>|<script src=\"/mini/theme.js?v=$(date +%s)\"></script>\n</body>|" /var/www/html/mini/index.html
echo "Theme script v3 installed"

sed -i "s|__PANEL_URL__|https://$MAIN_DOMAIN$SUFFIX/admin/|" /var/www/html/mini/index.html

/usr/local/bin/vpnshop-nginx || { echo -e "${RED}Nginx setup failed${NC}"; exit 1; }

echo -e "${GREEN}=== MINI APP INSTALLED! ===${NC}"
echo -e "Mini App URL: https://$KEY_DOMAIN$SUFFIX/mini/"
EOF
chmod +x /root/minitest.sh
/root/minitest.sh
