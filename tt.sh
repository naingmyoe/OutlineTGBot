#!/bin/bash

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${GREEN}=== VPN Shop Web Panel Installer (With Database Screen & Analytics) ===${NC}"

if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}Please run as root${NC}"
  exit 1
fi

mkdir -p /var/www/html
rm -rf /var/www/html/index.html

cat << 'EOF' > /var/www/html/index.html
<!DOCTYPE html>
<html lang="my">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>VPN Shop Manager</title>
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

        <!-- Sidebar (Menu Drawer) -->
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
                <button onclick="navigate('database')" id="nav-database" class="nav-item w-full flex items-center gap-3.5 px-4 py-3 rounded-xl text-sm font-semibold transition-all">
                    <i data-lucide="database" class="w-5 h-5"></i>
                    <span>Database</span>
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
                        </div>
                    </div>

                    <div id="keys-list" class="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4 sm:gap-6"></div>
                </div>

                <!-- VIEW: DATABASE SCREEN -->
                <div id="view-database" class="view-section hidden space-y-6">
                    <!-- Overall Database Summary Banner -->
                    <div class="grid grid-cols-2 sm:grid-cols-5 gap-3 sm:gap-4">
                        <div class="bg-white p-4 rounded-2xl border border-slate-200/80 shadow-xs">
                            <div class="flex items-center justify-between mb-1">
                                <span class="text-[11px] font-bold uppercase text-slate-400">Total Keys</span>
                                <i data-lucide="database" class="w-4 h-4 text-indigo-500"></i>
                            </div>
                            <p id="db-overall-total" class="text-2xl font-bold text-slate-900">0</p>
                        </div>
                        <div class="bg-white p-4 rounded-2xl border border-slate-200/80 shadow-xs">
                            <div class="flex items-center justify-between mb-1">
                                <span class="text-[11px] font-bold uppercase text-slate-400">Total Traffic</span>
                                <i data-lucide="hard-drive" class="w-4 h-4 text-blue-500"></i>
                            </div>
                            <p id="db-overall-traffic" class="text-2xl font-bold text-blue-600 truncate">0 B</p>
                        </div>
                        <div class="bg-white p-4 rounded-2xl border border-slate-200/80 shadow-xs">
                            <div class="flex items-center justify-between mb-1">
                                <span class="text-[11px] font-bold uppercase text-slate-400">Active Keys</span>
                                <i data-lucide="check-circle-2" class="w-4 h-4 text-emerald-500"></i>
                            </div>
                            <p id="db-overall-active" class="text-2xl font-bold text-emerald-600">0</p>
                        </div>
                        <div class="bg-white p-4 rounded-2xl border border-slate-200/80 shadow-xs">
                            <div class="flex items-center justify-between mb-1">
                                <span class="text-[11px] font-bold uppercase text-slate-400">Online Keys</span>
                                <span class="w-2 h-2 rounded-full bg-cyan-500 animate-ping"></span>
                            </div>
                            <p id="db-overall-online" class="text-2xl font-bold text-cyan-600">0</p>
                        </div>
                        <div class="col-span-2 sm:col-span-1 bg-white p-4 rounded-2xl border border-slate-200/80 shadow-xs">
                            <div class="flex items-center justify-between mb-1">
                                <span class="text-[11px] font-bold uppercase text-slate-400">End Keys</span>
                                <i data-lucide="x-octagon" class="w-4 h-4 text-rose-500"></i>
                            </div>
                            <p id="db-overall-end" class="text-2xl font-bold text-rose-600">0</p>
                        </div>
                    </div>

                    <!-- Server Cards Section -->
                    <div class="space-y-3">
                        <div class="flex items-center justify-between">
                            <h3 class="text-sm font-bold text-slate-800 flex items-center gap-2">
                                <i data-lucide="server" class="w-4 h-4 text-indigo-600"></i>
                                <span>Servers Database Overview (Card View)</span>
                            </h3>
                            <span class="text-xs text-slate-400">Tap any server card to filter keys below</span>
                        </div>
                        <div id="db-server-cards" class="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4 sm:gap-5"></div>
                    </div>

                    <!-- All Keys & Filter Section -->
                    <div class="space-y-4 pt-2 border-t border-slate-200/80">
                        <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-2">
                            <h3 class="text-base font-bold text-slate-900 flex items-center gap-2">
                                <i data-lucide="layers" class="w-4 h-4 text-indigo-600"></i>
                                <span>Database All Keys</span>
                                <span id="db-filtered-badge" class="text-xs bg-indigo-100 text-indigo-700 font-bold px-2.5 py-0.5 rounded-full">0 Keys</span>
                            </h3>
                        </div>

                        <!-- Server Name Quick Filter Pills -->
                        <div id="db-server-pills" class="flex flex-wrap items-center gap-2"></div>

                        <!-- Search & Dropdown Filters -->
                        <div class="bg-white p-3.5 rounded-2xl border border-slate-200/80 shadow-xs flex flex-col md:flex-row gap-3 justify-between items-stretch md:items-center">
                            <div class="relative flex-1">
                                <div class="absolute inset-y-0 left-0 pl-3.5 flex items-center pointer-events-none text-slate-400">
                                    <i data-lucide="search" class="w-4 h-4"></i>
                                </div>
                                <input type="text" id="db-key-search" oninput="applyDatabaseFilter()" placeholder="Search key name, server, or ID..." class="w-full pl-10 pr-4 py-2 bg-slate-50 border border-slate-200 rounded-xl text-sm focus:bg-white focus:ring-2 focus:ring-indigo-500 outline-none transition">
                            </div>
                            <div class="flex flex-col sm:flex-row items-stretch sm:items-center gap-2">
                                <select id="db-server-filter" onchange="applyDatabaseFilter()" class="w-full sm:w-48 bg-slate-50 border border-slate-200 text-slate-700 text-sm font-medium rounded-xl focus:ring-2 focus:ring-indigo-500 p-2 outline-none">
                                    <option value="all">All Servers (All Key)</option>
                                </select>
                                <select id="db-status-filter" onchange="applyDatabaseFilter()" class="w-full sm:w-44 bg-slate-50 border border-slate-200 text-slate-700 text-sm font-medium rounded-xl focus:ring-2 focus:ring-indigo-500 p-2 outline-none">
                                    <option value="all">All Status</option>
                                    <option value="active">Active Keys</option>
                                    <option value="online">Online Keys</option>
                                    <option value="end">End / Expired Keys</option>
                                </select>
                            </div>
                        </div>

                        <!-- Filtered Key Cards Grid -->
                        <div id="db-keys-list" class="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4 sm:gap-6"></div>
                    </div>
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

                        <!-- Hiddify Subscription Settings, Domain Mappings & Port -->
                        <div class="space-y-6">
                            <div class="bg-white p-5 sm:p-6 rounded-2xl border border-purple-200/80 shadow-xs space-y-4">
                                <h4 class="text-sm font-bold text-purple-900 flex items-center gap-2">
                                    <span class="p-2 bg-purple-50 text-purple-600 rounded-lg"><i data-lucide="smartphone" class="w-4 h-4"></i></span>
                                    Hiddify Subscription Display Settings
                                </h4>
                                <p class="text-xs text-slate-500">Hiddify App တွင် Data နှင့် ကျန်ရက်ပြသည့်အခါ အပေါ်ဆုံး၌ ပေါ်စေလိုသည့် ဆိုင်နာမည်နှင့် Link Domain ကို သတ်မှတ်ပါ။</p>
                                <div class="space-y-3">
                                    <div>
                                        <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Hiddify Profile Title (ဆိုင်နာမည်)</label>
                                        <input type="text" id="conf-shop-title" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm outline-none focus:bg-white focus:ring-2 focus:ring-purple-500" placeholder="UK OUTLINE VPN">
                                    </div>
                                    <div>
                                        <label class="block text-xs font-bold text-slate-500 uppercase mb-1">Subscription Host / Domain (Optional)</label>
                                        <input type="text" id="conf-sub-domain" class="w-full p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm font-mono outline-none focus:bg-white focus:ring-2 focus:ring-purple-500" placeholder="အလွတ်ထားပါက VPS IP ကို အလိုအလျောက်သုံးမည်">
                                    </div>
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
                                    <input type="text" id="btn-support" class="p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-sm" placeholder="Support Btn">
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
                        <span class="ml-3 block text-sm font-bold text-indigo-900">Reset Usage & Top Up (VPS Sync)</span>
                    </label>
                </div>

                <div class="grid grid-cols-2 gap-4">
                    <div>
                        <label class="block text-xs font-bold text-slate-500 uppercase tracking-wider mb-1.5 ml-1">Data Limit</label>
                        <div class="flex rounded-xl overflow-hidden border border-slate-200 bg-slate-50 focus-within:bg-white focus-within:ring-2 focus-within:ring-indigo-500">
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
        const nodeApi = `${window.location.protocol}//${window.location.hostname}:3000/api`;
        let serverList = []; 
        let globalAllKeys = []; 
        let globalUsageMap = {};
        let prevUsageMap = {};
        let onlineCompositeIds = new Set();
        let lastServerResults = [];
        let globalOffsets = {};
        let refreshInterval;
        let payments = [], plans = [], resellerPlans = [], resellers = [], domainMap = [];
        let botToken = '', currentPort = 80;
        let editingResellerIndex = -1;
        let editingServerIndex = -1;

        const pageMeta = {
            dashboard: { title: 'Dashboard & Keys', subtitle: 'Monitor active keys, traffic usage, and node status', isSettings: false },
            database:  { title: 'Database & Server Stats', subtitle: 'Server cards, Total/Active/Online/End keys breakdown, and All Keys filter', isSettings: false },
            server:    { title: 'Servers & Security', subtitle: 'Manage Outline API endpoints, Hiddify profile settings, and domains', isSettings: true },
            bot:       { title: 'Telegram Bot Config', subtitle: 'Configure bot token, admin IDs, welcome messages, and menu buttons', isSettings: true },
            reseller:  { title: 'Reseller Management', subtitle: 'Manage reseller accounts, wallet balances, and wholesale plans', isSettings: true },
            plans:     { title: 'Shop, Plans & Payments', subtitle: 'Set customer VPN packages, payment wallets, and free trial rules', isSettings: true }
        };

        async function callOutlineProxy(serverUrl, endpoint, method = 'GET', data = null) {
            const res = await fetch(`${nodeApi}/outline-proxy`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ serverUrl, endpoint, method, data })
            });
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
                const status = await res.json();
                if (status.hasAccount) {
                    if (sessionStorage.getItem('panel_logged_in') === 'true') {
                        showMainApp();
                        fetchServerConfig().then(() => { startAutoRefresh(); });
                    } else {
                        showAuthForm('form-user-login', 'Sign in with your Admin Username & Password');
                    }
                } else {
                    showAuthForm('form-api-verify', 'Enter your Outline API URL to initialize panel');
                }
            } catch (e) {
                showAuthForm('form-api-verify', 'Cannot connect to VPS Backend (:3000)');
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
            if (viewId === 'database') renderDatabaseView();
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
            setTimeout(() => toast.classList.add('translate-y-28'), 3500);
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

        function analyzeKeyState(key, usageMap) {
            const serverUrl = key._serverUrl;
            const compositeId = `${serverUrl}::${key.id}`;
            const rawLimit = key.dataLimit ? key.dataLimit.bytes : 0;
            const rawUsage = usageMap[compositeId] || 0;

            let offset = globalOffsets[key.id] || 0;
            if (rawUsage < offset) offset = 0;

            const displayUsed = Math.max(0, rawUsage - offset);
            const displayLimit = rawLimit > 0 ? Math.max(0, rawLimit - offset) : 0;

            const fullName = key.name || 'No Name';
            const cleanDisplayName = fullName.split('|')[0].replace(/\[ID:\d+\]/g, '').trim();
            const rawNameForEdit = fullName.split('|')[0].trim();
            let expireDate = null;
            if (fullName.includes('|')) {
                const parts = fullName.split('|');
                const potentialDate = parts[parts.length - 1].trim();
                if (/^\d{4}-\d{2}-\d{2}$/.test(potentialDate)) expireDate = potentialDate;
            }

            const today = new Date().toISOString().split('T')[0];
            const isBlocked = (rawLimit > 0 && rawLimit <= 5000) || fullName.startsWith("🔴");
            const isExpired = Boolean(expireDate && expireDate < today);
            const isDataExhausted = (rawLimit > 5000 && rawUsage >= rawLimit);

            // End key = Expired, Data Exhausted, or Blocked/Disabled
            const isEnd = isBlocked || isExpired || isDataExhausted;
            const isActive = !isEnd;
            const isOnline = isActive && (key.online === true || onlineCompositeIds.has(compositeId));

            return {
                compositeId, rawLimit, rawUsage, displayUsed, displayLimit,
                fullName, cleanDisplayName, rawNameForEdit, expireDate,
                isBlocked, isExpired, isDataExhausted, isEnd, isActive, isOnline
            };
        }

        async function fetchServerConfig() {
            try {
                const res = await fetch(`${nodeApi}/config`);
                if(!res.ok) throw new Error("Failed");
                const config = await res.json();
                
                if (config.panel_user) document.getElementById('sec-new-user').value = config.panel_user;
                document.getElementById('conf-shop-title').value = config.shop_title || 'UK OUTLINE VPN';
                document.getElementById('conf-sub-domain').value = config.sub_domain || '';

                try {
                    const offRes = await fetch(`${nodeApi}/offsets`);
                    globalOffsets = await offRes.json();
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
                resellers = config.resellers || [];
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

                const btns = config.buttons || {};
                document.getElementById('btn-trial').value = btns.trial || "🆓 Free Trial (အစမ်းသုံးရန်)";
                document.getElementById('btn-buy').value = btns.buy || "🛒 Buy Key (ဝယ်ယူရန်)";
                document.getElementById('btn-mykey').value = btns.mykey || "🔑 My Key (မိမိ Key ရယူရန်)";
                document.getElementById('btn-info').value = btns.info || "👤 Account Info (အကောင့်စစ်ရန်)";
                document.getElementById('btn-support').value = btns.support || "🆘 Support (ဆက်သွယ်ရန်)";
                document.getElementById('btn-reseller').value = btns.reseller || "🤝 Reseller Login";
                
                document.getElementById('btn-resell-buy').value = btns.resell_buy || "🛒 Buy Stock";
                document.getElementById('btn-resell-create').value = btns.resell_create || "📦 Create User Key";
                document.getElementById('btn-resell-users').value = btns.resell_users || "👥 My Users";
                document.getElementById('btn-resell-extend').value = btns.resell_extend || "⏳ Extend User";
                document.getElementById('btn-resell-logout').value = btns.resell_logout || "🔙 Logout Reseller";
                
                renderPayments(); renderPlans(); renderResellerPlans(); renderResellers(); renderDomainMap();
                document.getElementById('server-count-badge').innerText = `${serverList.length} Servers`;
                return true;
            } catch(e) { 
                showToast("Error", "Could not load config from VPS", "error"); 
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

            // Update Database Server Filter Dropdown
            const dbSelect = document.getElementById('db-server-filter');
            if (dbSelect) {
                const dbCurrent = dbSelect.value;
                dbSelect.innerHTML = '<option value="all">All Servers (All Key)</option>';
                serverList.forEach(s => {
                    const opt = document.createElement('option');
                    opt.value = s.url;
                    opt.text = `${s.name || "Server"}`;
                    dbSelect.appendChild(opt);
                });
                if ([...dbSelect.options].some(o => o.value === dbCurrent)) dbSelect.value = dbCurrent;
            }
        }

        function applyFilter() {
            const filterVal = document.getElementById('server-filter').value;
            const searchVal = (document.getElementById('key-search').value || '').toLowerCase().trim();
            let filteredKeys = globalAllKeys;
            let totalBytes = 0;

            if (filterVal !== 'all') filteredKeys = filteredKeys.filter(k => k._serverUrl === filterVal);
            if (searchVal) {
                filteredKeys = filteredKeys.filter(k => 
                    (k.name || '').toLowerCase().includes(searchVal) || String(k.id).includes(searchVal)
                );
            }

            filteredKeys.forEach(k => {
                const st = analyzeKeyState(k, globalUsageMap);
                totalBytes += st.displayUsed;
            });

            document.getElementById('total-keys').textContent = filteredKeys.length;
            document.getElementById('total-usage').textContent = formatBytes(totalBytes);
            renderKeyCardsGrid('keys-list', filteredKeys, globalUsageMap);
        }

        function selectDbServerFilter(serverUrl) {
            const dbSelect = document.getElementById('db-server-filter');
            if (dbSelect) {
                dbSelect.value = serverUrl;
                applyDatabaseFilter();
            }
        }

        function renderDatabaseView() {
            const cardsContainer = document.getElementById('db-server-cards');
            const pillsContainer = document.getElementById('db-server-pills');
            if (!cardsContainer || !pillsContainer) return;

            let overallTotal = 0;
            let overallTraffic = 0;
            let overallActive = 0;
            let overallOnline = 0;
            let overallEnd = 0;

            cardsContainer.innerHTML = '';

            // Build Server list combining configured servers and live status results
            const displayServers = serverList.length > 0
                ? serverList.map((s, idx) => {
                    const live = lastServerResults.find(r => r.url === s.url);
                    return {
                        name: s.name || `Server ${idx + 1}`,
                        url: s.url,
                        online: live ? live.online : false
                    };
                })
                : lastServerResults.map((r, idx) => ({
                    name: r.name || `Server ${idx + 1}`,
                    url: r.url,
                    online: r.online
                }));

            if (displayServers.length === 0) {
                cardsContainer.innerHTML = `<div class="col-span-full text-center py-10 bg-white rounded-2xl border border-dashed border-slate-300 text-slate-400 text-sm">No servers configured yet.</div>`;
            }

            displayServers.forEach(srv => {
                const srvKeys = globalAllKeys.filter(k => k._serverUrl === srv.url);
                let totalKeys = srvKeys.length;
                let totalTraffic = 0;
                let activeKeys = 0;
                let onlineKeys = 0;
                let endKeys = 0;

                srvKeys.forEach(k => {
                    const st = analyzeKeyState(k, globalUsageMap);
                    totalTraffic += st.displayUsed;
                    if (st.isEnd) endKeys++;
                    if (st.isActive) activeKeys++;
                    if (st.isOnline) onlineKeys++;
                });

                overallTotal += totalKeys;
                overallTraffic += totalTraffic;
                overallActive += activeKeys;
                overallOnline += onlineKeys;
                overallEnd += endKeys;

                const srvUrlEsc = srv.url.replace(/'/g, "\\'");
                const card = document.createElement('div');
                card.onclick = () => selectDbServerFilter(srv.url);
                card.className = "cursor-pointer group bg-white rounded-2xl border border-slate-200/80 p-5 shadow-xs hover:shadow-md hover:border-indigo-300 transition-all";
                card.innerHTML = `
                    <div class="flex items-center justify-between mb-4 pb-3 border-b border-slate-100">
                        <div class="flex items-center gap-3 min-w-0">
                            <div class="p-2.5 rounded-xl ${srv.online ? 'bg-indigo-50 text-indigo-600' : 'bg-red-50 text-red-500'} group-hover:bg-indigo-600 group-hover:text-white transition">
                                <i data-lucide="server" class="w-5 h-5"></i>
                            </div>
                            <div class="min-w-0">
                                <h4 class="font-bold text-slate-900 text-base truncate">${srv.name}</h4>
                                <p class="text-[11px] font-mono text-slate-400 truncate">${srv.url}</p>
                            </div>
                        </div>
                        <span class="px-2.5 py-1 rounded-full text-[11px] font-bold shrink-0 ${srv.online ? 'bg-emerald-50 text-emerald-600' : 'bg-red-50 text-red-600'}">
                            ${srv.online ? '● Online' : '● Offline'}
                        </span>
                    </div>

                    <div class="grid grid-cols-2 gap-2.5 mb-3">
                        <div class="bg-slate-50 p-3 rounded-xl border border-slate-100">
                            <span class="text-[10px] font-bold uppercase text-slate-400 block">Total Keys</span>
                            <span class="text-lg font-bold text-slate-900">${totalKeys}</span>
                        </div>
                        <div class="bg-blue-50/60 p-3 rounded-xl border border-blue-100/70">
                            <span class="text-[10px] font-bold uppercase text-blue-500 block">Total Traffic</span>
                            <span class="text-lg font-bold text-blue-700">${formatBytes(totalTraffic)}</span>
                        </div>
                    </div>

                    <div class="grid grid-cols-3 gap-2 text-center">
                        <div class="bg-emerald-50/70 py-2 px-1.5 rounded-xl border border-emerald-100">
                            <span class="text-[10px] font-bold uppercase text-emerald-600 block">Active</span>
                            <span class="text-sm font-bold text-emerald-700">${activeKeys}</span>
                        </div>
                        <div class="bg-cyan-50/70 py-2 px-1.5 rounded-xl border border-cyan-100">
                            <span class="text-[10px] font-bold uppercase text-cyan-600 block">Online</span>
                            <span class="text-sm font-bold text-cyan-700">${onlineKeys}</span>
                        </div>
                        <div class="bg-rose-50/70 py-2 px-1.5 rounded-xl border border-rose-100">
                            <span class="text-[10px] font-bold uppercase text-rose-600 block">End</span>
                            <span class="text-sm font-bold text-rose-700">${endKeys}</span>
                        </div>
                    </div>
                `;
                cardsContainer.appendChild(card);
            });

            document.getElementById('db-overall-total').textContent = overallTotal;
            document.getElementById('db-overall-traffic').textContent = formatBytes(overallTraffic);
            document.getElementById('db-overall-active').textContent = overallActive;
            document.getElementById('db-overall-online').textContent = overallOnline;
            document.getElementById('db-overall-end').textContent = overallEnd;

            // Quick Filter Pills (All Keys + Each Server Name)
            const currentFilter = document.getElementById('db-server-filter').value || 'all';
            pillsContainer.innerHTML = '';

            const allBtn = document.createElement('button');
            allBtn.onclick = () => selectDbServerFilter('all');
            allBtn.className = `px-3.5 py-1.5 rounded-xl text-xs font-bold transition border ${currentFilter === 'all' ? 'bg-indigo-600 text-white border-indigo-600 shadow-xs' : 'bg-white text-slate-600 border-slate-200 hover:border-indigo-300'}`;
            allBtn.textContent = `All Keys (${globalAllKeys.length})`;
            pillsContainer.appendChild(allBtn);

            displayServers.forEach(srv => {
                const count = globalAllKeys.filter(k => k._serverUrl === srv.url).length;
                const isSelected = currentFilter === srv.url;
                const btn = document.createElement('button');
                btn.onclick = () => selectDbServerFilter(srv.url);
                btn.className = `px-3.5 py-1.5 rounded-xl text-xs font-bold transition border ${isSelected ? 'bg-indigo-600 text-white border-indigo-600 shadow-xs' : 'bg-white text-slate-600 border-slate-200 hover:border-indigo-300'}`;
                btn.textContent = `${srv.name} (${count})`;
                pillsContainer.appendChild(btn);
            });

            applyDatabaseFilter();
            lucide.createIcons();
        }

        function applyDatabaseFilter() {
            const srvFilter = document.getElementById('db-server-filter').value;
            const statusFilter = document.getElementById('db-status-filter').value;
            const searchVal = (document.getElementById('db-key-search').value || '').toLowerCase().trim();

            let filtered = globalAllKeys;

            if (srvFilter !== 'all') {
                filtered = filtered.filter(k => k._serverUrl === srvFilter);
            }

            if (statusFilter !== 'all') {
                filtered = filtered.filter(k => {
                    const st = analyzeKeyState(k, globalUsageMap);
                    if (statusFilter === 'active') return st.isActive;
                    if (statusFilter === 'online') return st.isOnline;
                    if (statusFilter === 'end') return st.isEnd;
                    return true;
                });
            }

            if (searchVal) {
                filtered = filtered.filter(k =>
                    (k.name || '').toLowerCase().includes(searchVal) ||
                    (k._serverName || '').toLowerCase().includes(searchVal) ||
                    String(k.id).includes(searchVal)
                );
            }

            const badge = document.getElementById('db-filtered-badge');
            if (badge) badge.textContent = `${filtered.length} Keys`;

            // Update pill active state without rebuilding server cards unnecessarily
            const pills = document.querySelectorAll('#db-server-pills button');
            pills.forEach((btn, idx) => {
                const isAll = idx === 0 && srvFilter === 'all';
                const targetUrl = idx > 0 && serverList[idx - 1] ? serverList[idx - 1].url : null;
                const isMatch = isAll || (targetUrl && targetUrl === srvFilter);
                if (isMatch) {
                    btn.className = 'px-3.5 py-1.5 rounded-xl text-xs font-bold transition border bg-indigo-600 text-white border-indigo-600 shadow-xs';
                } else {
                    btn.className = 'px-3.5 py-1.5 rounded-xl text-xs font-bold transition border bg-white text-slate-600 border-slate-200 hover:border-indigo-300';
                }
            });

            renderKeyCardsGrid('db-keys-list', filtered, globalUsageMap);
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
                globalOffsets = await offRes.json();
                const results = await statusRes.json();
                lastServerResults = results;

                let allKeys = [];
                const newUsageMap = {};
                const nextOnlineSet = new Set();
                const breakdown = document.getElementById('server-breakdown');
                breakdown.innerHTML = '';

                if (results.length === 0) {
                    breakdown.innerHTML = '<div class="text-xs text-slate-400">No servers added yet.</div>';
                }

                results.forEach((res, idx) => {
                    const srvName = res.name || "Server " + (idx+1);
                    if(res.online) {
                        const mappedKeys = (res.keys || []).map(k => ({
                            ...k, _serverUrl: res.url, _serverName: srvName, _srvIndex: res.index
                        }));
                        allKeys = allKeys.concat(mappedKeys);
                        Object.entries(res.metrics || {}).forEach(([k, v]) => { 
                            const compId = `${res.url}::${k}`;
                            newUsageMap[compId] = v;
                            // Detect active traffic flow (online key) since last poll
                            if (prevUsageMap[compId] !== undefined && v > prevUsageMap[compId]) {
                                nextOnlineSet.add(compId);
                            }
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
                
                prevUsageMap = { ...newUsageMap };
                globalUsageMap = newUsageMap;
                onlineCompositeIds = nextOnlineSet;
                globalAllKeys = allKeys; 

                applyFilter();
                if (!document.getElementById('view-database').classList.contains('hidden')) {
                    renderDatabaseView();
                }
            } catch(e) { console.error("Sync error:", e); }
            finally { if(manual && syncIcon) setTimeout(() => syncIcon.classList.remove('animate-spin'), 400); }
        }

        function renderKeyCardsGrid(containerId, keys, usageMap) {
            const list = document.getElementById(containerId);
            if (!list) return;
            list.innerHTML = '';
            if (keys.length === 0) {
                list.innerHTML = `<div class="col-span-full text-center py-12 bg-white rounded-2xl border border-dashed border-slate-300 text-slate-400 text-sm">No VPN keys found matching your filter.</div>`;
                return;
            }

            const sortedKeys = [...keys].sort((a,b) => parseInt(a.id) - parseInt(b.id));

            for (const key of sortedKeys) {
                const serverUrl = key._serverUrl; 
                const st = analyzeKeyState(key, usageMap);
                
                let statusBadge, cardClass, progressBarColor, percentage = 0, switchState = true;
                if (st.isEnd) {
                    switchState = !st.isBlocked;
                    percentage = 100;
                    progressBarColor = 'bg-slate-300';
                    cardClass = 'border-slate-200/80 bg-slate-50/80 opacity-85';
                    statusBadge = st.isExpired
                        ? `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-amber-100 text-amber-700">Expired (End)</span>`
                        : (st.isDataExhausted
                            ? `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-red-100 text-red-700">Data Full (End)</span>`
                            : `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-slate-200 text-slate-600">Disabled (End)</span>`);
                } else {
                    cardClass = 'border-slate-200/80 bg-white';
                    percentage = st.displayLimit > 0 ? Math.min((st.displayUsed / st.displayLimit) * 100, 100) : 8;
                    progressBarColor = percentage > 90 ? 'bg-amber-500' : (st.displayLimit > 0 ? 'bg-indigo-600' : 'bg-emerald-500');
                    statusBadge = st.isOnline
                        ? `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-cyan-50 text-cyan-700 inline-flex items-center gap-1"><span class="w-1.5 h-1.5 rounded-full bg-cyan-500 animate-pulse"></span>Online</span>`
                        : `<span class="px-2 py-0.5 rounded-md text-[11px] font-bold bg-emerald-50 text-emerald-600">Active</span>`;
                }

                let finalAccessUrl = formatAccessUrl(key.accessUrl); 
                if(st.cleanDisplayName) finalAccessUrl = `${finalAccessUrl.split('#')[0]}#${encodeURIComponent(st.cleanDisplayName)}`;
                const hiddifySubUrl = key._subUrl || `${window.location.origin}/sub/${key._srvIndex || 0}/${key.id}`;
                const limitText = st.displayLimit > 0 ? formatBytes(st.displayLimit) : 'Unlimited';
                const serverUrlEnc = encodeURIComponent(serverUrl);

                const card = document.createElement('div');
                card.className = `rounded-2xl shadow-xs border p-5 hover:shadow-md hover:border-indigo-200 transition-all flex flex-col justify-between ${cardClass}`;
                card.innerHTML = `
                    <div>
                        <div class="flex justify-between items-start gap-3 mb-4">
                            <div class="flex items-center min-w-0">
                                <div class="w-11 h-11 rounded-xl shrink-0 ${st.isEnd ? 'bg-slate-200 text-slate-500' : 'bg-indigo-50 text-indigo-600'} font-bold flex items-center justify-center mr-3.5 text-sm">${key.id}</div>
                                <div class="min-w-0">
                                    <h4 class="font-bold text-slate-900 text-base leading-snug truncate" title="${st.fullName}">${st.cleanDisplayName}</h4>
                                    <div class="flex flex-wrap items-center gap-2 mt-1">
                                        ${statusBadge}
                                        <span class="text-[11px] font-semibold text-indigo-600 bg-indigo-50 px-1.5 py-0.5 rounded">${key._serverName}</span>
                                        ${st.expireDate ? `<span class="text-[11px] text-slate-400 font-medium">${st.expireDate}</span>` : ''}
                                    </div>
                                </div>
                            </div>
                            <button onclick="toggleKey('${key.id}', ${st.isBlocked}, '${serverUrlEnc}')" class="relative shrink-0 w-11 h-6 rounded-full transition-colors focus:outline-none ${switchState ? 'bg-emerald-500' : 'bg-slate-300'}">
                                <span class="inline-block w-4 h-4 transform rounded-full bg-white shadow transition-transform mt-1 ${switchState ? 'translate-x-5' : 'translate-x-1'}"></span>
                            </button>
                        </div>

                        <div class="mb-4">
                            <div class="flex justify-between text-xs mb-1.5 font-bold text-slate-500">
                                <span>${formatBytes(st.displayUsed)}</span>
                                <span>${limitText}</span>
                            </div>
                            <div class="w-full bg-slate-100 rounded-full h-2 overflow-hidden">
                                <div class="${progressBarColor} h-2 rounded-full transition-all duration-500" style="width: ${percentage}%"></div>
                            </div>
                        </div>
                    </div>

                    <div class="flex justify-between items-center pt-3.5 border-t border-slate-100 gap-2">
                        <div class="flex space-x-1 shrink-0">
                            <button onclick="editKey('${key.id}', '${st.rawNameForEdit.replace(/'/g, "\\'")}', '${st.expireDate || ''}', ${st.displayLimit}, '${serverUrlEnc}')" class="p-2 text-slate-400 hover:text-indigo-600 hover:bg-indigo-50 rounded-xl transition" title="Edit / Top-up"><i data-lucide="sliders-horizontal" class="w-4 h-4"></i></button>
                            <button onclick="deleteKey('${key.id}', '${serverUrlEnc}')" class="p-2 text-slate-400 hover:text-red-600 hover:bg-red-50 rounded-xl transition" title="Delete Key"><i data-lucide="trash-2" class="w-4 h-4"></i></button>
                        </div>
                        <div class="flex items-center gap-1.5">
                            <button onclick="copyKey('${finalAccessUrl}', 'Outline Key Copied')" class="flex items-center px-2.5 py-2 bg-slate-900 hover:bg-indigo-600 text-white rounded-xl text-[11px] font-bold transition shadow-xs" title="Copy Outline ss:// Key">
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
                if(isBlocked) await callOutlineProxy(url, `/access-keys/${id}/data-limit`, 'DELETE');
                else await callOutlineProxy(url, `/access-keys/${id}/data-limit`, 'PUT', { limit: { bytes: 1 } });
                showToast(isBlocked ? "Enabled" : "Disabled", isBlocked ? "Key activated" : "Key blocked");
                refreshData();
            } catch(e) { showToast("Error", "Action failed", 'error'); }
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
            if (editingServerIndex > -1) {
                serverList[editingServerIndex] = { name: name || "Server", url: url };
                editingServerIndex = -1;
                document.getElementById('btn-add-server').innerText = "Add Server";
                document.getElementById('btn-cancel-server').classList.add('hidden');
                showToast("Updated", "Server updated (Click Save & Sync)");
            } else {
                serverList.push({ name: name || "Server", url: url });
                showToast("Added", "Server added (Click Save & Sync)");
            }
            renderServerList(); updateFilterOptions();
            document.getElementById('new-server-name').value = '';
            document.getElementById('new-server-url').value = '';
        }

        function editServer(index) {
            const s = serverList[index];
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
            serverList.forEach((s, idx) => {
                const isEditing = (idx === editingServerIndex);
                const item = document.createElement('div');
                item.className = `flex justify-between items-center p-3 rounded-xl border text-sm transition ${isEditing ? 'bg-indigo-50/70 border-indigo-400 ring-1 ring-indigo-400' : 'bg-slate-50 border-slate-200/70 hover:border-indigo-300'}`;
                item.innerHTML = `
                    <div onclick="editServer(${idx})" class="flex items-center gap-2.5 overflow-hidden flex-1 cursor-pointer group" title="Click to edit server">
                        <span class="bg-indigo-100 text-indigo-700 px-2.5 py-1 rounded-lg text-xs font-bold whitespace-nowrap group-hover:bg-indigo-600 group-hover:text-white transition">${s.name || "Server"}</span>
                        <span class="font-mono text-slate-600 group-hover:text-indigo-600 underline decoration-slate-300 group-hover:decoration-indigo-400 underline-offset-2 text-xs truncate">${s.url}</span>
                    </div>
                    <div class="flex items-center gap-1 ml-2 shrink-0">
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

        function addReseller() { const u = document.getElementById('resell-user').value.trim(); const p = document.getElementById('resell-pass').value.trim(); const b = document.getElementById('resell-bal').value.trim(); if(!u || !p || !b) return showToast("Missing", "All fields required", "warn"); if (editingResellerIndex > -1) { resellers[editingResellerIndex] = { username: u, password: p, balance: parseInt(b) }; editingResellerIndex = -1; document.getElementById('btn-add-reseller').innerText = "Add"; showToast("Updated", "Reseller updated"); } else { resellers.push({ username: u, password: p, balance: parseInt(b) }); showToast("Added", "Reseller added"); } renderResellers(); document.getElementById('resell-user').value = ''; document.getElementById('resell-pass').value = ''; document.getElementById('resell-bal').value = ''; }
        function editReseller(index) { const r = resellers[index]; document.getElementById('resell-user').value = r.username; document.getElementById('resell-pass').value = r.password; document.getElementById('resell-bal').value = r.balance; editingResellerIndex = index; document.getElementById('btn-add-reseller').innerText = "Update"; }
        function removeReseller(index) { if(!confirm("Delete this reseller?")) return; resellers.splice(index, 1); renderResellers(); if(index === editingResellerIndex) { editingResellerIndex = -1; document.getElementById('btn-add-reseller').innerText = "Add"; document.getElementById('resell-user').value = ''; document.getElementById('resell-pass').value = ''; document.getElementById('resell-bal').value = ''; } }
        function renderResellers() { const list = document.getElementById('reseller-list'); list.innerHTML = ''; if(resellers.length === 0) list.innerHTML = '<div class="text-center text-slate-400 text-xs py-3">No resellers added.</div>'; resellers.forEach((r, idx) => { const item = document.createElement('div'); item.className = 'flex justify-between items-center bg-slate-50 p-3 rounded-xl border border-slate-200/70'; item.innerHTML = `<div class="flex items-center space-x-3"><div class="bg-purple-100 text-purple-600 p-2 rounded-xl"><i data-lucide="user-check" class="w-4 h-4"></i></div><div><p class="text-sm font-bold text-slate-800">${r.username}</p><p class="text-xs text-slate-500 font-mono">Pass: ${r.password} | Bal: <span class="text-emerald-600 font-bold">${r.balance} Ks</span></p></div></div><div class="flex space-x-1"><button onclick="editReseller(${idx})" class="p-2 text-slate-400 hover:text-indigo-600 hover:bg-indigo-50 rounded-lg transition"><i data-lucide="pencil" class="w-4 h-4"></i></button><button onclick="removeReseller(${idx})" class="p-2 text-slate-400 hover:text-red-500 hover:bg-red-50 rounded-lg transition"><i data-lucide="trash-2" class="w-4 h-4"></i></button></div>`; list.appendChild(item); }); lucide.createIcons(); }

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
            if(newPort && newPort != currentPort) {
                try {
                    await fetch(`${nodeApi}/change-port`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ port: newPort }) });
                    showToast("Port Changed", `Moved to port ${newPort}. Reloading...`);
                } catch(e) {
                    showToast("Error", "Failed to change port", "error");
                    btn.innerHTML = originalHTML; btn.disabled = false; return;
                }
            }

            const payload = {
                api_urls: serverList,
                shop_title: document.getElementById('conf-shop-title').value.trim(),
                sub_domain: document.getElementById('conf-sub-domain').value.trim(),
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
                    support: document.getElementById('btn-support').value,
                    reseller: document.getElementById('btn-reseller').value,
                    resell_buy: document.getElementById('btn-resell-buy').value,
                    resell_create: document.getElementById('btn-resell-create').value,
                    resell_users: document.getElementById('btn-resell-users').value,
                    resell_extend: document.getElementById('btn-resell-extend').value,
                    resell_logout: document.getElementById('btn-resell-logout').value
                },
                payments: payments, plans: plans, reseller_plans: resellerPlans, resellers: resellers
            };

            try {
                const res = await fetch(`${nodeApi}/update-config`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
                if(res.ok) { 
                    showToast("Saved & Synced", "Settings updated on VPS"); 
                    if(newPort && newPort != currentPort) {
                        setTimeout(() => { window.location.port = newPort; }, 2000);
                    } else { 
                        setTimeout(() => {
                            fetchServerConfig(); refreshData();
                            btn.innerHTML = originalHTML; btn.disabled = false;
                        }, 1200); 
                    } 
                } else { throw new Error("API Error"); }
            } catch (error) { 
                showToast("Error", "Could not connect to VPS Backend", "error"); 
                btn.innerHTML = originalHTML; btn.disabled = false;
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
                    await fetch(`${nodeApi}/set-offset`, { method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({ keyId: targetId, offset: 0 }) });
                } 
                await callOutlineProxy(targetUrl, `/access-keys/${targetId}/name`, 'PUT', { name: name });
                if(inputVal > 0) { 
                    let newQuota = (unit === 'GB') ? Math.floor(inputVal * 1024 * 1024 * 1024) : Math.floor(inputVal * 1024 * 1024); 
                    let finalLimit = newQuota; 
                    if (targetId && isTopUp) { 
                        const mData = await callOutlineProxy(targetUrl, '/metrics/transfer', 'GET');
                        const currentRaw = (mData.bytesTransferredByUserId && mData.bytesTransferredByUserId[targetId]) || 0;
                        await fetch(`${nodeApi}/set-offset`, { method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({ keyId: targetId, offset: currentRaw }) });
                        finalLimit = currentRaw + newQuota; 
                    } else if (targetId) { 
                        const offset = globalOffsets[targetId] || 0;
                        finalLimit = offset + newQuota; 
                    } 
                    await callOutlineProxy(targetUrl, `/access-keys/${targetId}/data-limit`, 'PUT', { limit: { bytes: finalLimit } });
                } else { 
                    await callOutlineProxy(targetUrl, `/access-keys/${targetId}/data-limit`, 'DELETE');
                } 
                closeModal(); refreshData();
                showToast("Saved", "Key updated successfully"); 
            } catch(e) { showToast("Error", "Failed to save key", 'error'); }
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

cat << 'NGINX' > /etc/nginx/sites-available/default
server {
    listen 80;
    server_name _;
    root /var/www/html;
    index index.html;

    location /api/ {
        proxy_pass http://localhost:3000/api/;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_cache_bypass $http_upgrade;
    }

    location /sub/ {
        proxy_pass http://localhost:3000/sub/;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
    }

    location / {
        try_files $uri $uri/ =404;
    }
}
NGINX
systemctl restart nginx

echo -e "${GREEN}=== STEP 2 COMPLETE! ===${NC}"
echo -e "Panel URL: http://$(curl -s ifconfig.me)"
