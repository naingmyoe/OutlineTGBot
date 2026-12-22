cat << 'EOF' > /root/minitest.sh
#!/bin/bash

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}=== Telegram Mini App Installer (minitest.sh) ===${NC}"

if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}Please run as root${NC}"
  exit 1
fi

MINI_DIR="/var/www/html/mini"
mkdir -p "$MINI_DIR"

echo -e "${YELLOW}Writing ${MINI_DIR}/index.html ...${NC}"

cat << 'HTML' > "$MINI_DIR/index.html"
<!DOCTYPE html>
<html lang="my">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <title>VPN Mini App</title>
  <script src="https://telegram.org/js/telegram-web-app.js"></script>
  <style>
    :root {
      --bg: #0f172a;
      --card: #1e293b;
      --card-2: #273549;
      --text: #f8fafc;
      --muted: #94a3b8;
      --primary: #3b82f6;
      --primary-hover: #2563eb;
      --success: #10b981;
      --danger: #ef4444;
      --warning: #f59e0b;
      --border: #334155;
    }
    * { box-sizing: border-box; margin: 0; padding: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
    body {
      background: var(--bg);
      color: var(--text);
      padding: 14px;
      padding-bottom: 40px;
      min-height: 100vh;
    }
    .header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      margin-bottom: 14px;
      padding-bottom: 10px;
      border-bottom: 1px solid var(--border);
    }
    .header h2 { font-size: 18px; font-weight: 700; }
    .badge {
      font-size: 11px;
      padding: 4px 8px;
      border-radius: 999px;
      background: var(--card-2);
      color: var(--muted);
      font-weight: 600;
    }
    .badge.admin { background: rgba(245, 158, 11, 0.2); color: var(--warning); }
    .badge.active { background: rgba(16, 185, 129, 0.18); color: var(--success); }
    .badge.danger { background: rgba(239, 68, 68, 0.18); color: var(--danger); }
    .status-box {
      background: var(--card);
      border: 1px solid var(--border);
      padding: 14px;
      border-radius: 12px;
      text-align: center;
      color: var(--muted);
      font-size: 14px;
      margin-bottom: 12px;
    }
    .card {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 14px;
      margin-bottom: 12px;
    }
    .card-top {
      display: flex;
      justify-content: space-between;
      align-items: flex-start;
      gap: 8px;
      margin-bottom: 8px;
    }
    .key-name { font-size: 15px; font-weight: 700; word-break: break-word; }
    .server-tag { font-size: 12px; color: var(--primary); margin-top: 2px; font-weight: 600; }
    .meta {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 6px;
      font-size: 12px;
      color: var(--muted);
      margin-bottom: 10px;
    }
    .meta b { color: var(--text); font-weight: 600; }
    .progress-wrap {
      width: 100%;
      height: 7px;
      background: var(--card-2);
      border-radius: 999px;
      overflow: hidden;
      margin-bottom: 10px;
    }
    .progress-bar { height: 100%; background: var(--primary); border-radius: 999px; transition: width 0.3s; }
    .progress-bar.full { background: var(--danger); }
    .row { display: flex; gap: 8px; align-items: center; margin-top: 8px; }
    select, input {
      width: 100%;
      background: var(--card-2);
      color: var(--text);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 9px 10px;
      font-size: 13px;
      outline: none;
    }
    button {
      border: none;
      border-radius: 10px;
      padding: 9px 12px;
      font-size: 13px;
      font-weight: 600;
      cursor: pointer;
      color: #fff;
      background: var(--primary);
      white-space: nowrap;
      transition: opacity 0.2s;
    }
    button:active { opacity: 0.8; }
    button:disabled { opacity: 0.5; cursor: not-allowed; }
    .btn-success { background: var(--success); }
    .btn-danger { background: var(--danger); }
    .btn-secondary { background: var(--card-2); border: 1px solid var(--border); color: var(--text); }
    .btn-full { width: 100%; }
    .toast {
      position: fixed;
      left: 50%;
      bottom: 18px;
      transform: translateX(-50%);
      background: #111827;
      border: 1px solid var(--border);
      color: #fff;
      padding: 10px 16px;
      border-radius: 10px;
      font-size: 13px;
      z-index: 9999;
      display: none;
      max-width: 90%;
      text-align: center;
      box-shadow: 0 8px 24px rgba(0,0,0,0.45);
    }
    .modal-backdrop {
      position: fixed;
      inset: 0;
      background: rgba(0,0,0,0.65);
      display: none;
      align-items: center;
      justify-content: center;
      padding: 16px;
      z-index: 1000;
    }
    .modal {
      width: 100%;
      max-width: 380px;
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 16px;
    }
    .modal h3 { font-size: 16px; margin-bottom: 12px; }
    .field { margin-bottom: 10px; }
    .field label { display: block; font-size: 12px; color: var(--muted); margin-bottom: 4px; }
  </style>
