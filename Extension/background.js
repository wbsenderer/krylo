// Gathers what the open Claude tabs of this profile say and hands it to Krylo.
//
// Not over the network: Chrome itself starts the small relay that Krylo
// registered, and only this extension may ask for it.

const HOST = 'com.prspkn.krylo';
const tabs = new Map();
let port = null;
let sent = '';
let timer = 0;
let tried = 0;

// MARK: Krylo

async function connect() {
  // Every try starts a program; with Krylo closed a talkative page would
  // start one after another.
  if (port || Date.now() - tried < 1500) return;
  tried = Date.now();
  if (await isOff()) return;
  let opened;
  try {
    opened = chrome.runtime.connectNative(HOST);
  } catch {
    return;
  }
  port = opened;
  sent = '';
  opened.onMessage.addListener(heard);
  opened.onDisconnect.addListener(() => {
    // Read, or Chrome complains that nobody did.
    void chrome.runtime.lastError;
    if (port === opened) port = null;
    // Most likely Krylo is being updated and will be back in a moment.
    setTimeout(connect, 3000);
    chrome.storage.session.set({ connected: false });
  });
  await readAll();
  send();
}

async function heard(message) {
  if (message.type === 'hello') {
    chrome.storage.session.set({ connected: true });
    const mine = chrome.runtime.getManifest().version;
    const { triedVersion } = await chrome.storage.local.get('triedVersion');
    // Krylo was updated and has put a newer copy into the same folder. Once
    // per version: if the folder is some other one, this would never end.
    if (message.extension && message.extension !== mine && message.extension !== triedVersion) {
      await chrome.storage.local.set({ triedVersion: message.extension });
      chrome.runtime.reload();
    }
  } else if (message.type === 'open') {
    openChat(message.id, message.path);
  } else if (message.type === 'limits') {
    wanted = Boolean(message.on);
    if (!wanted) limits = null;
    soon();
    look();
  }
}

// MARK: The switch

async function isOff() {
  return Boolean((await chrome.storage.local.get('off')).off);
}

/** Off means off: nothing is read on any page and nobody is connected. */
async function switched() {
  const off = await isOff();
  chrome.action.setBadgeBackgroundColor({ color: '#55555e' });
  chrome.action.setBadgeText({ text: off ? 'off' : '' });
  if (!off) {
    tried = 0;
    await connect();
    return;
  }
  const open = await chrome.tabs.query({ url: 'https://claude.ai/*' });
  for (const tab of open) chrome.tabs.sendMessage(tab.id, { type: 'off' }).catch(() => {});
  tabs.clear();
  limits = null;
  if (port) {
    const last = { type: 'state', version: chrome.runtime.getManifest().version, profile: await profile() };
    try {
      port.postMessage({ ...last, tabs: 0, watched: null, chats: [], quiet: [], off: true });
    } catch { /* gone already */ }
    const leaving = port;
    port = null;
    // Chrome drops what is still on its way when the port closes.
    setTimeout(() => leaving.disconnect(), 300);
  }
  chrome.storage.session.set({ connected: false });
}

// MARK: Limits

const EVERY = 10 * 60_000;
const QUIET = 20_000;
/** Krylo watches the limits of this very profile. */
let wanted = false;
let limits = null;
let looked = 0;
let looking = false;

/** Opens Usage for a moment in a Claude tab nobody is looking at, and closes
 *  it again. No tab of its own: a whole Claude page would cost far more. */
async function look() {
  if (!wanted || !port || looking) return;
  const now = Date.now();
  if (limits && now - limits.at < EVERY) return;
  if (now - looked < 2 * 60_000) return;
  // Just left is not left: people flick between tabs.
  const [id] = [...tabs].find(([, tab]) => !tab.visible && now - tab.hidden > QUIET) || [];
  if (!id) return;
  looking = true;
  looked = now;
  const ask = (type) => chrome.tabs.sendMessage(id, { type }).catch(() => null);
  try {
    if (!(await ask('look'))) return;
    // Counted here and not on the page, whose timers run once a minute while
    // it is in the background. Two equal answers, or the meters may still be
    // filling.
    let before = '';
    for (let step = 0; step < 20; step += 1) {
      await new Promise((done) => setTimeout(done, 1000));
      const found = await ask('limits');
      const text = JSON.stringify(found);
      if (found && text === before) {
        limits = { ...found, at: Date.now() };
        soon();
        break;
      }
      before = text;
    }
  } finally {
    await ask('unlook');
    looking = false;
  }
}

async function openChat(id, path) {
  if (!/^\/[\w/-]+$/.test(path)) return;
  const open = await chrome.tabs.query({ url: 'https://claude.ai/*' });
  const own = [...tabs].find(([, tab]) => tab.open === id)?.[0];
  let tab = open.find((item) => item.id === own);
  if (tab) {
    await chrome.tabs.update(tab.id, { active: true });
  } else {
    tab = await chrome.tabs.create({ url: 'https://claude.ai' + path });
  }
  await chrome.windows.update(tab.windowId, { focused: true });
}

