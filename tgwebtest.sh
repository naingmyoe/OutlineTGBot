cat << 'WEBINSTALLER' > /root/webtest.sh
#!/bin/bash

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${GREEN}=== VPN Shop Web Panel Installer (Outline + Hiddify Dual Copy + Switch Server + Mini Web URL) ===${NC}"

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

mkdir -p /var/www/html/admin
mkdir -p /var/www/html/mini
rm -rf /var/www/html/admin/index.html

cat << 'EOF' > /var/www/html/admin/index.html
<!DOCTYPE html>
<html lang="my">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover">
    <title>VPN Shop Manager</title>
    <script src="https://telegram.org/js/telegram-web-app.js"></script>
    <script src="https://cdn.tailwindcss.com"></script>
    <script src="https://unpkg.com/lucide@latest"></script>
    <style>
        @import url('https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700&display=swap');
        body { font-family: 'Plus Jakarta Sans', sans-serif; }
        .modal { transition: opacity 0.25s ease; }
        ::-webkit-scrollbar { width: 5px; height: 5px; }
        ::-webkit-scrollbar-track { background: transparent; }
        ::-webkit-scrollbar-thumb { background: #cbd5e1; border-radius: 9999px; }
        ::-webkit-scrollbar-thumb:hover { background: #94a3b8; }
        
        .nav-item.active {
            background: linear-gradient(135deg, #4f46e5 0%, #4338ca 100%);
            color: #ffffff;
            box-shadow: 0 4px 12px rgba(79, 70, 229, 0.25);
        }
        .nav-item:not(.active) { color: #94a3b8; }
        .nav-item:not(.active):hover {
            background-color: rgba(255, 255, 255, 0.06);
            color: #f8fafc;
        }

        /* ===== Responsive: mobile / tablet / desktop ===== */
        html, body { max-width: 100%; overflow-x: hidden; }
        #tabbar { display: none; }
        @media (max-width: 1023px) {
            #tabbar { display: grid; grid-template-columns: repeat(5, 1fr); position: fixed; left: 0; right: 0; bottom: 0; z-index: 30;
                background: #fff; border-top: 1px solid #e2e8f0; padding: 4px 4px calc(4px + env(safe-area-inset-bottom, 0px)); }
            #tabbar button { display: flex; flex-direction: column; align-items: center; gap: 2px; padding: 6px 2px; border-radius: 10px; font-size: 11px; font-weight: 700; color: #64748b; min-width: 0; }
            #tabbar button.on { background: #eef2ff; color: #4f46e5; }
            #app-layout main { padding-bottom: calc(96px + env(safe-area-inset-bottom, 0px)) !important; min-width: 0; }
            #menu-drawer { width: min(18rem, 85vw); }
            #toast { left: 12px; right: 12px; max-width: none; bottom: calc(76px + env(safe-area-inset-bottom, 0px)); }
            #toast.translate-y-28 { transform: translateY(calc(100% + 120px)) !important; }
            input:not([type=checkbox]):not([type=radio]), select, textarea { font-size: 16px !important; }
        }
        @media (max-width: 639px) {
            #app-layout main { padding-left: 12px !important; padding-right: 12px !important; }
            #app-layout header { padding-left: 12px; padding-right: 12px; }
            #key-form { padding: 16px; }
        }
        @media (min-width: 640px) and (max-width: 1023px) {
            #keys-list { grid-template-columns: repeat(2, minmax(0, 1fr)); }
        }
        #key-form { max-height: calc(var(--tg-viewport-stable-height, 100vh) - 140px); overflow-y: auto; }
    </style>
</head>
<body class="bg-slate-50 text-slate-800 antialiased selection:bg-indigo-500 selection:text-white">

    <!-- AUTHENTICATION SCREEN -->
    <div id="login-section" class="min-h-screen flex items-center justify-center p-4 bg-gradient-to-br from-slate-900 via-slate-800 to-indigo-950">
        <div class="bg-white/95 backdrop-blur-xl rounded-3xl shadow-2xl w-full max-w-md p-8 border border-white/20">
            <div class="text-center mb-8">
                <div class="w-16 h-16 bg-indigo-600 rounded-2xl flex items-center justify-center mx-auto mb-4 shadow-lg shadow-indigo-500/30 rotate-3">
                    <i data-lucide="shield-check" class="w-9 h-9 text-white -rotate-3"></i>
                </div>
                <h2 class="text-2xl font-bold text-slate-900 tracking-tight">VPN Shop Manager</h2>
                <p id="auth-subtitle" class="text-slate-500 mt-1.5 text-sm">Checking server status...</p>
            </div>

            <!-- STEP 1: FIRST-TIME API KEY VERIFICATION -->
            <form id="form-api-verify" onsubmit="verifyInitialApi(event)" class="hidden space-y-5">
                <div>
                    <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-2 ml-1">First-Time Outline API URL</label>
                    <div class="relative">
                        <div class="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-400">
                            <i data-lucide="key" class="w-4 h-4"></i>
                        </div>
                        <input type="password" id="login-api-url" class="w-full pl-10 pr-4 py-3.5 bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none transition font-mono text-sm" placeholder="https://1.2.3.4:12345/..." required>
                    </div>
                    <p class="text-[11px] text-amber-600 mt-1.5 ml-1 font-medium">* ပထမဆုံး ဝင်ရောက်သည့် API URL တစ်ခုတည်းကိုသာ လက်ခံပါမည်</p>
                </div>
                <button type="submit" id="btn-verify-api" class="w-full bg-indigo-600 hover:bg-indigo-700 text-white py-3.5 rounded-xl font-bold shadow-lg shadow-indigo-600/30 transition flex justify-center items-center gap-2">
                    <span>Verify API Key</span>
                    <i data-lucide="arrow-right" class="w-4 h-4"></i>
                </button>
            </form>

            <!-- STEP 2: CREATE ADMIN USERNAME & PASSWORD -->
            <form id="form-setup-account" onsubmit="setupAdminAccount(event)" class="hidden space-y-4">
                <div class="bg-emerald-50 border border-emerald-200 text-emerald-700 text-xs p-3 rounded-xl font-medium">
                    ✅ API Key မှန်ကန်ပါသည်။ နောက်ပိုင်း ဘယ် Browser ကမဆို ဝင်နိုင်ရန် Username နှင့် Password အသစ်သတ်မှတ်ပါ။
                </div>
                <div>
                    <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">New Admin Username</label>
                    <input type="text" id="setup-username" class="w-full px-4 py-3 bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none text-sm" placeholder="admin" required>
                </div>
                <div>
                    <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">New Admin Password</label>
                    <input type="password" id="setup-password" class="w-full px-4 py-3 bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none text-sm" placeholder="••••••••" required>
                </div>
                <button type="submit" id="btn-setup-acc" class="w-full bg-emerald-600 hover:bg-emerald-700 text-white py-3.5 rounded-xl font-bold shadow-lg shadow-emerald-600/30 transition flex justify-center items-center gap-2">
                    <span>Save & Enter Panel</span>
                    <i data-lucide="check-circle" class="w-4 h-4"></i>
                </button>
            </form>

            <!-- STEP 3: STANDARD USERNAME & PASSWORD LOGIN -->
            <form id="form-user-login" onsubmit="loginWithCredentials(event)" class="hidden space-y-4">
                <div>
                    <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">Username</label>
                    <div class="relative">
                        <div class="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-400">
                            <i data-lucide="user" class="w-4 h-4"></i>
                        </div>
                        <input type="text" id="login-username" class="w-full pl-10 pr-4 py-3.5 bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none text-sm" placeholder="Enter username" required>
                    </div>
                </div>
                <div>
                    <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">Password</label>
                    <div class="relative">
                        <div class="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-400">
                            <i data-lucide="lock" class="w-4 h-4"></i>
                        </div>
                        <input type="password" id="login-password" class="w-full pl-10 pr-4 py-3.5 bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none text-sm" placeholder="Enter password" required>
                    </div>
                </div>
                <button type="submit" id="btn-user-login" class="w-full bg-indigo-600 hover:bg-indigo-700 text-white py-3.5 rounded-xl font-bold shadow-lg shadow-indigo-600/30 transition flex justify-center items-center gap-2">
                    <span>Login Panel</span>
                    <i data-lucide="log-in" class="w-4 h-4"></i>
                </button>
            </form>
        </div>
    </div>

    <!-- MAIN APP LAYOUT -->
    <div id="app-layout" class="hidden min-h-screen flex bg-slate-50">
        
        <div id="drawer-backdrop" onclick="closeDrawer()" class="fixed inset-0 bg-slate-900/60 backdrop-blur-xs z-40 hidden lg:hidden transition-opacity opacity-0"></div>

        <nav id="tabbar">
        <button data-tab="dashboard" onclick="navigate('dashboard')" class="on"><i data-lucide="layout-dashboard" class="w-5 h-5"></i>Keys</button>
        <button data-tab="server" onclick="navigate('server')"><i data-lucide="server" class="w-5 h-5"></i>Servers</button>
        <button data-tab="bot" onclick="navigate('bot')"><i data-lucide="bot" class="w-5 h-5"></i>Bot</button>
        <button data-tab="plans" onclick="navigate('plans')"><i data-lucide="shopping-bag" class="w-5 h-5"></i>Shop</button>
        <button data-tab="more" onclick="openDrawer()"><i data-lucide="menu" class="w-5 h-5"></i>More</button>
    </nav>

    <!-- Sidebar -->
        <aside id="menu-drawer" class="fixed inset-y-0 left-0 z-50 w-72 bg-slate-900 text-white flex flex-col transform -translate-x-full lg:translate-x-0 transition-transform duration-300 ease-in-out shadow-2xl lg:shadow-none">
            <div class="p-6 flex items-center justify-between border-b border-slate-800/80">
                <div class="flex items-center space-x-3">
                    <div class="bg-indigo-600 p-2.5 rounded-xl shadow-lg shadow-indigo-600/30">
                        <i data-lucide="shield-check" class="w-6 h-6 text-white"></i>
                    </div>
                    <div>
                        <h1 class="text-lg font-bold tracking-tight leading-none">VPN Shop</h1>
                        <span class="inline-flex items-center gap-1.5 text-[11px] text-emerald-400 font-semibold mt-1">
                            <span class="w-1.5 h-1.5 rounded-full bg-emerald-400 animate-pulse"></span> VPS Synced
                        </span>
                    </div>
                </div>
                <button onclick="closeDrawer()" class="lg:hidden p-2 text-slate-400 hover:text-white hover:bg-slate-800 rounded-xl transition">
                    <i data-lucide="x" class="w-5 h-5"></i>
                </button>
            </div>

            <div class="flex-1 px-4 py-6 space-y-1.5 overflow-y-auto">
                <p class="px-3 text-[10px] font-bold uppercase tracking-widest text-slate-500 mb-2">Main Menu</p>
                <button onclick="navigate('dashboard')" id="nav-dashboard" class="nav-item active w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="layout-dashboard" class="w-5 h-5"></i>
                    <span>Dashboard & Keys</span>
                </button>

                <p class="px-3 text-[10px] font-bold uppercase tracking-widest text-slate-500 mt-6 mb-2 pt-4 border-t border-slate-800/80">Configuration</p>
                <button onclick="navigate('server')" id="nav-server" class="nav-item w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="server" class="w-5 h-5"></i>
                    <span>Servers & Security</span>
                </button>
                <button onclick="navigate('bot')" id="nav-bot" class="nav-item w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="bot" class="w-5 h-5"></i>
                    <span>Telegram Bot</span>
                </button>
                <button onclick="navigate('reseller')" id="nav-reseller" class="nav-item w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="briefcase" class="w-5 h-5"></i>
                    <span>Resellers</span>
                </button>
                <button onclick="navigate('plans')" id="nav-plans" class="nav-item w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="shopping-bag" class="w-5 h-5"></i>
                    <span>Shop & Plans</span>
                </button>
                <button onclick="navigate('codes')" id="nav-codes" class="nav-item w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="ticket" class="w-5 h-5"></i>
                    <span>Redeem Codes</span>
                </button>
                <button onclick="navigate('history')" id="nav-history" class="nav-item w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="history" class="w-5 h-5"></i>
                    <span>Topup History</span>
                </button>
                <button onclick="navigate('backup')" id="nav-backup" class="nav-item w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="database-backup" class="w-5 h-5"></i>
                    <span>Backup & Restore</span>
                </button>
            </div>

            <div class="p-4 border-t border-slate-800/80 space-y-2">
                <button onclick="copyPaymentInfo()" class="w-full flex items-center justify-center gap-2 px-4 py-2.5 bg-slate-800/80 hover:bg-slate-800 text-slate-300 hover:text-white rounded-xl text-xs font-semibold transition">
                    <i data-lucide="copy" class="w-4 h-4"></i>
                    <span>Copy Payment Info</span>
                </button>
                <button onclick="disconnect()" class="w-full flex items-center justify-center gap-2 px-4 py-2.5 bg-red-500/10 hover:bg-red-500/20 text-red-400 rounded-xl text-xs font-bold transition">
                    <i data-lucide="log-out" class="w-4 h-4"></i>
                    <span>Logout Panel</span>
                </button>
            </div>
        </aside>

        <!-- Main Content -->
        <div class="flex-1 flex flex-col lg:pl-72 min-w-0">
            <header class="sticky top-0 z-30 bg-white/80 backdrop-blur-md border-b border-slate-200/80 px-4 sm:px-8 py-3.5 flex items-center justify-between gap-4">
                <div class="flex items-center gap-3 min-w-0">
                    <button onclick="openDrawer()" class="lg:hidden p-2.5 -ml-2 text-slate-600 hover:text-slate-900 hover:bg-slate-100 rounded-xl transition shrink-0">
                        <i data-lucide="menu" class="w-6 h-6"></i>
                    </button>
                    <div class="min-w-0">
                        <h2 id="page-title" class="text-lg sm:text-xl font-bold text-slate-900 truncate">Dashboard</h2>
                        <p id="page-subtitle" class="text-xs text-slate-500 hidden sm:block truncate">Monitor keys, bandwidth usage, and active servers</p>
                    </div>
                </div>

                <div class="flex items-center gap-2.5 shrink-0">
                    <button onclick="refreshData(true)" class="p-2.5 text-slate-500 hover:text-indigo-600 hover:bg-indigo-50 rounded-xl transition border border-slate-200 bg-white" title="Sync Now">
                        <i data-lucide="refresh-cw" id="sync-icon" class="w-4 h-4"></i>
                    </button>
                    <button id="header-create-btn" onclick="openCreateModal()" class="bg-indigo-600 hover:bg-indigo-700 text-white px-4 py-2.5 rounded-xl text-sm font-bold shadow-md shadow-indigo-600/20 transition flex items-center gap-2">
                        <i data-lucide="plus" class="w-4 h-4"></i>
                        <span class="hidden sm:inline">New Key</span>
                    </button>
                    <button id="header-save-btn" onclick="saveGlobalSettings()" class="hidden bg-slate-900 hover:bg-indigo-600 text-white px-4 py-2.5 rounded-xl text-sm font-bold shadow-md transition flex items-center gap-2">
                        <i data-lucide="save" class="w-4 h-4"></i>
                        <span>Save & Sync</span>
                    </button>
                </div>
            </header>

            <main class="flex-1 p-4 sm:p-8 max-w-7xl w-full mx-auto">

                <!-- SESSION EXPIRED / CONFIG LOAD ERROR BANNER -->
                <div id="session-warning-banner" class="hidden mb-6 bg-red-50 border border-red-200 rounded-2xl p-4 sm:p-5 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4 shadow-xs">
                    <div class="flex items-start gap-3">
                        <div class="p-2 bg-red-100 text-red-600 rounded-xl shrink-0 mt-0.5">
                            <i data-lucide="alert-triangle" class="w-5 h-5"></i>
                        </div>
                        <div>
                            <h4 class="text-sm font-bold text-red-900">Could not load config from VPS (Session ပြတ်တောက်နေပါသည်)</h4>
                            <p class="text-xs text-red-700 mt-1">Login session သက်တမ်းကုန်သွားပါသည် (သို့မဟုတ် HTTP/HTTPS ပြောင်းသွားပါသည်)။ <b>Logout လုပ်ပြီး Login ပြန်ဝင်ပေးပါ။</b></p>
                        </div>
                    </div>
                    <button onclick="disconnect()" class="w-full sm:w-auto shrink-0 px-4 py-2.5 bg-red-600 hover:bg-red-700 text-white rounded-xl text-xs font-bold shadow-xs transition flex items-center justify-center gap-1.5">
                        <i data-lucide="log-out" class="w-4 h-4"></i>
                        <span>Logout လုပ်ပြီး Login ပြန်ဝင်မည်</span>
                    </button>
                </div>

                <!-- VIEW 1: DASHBOARD -->
                <div id="view-dashboard" class="view-section space-y-6">
                    <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4 sm:gap-6">
                        <div class="bg-white p-5 rounded-2xl shadow-xs border border-slate-200/80 flex flex-col justify-between">
                            <div class="flex items-start justify-between">
                                <div>
                                    <p class="text-slate-400 text-xs font-bold uppercase tracking-wider">Active Keys</p>
                                    <h3 class="text-3xl font-bold text-slate-900 mt-1" id="total-keys">0</h3>
                                </div>
                                <div class="p-3 bg-indigo-50 text-indigo-600 rounded-xl">
                                    <i data-lucide="key-round" class="w-6 h-6"></i>
                                </div>
                            </div>
                            <div id="server-breakdown" class="mt-4 pt-3 border-t border-slate-100 space-y-1.5 max-h-24 overflow-y-auto">
                                <div class="text-xs text-slate-400">Loading server stats...</div>
                            </div>
                        </div>

                        <div class="bg-white p-5 rounded-2xl shadow-xs border border-slate-200/80 flex flex-col justify-between">
                            <div class="flex items-start justify-between">
                                <div>
                                    <p class="text-slate-400 text-xs font-bold uppercase tracking-wider">Total Traffic</p>
                                    <h3 class="text-3xl font-bold text-slate-900 mt-1" id="total-usage">0 B</h3>
                                </div>
                                <div class="p-3 bg-emerald-50 text-emerald-600 rounded-xl">
                                    <i data-lucide="activity" class="w-6 h-6"></i>
                                </div>
                            </div>
                            <div class="mt-4 pt-3 border-t border-slate-100 flex items-center justify-between text-xs">
                                <span class="text-slate-500">Connected Nodes</span>
                                <span id="server-count-badge" class="font-bold text-indigo-600 bg-indigo-50 px-2.5 py-0.5 rounded-md">0 Servers</span>
                            </div>
                        </div>

                        <div onclick="openCreateModal()" class="sm:col-span-2 lg:col-span-1 cursor-pointer group bg-gradient-to-br from-slate-900 to-slate-800 hover:from-indigo-600 hover:to-indigo-700 p-6 rounded-2xl shadow-lg shadow-slate-900/10 text-white flex flex-col justify-between transition-all duration-300">
                            <div class="flex items-center justify-between">
                                <div class="p-3 bg-white/10 rounded-xl group-hover:scale-110 transition-transform">
                                    <i data-lucide="plus-circle" class="w-6 h-6 text-white"></i>
                                </div>
                                <i data-lucide="arrow-up-right" class="w-5 h-5 text-slate-400 group-hover:text-white transition"></i>
                            </div>
                            <div class="mt-6">
                                <h4 class="text-lg font-bold">Create VPN Key</h4>
                                <p class="text-xs text-slate-300 mt-1">Generate Outline & Hiddify keys with custom GB & expiry</p>
                            </div>
                        </div>
                    </div>

                    <div class="bg-white p-3.5 rounded-2xl border border-slate-200/80 shadow-xs flex flex-col sm:flex-row gap-3 justify-between items-stretch sm:items-center">
                        <div class="relative flex-1">
                            <div class="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-400">
                                <i data-lucide="search" class="w-4 h-4"></i>
                            </div>
                            <input type="text" id="key-search" oninput="applyFilter()" placeholder="Search key name or ID..." class="w-full pl-10 pr-4 py-2 bg-slate-50 border border-slate-200 rounded-xl text-sm focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none transition">
                        </div>
                        <div class="flex items-center gap-2">
                            <i data-lucide="filter" class="w-4 h-4 text-slate-400 hidden sm:block"></i>
                            <select id="server-filter" onchange="applyFilter()" class="w-full sm:w-48 bg-slate-50 border border-slate-200 text-slate-700 text-sm font-medium rounded-xl focus:ring-2 focus:ring-indigo-500 p-2 outline-none">
                                <option value="all">All Servers</option>
                            </select>
                            <select id="status-filter" onchange="applyFilter()" class="w-full sm:w-40 bg-slate-50 border border-slate-200 text-slate-700 text-sm font-medium rounded-xl focus:ring-2 focus:ring-indigo-500 p-2 outline-none">
                                <option value="all">All Status</option>
                                <option value="online">🟢 Online</option>
                                <option value="offline">⚪ Offline</option>
                                <option value="active">Active</option>
                                <option value="ended">End (Expired/Full/Disabled)</option>
                            </select>
                        </div>
                    </div>

                    <div id="keys-list" class="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4 sm:gap-6"></div>
                </div>

                <!-- VIEW 2: SERVERS, SECURITY & DOMAINS -->
                <div id="view-server" class="view-section hidden space-y-6">
                    <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
                        <div class="space-y-6">
                            <!-- Outline Servers -->
                            <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                                <div class="flex items-center justify-between">
                                    <h4 class="text-sm font-bold text-slate-900 flex items-center gap-2">
                                        <span class="p-2 bg-indigo-50 text-indigo-600 rounded-lg"><i data-lucide="network" class="w-4 h-4"></i></span>
                                        Outline API Servers
                                    </h4>
                                    <span class="text-[11px] text-slate-400 font-medium">Tap server to edit</span>
                                </div>
                                <div class="space-y-2.5 bg-slate-50 p-3.5 rounded-xl border border-slate-200/60">
                                    <div class="flex flex-col sm:flex-row gap-2">
                                        <select id="new-server-country" class="p-2.5 bg-white border border-slate-200 rounded-xl text-sm"><option value="">Country ရွေးပါ</option><option value="SG">🇸🇬 Singapore</option><option value="TH">🇹🇭 Thailand</option><option value="ID">🇮🇩 Indonesia</option><option value="IN">🇮🇳 India</option><option value="AU">🇦🇺 Australia</option><option value="KR">🇰🇷 South Korea</option><option value="JP">🇯🇵 Japan</option><option value="US">🇺🇸 United States</option><option value="GB">🇬🇧 United Kingdom</option><option value="DE">🇩🇪 Germany</option><option value="NL">🇳🇱 Netherlands</option><option value="FR">🇫🇷 France</option><option value="HK">🇭🇰 Hong Kong</option><option value="TW">🇹🇼 Taiwan</option><option value="MY">🇲🇾 Malaysia</option><option value="VN">🇻🇳 Vietnam</option><option value="MM">🇲🇲 Myanmar</option><option value="CA">🇨🇦 Canada</option><option value="AE">🇦🇪 UAE</option><option value="PH">🇵🇭 Philippines</option></select>
                                        <input type="text" id="new-server-name" class="sm:w-1/3 p-2.5 bg-white border border-slate-200 rounded-xl text-sm outline-none focus:ring-2 focus:ring-indigo-500" placeholder="Name (SG-01)">
                                        <input type="text" id="new-server-url" class="flex-1 p-2.5 bg-white border border-slate-200 rounded-xl text-sm outline-none font-mono focus:ring-2 focus:ring-indigo-500" placeholder="API URL (https://...)">
                                    </div>
                                    <div class="flex items-center justify-end gap-2">
                                        <button onclick="cancelEditServer()" id="btn-cancel-server" class="hidden px-4 py-2 bg-slate-200 hover:bg-slate-300 text-slate-700 rounded-xl text-xs font-bold transition">Cancel</button>
                                        <button onclick="addServer()" id="btn-add-server" class="w-full sm:w-auto px-5 py-2.5 bg-indigo-600 hover:bg-indigo-700 text-white rounded-xl text-xs font-bold shadow-xs transition">Add Server</button>
                                    </div>
                                </div>
                                <div id="server-list-container" class="space-y-2.5"></div>
                            </div>

                            <!-- CHANGE ADMIN PANEL USERNAME & PASSWORD -->
                            <div class="bg-white p-5 sm:p-6 rounded-2xl border border-indigo-200/80 shadow-xs space-y-4">
                                <div class="flex items-center justify-between">
                                    <h4 class="text-sm font-bold text-indigo-900 flex items-center gap-2">
                                        <span class="p-2 bg-indigo-50 text-indigo-600 rounded-lg"><i data-lucide="shield-alert" class="w-4 h-4"></i></span>
                                        Admin Panel Login Security
                                    </h4>
                                    <span class="text-[11px] bg-indigo-50 text-indigo-600 font-bold px-2 py-0.5 rounded">All Browsers</span>
                                </div>
                                <p class="text-xs text-slate-500">Web Panel သို့ ဘယ် Browser ကနေမဆို ဝင်ရောက်မည့် Username နှင့် Password ကို ဤနေရာတွင် ပြောင်းလဲနိုင်ပါသည်။</p>
                                <div class="space-y-3 pt-1">
                                    <div>
                                        <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Current Password</label>
                                        <input type="password" id="sec-curr-pass" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500" placeholder="လက်ရှိ Password ရိုက်ထည့်ပါ">
                                    </div>
                                    <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
                                        <div>
                                            <label class="block text-xs font-bold text-slate-500 uppercase mb-1">New Username</label>
                                            <input type="text" id="sec-new-user" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500" placeholder="Username အသစ်">
                                        </div>
                                        <div>
                                            <label class="block text-xs font-bold text-slate-500 uppercase mb-1">New Password</label>
                                            <input type="password" id="sec-new-pass" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500" placeholder="Password အသစ်">
                                        </div>
                                    </div>
                                    <button onclick="updatePanelCredentials()" id="btn-change-creds" class="w-full bg-indigo-600 hover:bg-indigo-700 text-white py-2.5 rounded-xl text-xs font-bold shadow-xs transition">
                                        Update Login Username & Password
                                    </button>
                                </div>
                            </div>
                        </div>

                        <!-- Hiddify Subscription Settings, Mini Web URL, Domain Mappings & Port -->
                        <div class="space-y-6">
                            <div class="bg-white p-5 sm:p-6 rounded-2xl border border-purple-200/80 shadow-xs space-y-4">
                                <h4 class="text-sm font-bold text-purple-900 flex items-center gap-2">
                                    <span class="p-2 bg-purple-50 text-purple-600 rounded-lg"><i data-lucide="smartphone" class="w-4 h-4"></i></span>
                                    Hiddify Subscription & Mini Web Settings
                                </h4>
                                <p class="text-xs text-slate-500">Hiddify App တွင် Data နှင့် ကျန်ရက်ပြသည့်အခါ အပေါ်ဆုံး၌ ပေါ်စေလိုသည့် ဆိုင်နာမည်၊ Link Domain နှင့် Mini Web App URL ကို သတ်မှတ်ပါ။</p>
                                <div class="space-y-3">
                                    <div>
                                        <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Hiddify Profile Title (ဆိုင်နာမည်)</label>
                                        <input type="text" id="conf-shop-title" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:bg-white focus:ring-2 focus:ring-purple-500" placeholder="UK OUTLINE VPN">
                                    </div>
                                    <div>
                                        <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Subscription Host / Domain (Optional)</label>
                                        <input type="text" id="conf-sub-domain" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm font-mono outline-none focus:bg-white focus:ring-2 focus:ring-purple-500" placeholder="အလွတ်ထားပါက VPS IP ကို အလိုအလျောက်သုံးမည်">
                                    </div>
                                    <div>
                                        <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Mini Web App URL (Optional)</label>
                                        <input type="text" id="conf-mini-app-url" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm font-mono outline-none focus:bg-white focus:ring-2 focus:ring-purple-500" placeholder="https://example.com/mini/">
                                        <p class="text-[11px] text-slate-400 mt-1">* အလွတ်ထားပါက Subscription Domain ၏ /mini/ လမ်းကြောင်းကို အလိုအလျောက်သုံးပါမည်</p>
                                    </div>
                                    <div class="grid grid-cols-1 sm:grid-cols-3 gap-3 pt-3 border-t border-slate-100">
                                        <div class="sm:col-span-1">
                                            <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Mini App Currency Symbol</label>
                                            <input type="text" id="conf-currency-symbol" maxlength="8" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="Ks">
                                        </div>
                                        <div>
                                            <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Symbol Position</label>
                                            <select id="conf-currency-position" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm"><option value="after">After (1000 Ks)</option><option value="before">Before (Ks 1000)</option></select>
                                        </div>
                                        <div>
                                            <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Default Language</label>
                                            <select id="conf-mini-language" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm"><option value="my">မြန်မာ</option><option value="en">English</option></select>
                                        </div>
                                    </div>
                                    <p class="text-[11px] text-slate-400">Currency symbol နှင့် Default Language ကို Mini App တွင် အသုံးပြုပါမည်။ User က Language ခလုတ်ဖြင့် မိမိဘာသာ ပြောင်းနိုင်ပါသည်။</p>
                                </div>
                            </div>

                            <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                                <h4 class="text-sm font-bold text-slate-900 flex items-center gap-2">
                                    <span class="p-2 bg-emerald-50 text-emerald-600 rounded-lg"><i data-lucide="globe" class="w-4 h-4"></i></span>
                                    Domain Mappings (IP Masking)
                                </h4>
                                <div class="flex flex-col sm:flex-row gap-2">
                                    <input type="text" id="map-ip" class="flex-1 p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm font-mono outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500" placeholder="Server IP">
                                    <input type="text" id="map-domain" class="flex-1 p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm font-mono outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500" placeholder="Domain (sg.example.com)">
                                    <button onclick="addDomainMap()" class="w-full sm:w-auto shrink-0 bg-slate-900 hover:bg-indigo-600 text-white px-5 py-2.5 rounded-xl text-xs font-bold transition">Add</button>
                                </div>
                                <div id="domain-map-list" class="space-y-2"></div>
                            </div>

                            <div class="bg-white p-5 sm:p-6 rounded-2xl border border-amber-200/80 shadow-xs">
                                <h4 class="text-sm font-bold text-amber-800 flex items-center gap-2 mb-3">
                                    <span class="p-2 bg-amber-50 text-amber-600 rounded-lg"><i data-lucide="plug" class="w-4 h-4"></i></span>
                                    Web Panel Port
                                </h4>
                                <input type="number" id="conf-panel-port" class="w-full p-2.5 bg-amber-50/40 border border-amber-200 rounded-xl text-sm font-mono outline-none focus:ring-2 focus:ring-amber-500" placeholder="80">
                                <p class="text-xs text-slate-500 mt-2">Changing port will restart the web server and redirect automatically.</p>
                            </div>
                        </div>
                    </div>
                </div>

                <!-- VIEW 3: BOT CONFIG -->
                <div id="view-bot" class="view-section hidden space-y-6">
                    <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
                        <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                            <h4 class="text-sm font-bold text-slate-900 flex items-center gap-2">
                                <span class="p-2 bg-indigo-50 text-indigo-600 rounded-lg"><i data-lucide="cpu" class="w-4 h-4"></i></span>
                                Telegram Credentials
                            </h4>
                            <div>
                                <label class="block text-xs font-bold text-slate-500 uppercase mb-1.5">Bot Token</label>
                                <input type="text" id="conf-bot-token" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm font-mono outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500">
                            </div>
                            <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
                                <div>
                                    <label class="block text-xs font-bold text-slate-500 uppercase mb-1.5">Admin Chat ID</label>
                                    <input type="text" id="conf-tg-id" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm font-mono outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500">
                                </div>
                                <div>
                                    <label class="block text-xs font-bold text-slate-500 uppercase mb-1.5">Admin Usernames</label>
                                    <input type="text" id="conf-admin-user" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm font-mono outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500" placeholder="user1, user2">
                                </div>
                            </div>
                            <div>
                                <label class="block text-xs font-bold text-slate-500 uppercase mb-1.5">Welcome Message</label>
                                <textarea id="conf-welcome" class="w-full p-3 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:bg-white focus:ring-2 focus:ring-indigo-500" rows="4"></textarea>
                            </div>
                        </div>

                        <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-5">
                            <div>
                                <h4 class="text-sm font-bold text-slate-900 mb-3">User Menu Buttons</h4>
                                <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
                                    <input type="text" id="btn-trial" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="Trial Btn">
                                    <input type="text" id="btn-buy" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="Buy Btn">
                                    <input type="text" id="btn-mykey" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="My Key Btn">
                                    <input type="text" id="btn-info" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="Info Btn">
                                    <input type="text" id="btn-switch-server" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm sm:col-span-2" placeholder="Switch Server Btn">
                                    <input type="text" id="btn-support" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="Support Btn">
                                    <input type="text" id="btn-restart" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm sm:col-span-2" placeholder="Restart Btn">
                                    <input type="text" id="btn-reseller" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="Reseller Btn">
                                </div>
                            </div>
                            <div class="pt-4 border-t border-slate-100">
                                <h4 class="text-sm font-bold text-purple-700 mb-3">Reseller Menu Buttons</h4>
                                <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
                                    <input type="text" id="btn-resell-buy" class="p-2.5 bg-purple-50/50 border border-purple-200 rounded-xl text-sm" placeholder="Buy Stock Btn">
                                    <input type="text" id="btn-resell-create" class="p-2.5 bg-purple-50/50 border border-purple-200 rounded-xl text-sm" placeholder="Create User Btn">
                                    <input type="text" id="btn-resell-users" class="p-2.5 bg-purple-50/50 border border-purple-200 rounded-xl text-sm" placeholder="My Users Btn">
                                    <input type="text" id="btn-resell-extend" class="p-2.5 bg-purple-50/50 border border-purple-200 rounded-xl text-sm" placeholder="Extend User Btn">
                                    <input type="text" id="btn-resell-logout" class="p-2.5 bg-purple-50/50 border border-purple-200 rounded-xl text-sm sm:col-span-2" placeholder="Logout Btn">
                                </div>
                            </div>
                        </div>
                    </div>
                    <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                        <div class="flex flex-wrap items-center justify-between gap-3">
                            <h4 class="text-sm font-bold text-slate-900">စာသား စီမံခန့်ခွဲမှု (Admin / Reseller / Bot)</h4>
                            <button id="btn-restart-bot" onclick="restartBot()" class="px-4 py-2.5 bg-amber-500 hover:bg-amber-600 text-white rounded-xl text-xs font-bold">Bot Restart</button>
                        </div>
                        <p class="text-[11px] text-slate-400">အကွက်ကို အလွတ်ထားလျှင် မူရင်းစာကို သုံးပါမည်။ ပြင်ပြီးရင် Save & Sync နှိပ်ပါ။</p>
                        <div id="bot-text-list" class="grid grid-cols-1 lg:grid-cols-2 gap-3"></div>
                    </div>
                </div>

                <!-- VIEW 4: RESELLERS -->
                <div id="view-reseller" class="view-section hidden space-y-6">
                    <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
                        <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                            <h4 class="text-sm font-bold text-purple-700 flex items-center gap-2">
                                <span class="p-2 bg-purple-50 text-purple-600 rounded-lg"><i data-lucide="users" class="w-4 h-4"></i></span>
                                Reseller Accounts
                            </h4>
                            <div class="flex flex-col sm:flex-row gap-2 bg-purple-50/50 p-3 rounded-xl border border-purple-100">
                                <input type="text" id="resell-user" class="flex-1 min-w-0 p-2.5 bg-white border border-purple-200 rounded-xl text-sm outline-none" placeholder="Username">
                                <input type="text" id="resell-pass" class="flex-1 min-w-0 p-2.5 bg-white border border-purple-200 rounded-xl text-sm outline-none" placeholder="Password">
                                <input type="number" id="resell-bal" class="sm:w-28 p-2.5 bg-white border border-purple-200 rounded-xl text-sm outline-none" placeholder="Balance">
                                <button onclick="addReseller()" id="btn-add-reseller" class="w-full sm:w-auto shrink-0 px-5 py-2.5 bg-purple-600 hover:bg-purple-700 text-white rounded-xl text-xs font-bold shadow-xs transition">Add</button>
                            </div>
                            <div id="reseller-list" class="space-y-2.5"></div>
                        </div>

                        <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                            <h4 class="text-sm font-bold text-purple-700 flex items-center gap-2">
                                <span class="p-2 bg-purple-50 text-purple-600 rounded-lg"><i data-lucide="tag" class="w-4 h-4"></i></span>
                                Reseller Wholesale Plans
                            </h4>
                            <div class="grid grid-cols-2 sm:flex gap-2 bg-slate-50 p-3 rounded-xl border border-slate-200">
                                <input type="number" id="rplan-days" class="w-full sm:w-24 p-2.5 bg-white border border-slate-200 rounded-xl text-sm text-center outline-none" placeholder="Days">
                                <input type="text" id="rplan-gb" class="w-full sm:w-24 p-2.5 bg-white border border-slate-200 rounded-xl text-sm text-center outline-none" placeholder="GB">
                                <input type="number" id="rplan-price" class="w-full sm:flex-1 min-w-0 p-2.5 bg-white border border-slate-200 rounded-xl text-sm text-center outline-none" placeholder="Price (Ks)">
                                <button onclick="addResellerPlan()" class="w-full sm:w-auto shrink-0 bg-purple-600 hover:bg-purple-700 text-white px-5 py-2.5 rounded-xl text-xs font-bold transition">Add</button>
                            </div>
                            <div id="rplan-list" class="space-y-2.5"></div>
                        </div>
                    </div>
                </div>

                <!-- VIEW 5: SHOP & PLANS -->
                <div id="view-plans" class="view-section hidden space-y-6">
                    <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
                        <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                            <h4 class="text-sm font-bold text-blue-600 flex items-center gap-2">
                                <span class="p-2 bg-blue-50 text-blue-600 rounded-lg"><i data-lucide="package" class="w-4 h-4"></i></span>
                                Customer VPN Plans
                            </h4>
                            <div class="grid grid-cols-2 sm:flex gap-2 bg-blue-50/40 p-3 rounded-xl border border-blue-100">
                                <input type="number" id="plan-days" class="w-full sm:w-24 p-2.5 bg-white border border-blue-200 rounded-xl text-sm text-center outline-none" placeholder="Days">
                                <input type="text" id="plan-gb" class="w-full sm:w-24 p-2.5 bg-white border border-blue-200 rounded-xl text-sm text-center outline-none" placeholder="GB">
                                <input type="number" id="plan-price" class="w-full sm:flex-1 min-w-0 p-2.5 bg-white border border-blue-200 rounded-xl text-sm text-center outline-none" placeholder="Price (Ks)">
                                <button onclick="addPlan()" class="w-full sm:w-auto shrink-0 bg-blue-600 hover:bg-blue-700 text-white px-5 py-2.5 rounded-xl text-xs font-bold transition">Add</button>
                            </div>
                            <div id="plan-list" class="space-y-2.5"></div>
                        </div>

                        <div class="space-y-6">
                            <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                                <h4 class="text-sm font-bold text-emerald-600 flex items-center gap-2">
                                    <span class="p-2 bg-emerald-50 text-emerald-600 rounded-lg"><i data-lucide="credit-card" class="w-4 h-4"></i></span>
                                    Payment Wallets
                                </h4>
                                <div class="flex flex-col sm:flex-row gap-2 bg-emerald-50/40 p-3 rounded-xl border border-emerald-100">
                                    <input type="text" id="pay-name" class="flex-1 min-w-0 p-2.5 bg-white border border-emerald-200 rounded-xl text-sm outline-none" placeholder="Wallet (KPay)">
                                    <input type="text" id="pay-num" class="flex-1 min-w-0 p-2.5 bg-white border border-emerald-200 rounded-xl text-sm outline-none" placeholder="Number">
                                    <input type="text" id="pay-owner" class="flex-1 min-w-0 p-2.5 bg-white border border-emerald-200 rounded-xl text-sm outline-none" placeholder="Owner">
                                    <button onclick="addPayment()" class="w-full sm:w-auto shrink-0 px-5 py-2.5 bg-emerald-600 hover:bg-emerald-700 text-white rounded-xl text-xs font-bold transition">Add</button>
                                </div>
                                <div id="payment-list" class="space-y-2.5"></div>
                            </div>

                            <div class="bg-white p-5 sm:p-6 rounded-2xl border border-indigo-200/80 shadow-xs space-y-4">
                                <div class="flex items-center justify-between">
                                    <div class="flex items-center gap-3">
                                        <span class="p-2.5 bg-indigo-50 text-indigo-600 rounded-xl"><i data-lucide="gift" class="w-5 h-5"></i></span>
                                        <div>
                                            <h4 class="text-sm font-bold text-slate-900">Free Trial Mode</h4>
                                            <p class="text-xs text-slate-500">Allow users to test VPN before buying</p>
                                        </div>
                                    </div>
                                    <input type="checkbox" id="conf-trial" class="w-5 h-5 text-indigo-600 rounded focus:ring-indigo-500 border-slate-300">
                                </div>
                                <div class="grid grid-cols-2 gap-4 pt-2">
                                    <div>
                                        <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Trial Days</label>
                                        <input type="number" id="conf-trial-days" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="1">
                                    </div>
                                    <div>
                                        <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Trial Data (GB)</label>
                                        <input type="number" id="conf-trial-gb" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="1" step="0.1">
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>
                </div>

                <div id="view-codes" class="view-section hidden space-y-6">
                    <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                        <h4 class="text-sm font-bold text-slate-900">Code အသစ်ထုတ်ရန်</h4>
                        <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
                            <div>
                                <label for="code-gb" class="block text-xs font-bold text-slate-500 mb-1">Data (GB)</label>
                                <input id="code-gb" type="number" min="0.1" step="0.1" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none">
                            </div>
                            <div>
                                <label for="code-days" class="block text-xs font-bold text-slate-500 mb-1">သက်တမ်း (ရက်)</label>
                                <input id="code-days" type="number" min="1" step="1" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none">
                            </div>
                            <div>
                                <label for="code-expires" class="block text-xs font-bold text-slate-500 mb-1">Code ကုန်ဆုံးရက်</label>
                                <input id="code-expires" type="date" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none">
                            </div>
                            <div>
                                <label for="code-count" class="block text-xs font-bold text-slate-500 mb-1">အရေအတွက်</label>
                                <input id="code-count" type="number" min="1" max="100" value="1" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none">
                            </div>
                        </div>
                        <button id="code-create-btn" onclick="createCodes()" class="w-full sm:w-auto px-5 py-2.5 bg-indigo-600 hover:bg-indigo-700 text-white rounded-xl text-xs font-bold">Code ထုတ်မည်</button>
                        <p class="text-[11px] text-slate-400">Code တစ်ခုကို တစ်ကြိမ်သာ သုံးနိုင်ပါသည်။ ကုန်ဆုံးရက် ညသန်းခေါင် (မြန်မာစံတော်ချိန်) အထိ သုံးနိုင်ပါသည်။</p>
                    </div>
                    <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-3">
                        <div class="flex items-center justify-between gap-3">
                            <h4 class="text-sm font-bold text-slate-900">Code စာရင်း</h4>
                            <button onclick="copyUnusedCodes()" class="px-3 py-2 bg-slate-100 text-slate-700 rounded-xl text-xs font-bold">မသုံးရသေးသမျှ Copy</button>
                        </div>
                        <div id="code-tags" class="flex flex-wrap gap-2"></div>
                        <div id="code-list" class="space-y-2"></div>
                    </div>
                </div>

                <!-- VIEW 6: BACKUP & RESTORE -->
                <div id="view-history" class="view-section hidden space-y-4">
                    <div class="bg-white p-4 rounded-2xl border border-slate-200/80 space-y-3">
                        <div class="grid grid-cols-1 sm:grid-cols-3 gap-2">
                            <select id="history-type" onchange="renderHistory()" class="border border-slate-200 rounded-xl px-3 py-2 text-sm">
                                <option value="">အားလုံး</option><option value="renew">သက်တမ်းတိုး / Top-Up</option><option value="new">Reseller Key အသစ်</option><option value="edit">GB ပြင်ဆင်</option><option value="balance">Reseller Balance</option>
                            </select>
                            <select id="history-reseller" onchange="renderHistory()" class="border border-slate-200 rounded-xl px-3 py-2 text-sm"></select>
                            <input id="history-search" oninput="renderHistory()" placeholder="Key အမည် / ID ရှာရန်" class="border border-slate-200 rounded-xl px-3 py-2 text-sm">
                        </div>
                        <div class="flex items-center justify-between gap-2">
                            <p id="history-count" class="text-xs text-slate-500"></p>
                            <button onclick="loadHistory()" class="px-3 py-1.5 bg-indigo-50 text-indigo-700 rounded-lg text-xs font-bold">Refresh</button>
                        </div>
                        <div id="history-list" class="space-y-2"></div>
                    </div>
                </div>

                <div id="view-backup" class="view-section hidden space-y-6">
                    <div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
                        <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                            <div class="flex items-center justify-between gap-3">
                                <div>
                                    <h4 class="text-sm font-bold text-slate-900">Auto Backup</h4>
                                    <p class="text-xs text-slate-500 mt-0.5">မြန်မာစံတော်ချိန် မနက် 2:00 တွင် Telegram Admin ထံ ပို့ပါမည်</p>
                                </div>
                                <input type="checkbox" id="conf-backup-enabled" class="w-5 h-5 shrink-0 text-indigo-600 rounded border-slate-300">
                            </div>
                            <div>
                                <label class="block text-xs font-bold text-slate-500 uppercase mb-1">ဘယ်နှစ်ရက်တစ်ကြိမ်</label>
                                <input type="number" id="conf-backup-days" min="1" max="365" step="1" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="1">
                                <p class="text-[11px] text-slate-400 mt-1">1 = နေ့တိုင်း၊ 7 = တစ်ပတ်တစ်ကြိမ်။ ပြောင်းပြီးရင် Save & Sync နှိပ်ပါ</p>
                            </div>
                            <p id="backup-last" class="text-xs text-slate-500"></p>
                        </div>

                        <div class="bg-white p-5 sm:p-6 rounded-2xl border border-slate-200/80 shadow-xs space-y-4">
                            <h4 class="text-sm font-bold text-slate-900">Backup ယူရန်</h4>
                            <button onclick="downloadBackup()" class="w-full bg-indigo-600 hover:bg-indigo-700 text-white py-2.5 rounded-xl text-xs font-bold">Download Backup (.json)</button>
                            <button onclick="telegramBackup()" id="btn-tg-backup" class="w-full bg-slate-900 hover:bg-slate-800 text-white py-2.5 rounded-xl text-xs font-bold">Telegram သို့ ပို့မည်</button>
                            <div class="pt-4 border-t border-slate-100 space-y-3">
                                <h4 class="text-sm font-bold text-red-700">Restore</h4>
                                <p class="text-xs text-slate-500">Telegram သို့မဟုတ် Web မှ ယူထားသော .json ဖိုင်ကို ရွေးပါ။ လက်ရှိ data များကို အစားထိုးပါမည်။</p>
                                <input type="file" id="restore-file" accept=".json,application/json" class="w-full text-xs">
                                <button onclick="restoreBackup()" id="btn-restore" class="w-full bg-red-600 hover:bg-red-700 text-white py-2.5 rounded-xl text-xs font-bold">Restore Data</button>
                            </div>
                        </div>
                    </div>
                </div>

            </main>
        </div>
    </div>

    <!-- CREATE / EDIT KEY MODAL -->
    <div id="modal-overlay" class="fixed inset-0 bg-slate-900/60 hidden z-50 flex items-center justify-center p-4 backdrop-blur-xs opacity-0 modal">
        <div class="bg-white rounded-3xl shadow-2xl w-full max-w-md transform transition-all scale-95 overflow-hidden" id="modal-content">
            <div class="p-6 border-b border-slate-100 flex justify-between items-center bg-slate-50/70">
                <h3 class="text-lg font-bold text-slate-900 flex items-center gap-2">
                    <span class="p-2 bg-indigo-100 text-indigo-600 rounded-xl"><i data-lucide="key" class="w-4 h-4"></i></span>
                    <span id="modal-title">Manage Access Key</span>
                </h3>
                <button onclick="closeModal()" class="p-2 text-slate-400 hover:text-slate-600 hover:bg-slate-200/70 rounded-xl transition"><i data-lucide="x" class="w-5 h-5"></i></button>
            </div>
            <form id="key-form" class="p-6 space-y-5">
                <input type="hidden" id="key-id">
                <input type="hidden" id="key-server-url"> 
                <div id="server-select-div">
                    <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">Target Server</label>
                    <select id="server-select" class="w-full p-3 bg-slate-50 border border-slate-200 rounded-xl outline-none text-sm font-medium focus:bg-white focus:ring-2 focus:ring-indigo-500"></select>
                </div>

                <div>
                    <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">Key Name</label>
                    <input type="text" id="key-name" class="w-full p-3 bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none transition text-sm" placeholder="e.g. Mg Mg" required>
                </div>

                <div id="topup-container" class="hidden">
                    <label for="topup-mode" class="bg-indigo-50/80 p-3.5 rounded-xl border border-indigo-100 flex items-center cursor-pointer">
                        <input type="checkbox" id="topup-mode" class="w-5 h-5 text-indigo-600 rounded focus:ring-indigo-500 border-gray-300">
                        <span class="ml-3 block text-sm font-bold text-indigo-900">Restart & Top Up (Used 0 B၊ Limit = အပေါ်က GB)</span>
                    </label>
                    <p class="text-[11px] text-slate-500 mt-1.5 ml-1">* GB မပေါင်းဘဲ ရက်သီးသန့်ပဲ တိုးလိုပါက အမှန်ခြစ် မခြစ်ဘဲ Expiry Date ကိုသာ ပြောင်းပြီး Save နှိပ်ပါ</p>
                </div>

                <div class="grid grid-cols-2 gap-4">
                    <div>
                        <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">Data Limit</label>
                        <div class="flex rounded-xl overflow-hidden border border-slate-200 bg-slate-50 focus-within:bg-white focus-within:ring-2 focus:ring-indigo-500">
                            <input type="number" id="key-limit" class="w-full p-3 bg-transparent outline-none text-sm" placeholder="Unlimited" min="0.1" step="0.1">
                            <select id="key-unit" class="bg-slate-100 border-l border-slate-200 px-2.5 text-xs font-bold text-slate-600 outline-none">
                                <option value="GB">GB</option>
                                <option value="MB">MB</option>
                            </select>
                        </div>
                    </div>
                    <div>
                        <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">Expiry Date</label>
                        <input type="date" id="key-expire" class="w-full p-3 bg-slate-50 border border-slate-200 rounded-xl focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none text-sm text-slate-700">
                    </div>
                </div>

                <div class="pt-2">
                    <button type="submit" id="save-btn" class="w-full bg-indigo-600 hover:bg-indigo-700 text-white py-3.5 rounded-xl font-bold shadow-lg shadow-indigo-600/25 transition flex justify-center items-center">Save Key</button>
                </div>
            </form>
        </div>
    </div>

    <!-- TOAST NOTIFICATION -->
    <div id="toast" class="fixed bottom-5 right-5 bg-slate-900 text-white px-5 py-3.5 rounded-2xl shadow-2xl transform translate-y-28 transition-transform duration-300 flex items-center z-[70] max-w-sm border border-slate-700/60">
        <div id="toast-icon" class="mr-3 text-emerald-400"></div>
        <div>
            <h4 class="font-bold text-sm" id="toast-title">Success</h4>
            <p class="text-xs text-slate-300 mt-0.5" id="toast-msg">Completed.</p>
        </div>
    </div>

    <script>
        const nodeApi = '/api';
        const tg = window.Telegram && window.Telegram.WebApp;
        if (tg && tg.initData) {
            tg.ready();
            tg.expand();
            if (history.length > 1) { tg.BackButton.show(); tg.BackButton.onClick(() => history.back()); }
        }
        let serverList = []; 
        let globalAllKeys = []; 
        let globalUsageMap = {};
        let globalOffsets = {};
        function offsetOf(url, id) {
            const v = globalOffsets[`${String(url).replace(/\/$/, '')}|${id}`];
            return (v !== undefined ? v : globalOffsets[id]) || 0;
        }
        let refreshInterval;
        let payments = [], plans = [], resellerPlans = [], resellers = [], domainMap = [];
        let resellerBase = [];
        let botToken = '', currentPort = 80;
        let editingResellerIndex = -1;
        let expandedReseller = -1;
        let editingServerIndex = -1;

        const pageMeta = {
            dashboard: { title: 'Dashboard & Keys', subtitle: 'Monitor active keys, traffic usage, and node status', isSettings: false },
            server:    { title: 'Servers & Security', subtitle: 'Manage Outline API endpoints, Hiddify profile settings, Mini Web URL, and domains', isSettings: true },
            bot:       { title: 'Telegram Bot Config', subtitle: 'Configure bot token, admin IDs, welcome messages, and menu buttons', isSettings: true },
            reseller:  { title: 'Reseller Management', subtitle: 'Manage reseller accounts, wallet balances, and wholesale plans', isSettings: true },
            plans:     { title: 'Shop, Plans & Payments', subtitle: 'Set customer VPN packages, payment wallets, and free trial rules', isSettings: true },
            history: { title: 'Topup History', subtitle: 'Top-up and balance records' },
            codes:     { title: 'Redeem Codes', subtitle: 'Single-use codes with data and days', isSettings: false },
            backup:    { title: 'Backup & Restore', subtitle: 'Auto backup schedule, download, and restore', isSettings: true }
        };

        function showSessionWarning(customMsg = "Could not load config from VPS — Logout လုပ်ပြီး Login ပြန်ဝင်ပါ") {
            const banner = document.getElementById('session-warning-banner');
            if (banner) banner.classList.remove('hidden');
            showToast("Session Error", customMsg, "error");
            lucide.createIcons();
        }

        async function callOutlineProxy(serverUrl, endpoint, method = 'GET', data = null) {
            const res = await fetch(`${nodeApi}/outline-proxy`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ serverUrl, endpoint, method, data })
            });
            if (res.status === 401) {
                showSessionWarning("Session သက်တမ်းကုန်သွားပါသည် — Logout လုပ်ပြီး Login ပြန်ဝင်ပါ");
                throw new Error('Unauthorized. Please logout and login again.');
            }
            if (!res.ok) {
                const err = await res.json().catch(() => ({}));
                throw new Error(err.error || 'Proxy request failed');
            }
            return await res.json();
        }

        document.addEventListener('DOMContentLoaded', async () => {
            lucide.createIcons();
            try {
                const res = await fetch(`${nodeApi}/auth-status`);
                if (!res.ok) {
                    if (res.status === 401) {
                        sessionStorage.removeItem('panel_logged_in');
                        showAuthForm('form-user-login', 'Session expired — Please login again');
                        return;
                    }
                    throw new Error('Backend error');
                }
                const status = await res.json();
                if (status.hasAccount) {
                    if (status.authenticated) {
                        showMainApp();
                        fetchServerConfig().then(() => { startAutoRefresh(); });
                    } else {
                        showAuthForm('form-user-login', 'Sign in with your Admin Username & Password');
                    }
                } else {
                    showAuthForm('form-api-verify', 'Enter your Outline API URL to initialize panel');
                }
            } catch (e) {
                showAuthForm('form-api-verify', 'Cannot connect to VPS Backend (/api)');
            }
        });

        function showAuthForm(formId, subtitleText) {
            document.getElementById('form-api-verify').classList.add('hidden');
            document.getElementById('form-setup-account').classList.add('hidden');
            document.getElementById('form-user-login').classList.add('hidden');
            document.getElementById(formId).classList.remove('hidden');
            document.getElementById('auth-subtitle').textContent = subtitleText;
            lucide.createIcons();
        }

        async function verifyInitialApi(e) {
            e.preventDefault();
            const apiUrl = document.getElementById('login-api-url').value.trim();
            const btn = document.getElementById('btn-verify-api');
            btn.disabled = true; btn.innerHTML = '<span>Verifying...</span>';
            try {
                const res = await fetch(`${nodeApi}/verify-initial-api`, {
                    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ apiUrl })
                });
                const data = await res.json();
                if (!res.ok) throw new Error(data.error || 'Verification failed');
                if (data.hasAccount) showAuthForm('form-user-login', 'Sign in with your Admin Username & Password');
                else showAuthForm('form-setup-account', 'Create your Admin Username & Password');
            } catch (err) {
                showToast("Access Denied", err.message, "error");
            } finally {
                btn.disabled = false; btn.innerHTML = '<span>Verify API Key</span><i data-lucide="arrow-right" class="w-4 h-4"></i>';
                lucide.createIcons();
            }
        }

        async function setupAdminAccount(e) {
            e.preventDefault();
            const username = document.getElementById('setup-username').value.trim();
            const password = document.getElementById('setup-password').value.trim();
            const btn = document.getElementById('btn-setup-acc');
            btn.disabled = true;
            try {
                const res = await fetch(`${nodeApi}/setup-credentials`, {
                    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ username, password })
                });
                const data = await res.json();
                if (!res.ok) throw new Error(data.error || 'Setup failed');
                sessionStorage.setItem('panel_logged_in', 'true');
                showMainApp();
                await fetchServerConfig();
                startAutoRefresh();
                showToast("Welcome", "Admin account created & saved on VPS!");
            } catch (err) {
                showToast("Error", err.message, "error"); btn.disabled = false;
            }
        }

        async function loginWithCredentials(e) {
            e.preventDefault();
            const username = document.getElementById('login-username').value.trim();
            const password = document.getElementById('login-password').value.trim();
            const btn = document.getElementById('btn-user-login');
            btn.disabled = true; btn.innerHTML = '<span>Logging in...</span>';
            try {
                const res = await fetch(`${nodeApi}/panel-login`, {
                    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ username, password })
                });
                const data = await res.json();
                if (!res.ok) throw new Error(data.error || 'Login failed');
                sessionStorage.setItem('panel_logged_in', 'true');
                showMainApp();
                await fetchServerConfig();
                startAutoRefresh();
            } catch (err) {
                showToast("Login Failed", err.message, "error");
            } finally {
                btn.disabled = false; btn.innerHTML = '<span>Login Panel</span><i data-lucide="log-in" class="w-4 h-4"></i>';
                lucide.createIcons();
            }
        }

        async function updatePanelCredentials() {
            const currentPassword = document.getElementById('sec-curr-pass').value.trim();
            const newUsername = document.getElementById('sec-new-user').value.trim();
            const newPassword = document.getElementById('sec-new-pass').value.trim();
            if (!currentPassword || !newUsername || !newPassword) return showToast("Missing Info", "အကွက်အားလုံး ပြည့်စုံအောင် ဖြည့်ပါ", "warn");

            const btn = document.getElementById('btn-change-creds');
            btn.disabled = true; btn.textContent = "Updating...";
            try {
                const res = await fetch(`${nodeApi}/change-credentials`, {
                    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ currentPassword, newUsername, newPassword })
                });
                const data = await res.json();
                if (!res.ok) throw new Error(data.error || "Update failed");
                document.getElementById('sec-curr-pass').value = '';
                document.getElementById('sec-new-user').value = '';
                document.getElementById('sec-new-pass').value = '';
                showToast("Updated", "Username & Password ပြောင်းလဲပြီးပါပြီ (Browser အားလုံးတွင် အကျုံးဝင်သည်)");
            } catch (err) {
                showToast("Error", err.message, "error");
            } finally {
                btn.disabled = false; btn.textContent = "Update Login Username & Password";
            }
        }

        function showMainApp() {
            document.getElementById('login-section').classList.add('hidden');
            document.getElementById('app-layout').classList.remove('hidden');
        }

        function disconnect() {
            sessionStorage.removeItem('panel_logged_in');
            localStorage.removeItem('outline_connected');
            if(refreshInterval) clearInterval(refreshInterval);
            location.reload();
        }

        function openDrawer() {
            const drawer = document.getElementById('menu-drawer');
            const backdrop = document.getElementById('drawer-backdrop');
            backdrop.classList.remove('hidden');
            setTimeout(() => { backdrop.classList.remove('opacity-0'); drawer.classList.remove('-translate-x-full'); }, 10);
        }

        function closeDrawer() {
            const drawer = document.getElementById('menu-drawer');
            const backdrop = document.getElementById('drawer-backdrop');
            drawer.classList.add('-translate-x-full');
            backdrop.classList.add('opacity-0');
            setTimeout(() => backdrop.classList.add('hidden'), 300);
        }

        function navigate(viewId) {
            document.querySelectorAll('.nav-item').forEach(el => el.classList.remove('active'));
            const activeNav = document.getElementById('nav-' + viewId);
            if(activeNav) activeNav.classList.add('active');

            document.querySelectorAll('.view-section').forEach(el => el.classList.add('hidden'));
            const targetView = document.getElementById('view-' + viewId);
            if(targetView) targetView.classList.remove('hidden');

            const tabs = document.querySelectorAll('#tabbar button');
            const match = document.querySelector(`#tabbar [data-tab="${viewId}"]`) || document.querySelector('#tabbar [data-tab="more"]');
            tabs.forEach(b => b.classList.toggle('on', b === match));
            window.scrollTo(0, 0);
            const meta = pageMeta[viewId] || pageMeta.dashboard;
            document.getElementById('page-title').textContent = meta.title;
            document.getElementById('page-subtitle').textContent = meta.subtitle;

            if (meta.isSettings) {
                document.getElementById('header-create-btn').classList.add('hidden');
                document.getElementById('header-save-btn').classList.remove('hidden');
            } else {
                document.getElementById('header-create-btn').classList.remove('hidden');
                document.getElementById('header-save-btn').classList.add('hidden');
            }
            if (viewId === 'backup') loadBackupStatus();
            if (viewId === 'codes') loadCodes();
            if (viewId === 'history') loadHistory();
            if (expandedReseller > -1) { expandedReseller = -1; renderResellers(); }
            closeDrawer();
            lucide.createIcons();
        }

        function showToast(title, msg, type = 'success') {
            const toast = document.getElementById('toast');
            const iconDiv = document.getElementById('toast-icon');
            document.getElementById('toast-title').textContent = title;
            document.getElementById('toast-msg').textContent = msg;
            let icon = 'check-circle'; let color = 'text-emerald-400';
            if(type === 'error') { icon = 'alert-circle'; color = 'text-red-400'; }
            else if (type === 'warn') { icon = 'shield-alert'; color = 'text-amber-400'; }
            iconDiv.innerHTML = `<i data-lucide="${icon}" class="w-5 h-5"></i>`;
            iconDiv.className = `mr-3 ${color}`;
            lucide.createIcons();
            toast.classList.remove('translate-y-28');
            setTimeout(() => toast.classList.add('translate-y-28'), 4500);
        }

        function formatAccessUrl(url) {
            if (!url) return url;
            try {
                const urlObj = new URL(url);
                const originalIp = urlObj.hostname;
                if (domainMap && domainMap.length > 0) {
                    const mapping = domainMap.find(m => m.ip === originalIp);
                    if (mapping && mapping.domain) return url.replace(originalIp, mapping.domain);
                }
                return url;
            } catch(e) { return url; }
        }

        function formatBytes(bytes) {
            if (!bytes || bytes === 0) return '0 B';
            const i = parseInt(Math.floor(Math.log(bytes) / Math.log(1024)));
            return (bytes / Math.pow(1024, i)).toFixed(2) + ' ' + ['B', 'KB', 'MB', 'GB', 'TB'][i];
        }

        const sleep = ms => new Promise(r => setTimeout(r, ms));

        // Backend restart ဖြစ်နေချိန် (502/503/504 သို့ network error) ဆိုရင် ခဏစောင့်ပြီး ပြန်ခေါ်မယ်
        async function fetchRetry(url, options, tries = 20) {
            for (let i = 1; ; i++) {
                try {
                    const res = await fetch(url, options);
                    if (![502, 503, 504].includes(res.status) || i >= tries) return res;
                } catch (e) {
                    if (i >= tries) throw e;
                }
                await sleep(1000);
            }
        }

        async function fetchServerConfig() {
            try {
                const res = await fetchRetry(`${nodeApi}/config`);
                if (res.status === 401) {
                    showSessionWarning("Session သက်တမ်းကုန်သွားပါသည် — Logout လုပ်ပြီး Login ပြန်ဝင်ပါ");
                    return false;
                }
                if(!res.ok) throw new Error("Failed");
                const config = await res.json();
                
                const banner = document.getElementById('session-warning-banner');
                if (banner) banner.classList.add('hidden');

                if (config.panel_user) document.getElementById('sec-new-user').value = config.panel_user;
                document.getElementById('conf-shop-title').value = config.shop_title || 'UK OUTLINE VPN';
                document.getElementById('conf-sub-domain').value = config.sub_domain || '';
                document.getElementById('conf-mini-app-url').value = config.mini_app_url || '';
                document.getElementById('conf-currency-symbol').value = config.currency_symbol || 'Ks';
                document.getElementById('conf-currency-position').value = config.currency_position === 'before' ? 'before' : 'after';
                document.getElementById('conf-mini-language').value = config.mini_default_language === 'en' ? 'en' : 'my';

                try {
                    const offRes = await fetch(`${nodeApi}/offsets`);
                    if (offRes.ok) globalOffsets = await offRes.json();
                } catch(e) {}

                let rawUrls = config.api_urls || [];
                serverList = [];
                rawUrls.forEach(item => {
                    if(typeof item === 'string') serverList.push({ name: "Server", url: item });
                    else serverList.push(item);
                });
                renderServerList();
                updateFilterOptions(); 

                payments = config.payments || [];
                plans = config.plans || [];
                resellerPlans = config.reseller_plans || [];
                resellerBase = config.resellers || [];
                resellers = resellerBase.map(r => ({ ...r, orig: r.username }));
                domainMap = config.domain_map || [];
                botToken = config.bot_token || '';
                currentPort = config.panel_port || 80;

                document.getElementById('conf-bot-token').value = config.bot_token || '';
                document.getElementById('conf-tg-id').value = config.admin_id || '';
                document.getElementById('conf-admin-user').value = config.admin_username || '';
                document.getElementById('conf-welcome').value = config.welcome_msg || '';
                document.getElementById('conf-panel-port').value = currentPort;
                document.getElementById('conf-trial').checked = config.trial_enabled !== false; 
                document.getElementById('conf-trial-days').value = config.trial_days || 1;
                document.getElementById('conf-trial-gb').value = config.trial_gb || 1;

                document.getElementById('conf-backup-enabled').checked = config.backup_enabled !== false;
                document.getElementById('conf-backup-days').value = config.backup_days || 1;

                const btns = config.buttons || {};
                document.getElementById('btn-trial').value = btns.trial || "🆓 Free Trial (အစမ်းသုံးရန်)";
                document.getElementById('btn-buy').value = btns.buy || "🛒 Buy Key (ဝယ်ယူရန်)";
                document.getElementById('btn-mykey').value = btns.mykey || "🔑 My Key (မိမိ Key ရယူရန်)";
                document.getElementById('btn-info').value = btns.info || "👤 Account Info (အကောင့်စစ်ရန်)";
                document.getElementById('btn-switch-server').value = btns.switch_server || "🔄 Switch Server";
                document.getElementById('btn-support').value = btns.support || "🆘 Support (ဆက်သွယ်ရန်)";
                document.getElementById('btn-restart').value = btns.restart || "🔄 Restart Bot";
                document.getElementById('btn-reseller').value = btns.reseller || "🤝 Reseller Login";
                
                document.getElementById('btn-resell-buy').value = btns.resell_buy || "🛒 Buy Stock";
                document.getElementById('btn-resell-create').value = btns.resell_create || "📦 Create User Key";
                document.getElementById('btn-resell-users').value = btns.resell_users || "👥 My Users";
                document.getElementById('btn-resell-extend').value = btns.resell_extend || "⏳ Extend User";
                document.getElementById('btn-resell-logout').value = btns.resell_logout || "🔙 Logout Reseller";
                
                renderButtonSwitches(config.buttons_off || []);
                loadBotTexts();
                renderPayments(); renderPlans(); renderResellerPlans(); renderResellers(); renderDomainMap();
                document.getElementById('server-count-badge').innerText = `${serverList.length} Servers`;
                return true;
            } catch(e) { 
                showSessionWarning("Could not load config from VPS — Logout လုပ်ပြီး Login ပြန်ဝင်ပါ");
                return false;
            }
        }

        function updateFilterOptions() {
            const select = document.getElementById('server-filter');
            const currentVal = select.value;
            select.innerHTML = '<option value="all">All Servers</option>';
            serverList.forEach(s => {
                const opt = document.createElement('option');
                opt.value = s.url; opt.text = s.name || "Server";
                select.appendChild(opt);
            });
            if ([...select.options].some(o => o.value === currentVal)) select.value = currentVal;
        }

        function timeAgo(ts) {
            if (!ts) return 'Never';
            const sec = Math.floor((Date.now() - ts) / 1000);
            if (sec < 60) return 'Just now';
            if (sec < 3600) return Math.floor(sec / 60) + ' min ago';
            if (sec < 86400) return Math.floor(sec / 3600) + ' hr ago';
            return Math.floor(sec / 86400) + ' day ago';
        }
        function isKeyEnded(k) {
            const name = k.name || '';
            const rawLimit = k.dataLimit ? k.dataLimit.bytes : 0;
            const rawUsage = globalUsageMap[`${k._serverUrl}::${k.id}`] || 0;
            const today = new Date().toISOString().split('T')[0];
            let exp = null;
            if (name.includes('|')) { const d = name.split('|').pop().trim(); if (/^\d{4}-\d{2}-\d{2}$/.test(d)) exp = d; }
            const blocked = (rawLimit > 0 && rawLimit <= 5000) || name.startsWith('🔴');
            return blocked || (exp && exp < today) || (rawLimit > 5000 && rawUsage >= rawLimit);
        }

        function applyFilter() {
            const filterVal = document.getElementById('server-filter').value;
            const searchVal = (document.getElementById('key-search').value || '').toLowerCase().trim();
            let filteredKeys = globalAllKeys;
            let totalBytes = 0;

            if (filterVal !== 'all') filteredKeys = filteredKeys.filter(k => k._serverUrl === filterVal);
            const statusVal = (document.getElementById('status-filter') || {}).value || 'all';
            if (statusVal === 'online') filteredKeys = filteredKeys.filter(k => k._online);
            else if (statusVal === 'offline') filteredKeys = filteredKeys.filter(k => !k._online);
            else if (statusVal === 'active') filteredKeys = filteredKeys.filter(k => !isKeyEnded(k));
            else if (statusVal === 'ended') filteredKeys = filteredKeys.filter(k => isKeyEnded(k));
            if (searchVal) {
                filteredKeys = filteredKeys.filter(k => 
                    (k.name || '').toLowerCase().includes(searchVal) || String(k.id).includes(searchVal)
                );
            }

            filteredKeys.forEach(k => {
                const compositeId = `${k._serverUrl}::${k.id}`;
                const rawUsage = globalUsageMap[compositeId] || 0; 
                let offset = offsetOf(k._serverUrl, k.id);
                if(rawUsage < offset) offset = 0;
                totalBytes += Math.max(0, rawUsage - offset);
            });

            document.getElementById('total-keys').textContent = filteredKeys.length;
            document.getElementById('total-usage').textContent = formatBytes(totalBytes);
            renderDashboard(filteredKeys, globalUsageMap);
        }
        
        function startAutoRefresh() {
            refreshData();
            refreshInterval = setInterval(() => refreshData(false), 5000);
        }

        async function refreshData(manual = false) {
            const syncIcon = document.getElementById('sync-icon');
            if(manual && syncIcon) syncIcon.classList.add('animate-spin');

            try {
                const [offRes, statusRes] = await Promise.all([
                    fetch(`${nodeApi}/offsets`),
                    fetch(`${nodeApi}/servers-status`)
                ]);
                if (offRes.status === 401 || statusRes.status === 401) {
                    showSessionWarning("Session သက်တမ်းကုန်သွားပါသည် — Logout လုပ်ပြီး Login ပြန်ဝင်ပါ");
                    return;
                }
                globalOffsets = await offRes.json();
                const results = await statusRes.json();

                let allKeys = [];
                globalUsageMap = {}; 
                const breakdown = document.getElementById('server-breakdown');
                breakdown.innerHTML = '';

                if (results.length === 0) {
                    breakdown.innerHTML = '<div class="text-xs text-slate-400">No servers added yet.</div>';
                }

                results.forEach((res, idx) => {
                    const srvName = res.name || "Server " + (idx+1);
                    if(res.online) {
                        const mappedKeys = (res.keys || []).map(k => ({
                            ...k, name: String(k.name || '').replace(/[<>"'`\\]/g, ''), _serverUrl: res.url, _serverName: srvName, _srvIndex: res.index
                        }));
                        allKeys = allKeys.concat(mappedKeys);
                        Object.entries(res.metrics || {}).forEach(([k, v]) => { 
                            globalUsageMap[`${res.url}::${k}`] = v; 
                        });
                        breakdown.innerHTML += `
                            <div class="flex justify-between items-center text-xs">
                                <span class="font-medium text-slate-600 truncate max-w-[140px]" title="${srvName}">${srvName}</span>
                                <span class="font-bold bg-emerald-50 text-emerald-700 px-2 py-0.5 rounded-md">${mappedKeys.length} keys</span>
                            </div>`;
                    } else {
                        breakdown.innerHTML += `
                            <div class="flex justify-between items-center text-xs">
                                <span class="font-medium text-red-500 truncate max-w-[140px]" title="${srvName}">${srvName}</span>
                                <span class="font-bold bg-red-50 text-red-500 px-2 py-0.5 rounded-md">OFFLINE</span>
                            </div>`;
                    }
                });
                
                globalAllKeys = allKeys; 
                applyFilter();
            } catch(e) { console.error("Sync error:", e); }
            finally { if(manual && syncIcon) setTimeout(() => syncIcon.classList.remove('animate-spin'), 400); }
        }

        async function renderDashboard(keys, usageMap) {
            const list = document.getElementById('keys-list');
            list.innerHTML = '';
            if (keys.length === 0) {
                list.innerHTML = `<div class="col-span-full text-center py-12 bg-white rounded-2xl border border-dashed border-slate-300 text-slate-400 text-sm">No VPN keys found matching your filter.</div>`;
                return;
            }

            keys.sort((a,b) => parseInt(a.id) - parseInt(b.id));
            const today = new Date().toISOString().split('T')[0];

            for (const key of keys) {
                const serverUrl = key._serverUrl; 
                const compositeId = `${serverUrl}::${key.id}`;
                const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0; 
                const rawUsage = usageMap[compositeId] || 0;
                
                let offset = offsetOf(serverUrl, key.id);
                if(rawUsage < offset) offset = 0;
                
                const displayUsed = Math.max(0, rawUsage - offset);
                let displayLimit = rawLimit > 0 ? Math.max(0, rawLimit - offset) : 0;
                
                let fullName = key.name || 'No Name';
                let cleanDisplayName = fullName.split('|')[0].replace(/\[ID:\d+\]/g, '').trim();
                let rawNameForEdit = fullName.split('|')[0].trim();
                let expireDate = null;
                if (fullName.includes('|')) {
                    const parts = fullName.split('|');
                    const potentialDate = parts[parts.length - 1].trim();
                    if (/^\d{4}-\d{2}-\d{2}$/.test(potentialDate)) expireDate = potentialDate;
                }

                const isBlocked = (rawLimit > 0 && rawLimit <= 5000) || fullName.startsWith("🔴");
                const isExpired = expireDate && expireDate < today;
                const isDataExhausted = (rawLimit > 5000 && rawUsage >= rawLimit);
                
                let statusBadge, cardClass, progressBarColor, percentage = 0, switchState = true;
                if (isBlocked) {
                    switchState = false; percentage = 100; progressBarColor = 'bg-slate-300';
                    cardClass = 'border-slate-200/80 bg-slate-50/80 opacity-85';
                    statusBadge = isExpired
                        ? `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-amber-100 text-amber-700">Expired</span>`
                        : (isDataExhausted
                            ? `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-red-100 text-red-700">Data Full</span>`
                            : `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-slate-200 text-slate-600">Disabled</span>`);
                } else {
                    cardClass = 'border-slate-200/80 bg-white';
                    percentage = displayLimit > 0 ? Math.min((displayUsed / displayLimit) * 100, 100) : 8;
                    progressBarColor = percentage > 90 ? 'bg-amber-500' : (displayLimit > 0 ? 'bg-indigo-600' : 'bg-emerald-500');
                    statusBadge = `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-emerald-50 text-emerald-600">Active</span>`;
                }

                let finalAccessUrl = formatAccessUrl(key.accessUrl); 
                if(cleanDisplayName) finalAccessUrl = `${finalAccessUrl.split('#')[0]}#${encodeURIComponent(cleanDisplayName)}`;
                const hiddifySubUrl = key._subUrl || `${window.location.origin}/sub/${key._srvIndex || 0}/${key.id}`;
                const outlineCopyUrl = (key._ssconfUrl || finalAccessUrl).replace(/'/g, '%27');
                const limitText = displayLimit > 0 ? formatBytes(displayLimit) : 'Unlimited';
                const serverUrlEnc = encodeURIComponent(serverUrl);

                const card = document.createElement('div');
                card.className = `rounded-2xl shadow-xs border p-5 hover:shadow-md hover:border-indigo-200 transition-all flex flex-col justify-between ${cardClass}`;
                card.innerHTML = `
                    <div>
                        <div class="flex justify-between items-start gap-3 mb-4">
                            <div class="flex items-center min-w-0">
                                <div class="w-11 h-11 rounded-xl shrink-0 ${isBlocked ? 'bg-slate-200 text-slate-500' : 'bg-indigo-50 text-indigo-600'} font-bold flex items-center justify-center mr-3.5 text-sm">${key.id}</div>
                                <div class="min-w-0">
                                    <h4 class="font-bold text-slate-900 text-base leading-snug truncate" title="${fullName}">${cleanDisplayName}</h4>
                                    <div class="flex flex-wrap items-center gap-2 mt-1">
                                        ${statusBadge}
                                        <span class="text-[11px] font-semibold text-slate-400 bg-slate-100 px-1.5 py-0.5 rounded">${key._serverName}</span>
                                        ${expireDate ? `<span class="text-[11px] text-slate-400 font-medium">${expireDate}</span>` : ''}
                                        ${key._online
                                            ? `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-green-100 text-green-700 flex items-center gap-1"><span class="w-1.5 h-1.5 rounded-full bg-green-500 animate-pulse"></span>Online</span>`
                                            : `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-slate-100 text-slate-500">Offline</span>`}
                                    </div>
                                </div>
                            </div>
                            <button onclick="toggleKey('${key.id}', ${isBlocked}, '${serverUrlEnc}')" class="relative shrink-0 w-11 h-6 rounded-full transition-colors focus:outline-none ${switchState ? 'bg-emerald-500' : 'bg-slate-300'}">
                                <span class="inline-block w-4 h-4 transform rounded-full bg-white shadow transition-transform mt-1 ${switchState ? 'translate-x-5' : 'translate-x-1'}"></span>
                            </button>
                        </div>

                        <div class="text-[11px] text-slate-400 font-medium mb-2">Last online: <span class="${key._online ? 'text-green-600 font-bold' : 'text-slate-500'}">${key._online ? 'Now' : timeAgo(key._lastSeen)}</span>${key._lastSeen ? ' · ' + new Date(key._lastSeen).toLocaleString() : ''}</div>
                        <div class="mb-4">
                            <div class="flex justify-between text-xs mb-1.5 font-bold text-slate-500">
                                <span>${formatBytes(displayUsed)}</span>
                                <span>${limitText}</span>
                            </div>
                            <div class="w-full bg-slate-100 rounded-full h-2 overflow-hidden">
                                <div class="${progressBarColor} h-2 rounded-full transition-all duration-500" style="width: ${percentage}%"></div>
                            </div>
                        </div>
                    </div>

                    <div class="flex justify-between items-center pt-3.5 border-t border-slate-100 gap-2">
                        <div class="flex space-x-1 shrink-0">
                            <button onclick="editKey('${key.id}', '${rawNameForEdit.replace(/'/g, "\\'")}', '${expireDate || ''}', ${displayLimit}, '${serverUrlEnc}')" class="p-2 text-slate-400 hover:text-indigo-600 hover:bg-indigo-50 rounded-xl transition" title="Edit / Top-up"><i data-lucide="sliders-horizontal" class="w-4 h-4"></i></button>
                            <button onclick="deleteKey('${key.id}', '${serverUrlEnc}')" class="p-2 text-slate-400 hover:text-red-600 hover:bg-red-50 rounded-xl transition" title="Delete Key"><i data-lucide="trash-2" class="w-4 h-4"></i></button>
                        </div>
                        <div class="flex items-center gap-1.5">
                            <button onclick="copyKey('${outlineCopyUrl}', 'Outline Key Copied')" class="flex items-center px-2.5 py-2 bg-slate-900 hover:bg-indigo-600 text-white rounded-xl text-[11px] font-bold transition shadow-xs" title="Copy Outline ssconf:// Key">
                                <i data-lucide="copy" class="w-3 h-3 mr-1"></i> Outline
                            </button>
                            <button onclick="copyKey('${hiddifySubUrl}', 'Hiddify Link Copied')" class="flex items-center px-2.5 py-2 bg-purple-600 hover:bg-purple-700 text-white rounded-xl text-[11px] font-bold transition shadow-xs" title="Copy Hiddify Subscription Link">
                                <i data-lucide="smartphone" class="w-3 h-3 mr-1"></i> Hiddify
                            </button>
                        </div>
                    </div>`;
                list.appendChild(card);
            }
            lucide.createIcons();
        }

        async function toggleKey(id, isBlocked, serverUrlEnc) {
            const url = decodeURIComponent(serverUrlEnc);
            try {
                const r = await fetch(`${nodeApi}/toggle-key`, { method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({ serverUrl: url, keyId: id, enable: isBlocked }) });
                const out = await r.json().catch(() => ({}));
                if (!r.ok) throw new Error(out.error || 'Action failed');
                showToast(isBlocked ? "Enabled" : "Disabled", isBlocked ? "Key activated" : "Key blocked");
                refreshData();
            } catch(e) { showToast("Error", e.message || "Action failed", 'error'); }
        }

        async function deleteKey(id, serverUrlEnc) {
            const url = decodeURIComponent(serverUrlEnc);
            if(!confirm("Delete this VPN key permanently?")) return;
            try {
                await callOutlineProxy(url, `/access-keys/${id}`, 'DELETE');
                showToast("Deleted", "Key removed");
                refreshData();
            } catch(e) { showToast("Error", "Delete failed", 'error'); }
        }

        // *** SETTINGS CRUD LISTS ***
        function addPayment() { const name = document.getElementById('pay-name').value.trim(); const num = document.getElementById('pay-num').value.trim(); const owner = document.getElementById('pay-owner').value.trim(); if(!name || !num) return showToast("Info Missing", "Wallet & Number required", "warn"); payments.push({ name, num, owner }); renderPayments(); document.getElementById('pay-name').value = ''; document.getElementById('pay-num').value = ''; document.getElementById('pay-owner').value = ''; }
        function removePayment(index) { payments.splice(index, 1); renderPayments(); }
        function renderPayments() { const list = document.getElementById('payment-list'); list.innerHTML = ''; if(payments.length === 0) list.innerHTML = '<div class="text-center text-slate-400 text-xs py-3">No payment methods added.</div>'; payments.forEach((p, idx) => { const item = document.createElement('div'); item.className = 'flex justify-between items-center bg-slate-50 p-3 rounded-xl border border-slate-200/70'; item.innerHTML = `<div class="flex items-center space-x-3"><div class="bg-emerald-100 text-emerald-600 p-2 rounded-xl"><i data-lucide="wallet" class="w-4 h-4"></i></div><div><p class="text-sm font-bold text-slate-800">${p.name}</p><p class="text-xs text-slate-500 font-mono">${p.num} ${p.owner ? `(${p.owner})` : ''}</p></div></div><button onclick="removePayment(${idx})" class="p-1.5 text-slate-400 hover:text-red-500 rounded-lg"><i data-lucide="trash-2" class="w-4 h-4"></i></button>`; list.appendChild(item); }); lucide.createIcons(); }
        
        function addPlan() { const days = document.getElementById('plan-days').value; const gb = document.getElementById('plan-gb').value; const price = document.getElementById('plan-price').value; if(!days || !gb || !price) return showToast("Info Missing", "Fill all plan details", "warn"); plans.push({ days, gb, price }); renderPlans(); document.getElementById('plan-days').value = ''; document.getElementById('plan-gb').value = ''; document.getElementById('plan-price').value = ''; }
        function removePlan(index) { plans.splice(index, 1); renderPlans(); }
        function renderPlans() { const list = document.getElementById('plan-list'); list.innerHTML = ''; if(plans.length === 0) list.innerHTML = '<div class="text-center text-slate-400 text-xs py-3">No plans added.</div>'; plans.forEach((p, idx) => { const item = document.createElement('div'); item.className = 'flex justify-between items-center bg-slate-50 p-3 rounded-xl border border-slate-200/70'; item.innerHTML = `<div class="flex items-center space-x-3 w-full"><div class="bg-blue-100 text-blue-600 p-2 rounded-xl shrink-0"><i data-lucide="zap" class="w-4 h-4"></i></div><div class="flex justify-between w-full pr-4 text-sm"><span class="font-bold text-slate-800">${p.days} Days</span><span class="font-semibold text-slate-600">${p.gb}</span><span class="font-bold text-emerald-600">${p.price} Ks</span></div></div><button onclick="removePlan(${idx})" class="p-1.5 text-slate-400 hover:text-red-500 shrink-0"><i data-lucide="trash-2" class="w-4 h-4"></i></button>`; list.appendChild(item); }); lucide.createIcons(); }

        function addServer() {
            const name = document.getElementById('new-server-name').value.trim();
            const url = document.getElementById('new-server-url').value.trim();
            if(!url) return showToast("Missing", "API URL is required", "warn");
            const country = document.getElementById('new-server-country').value;
            if(!country) return showToast("Missing", "Country ရွေးပါ", "warn");
            if (editingServerIndex > -1) {
                serverList[editingServerIndex] = { country: country, name: name || "Server", url: url, enabled: serverList[editingServerIndex].enabled !== false };
                editingServerIndex = -1;
                document.getElementById('btn-add-server').innerText = "Add Server";
                document.getElementById('btn-cancel-server').classList.add('hidden');
                showToast("Updated", "Server updated (Click Save & Sync)");
            } else {
                serverList.push({ country: country, name: name || "Server", url: url, enabled: true });
                showToast("Added", "Server added (Click Save & Sync)");
            }
            renderServerList(); updateFilterOptions();
            document.getElementById('new-server-name').value = '';
            document.getElementById('new-server-url').value = '';
        }

        function editServer(index) {
            const s = serverList[index];
            document.getElementById('new-server-country').value = s.country || '';
            document.getElementById('new-server-name').value = s.name || '';
            document.getElementById('new-server-url').value = s.url || '';
            editingServerIndex = index;
            document.getElementById('btn-add-server').innerText = "Update Server";
            document.getElementById('btn-cancel-server').classList.remove('hidden');
            document.getElementById('new-server-url').focus();
            renderServerList();
        }

        function cancelEditServer() {
            editingServerIndex = -1;
            document.getElementById('new-server-name').value = '';
            document.getElementById('new-server-url').value = '';
            document.getElementById('btn-add-server').innerText = "Add Server";
            document.getElementById('btn-cancel-server').classList.add('hidden');
            renderServerList();
        }

        function toggleServer(index) {
            const s = serverList[index];
            s.enabled = (s.enabled === false);
            renderServerList();
            showToast(s.enabled ? "Sales ON" : "Sales OFF", `${s.name || 'Server'} — Telegram ${s.enabled ? 'ဝယ်ခွင့် ဖွင့်မည်' : 'ဝယ်ခွင့် ပိတ်မည်'} (Click Save & Sync)`, s.enabled ? 'success' : 'warn');
        }

        function removeServer(index) {
            serverList.splice(index, 1);
            if (editingServerIndex === index) cancelEditServer();
            else if (editingServerIndex > index) editingServerIndex--;
            renderServerList(); updateFilterOptions();
        }

        function renderServerList() {
            const list = document.getElementById('server-list-container');
            list.innerHTML = '';
            if(serverList.length === 0) {
                list.innerHTML = '<div class="text-center text-slate-400 text-xs py-3">No servers configured.</div>';
                return;
            }
            let lastCountry = null;
            const countryKey = s => s.country || '';
            serverList.map((s, idx) => [s, idx]).sort((a, b) => countryKey(a[0]).localeCompare(countryKey(b[0]))).forEach(([s, idx]) => {
                if (countryKey(s) !== lastCountry) {
                    lastCountry = countryKey(s);
                    const head = document.createElement('p');
                    head.className = 'text-sm font-bold text-slate-700 pt-2';
                    const opt = document.querySelector(`#new-server-country option[value="${lastCountry}"]`);
                    const count = serverList.filter(x => countryKey(x) === lastCountry).length;
                    head.textContent = `${lastCountry && opt ? opt.textContent : 'Country မရွေးရသေး'} (${count})`;
                    list.appendChild(head);
                }
                const salesOn = (s.enabled !== false);
                const isEditing = (idx === editingServerIndex);
                const item = document.createElement('div');
                item.className = `flex justify-between items-center p-3 rounded-xl border text-sm transition ${isEditing ? 'bg-indigo-50/70 border-indigo-400 ring-1 ring-indigo-400' : 'bg-slate-50 border-slate-200/70 hover:border-indigo-300'} ${salesOn ? '' : 'opacity-70'}`;
                item.innerHTML = `
                    <div onclick="editServer(${idx})" class="flex items-center gap-2.5 overflow-hidden flex-1 cursor-pointer group" title="Click to edit server">
                        <span class="bg-indigo-100 text-indigo-700 px-2.5 py-1 rounded-lg text-xs font-bold whitespace-nowrap group-hover:bg-indigo-600 group-hover:text-white transition">${s.name || "Server"}</span>
                        <span class="font-mono text-slate-600 group-hover:text-indigo-600 underline decoration-slate-300 group-hover:decoration-indigo-400 underline-offset-2 text-xs truncate">${s.url}</span>
                    </div>
                    <div class="flex items-center gap-1 ml-2 shrink-0">
                        <button onclick="toggleServer(${idx})" class="flex items-center gap-1.5 mr-1" title="Telegram ဝယ်ခွင့် ဖွင့်/ပိတ်">
                            <span class="text-[10px] font-bold ${salesOn ? 'text-emerald-600' : 'text-red-500'}">${salesOn ? 'SALES ON' : 'SALES OFF'}</span>
                            <span class="relative w-9 h-5 rounded-full transition-colors ${salesOn ? 'bg-emerald-500' : 'bg-slate-300'}">
                                <span class="absolute top-0.5 w-4 h-4 rounded-full bg-white shadow transition-transform ${salesOn ? 'translate-x-4' : 'translate-x-0.5'}"></span>
                            </span>
                        </button>
                        <button onclick="copyKey('${s.url.replace(/'/g, "\\'")}', 'API URL Copied')" class="p-1.5 text-slate-400 hover:text-emerald-600 hover:bg-emerald-50 rounded-lg transition" title="Copy API URL"><i data-lucide="copy" class="w-4 h-4"></i></button>
                        <button onclick="editServer(${idx})" class="p-1.5 text-slate-400 hover:text-indigo-600 hover:bg-indigo-50 rounded-lg transition" title="Edit Server"><i data-lucide="pencil" class="w-4 h-4"></i></button>
                        <button onclick="removeServer(${idx})" class="p-1.5 text-slate-400 hover:text-red-500 hover:bg-red-50 rounded-lg transition" title="Delete Server"><i data-lucide="trash-2" class="w-4 h-4"></i></button>
                    </div>`;
                list.appendChild(item);
            });
            lucide.createIcons();
        }

        function addDomainMap() { const ip = document.getElementById('map-ip').value.trim(); const domain = document.getElementById('map-domain').value.trim(); if(!ip || !domain) return showToast("Missing", "IP and Domain required", "warn"); domainMap.push({ ip, domain }); renderDomainMap(); document.getElementById('map-ip').value = ''; document.getElementById('map-domain').value = ''; }
        function removeDomainMap(index) { domainMap.splice(index, 1); renderDomainMap(); }
        function renderDomainMap() { const list = document.getElementById('domain-map-list'); list.innerHTML = ''; if(domainMap.length === 0) list.innerHTML = '<div class="text-center text-slate-400 text-xs py-3">No domain mappings added.</div>'; domainMap.forEach((m, idx) => { const item = document.createElement('div'); item.className = 'flex justify-between items-center bg-slate-50 p-3 rounded-xl border border-slate-200/70 text-sm'; item.innerHTML = `<div class="font-mono text-xs truncate"><span class="text-indigo-600 font-bold">${m.ip}</span> <span class="text-slate-400 mx-1">→</span> <span class="font-bold text-slate-700">${m.domain}</span></div><button onclick="removeDomainMap(${idx})" class="p-1.5 text-slate-400 hover:text-red-500 shrink-0"><i data-lucide="trash-2" class="w-4 h-4"></i></button>`; list.appendChild(item); }); lucide.createIcons(); }

        function addResellerPlan() { const days = document.getElementById('rplan-days').value; const gb = document.getElementById('rplan-gb').value; const price = document.getElementById('rplan-price').value; if(!days || !gb || !price) return showToast("Info Missing", "Fill all plan details", "warn"); resellerPlans.push({ days, gb, price }); renderResellerPlans(); document.getElementById('rplan-days').value = ''; document.getElementById('rplan-gb').value = ''; document.getElementById('rplan-price').value = ''; }
        function removeResellerPlan(index) { resellerPlans.splice(index, 1); renderResellerPlans(); }
        function renderResellerPlans() { const list = document.getElementById('rplan-list'); list.innerHTML = ''; if(resellerPlans.length === 0) list.innerHTML = '<div class="text-center text-slate-400 text-xs py-3">No reseller plans added.</div>'; resellerPlans.forEach((p, idx) => { const item = document.createElement('div'); item.className = 'flex justify-between items-center bg-purple-50/50 p-3 rounded-xl border border-purple-100'; item.innerHTML = `<div class="flex items-center space-x-3 w-full"><div class="bg-purple-100 text-purple-600 p-2 rounded-xl shrink-0"><i data-lucide="tag" class="w-4 h-4"></i></div><div class="flex justify-between w-full pr-4 text-sm"><span class="font-bold text-slate-800">${p.days} Days</span><span class="font-semibold text-slate-600">${p.gb}</span><span class="font-bold text-purple-600">${p.price} Ks</span></div></div><button onclick="removeResellerPlan(${idx})" class="p-1.5 text-slate-400 hover:text-red-500 shrink-0"><i data-lucide="trash-2" class="w-4 h-4"></i></button>`; list.appendChild(item); }); lucide.createIcons(); }

        function addReseller() { const u = document.getElementById('resell-user').value.trim(); const p = document.getElementById('resell-pass').value.trim(); const b = document.getElementById('resell-bal').value.trim(); if(!u || !b || (editingResellerIndex < 0 && p.length < 8) || (p && p.length < 8)) return showToast("Missing", "Username, balance နှင့် password အသစ် အနည်းဆုံး ၈ လုံး ထည့်ပါ", "warn"); if (editingResellerIndex > -1) { resellers[editingResellerIndex] = { orig: resellers[editingResellerIndex].orig, username: u, password: p, balance: parseInt(b) }; editingResellerIndex = -1; document.getElementById('btn-add-reseller').innerText = "Add"; showToast("Updated", p ? "Reseller updated; password changed" : "Reseller updated; existing password kept"); } else { resellers.push({ username: u, password: p, balance: parseInt(b) }); showToast("Added", "Reseller added"); } expandedReseller = -1; renderResellers(); document.getElementById('resell-user').value = ''; document.getElementById('resell-pass').value = ''; document.getElementById('resell-bal').value = ''; document.getElementById('resell-pass').placeholder = 'New password (min 8 characters)'; }
        function editReseller(index) { const r = resellers[index]; document.getElementById('resell-user').value = r.username; document.getElementById('resell-pass').value = ''; document.getElementById('resell-pass').placeholder = 'Leave blank to keep current password'; document.getElementById('resell-bal').value = r.balance; editingResellerIndex = index; document.getElementById('btn-add-reseller').innerText = "Update"; }
        function removeReseller(index) { if(!confirm("Delete this reseller?")) return; resellers.splice(index, 1); expandedReseller = -1; renderResellers(); if(index === editingResellerIndex) { editingResellerIndex = -1; document.getElementById('btn-add-reseller').innerText = "Add"; document.getElementById('resell-user').value = ''; document.getElementById('resell-pass').value = ''; document.getElementById('resell-bal').value = ''; } }
        function toggleReseller(index) { expandedReseller = expandedReseller === index ? -1 : index; renderResellers(); }
        function renderResellers() {
            const list = document.getElementById('reseller-list');
            list.innerHTML = '';
            if (resellers.length === 0) list.innerHTML = '<div class="text-center text-slate-400 text-xs py-3">No resellers added.</div>';
            resellers.forEach((r, idx) => {
                const open = idx === expandedReseller;
                const item = document.createElement('div');
                item.className = 'bg-slate-50 p-3 rounded-xl border border-slate-200/70';
                item.innerHTML = `<div onclick="toggleReseller(${idx})" class="flex justify-between items-center cursor-pointer">
                        <div class="flex items-center space-x-3"><div class="bg-purple-100 text-purple-600 p-2 rounded-xl"><i data-lucide="user-check" class="w-4 h-4"></i></div><p class="text-sm font-bold text-slate-800">${r.username}</p></div>
                        <i data-lucide="${open ? 'chevron-up' : 'chevron-down'}" class="w-4 h-4 text-slate-400"></i>
                    </div>` + (open ? `<div class="flex justify-between items-center gap-2 mt-3 pt-3 border-t border-slate-200">
                        <p class="text-xs text-slate-500 font-mono">Password: ${r.password_set ? 'Set (hidden)' : 'Not set'} | Bal: <span class="text-emerald-600 font-bold">${r.balance} Ks</span></p>
                        <div class="flex space-x-1 shrink-0"><button onclick="editReseller(${idx})" class="p-2 text-slate-400 hover:text-indigo-600 hover:bg-indigo-50 rounded-lg transition"><i data-lucide="pencil" class="w-4 h-4"></i></button><button onclick="removeReseller(${idx})" class="p-2 text-slate-400 hover:text-red-500 hover:bg-red-50 rounded-lg transition"><i data-lucide="trash-2" class="w-4 h-4"></i></button></div>
                    </div>` : '');
                list.appendChild(item);
            });
            lucide.createIcons();
        }

        function copyPaymentInfo() {
            if (!payments || payments.length === 0) return showToast("Empty", "No payment methods to copy", "warn");
            const text = payments.map(p => `${p.name}: ${p.num}${p.owner ? ' (' + p.owner + ')' : ''}`).join('\n');
            copyKey(text, 'Payment Info Copied');
        }

        async function saveGlobalSettings() {
            const btn = document.getElementById('header-save-btn');
            const originalHTML = btn.innerHTML;
            btn.innerHTML = `<span>Saving...</span>`; btn.disabled = true;

            const newPort = document.getElementById('conf-panel-port').value;
            const payload = {
                api_urls: serverList,
                backup_enabled: document.getElementById('conf-backup-enabled').checked,
                backup_days: Math.min(365, Math.max(1, parseInt(document.getElementById('conf-backup-days').value, 10) || 1)),
                shop_title: document.getElementById('conf-shop-title').value.trim(),
                sub_domain: document.getElementById('conf-sub-domain').value.trim(),
                mini_app_url: document.getElementById('conf-mini-app-url').value.trim(),
                currency_symbol: (document.getElementById('conf-currency-symbol').value.trim() || 'Ks').slice(0, 8),
                currency_position: document.getElementById('conf-currency-position').value === 'before' ? 'before' : 'after',
                mini_default_language: document.getElementById('conf-mini-language').value === 'en' ? 'en' : 'my',
                bot_token: document.getElementById('conf-bot-token').value,
                admin_id: document.getElementById('conf-tg-id').value,
                admin_username: document.getElementById('conf-admin-user').value,
                domain_map: domainMap, 
                welcome_msg: document.getElementById('conf-welcome').value,
                trial_enabled: document.getElementById('conf-trial').checked,
                trial_days: parseInt(document.getElementById('conf-trial-days').value) || 1,
                trial_gb: parseFloat(document.getElementById('conf-trial-gb').value) || 1,
                buttons: {
                    trial: document.getElementById('btn-trial').value,
                    buy: document.getElementById('btn-buy').value,
                    mykey: document.getElementById('btn-mykey').value,
                    info: document.getElementById('btn-info').value,
                    switch_server: document.getElementById('btn-switch-server').value,
                    support: document.getElementById('btn-support').value,
                    restart: document.getElementById('btn-restart').value,
                    reseller: document.getElementById('btn-reseller').value,
                    resell_buy: document.getElementById('btn-resell-buy').value,
                    resell_create: document.getElementById('btn-resell-create').value,
                    resell_users: document.getElementById('btn-resell-users').value,
                    resell_extend: document.getElementById('btn-resell-extend').value,
                    resell_logout: document.getElementById('btn-resell-logout').value
                },
                buttons_off: buttonsOff(),
                ...(botTextsLoaded ? { texts: collectBotTexts() } : {}),
                payments: payments, plans: plans, reseller_plans: resellerPlans, resellers: resellers, reseller_base: resellerBase
            };

            try {
                const res = await fetchRetry(`${nodeApi}/update-config`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
                if (res.status === 401) {
                    showSessionWarning("Session သက်တမ်းကုန်သွားပါသည် — Logout လုပ်ပြီး Login ပြန်ဝင်ပါ");
                    btn.innerHTML = originalHTML; btn.disabled = false; return;
                }
                if(res.ok) { 
                    showToast("Saved & Synced", "Settings updated on VPS"); 
                    // Bot restart (~1s အကြာမှာ စတင်) ပြီးအောင် စောင့်မယ်
                    await sleep(2500);
                    await fetchRetry(`${nodeApi}/auth-status`);
                    if(newPort && newPort != currentPort) {
                        const portRes = await fetchRetry(`${nodeApi}/change-port`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ port: newPort }) });
                        if (!portRes.ok) {
                            showToast("Error", "Failed to change port", "error");
                            btn.innerHTML = originalHTML; btn.disabled = false; return;
                        }
                        showToast("Port Changed", `Moved to port ${newPort}. Reloading...`);
                        setTimeout(() => { window.location.port = newPort; }, 2000);
                    } else { 
                        await fetchServerConfig();
                        refreshData();
                        btn.innerHTML = originalHTML; btn.disabled = false;
                    } 
                } else { throw new Error("API Error"); }
            } catch (error) { 
                showToast("Save Failed", "VPS ကို ချိတ်မရပါ — ခဏနေပြီး Save ပြန်နှိပ်ပါ", "error");
                btn.innerHTML = originalHTML; btn.disabled = false;
            }
        }

        // *** BACKUP & RESTORE ***
        const SWITCH_BUTTONS = ['trial', 'buy', 'mykey', 'info', 'switch_server', 'support', 'reseller', 'resell_buy', 'resell_create', 'resell_users', 'resell_extend', 'restart'];
        const buttonInput = key => document.getElementById('btn-' + key.replace(/_/g, '-'));
        let botTextsLoaded = false;

        function renderButtonSwitches(off) {
            SWITCH_BUTTONS.forEach(key => {
                const input = buttonInput(key);
                let box = document.getElementById('on-' + key);
                if (!box) {
                    const row = document.createElement('div');
                    row.className = 'flex items-center gap-2' + (input.classList.contains('sm:col-span-2') ? ' sm:col-span-2' : '');
                    input.parentNode.insertBefore(row, input);
                    row.appendChild(input);
                    input.classList.add('flex-1', 'min-w-0');
                    row.insertAdjacentHTML('beforeend', `
                        <label class="relative inline-flex shrink-0 cursor-pointer" title="ခလုတ် ဖွင့်/ပိတ်">
                            <input type="checkbox" role="switch" id="on-${key}" aria-label="${key} on/off" class="sr-only peer">
                            <span class="w-10 h-6 rounded-full bg-slate-300 peer-checked:bg-emerald-500 peer-focus-visible:ring-2 peer-focus-visible:ring-indigo-500 after:content-[''] after:absolute after:top-1 after:left-1 after:w-4 after:h-4 after:rounded-full after:bg-white after:transition-all peer-checked:after:translate-x-4"></span>
                        </label>`);
                    box = document.getElementById('on-' + key);
                    // Trial switch နှင့် Free Trial Mode သည် တစ်ခုတည်းဖြစ်ပါသည်
                    if (key === 'trial') {
                        const mode = document.getElementById('conf-trial');
                        box.addEventListener('change', () => { mode.checked = box.checked; });
                        mode.addEventListener('change', () => { box.checked = mode.checked; });
                    }
                }
                box.checked = key === 'trial' ? document.getElementById('conf-trial').checked : !off.includes(key);
            });
        }

        const buttonsOff = () => SWITCH_BUTTONS.filter(k => k !== 'trial' && document.getElementById('on-' + k) && !document.getElementById('on-' + k).checked);

        async function loadBotTexts() {
            const box = document.getElementById('bot-text-list');
            try {
                const list = await codeApi('/bot-texts');
                box.innerHTML = '';
                const groups = [
                    { id: 'admin_', title: '🛡️ Admin Panel စာသားများ' },
                    { id: 'reseller_', title: '🤝 Reseller Bot စာသားများ' },
                    { id: '', title: '🤖 အခြား Telegram Bot စာသားများ' }
                ];
                groups.forEach(group => {
                    const items = list.filter(t => group.id ? t.key.startsWith(group.id) : !t.key.startsWith('admin_') && !t.key.startsWith('reseller_'));
                    if (!items.length) return;
                    const section = document.createElement('section');
                    section.className = 'lg:col-span-2 bg-slate-50 border border-slate-200 rounded-xl p-3 space-y-3';
                    const heading = document.createElement('h5');
                    heading.className = 'text-sm font-extrabold text-slate-800';
                    heading.textContent = group.title;
                    section.appendChild(heading);
                    const grid = document.createElement('div');
                    grid.className = 'grid grid-cols-1 lg:grid-cols-2 gap-3';
                    items.forEach(t => {
                        const wrap = document.createElement('label');
                        wrap.className = 'block text-xs font-bold text-slate-500';
                        wrap.textContent = t.label;
                        const area = document.createElement('textarea');
                        area.dataset.textKey = t.key;
                        area.rows = 3;
                        area.value = t.value;
                        area.placeholder = t.def;
                        area.className = 'mt-1 w-full p-3 bg-white border border-slate-200 rounded-xl text-sm font-normal text-slate-900 outline-none';
                        wrap.appendChild(area);
                        grid.appendChild(wrap);
                    });
                    section.appendChild(grid);
                    box.appendChild(section);
                });
                botTextsLoaded = true;
            } catch (e) { botTextsLoaded = false; box.textContent = 'စာများ ဖတ်မရပါ — Backend installer အသစ်ကို run ပါ'; }
        }

        const collectBotTexts = () => Object.fromEntries([...document.querySelectorAll('[data-text-key]')].map(a => [a.dataset.textKey, a.value.trim()]));

        async function restartBot() {
            if (!confirm('Bot ကို Restart လုပ်မလား? (မသိမ်းရသေးသော ပြင်ဆင်ချက်များ ပါမသွားပါ)')) return;
            const btn = document.getElementById('btn-restart-bot');
            btn.disabled = true; btn.textContent = 'Restarting...';
            try {
                await codeApi('/restart-bot', {});
                await sleep(3000);
                const res = await fetchRetry(`${nodeApi}/auth-status`);
                if (!res.ok) throw new Error('Server ပြန်မတက်သေးပါ');
                showToast('Bot', 'Restart ပြီးပါပြီ');
            } catch (e) { showToast('Error', e.message, 'error'); }
            finally { btn.disabled = false; btn.textContent = 'Bot Restart'; }
        }

        let historyList = [];

        async function loadHistory() {
            try {
                historyList = await codeApi('/history');
                const sel = document.getElementById('history-reseller');
                const current = sel.value;
                sel.innerHTML = '';
                sel.add(new Option('Reseller အားလုံး', ''));
                [...new Set(historyList.map(h => h.reseller).filter(Boolean))].sort().forEach(r => sel.add(new Option(r, r)));
                sel.value = current;
                renderHistory();
            } catch (e) { document.getElementById('history-list').textContent = e.message; }
        }

        function renderHistory() {
            const val = id => document.getElementById(id).value;
            const esc = v => String(v ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
            const type = val('history-type'), reseller = val('history-reseller'), q = val('history-search').trim().toLowerCase();
            const rows = historyList.filter(h => (!type || h.type === type) && (!reseller || h.reseller === reseller)
                && (!q || `${h.key || ''} ${h.keyId || ''} ${h.actor || ''}`.toLowerCase().includes(q)));
            const names = { renew: 'Top-Up', new: 'Key အသစ်', edit: 'GB ပြင်ဆင်', balance: 'Balance' };
            const money = h => h.amount ? `<span class="${h.amount > 0 ? 'text-emerald-600' : 'text-red-600'} font-bold">${h.amount > 0 ? '+' : ''}${Number(h.amount)} Ks</span> (ကျန် ${Number(h.balance)} Ks)` : '';
            document.getElementById('history-count').textContent = `${rows.length} ခု${rows.length > 300 ? ' (နောက်ဆုံး ၃၀၀ ပြထားသည်)' : ''}`;
            document.getElementById('history-list').innerHTML = rows.slice(0, 300).map(h => `
                <div class="p-3 border border-slate-200 rounded-xl text-xs text-slate-600 space-y-1">
                    <div class="flex justify-between gap-2"><span class="font-bold text-indigo-700">${names[h.type] || esc(h.type)}</span><span class="text-slate-400">${esc(h.time)}</span></div>
                    ${h.type === 'balance'
                        ? `<p class="text-sm font-bold text-slate-900">${esc(h.reseller)}</p>`
                        : `<p class="text-sm font-bold text-slate-900 break-all">${esc(h.key)} <span class="text-slate-400 font-normal">#${esc(h.keyId)} · ${esc(h.server)}</span></p>
                           <p>📦 ${Number(h.gb)} GB${h.expire ? ` · 📅 ${esc(h.expire)}` : ''}</p>`}
                    ${h.amount ? `<p>${money(h)}</p>` : ''}
                    <p class="text-slate-500">👤 ${esc(h.actor)} · ${esc(h.via)}${h.code ? ` · ${esc(h.code)}` : ''}</p>
                </div>`).join('') || '<p class="py-6 text-center text-xs text-slate-400">မှတ်တမ်း မရှိသေးပါ</p>';
        }

        let redeemList = [];
        let codeFilter = 'all';

        async function codeApi(path, body) {
            const res = await fetch(`${nodeApi}${path}`, body ? { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) } : undefined);
            const data = await res.json().catch(() => ({}));
            if (!res.ok) throw new Error(data.error || 'Request failed');
            return data;
        }

        async function loadCodes() {
            const box = document.getElementById('code-list');
            try {
                redeemList = await codeApi('/redeem-codes');
                const tones = { unused: ['မသုံးရသေး', 'bg-emerald-100 text-emerald-700'], used: ['သုံးပြီး', 'bg-slate-200 text-slate-600'], expired: ['ကုန်ဆုံး', 'bg-amber-100 text-amber-700'] };
                const tags = { all: 'အားလုံး', unused: tones.unused[0], used: tones.used[0], expired: tones.expired[0] };
                document.getElementById('code-tags').innerHTML = Object.entries(tags).map(([key, label]) => `
                    <button onclick="codeFilter = '${key}'; loadCodes()" aria-pressed="${codeFilter === key}" class="px-3 py-1.5 rounded-full text-xs font-bold ${codeFilter === key ? 'bg-indigo-600 text-white' : 'bg-slate-100 text-slate-600'}">${label} (${redeemList.filter(c => key === 'all' || c.status === key).length})</button>`).join('');
                box.innerHTML = redeemList.filter(c => codeFilter === 'all' || c.status === codeFilter).map(c => `
                    <div class="flex flex-wrap items-center justify-between gap-2 p-3 border border-slate-200 rounded-xl">
                        <div class="min-w-0">
                            <p class="text-sm font-bold text-slate-900 select-all">${c.code}</p>
                            <p class="text-[11px] text-slate-500">${Number(c.gb)} GB, ${Number(c.days)} ရက်, ${c.expiresAt} အထိ${c.usedAt ? `<br>${c.usedAt} တွင် ID ${Number(c.usedBy)} သုံး` : ''}</p>
                        </div>
                        <div class="flex items-center gap-2">
                            <span class="px-2 py-1 rounded-lg text-[10px] font-bold ${tones[c.status][1]}">${tones[c.status][0]}</span>
                            ${c.status === 'unused' ? `<button onclick="copyKey('${c.code}')" class="px-3 py-1.5 bg-indigo-50 text-indigo-700 rounded-lg text-xs font-bold">Copy</button>` : ''}
                            <button onclick="deleteCode('${c.code}')" class="px-3 py-1.5 bg-red-50 text-red-600 rounded-lg text-xs font-bold">ဖျက်</button>
                        </div>
                    </div>`).join('') || '<p class="py-6 text-center text-xs text-slate-400">ဤအမျိုးအစားတွင် Code မရှိပါ</p>';
            } catch (e) { box.textContent = e.message; }
        }

        async function createCodes() {
            const val = id => document.getElementById(id).value;
            const btn = document.getElementById('code-create-btn');
            btn.disabled = true;
            try {
                const r = await codeApi('/redeem-codes', { gb: Number(val('code-gb')), days: Number(val('code-days')), expiresAt: val('code-expires'), count: Number(val('code-count')) });
                showToast('Redeem Codes', `${r.codes.length} ခု ထုတ်ပြီးပါပြီ`);
                await loadCodes();
            } catch (e) { showToast('Error', e.message, 'error'); }
            finally { btn.disabled = false; }
        }

        async function deleteCode(code) {
            if (!confirm(`${code} ကို ဖျက်မလား?`)) return;
            try { await codeApi('/redeem-codes/delete', { code }); await loadCodes(); }
            catch (e) { showToast('Error', e.message, 'error'); }
        }

        function copyUnusedCodes() {
            const text = redeemList.filter(c => c.status === 'unused').map(c => `${c.code}  (${c.gb}GB / ${c.days} ရက် / ${c.expiresAt} အထိ)`).join('\n');
            if (!text) return showToast('Redeem Codes', 'Copy ယူစရာ မရှိပါ', 'warn');
            copyKey(text);
        }

        async function loadBackupStatus() {
            const el = document.getElementById('backup-last');
            try {
                const res = await fetch(`${nodeApi}/backup/status`);
                if (!res.ok) throw new Error();
                const s = await res.json();
                el.textContent = `နောက်ဆုံး Auto Backup: ${s.lastSuccessAt || 'မရှိသေးပါ'}${s.lastError ? ' | Error: ' + s.lastError : ''}`;
            } catch (e) { el.textContent = 'Backup status ကို ဖတ်မရပါ'; }
        }

        async function downloadBackup() {
            try {
                const res = await fetch(`${nodeApi}/backup/download`);
                if (!res.ok) throw new Error((await res.json().catch(() => ({}))).error || 'Download failed');
                const name = (res.headers.get('Content-Disposition') || '').match(/filename="([^"]+)"/);
                const a = document.createElement('a');
                a.href = URL.createObjectURL(await res.blob());
                a.download = name ? name[1] : 'vpn-shop-backup.json';
                document.body.appendChild(a);
                a.click();
                a.remove();
                setTimeout(() => URL.revokeObjectURL(a.href), 10000);
            } catch (e) { showToast("Backup Failed", e.message, "error"); }
        }

        async function telegramBackup() {
            const btn = document.getElementById('btn-tg-backup');
            btn.disabled = true;
            try {
                const res = await fetch(`${nodeApi}/backup/send-telegram`, { method: 'POST' });
                if (!res.ok) throw new Error((await res.json().catch(() => ({}))).error || 'Send failed');
                showToast("Sent", "Backup ကို Telegram သို့ ပို့ပြီးပါပြီ");
            } catch (e) { showToast("Backup Failed", e.message, "error"); }
            finally { btn.disabled = false; }
        }

        async function restoreBackup() {
            const file = document.getElementById('restore-file').files[0];
            if (!file) return showToast("Missing", "Backup .json ဖိုင်ကို ရွေးပါ", "warn");
            if (file.size > 15 * 1024 * 1024) return showToast("Too Large", "15MB ထက် မကျော်ရပါ", "warn");
            if (!confirm("လက်ရှိ Settings, Resellers, User data များကို အစားထိုးပါမည်။ Restore လုပ်မလား?")) return;
            const btn = document.getElementById('btn-restore');
            btn.disabled = true; btn.textContent = 'Restoring...';
            try {
                const body = (await file.text()).replace(/^\uFEFF/, '');
                JSON.parse(body);
                const res = await fetch(`${nodeApi}/backup/restore`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body });
                const data = await res.json().catch(() => ({}));
                if (!res.ok) throw new Error(data.error || 'Restore failed');
                if (refreshInterval) clearInterval(refreshInterval);
                showToast("Restored", `Servers ${data.servers}, Resellers ${data.resellers}, Users ${data.users}`);
                // Data အဟောင်းနဲ့ Save မမိစေရန် page ကို reload လုပ်ပါ
                setTimeout(() => location.reload(), 4000);
            } catch (e) {
                showToast("Restore Failed", e.message, "error");
                btn.disabled = false; btn.textContent = 'Restore Data';
            }
        }

        // *** KEY MODAL LOGIC ***
        const modal = document.getElementById('modal-overlay');
        const modalContent = document.getElementById('modal-content');
        
        function openCreateModal() { 
            document.getElementById('key-form').reset();
            document.getElementById('modal-title').textContent = 'Create New Key';
            document.getElementById('key-id').value = '';
            document.getElementById('key-unit').value = 'GB';
            document.getElementById('topup-container').classList.add('hidden'); 
            const d = new Date(); d.setDate(d.getDate() + 30);
            document.getElementById('key-expire').value = d.toISOString().split('T')[0]; 
            document.getElementById('key-server-url').value = ''; 
            
            const sel = document.getElementById('server-select');
            sel.innerHTML = '';
            if(serverList.length === 0) sel.innerHTML = '<option value="">No Servers Configured</option>';
            else {
                serverList.forEach(s => {
                    const opt = document.createElement('option');
                    opt.value = s.url; opt.text = s.name || s.url; 
                    sel.appendChild(opt);
                });
            }
            sel.parentElement.classList.remove('hidden');

            modal.classList.remove('hidden');
            setTimeout(() => { modal.classList.remove('opacity-0'); modalContent.classList.remove('scale-95'); }, 10);
            lucide.createIcons(); 
        }

        function closeModal() {
            modal.classList.add('opacity-0');
            modalContent.classList.add('scale-95');
            setTimeout(() => modal.classList.add('hidden'), 200);
        }
        
        function editKey(id, name, date, displayBytes, serverUrlEnc) { 
            const url = decodeURIComponent(serverUrlEnc);
            document.getElementById('modal-title').textContent = 'Edit / Top-Up Key';
            document.getElementById('key-id').value = id; 
            document.getElementById('key-server-url').value = url; 
            document.getElementById('server-select').parentElement.classList.add('hidden');
            
            document.getElementById('key-name').value = name;
            document.getElementById('key-expire').value = date;
            document.getElementById('topup-container').classList.remove('hidden');
            document.getElementById('topup-mode').checked = false;

            if(displayBytes > 0) {
                if (displayBytes >= 1073741824) {
                    document.getElementById('key-limit').value = (displayBytes / 1073741824).toFixed(2);
                    document.getElementById('key-unit').value = 'GB';
                } else {
                    document.getElementById('key-limit').value = (displayBytes / 1048576).toFixed(2);
                    document.getElementById('key-unit').value = 'MB';
                }
            } else { document.getElementById('key-limit').value = ''; }
            modal.classList.remove('hidden');
            setTimeout(() => { modal.classList.remove('opacity-0'); modalContent.classList.remove('scale-95'); }, 10);
            lucide.createIcons(); 
        }
        
        document.getElementById('key-form').addEventListener('submit', async (e) => { 
            e.preventDefault(); 
            const btn = document.getElementById('save-btn');
            btn.innerHTML = 'Saving...'; btn.disabled = true; 

            const id = document.getElementById('key-id').value; 
            let name = document.getElementById('key-name').value.trim(); 
            const date = document.getElementById('key-expire').value; 
            const inputVal = parseFloat(document.getElementById('key-limit').value); 
            const unit = document.getElementById('key-unit').value; 
            const isTopUp = document.getElementById('topup-mode').checked; 
            
            let targetUrl = document.getElementById('key-server-url').value;
            if(!targetUrl && !id) targetUrl = document.getElementById('server-select').value;
            if(!targetUrl) {
                showToast("Error", "No server selected", 'error');
                btn.innerHTML = 'Save Key'; btn.disabled = false; return;
            }

            if (date) name = `${name} | ${date}`; 
            try { 
                let targetId = id; 
                if(!targetId) { 
                    const data = await callOutlineProxy(targetUrl, '/access-keys', 'POST');
                    targetId = data.id; 
                    await fetch(`${nodeApi}/set-offset`, { method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({ keyId: targetId, serverUrl: targetUrl, offset: 0 }) });
                } 
                if (id && isTopUp) {
                    // Restart & Top Up: used = 0 B, limit = ထည့်လိုက်သော GB
                    if (!(inputVal > 0)) throw new Error('GB ထည့်ပါ');
                    const gb = unit === 'GB' ? inputVal : inputVal / 1024;
                    const r = await fetch(`${nodeApi}/renew-key`, { method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({ serverUrl: targetUrl, keyId: id, gb, name }) });
                    const out = await r.json().catch(() => ({}));
                    if (!r.ok) throw new Error(out.error || 'Restart & Top Up မအောင်မြင်ပါ');
                    closeModal(); refreshData();
                    showToast("Saved", "Restart & Top Up ပြီးပါပြီ");
                    return;
                }
                await callOutlineProxy(targetUrl, `/access-keys/${targetId}/name`, 'PUT', { name: name });
                if(inputVal > 0) { 
                    let newQuota = (unit === 'GB') ? Math.floor(inputVal * 1024 * 1024 * 1024) : Math.floor(inputVal * 1024 * 1024); 
                    let finalLimit = newQuota; 
                    if (targetId) { 
                        const offset = offsetOf(targetUrl, targetId);
                        finalLimit = Math.max(1, offset + newQuota); 
                    } 
                    await callOutlineProxy(targetUrl, `/access-keys/${targetId}/data-limit`, 'PUT', { limit: { bytes: finalLimit } });
                } else { 
                    await callOutlineProxy(targetUrl, `/access-keys/${targetId}/data-limit`, 'DELETE');
                } 
                closeModal(); refreshData();
                showToast("Saved", "Key updated successfully"); 
            } catch(e) { showToast("Error", e.message || "Failed to save key", 'error'); }
            finally { btn.innerHTML = 'Save Key'; btn.disabled = false; } 
        });

        function copyKey(text, title = 'Copied') {
            if (navigator.clipboard && window.isSecureContext) {
                navigator.clipboard.writeText(text).then(() => showToast(title, "Copied to clipboard"));
            } else {
                const temp = document.createElement('textarea');
                temp.value = text;
                document.body.appendChild(temp);
                temp.select();
                document.execCommand('copy');
                document.body.removeChild(temp);
                showToast(title, "Copied to clipboard");
            }
        }
    </script>