</head>
<body>
  <div class="header">
    <div>
      <h2>🔑 VPN Mini App</h2>
      <div id="userInfo" style="font-size:12px; color:var(--muted); margin-top:2px;">Connecting...</div>
    </div>
    <div style="display:flex; gap:6px; align-items:center;">
      <span id="roleBadge" class="badge">User</span>
      <button class="btn-secondary" style="padding:6px 10px; font-size:12px;" onclick="loadAll()">🔄</button>
    </div>
  </div>

  <div id="statusBox" class="status-box">Loading keys...</div>
  <div id="keysList"></div>

  <!-- Admin Edit Modal -->
  <div id="editModal" class="modal-backdrop">
    <div class="modal">
      <h3>✏️ Edit Key (Admin)</h3>
      <input type="hidden" id="editToken" />
      <div class="field">
        <label>Key Name</label>
        <input type="text" id="editName" placeholder="Customer Name" />
      </div>
      <div class="field">
        <label>Data Limit (GB)</label>
        <input type="number" step="0.1" id="editLimitGB" placeholder="Leave empty to keep current" />
      </div>
      <div class="field">
        <label>Expire Date (YYYY-MM-DD)</label>
        <input type="text" id="editExpire" placeholder="2026-12-31" />
      </div>
      <div class="row" style="margin-top:14px;">
        <button class="btn-secondary btn-full" onclick="closeEditModal()">Cancel</button>
        <button class="btn-success btn-full" onclick="saveEditKey()">Save</button>
      </div>
    </div>
  </div>

  <div id="toast" class="toast"></div>

  <script>
    const tg = window.Telegram && window.Telegram.WebApp ? window.Telegram.WebApp : null;
    if (tg) {
      tg.ready();
      tg.expand();
    }

    const initData = tg ? (tg.initData || '') : '';
    const headers = {
      'Content-Type': 'application/json',
      'x-telegram-init-data': initData
    };

    let me = { isAdmin: false };
    let servers = [];

    function showToast(msg, duration = 2600) {
      const el = document.getElementById('toast');
      el.innerText = msg;
      el.style.display = 'block';
      clearTimeout(window._toastTimer);
      window._toastTimer = setTimeout(() => { el.style.display = 'none'; }, duration);
    }

    function formatBytes(bytes) {
      if (!bytes || bytes <= 0) return '0 B';
      const units = ['B', 'KB', 'MB', 'GB', 'TB'];
      const i = Math.min(Math.floor(Math.log(bytes) / Math.log(1024)), units.length - 1);
      return (bytes / Math.pow(1024, i)).toFixed(2) + ' ' + units[i];
    }

    function copyText(text, label) {
      if (!text) return showToast('Copy လုပ်စရာ Link မရှိပါ');
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(() => showToast(label + ' Copy ကူးပြီးပါပြီ ✅'))
          .catch(() => fallbackCopy(text, label));
      } else {
        fallbackCopy(text, label);
      }
    }

    function fallbackCopy(text, label) {
      const ta = document.createElement('textarea');
      ta.value = text;
      document.body.appendChild(ta);
      ta.select();
      document.execCommand('copy');
      document.body.removeChild(ta);
      showToast(label + ' Copy ကူးပြီးပါပြီ ✅');
    }

    async function loadAll() {
      const statusBox = document.getElementById('statusBox');
      const keysList = document.getElementById('keysList');
      statusBox.style.display = 'block';
      statusBox.innerText = 'Loading keys...';
      keysList.innerHTML = '';

      try {
        const [meRes, srvRes, keysRes] = await Promise.all([
          fetch('/api/mini/me', { headers }),
          fetch('/api/mini/servers', { headers }),
          fetch('/api/mini/keys', { headers })
        ]);

        if (meRes.status === 401 || keysRes.status === 401) {
          document.getElementById('userInfo').innerText = 'Unauthorized';
          statusBox.innerText = '⚠️ ဤစာမျက်နှာကို Telegram Bot ထဲကနေသာ ဖွင့်ပါ။';
          return;
        }

        me = await meRes.json();
        servers = await srvRes.json();
        const keys = await keysRes.json();

        document.getElementById('userInfo').innerText = `${me.name || 'User'} (ID: ${me.id})`;
        const roleBadge = document.getElementById('roleBadge');
        if (me.isAdmin) {
          roleBadge.innerText = 'Admin';
          roleBadge.className = 'badge admin';
        } else {
          roleBadge.innerText = 'User';
          roleBadge.className = 'badge';
        }

        if (!Array.isArray(keys) || keys.length === 0) {
          statusBox.innerText = 'သင့် Telegram ID ဖြင့် ဝယ်ယူထားသော Key မတွေ့ပါ။';
          return;
        }

        statusBox.style.display = 'none';
        keys.forEach(k => renderKeyCard(k, keysList));
      } catch (e) {
        statusBox.innerText = '❌ Server ချိတ်ဆက်မှု မအောင်မြင်ပါ။ ပြန်လည်ကြိုးစားပါ။';
      }
    }

    function renderKeyCard(k, container) {
      const card = document.createElement('div');
      card.className = 'card';

      let badgeHtml = '<span class="badge active">Active</span>';
      if (k.isBlocked) badgeHtml = '<span class="badge danger">Blocked</span>';
      else if (k.isExpired) badgeHtml = '<span class="badge danger">Expired</span>';
      else if (k.isFull) badgeHtml = '<span class="badge danger">Data Full</span>';
      else if (k.isTrial) badgeHtml = '<span class="badge">Trial</span>';

      const pct = k.limitBytes > 0 ? Math.min((k.usedBytes / k.limitBytes) * 100, 100) : 0;
      const otherServers = servers.filter(s => s.index !== k.serverIndex && (me.isAdmin || (s.online && s.enabled)));
      const optionsHtml = otherServers.map(s => `<option value="${s.index}">${s.name}${s.online ? '' : ' (OFFLINE)'}</option>`).join('');

      const switchHtml = (k.canSwitch && otherServers.length > 0) ? `
        <div class="row">
          <select id="sel-${k.token}">${optionsHtml}</select>
          <button onclick="switchServer('${k.token}')">Switch</button>
        </div>
      ` : '';

      const copyHtml = k.ssconfUrl ? `
        <div class="row">
          <button class="btn-secondary btn-full" onclick="copyText('${k.ssconfUrl.replace(/'/g, "\\'")}', 'Dynamic Key')">📋 Copy Dynamic Key (ssconf)</button>
        </div>
      ` : '';

      const adminHtml = me.isAdmin ? `
        <div class="row">
          <button class="btn-secondary btn-full" onclick='openEditModal(${JSON.stringify(k.token)}, ${JSON.stringify(k.rawName || k.name)}, ${JSON.stringify(k.expireDate || "")})'>✏️ Edit</button>
          <button class="btn-danger btn-full" onclick="deleteKey('${k.token}', ${JSON.stringify(k.name)})">🗑️ Delete</button>
        </div>
      ` : '';

      card.innerHTML = `
        <div class="card-top">
          <div>
            <div class="key-name">${escapeHtml(k.name)}</div>
            <div class="server-tag">🖥️ ${escapeHtml(k.serverName)}</div>
          </div>
          ${badgeHtml}
        </div>
        <div class="meta">
          <div>Used: <b>${formatBytes(k.usedBytes)}</b></div>
          <div>Limit: <b>${k.limitBytes > 0 ? formatBytes(k.limitBytes) : 'Unlimited'}</b></div>
          <div>Free: <b>${k.limitBytes > 0 ? formatBytes(k.remainingBytes) : 'Unlimited'}</b></div>
          <div>Expire: <b>${k.expireDate || '-'}</b></div>
        </div>
        <div class="progress-wrap">
          <div class="progress-bar ${pct >= 99 ? 'full' : ''}" style="width:${pct.toFixed(1)}%"></div>
        </div>
        ${copyHtml}
        ${switchHtml}
        ${adminHtml}
      `;
      container.appendChild(card);
    }

    function escapeHtml(str) {
      return String(str || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    }

    async function switchServer(token) {
      const sel = document.getElementById('sel-' + token);
      if (!sel) return;
      const targetServerIndex = Number(sel.value);
      showToast('Server ပြောင်းနေပါသည်... ခဏစောင့်ပါ');
      try {
        const res = await fetch('/api/mini/switch-server', {
          method: 'POST',
          headers,
          body: JSON.stringify({ token, targetServerIndex })
        });
        const data = await res.json();
        if (res.ok && data.success) {
          showToast(`✅ ${data.serverName} သို့ ပြောင်းပြီးပါပြီ`);
          loadAll();
        } else {
          showToast('❌ ' + (data.error || 'Switch failed'));
        }
      } catch (e) {
        showToast('❌ Network error');
      }
    }

    function openEditModal(token, name, expireDate) {
      document.getElementById('editToken').value = token;
      document.getElementById('editName').value = name || '';
      document.getElementById('editLimitGB').value = '';
      document.getElementById('editExpire').value = expireDate || '';
      document.getElementById('editModal').style.display = 'flex';
    }

    function closeEditModal() {
      document.getElementById('editModal').style.display = 'none';
    }

    async function saveEditKey() {
      const token = document.getElementById('editToken').value;
      const name = document.getElementById('editName').value.trim();
      const limitGB = document.getElementById('editLimitGB').value.trim();
      const expireDate = document.getElementById('editExpire').value.trim();
      if (!name) return showToast('Name ထည့်ပါ');
      try {
        const res = await fetch('/api/mini/edit-key', {
          method: 'POST',
          headers,
          body: JSON.stringify({ token, name, limitGB, expireDate })
        });
        const data = await res.json();
        if (res.ok && data.success) {
          closeEditModal();
          showToast('✅ ပြင်ဆင်ပြီးပါပြီ');
          loadAll();
        } else {
          showToast('❌ ' + (data.error || 'Edit failed'));
        }
      } catch (e) {
        showToast('❌ Network error');
      }
    }

    async function deleteKey(token, name) {
      if (!confirm(`"${name}" ကို အပြီးတိုင် ဖျက်မှာ သေချာပါသလား?`)) return;
      try {
        const res = await fetch('/api/mini/delete-key', {
          method: 'POST',
          headers,
          body: JSON.stringify({ token })
        });
        const data = await res.json();
        if (res.ok && data.success) {
          showToast('🗑️ Key ဖျက်ပြီးပါပြီ');
          loadAll();
        } else {
          showToast('❌ ' + (data.error || 'Delete failed'));
        }
      } catch (e) {
        showToast('❌ Network error');
      }
    }

    loadAll();
  </script>
</body>
</html>
HTML

chmod -R 755 "$MINI_DIR"

# Reload nginx if config test passes
if command -v nginx &> /dev/null; then
    nginx -t && systemctl reload nginx 2>/dev/null || true
fi

echo -e "${GREEN}=== minitest.sh COMPLETE ===${NC}"
echo -e "Mini App path: ${MINI_DIR}/index.html"
echo -e "Verify with: curl -I https://key.outlinevpn.dpdns.org:8443/mini/"
EOF
chmod +x /root/minitest.sh
/root/minitest.sh
