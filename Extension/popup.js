const text = (key) => chrome.i18n.getMessage(key);
for (const item of document.querySelectorAll('[data-text]')) item.textContent = text(item.dataset.text);
document.documentElement.lang = chrome.i18n.getUILanguage();
if (location.search === '?first') document.body.classList.add('first');

const name = document.getElementById('name');
const state = document.getElementById('state');

async function show() {
  const { connected } = await chrome.storage.session.get('connected');
  state.classList.toggle('on', Boolean(connected));
  state.textContent = text(connected ? 'connected' : 'waiting');
}

chrome.storage.local.get(['name', 'account']).then((saved) => {
  name.value = saved.name || '';
  name.placeholder = saved.account || text('namePlaceholder');
});
name.addEventListener('input', async () => {
  await chrome.storage.local.set({ name: name.value.trim() });
  chrome.runtime.sendMessage({ type: 'renamed' }).catch(() => {});
});
chrome.storage.onChanged.addListener(show);
show();