// MARK: Profile

async function profile() {
  const saved = await chrome.storage.local.get(['id', 'name', 'account']);
  if (!saved.id) {
    saved.id = crypto.randomUUID();
    await chrome.storage.local.set({ id: saved.id });
  }
  return { id: saved.id, name: saved.name || saved.account || 'Chrome' };
}

// MARK: Tabs

/** Two tabs may disagree: one in the background hears later. The chat's own
 *  page knows best, then a page on screen, then whichever spoke last. */
function gather() {
  const best = new Map();
  for (const tab of tabs.values()) {
    for (const chat of tab.chats) {
      const weight = tab.open === chat.id ? 2 : tab.visible ? 1 : 0;
      const known = best.get(chat.id);
      if (!known || weight > known.weight || (weight === known.weight && tab.at > known.at)) {
        best.set(chat.id, { ...chat, weight, at: tab.at });
      }
    }
  }
  const all = [...best.values()];
  return {
    chats: all.filter((chat) => chat.state).map(({ id, path, title, state }) => ({ id, path, title, state })),
    // Seen and silent. A chat that is in neither list is merely out of
    // sight: a folded sidebar must not pass for an answer.
    quiet: all.filter((chat) => !chat.state).map((chat) => chat.id),
  };
}

/** The chat in front of somebody's eyes: on screen, in the window in use. */
async function watched() {
  const [tab] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
  const open = tab && tabs.get(tab.id)?.open;
  if (!open) return null;
  const window = await chrome.windows.get(tab.windowId).catch(() => null);
  return window?.focused ? open : null;
}

async function send() {
  clearTimeout(timer);
  timer = 0;
  if (!port) return;
  const state = {
    type: 'state',
    version: chrome.runtime.getManifest().version,
    profile: await profile(),
    tabs: tabs.size,
    watched: await watched(),
    ...gather(),
  };
  if (wanted && limits) state.limits = { ...limits, at: Math.round(limits.at / 1000) };
  const text = JSON.stringify(state);
  if (text === sent || !port) return;
  sent = text;
  try {
    port.postMessage(state);
  } catch {
    port = null;
  }
}

function soon() {
  if (!timer) timer = setTimeout(send, 150);
}

async function readAll() {
  if (await isOff()) return;
  const open = await chrome.tabs.query({ url: 'https://claude.ai/*' });
  const ids = new Set(open.map((tab) => tab.id));
  for (const id of tabs.keys()) if (!ids.has(id)) tabs.delete(id);
  await Promise.all(open.map(async (tab) => {
    try {
      await chrome.tabs.sendMessage(tab.id, { type: 'read' });
    } catch {
      // Opened before the extension was added, or before its last update.
      if (!tab.discarded) {
        await chrome.scripting.executeScript({ target: { tabId: tab.id }, files: ['content.js'] }).catch(() => {});
      }
    }
  }));
}

chrome.runtime.onMessage.addListener((message, sender) => {
  if (message.type === 'renamed') {
    soon();
  } else if (message.type === 'switched') {
    switched();
  } else if (message.type === 'chats' && sender.tab) {
    // Chrome puts tabs nobody looks at to sleep, and this one is listened to.
    if (!tabs.has(sender.tab.id)) chrome.tabs.update(sender.tab.id, { autoDiscardable: false }).catch(() => {});
    const known = tabs.get(sender.tab.id);
    const hidden = message.visible ? 0 : known && !known.visible ? known.hidden : Date.now();
    if (message.limits && wanted) limits = { ...message.limits, at: Date.now() };
    tabs.set(sender.tab.id, { ...message, at: Date.now(), hidden });
    if (message.account) {
      chrome.storage.local.get('account').then(({ account }) => {
        if (account !== message.account) chrome.storage.local.set({ account: message.account }).then(soon);
      });
    }
    if (port) soon();
    else connect();
  }
});

chrome.tabs.onRemoved.addListener((id) => {
  if (tabs.delete(id)) soon();
});
chrome.tabs.onUpdated.addListener((id, change, tab) => {
  // The address is only told for pages this extension may see.
  if (change.status === 'loading' && !tab.url?.startsWith('https://claude.ai/') && tabs.delete(id)) soon();
});

chrome.tabs.onActivated.addListener(soon);
chrome.windows.onFocusChanged.addListener(soon);

// MARK: Life

chrome.alarms.create('pulse', { periodInMinutes: 0.5 });
chrome.alarms.onAlarm.addListener(() => {
  if (port) {
    readAll();
    look();
  } else {
    connect();
  }
});
chrome.runtime.onStartup.addListener(connect);
chrome.runtime.onInstalled.addListener(({ reason }) => {
  if (reason === 'install') chrome.tabs.create({ url: 'popup.html?first' });
});
switched();