</body>
</html>
EOF

cat << 'THEMEADMIN' > /var/www/html/admin/theme-admin.js
(() => {
  const UI = { bento: 'ပုံမှန်', night: 'ညမီးရောင်', ticket: 'ရိုးရှင်း' };
  const TH = { default: ['ပုံမှန်','#4f46e5','#f8fafc','#eef2ff',''], auto: ['ရာသီအလိုက်','#64748b','#fee2e2','#cffafe','🔄'],
    newyear: ['နှစ်သစ်ကူး','#7c3aed','#ede9fe','#fef9c3','🎉'], christmas: ['ခရစ္စမတ်','#b91c1c','#fee2e2','#dcfce7','🎄'],
    thadingyut: ['သီတင်းကျွတ်','#d97706','#fef3c7','#ffedd5','🏮'], thingyan: ['သင်္ကြန်','#0891b2','#cffafe','#fef9c3','💧'],
    ocean: ['ပင်လယ်ပြာ','#0284c7','#e0f2fe','#f0fdfa','🌊'], rose: ['နှင်းဆီ','#e11d48','#fff1f2','#fdf4ff','🌹'] };
  document.head.insertAdjacentHTML('beforeend', `<style>
    #view-themes{color:#0f172a}#view-themes .box{background:#fff;border:1px solid #e2e8f0;border-radius:18px;padding:14px;margin-bottom:12px}
    #view-themes h3{font-weight:700;font-size:14px;margin-bottom:10px}
    .tiles{display:grid;grid-template-columns:repeat(auto-fill,minmax(92px,1fr));gap:10px}
    .tile{border:2px solid #e2e8f0;border-radius:14px;padding:6px;font-size:12px;font-weight:600;background:#fff}
    .tile[aria-pressed=true]{border-color:#4f46e5;box-shadow:0 0 0 3px #4f46e533}
    .ph{height:150px;border-radius:12px;padding:8px;display:grid;grid-template-columns:1.6fr 1fr;grid-auto-rows:min-content;gap:5px;background-size:cover;background-position:center;overflow:hidden;margin-bottom:6px;text-align:left}
    .ph i{display:block;height:28px;border-radius:6px;background:var(--card)}
    .ph .hd,.ph .wd{grid-column:1/-1;height:14px}.ph .big{grid-row:span 2;height:61px;background:linear-gradient(to left,var(--a) 30%,var(--card) 30%)}
    .ph .btn{background:var(--a);grid-column:1/-1;height:16px}
    .ph.night{--card:#111827!important;background:#0f172a!important}.ph.night i{border:1px solid #22d3ee88}
    .ph.night .big{grid-column:1/-1;grid-row:auto;background:radial-gradient(circle,#111827 16px,#22d3ee 17px 23px,#111827 24px)}
    .ph.ticket i{border-radius:12px}.ph.ticket .big{grid-column:1/-1;grid-row:auto;background:linear-gradient(90deg,#34d399,#38bdf8) 12px 75%/60% 8px no-repeat var(--card)}.ph.ticket .btn{border-radius:99px}
    .sw{display:flex;flex-wrap:wrap;gap:10px;margin-bottom:16px}.sw button,.sw label{width:38px;height:38px;border-radius:50%;border:3px solid #fff;box-shadow:0 0 0 1px #cbd5e1;cursor:pointer;display:grid;place-items:center;font-size:12px}
    .sw [aria-pressed=true]{box-shadow:0 0 0 3px #0f172a}
    .drop{display:grid;place-items:center;height:120px;border:2px dashed #a5b4fc;border-radius:16px;background:#eef2ff center/cover;font-weight:700;color:#4338ca;cursor:pointer}
    .drop.has span{background:#0009;color:#fff;padding:6px 14px;border-radius:99px}
    #view-themes input[type=range]{accent-color:#4f46e5;margin:8px 0 14px}
    #live{width:190px;margin:0 auto}#live .ph{height:290px}#live .ph i{height:48px}#live .ph .hd,#live .ph .wd{height:24px}#live .ph .big{height:102px}#live .ph.night .big,#live .ph.ticket .big{height:80px}#live .ph .btn{height:28px}
  </style>`);
  const view = document.createElement('div');
  view.id = 'view-themes'; view.className = 'view-section hidden';
  view.innerHTML = `<div class="box"><div id="live"></div></div>
    <div class="box"><h3>UI ဒီဇိုင်း</h3><div class="tiles" id="uis"></div></div>
    <div class="box"><h3>Theme</h3><div class="tiles" id="ths"></div></div>
    <div class="box"><h3>အရောင်</h3><div class="sw" id="t-sw"></div><input type="checkbox" id="t-own" hidden></div>
    <div class="box"><h3>နောက်ခံပုံ</h3><label class="drop" id="t-drop"><span>＋ ပုံရွေးရန်</span><input type="file" id="t-file" accept="image/*" hidden></label>
      <button type="button" id="t-clr" style="margin:8px 0 14px;color:#dc2626;font-weight:600">ပုံဖယ်မည်</button>
      <label style="display:block">ကတ် ကြည် ↔ ထူ<input type="range" id="t-op" min="40" max="100" style="width:100%"></label>
      <label>ကြော်ငြာစာ<input id="t-bn" maxlength="120" style="display:block;width:100%;padding:10px;border:1px solid #cbd5e1;border-radius:12px"></label></div>
    <button type="button" id="t-save" style="width:100%;padding:13px;border-radius:14px;background:#4f46e5;color:#fff;font-weight:700">သိမ်းမည်</button>`;
  document.getElementById('view-backup').after(view);
  const q = id => view.querySelector('#' + id);
  let s = { ui: 'bento', theme: 'default', bg: '' };
  const phone = (ui, th) => {
    const [, a, g1, g2, icon] = TH[th];
    const accent = q('t-own').checked ? q('t-ac').value : a;
    const bg = s.bg ? `url('${encodeURI(decodeURI(s.bg))}')` : `linear-gradient(160deg,${g1},${g2})`;
    return `<div class="ph ${ui}" style="--a:${accent};--card:color-mix(in srgb,#fff ${q('t-op').value - 30}%,transparent);background-image:${bg}"><i class="hd"></i><i class="big"></i><i></i><i></i><i class="wd">${icon}</i><i class="btn"></i></div>`;
  };
  const tile = (kind, key, label, html) => `<button type="button" class="tile" data-k="${kind}" data-v="${key}" aria-pressed="${s[kind] === key}">${html}${label}</button>`;
  const COLORS = ['#4f46e5', '#0284c7', '#0891b2', '#059669', '#d97706', '#dc2626', '#e11d48', '#9333ea'];
  const draw = () => {
    const own = q('t-own').checked, val = q('t-ac').value;
    q('t-sw').querySelectorAll('button').forEach(b => b.setAttribute('aria-pressed', b.dataset.c ? own && b.dataset.c === val : !own));
    q('t-drop').classList.toggle('has', !!s.bg);
    q('t-drop').style.backgroundImage = s.bg ? `url("${s.bg}")` : '';
    q('t-drop').querySelector('span').textContent = s.bg ? 'ပုံပြောင်းရန်' : '＋ ပုံရွေးရန်';
    q('live').innerHTML = phone(s.ui, s.theme);
    q('uis').innerHTML = Object.entries(UI).map(([k, n]) => tile('ui', k, n, phone(k, s.theme))).join('');
    q('ths').innerHTML = Object.entries(TH).map(([k, v]) => tile('theme', k, v[0], phone(s.ui, k))).join('');
  };
  q('t-sw').innerHTML = '<button type="button" data-c="" title="Theme အရောင်">Auto</button>'
    + COLORS.map(c => `<button type="button" data-c="${c}" style="background:${c}" aria-label="${c}"></button>`).join('')
    + '<label style="background:conic-gradient(red,yellow,lime,cyan,blue,magenta,red)"><input type="color" id="t-ac" style="opacity:0;width:1px;height:1px"></label>';
  q('t-sw').onclick = e => { const b = e.target.closest('button'); if (!b) return; q('t-own').checked = !!b.dataset.c; if (b.dataset.c) q('t-ac').value = b.dataset.c; draw(); };
  view.addEventListener('click', e => { const t = e.target.closest('.tile'); if (t) { s[t.dataset.k] = t.dataset.v; draw(); } });
  q('t-op').oninput = draw;
  q('t-ac').oninput = () => { q('t-own').checked = true; draw(); };
  q('t-clr').onclick = () => { s.bg = ''; q('t-file').value = ''; draw(); };
  q('t-file').onchange = async e => {
    try {
      const img = await createImageBitmap(e.target.files[0]);
      const k = Math.min(1, 1280 / Math.max(img.width, img.height)), cv = document.createElement('canvas');
      cv.width = img.width * k; cv.height = img.height * k;
      cv.getContext('2d').drawImage(img, 0, 0, cv.width, cv.height);
      s.bg = cv.toDataURL('image/jpeg', 0.75); draw();
    } catch (err) { alert('ဒီပုံကို ဖတ်မရပါ'); }
  };
  q('t-save').onclick = async e => {
    const r = await fetch('/api/update-config', { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ mini_ui: s.ui, mini_theme: s.theme, mini_bg: s.bg, mini_accent: q('t-own').checked ? q('t-ac').value : '', mini_card_opacity: Number(q('t-op').value), mini_banner: q('t-bn').value.trim() }) });
    e.target.textContent = r.ok ? 'သိမ်းပြီးပါပြီ' : 'သိမ်းမရပါ';
    setTimeout(() => e.target.textContent = 'သိမ်းမည်', 2000);
  };
  pageMeta.themes = { title: 'Themes', subtitle: 'Mini App ပုံစံ' };
  const ref = document.getElementById('nav-backup'), btn = document.createElement('button');
  btn.type = 'button'; btn.id = 'nav-themes'; btn.className = ref.className.replace(/\bactive\b/, '');
  btn.innerHTML = '<span style="font-size:18px">🎨</span><span>Themes</span>';
  ref.after(btn);
  btn.onclick = async () => {
    navigate('themes'); closeDrawer();
    document.getElementById('header-create-btn').classList.add('hidden');
    const r = await fetch('/api/config'); if (!r.ok) return;
    const c = await r.json();
    s = { ui: c.mini_ui || 'bento', theme: c.mini_theme || 'default', bg: c.mini_bg || '' };
    q('t-own').checked = !!c.mini_accent; q('t-ac').value = c.mini_accent || '#4f46e5';
    q('t-op').value = c.mini_card_opacity || 88; q('t-bn').value = c.mini_banner || ''; draw();
  };
})();
THEMEADMIN
sed -i 's|</body>|<script src="/admin/theme-admin.js?v=4"></script>\n</body>|' /var/www/html/admin/index.html

/usr/local/bin/vpnshop-nginx || { echo -e "${RED}Nginx setup failed${NC}"; exit 1; }

echo -e "${GREEN}=== STEP 2 COMPLETE! ===${NC}"
echo -e "Panel URL: https://$MAIN_DOMAIN$SUFFIX/admin/"
WEBINSTALLER
chmod +x /root/webtest.sh
/root/webtest.sh
