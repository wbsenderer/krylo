// Reads which chats are at work and which have answered.
//
// Claude writes it into the name its sidebar gives every chat for screen
// readers: "Weekly report, running". Nothing else on the page is looked at,
// and of a chat only its title and that mark leave it. When Krylo keeps an eye
// on the limits of this profile, the two meters in Settings, Usage are read too.

(() => {
  if (window.kryloWatches) return;
  window.kryloWatches = true;

  /** Whether this page's own chat has been seen at work, see `read`. */
  let ran = null;

  const CHAT = /^\/(chat|code|cowork|task|local_sessions|epitaxy)\/([\w-]*[0-9a-f]{6}[\w-]*)/i;
  const WORKS = /выполня|в работе|думает|викону|в роботі|думає|running|in progress|working|thinking|generating|responding/i;
  const ASKS = /ожида|жд[её]т|требу|нужен ответ|очіку|чека|потр[іе]б|waiting|awaiting|needs|requires|approval/i;
  // The one mark that says nothing about the state: "has an artifact".
  const ARTIFACT = /(содержит|містить|contains?|includes?|has)\s+(an?\s+)?\S*\s*(артефакт|artifact)\S*/gi;
  const SETTLES = 8000;
  const STOPS = /^(stop|остановить|прервать|зупинити|перервати)/i;

  /** The sidebar's own name of a chat, apart from the marks beside it. */
  function titleOf(link, whole) {
    const row = link.closest('li') || link.parentElement;
    for (const button of row ? row.querySelectorAll('button[aria-label]') : []) {
      const label = button.getAttribute('aria-label');
      const title = label.slice(label.indexOf(': ') + 2).trim();
      if (label.includes(': ') && title && whole.startsWith(title)) return title;
    }
    for (const part of link.querySelectorAll('span, div')) {
      const text = part.textContent.trim();
      if (!part.children.length && text && whole.startsWith(text)) return text;
    }
    return whole;
  }

  function nameOf(link) {
    const label = link.getAttribute('aria-label');
    if (label) return label.trim();
    const ids = (link.getAttribute('aria-labelledby') || '').split(/\s+/).filter(Boolean);
    const parts = ids.map((id) => document.getElementById(id)?.textContent.trim()).filter(Boolean);
    return parts.length ? parts.join(' ') : link.textContent.trim();
  }

  function stateOf(marks) {
    if (ASKS.test(marks)) return 'asks';
    if (WORKS.test(marks)) return 'working';
    // Whatever else is said of a chat is that there is something new in it.
    return marks.replace(ARTIFACT, '').replace(/[\s.,·—-]/g, '') ? 'unread' : '';
  }

  function read() {
    const chats = new Map();
    for (const link of document.querySelectorAll('a[href]')) {
      const found = CHAT.exec(link.pathname);
      if (!found || link.host !== location.host || link.closest('main')) continue;
      const whole = nameOf(link);
      const title = titleOf(link, whole);
      const state = stateOf(whole.slice(title.length));
      const known = chats.get(found[2]);
      if (!known || (!known.state && state)) chats.set(found[2], { id: found[2], path: found[0], title, state });
    }
    // The chat on this very page says it itself, sidebar or no sidebar.
    const here = CHAT.exec(location.pathname);
    if (!here || here[2] !== ran) ran = null;
    if (here) {
      const stops = [...document.querySelectorAll('main button[aria-label], fieldset button[aria-label]')]
        .some((button) => STOPS.test(button.getAttribute('aria-label')));
      const known = chats.get(here[2]);
      if (stops && (!known || !known.state)) {
        const title = known?.title || document.title.replace(/\s+[-–—|]\s+Claude$/, '');
        chats.set(here[2], { id: here[2], path: here[0], title, state: 'working' });
      }
      if (stops) ran = here[2];
      // No sidebar to say that it is over; the button that is gone does.
      else if (ran && !known) chats.set(ran, { id: ran, path: here[0], title: '', state: '' });
    }
    // A page that is still loading shows the list before the marks, and a
    // chat at work would seem to have stopped.
    if (performance.now() < SETTLES) {
      for (const [id, chat] of chats) if (!chat.state) chats.delete(id);
    }
    return {
      type: 'chats',
      chats: [...chats.values()],
      open: here ? here[2] : null,
      visible: document.visibilityState === 'visible',
      account: accountName(),
    };
  }

  /** What the account is called, at the foot of the sidebar: the first words
   *  on that button, the plan comes after. */
  function accountName() {
    const foot = document.querySelector('aside footer button, aside [role=contentinfo] button, footer button');
    if (!foot) return '';
    const words = document.createTreeWalker(foot, NodeFilter.SHOW_TEXT);
    while (words.nextNode()) {
      const text = words.currentNode.textContent.trim();
      // A single letter is the picture of somebody without a picture.
      if (text.length > 1) return text.slice(0, 24);
    }
    return '';
  }

  // MARK: Limits

  const USAGE = '#settings/usage';
  /** Opened by `look`, not by a person. */
  let ours = false;

  /** The two meters: how much is used, and how far their windows have got. */
  function limits() {
    if (location.hash !== USAGE) return null;
    const meters = [...document.querySelectorAll('[role=meter][aria-valuenow], [role=progressbar][aria-valuenow]')];
    const found = {};
    for (const meter of meters) {
      // As far up as the words are about this meter alone.
      let row = meter;
      while (row.parentElement && meters.filter((other) => row.parentElement.contains(other)).length === 1) {
        row = row.parentElement;
      }
      const words = (row.innerText || row.textContent).slice(0, 400);
      const used = Number(meter.getAttribute('aria-valuenow'));
      if (!Number.isFinite(used)) continue;
      const day = /(?:день|day)\s*(\d)/i.exec(words);
      const hours = /(?:(\d+)\s*(?:ч|год|h)\S*\s+)?(?:(\d+)\s*(?:м|хв|m)\S*\s+)?\S+\s+5\s*(?:ч|год|h)/i.exec(words);
      if (day || /недел|тиж|week/i.test(words)) {
        // The first is for all models; others may have a week of their own.
        found.week ??= { used, day: day ? Number(day[1]) : null };
      } else if (hours) {
        const passed = hours[1] || hours[2] ? Number(hours[1] || 0) * 60 + Number(hours[2] || 0) : null;
        // To five minutes, or it would be news every time it is read.
        const ends = passed === null ? null : Math.round((Date.now() / 60000 + 300 - passed) / 5) * 300;
        found.session ??= { used, ends };
      }
    }
    return found.week || found.session ? found : null;
  }

  function look() {
    if (document.visibilityState === 'visible' || location.hash) return false;
    ours = true;
    location.hash = USAGE;
    return true;
  }

  function unlook() {
    if (ours && location.hash === USAGE) history.back();
    ours = false;
  }

  // MARK: Reports

  let paused = false;
  let last = '';
  let at = 0;
  let timer = 0;

  function report(force) {
    clearTimeout(timer);
    timer = 0;
    at = Date.now();
    if (paused) return;
    const now = read();
    // Somebody has the page open himself: read along.
    if (!ours) now.limits = limits();
    const text = JSON.stringify(now);
    if (!force && text === last) return;
    last = text;
    // Throws once the extension has been updated under an open page; the new
    // copy has started its own watch by then.
    try {
      chrome.runtime.sendMessage(now).catch(() => {});
    } catch {
      stop();
    }
  }

  // A background tab gets its timers about once a minute, but hears about
  // changes at once, so a change after a pause is read on the spot.
  function changed() {
    if (Date.now() - at > 400) report(false);
    else if (!timer) timer = setTimeout(() => report(false), 400);
  }

  const observer = new MutationObserver(changed);
  function watch() {
    observer.observe(document.documentElement, {
      subtree: true, childList: true, characterData: true, attributes: true,
      attributeFilter: ['aria-label', 'aria-labelledby', 'aria-valuenow', 'href'],
    });
  }
  const moments = [[document, 'visibilitychange'], [window, 'focus'], [window, 'blur'], [window, 'popstate']];
  for (const [target, name] of moments) target.addEventListener(name, changed);
  // Somebody has come back to the page: out of the way at once.
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') unlook();
  });

  function stop() {
    observer.disconnect();
    for (const [target, name] of moments) target.removeEventListener(name, changed);
    window.kryloWatches = false;
  }

  chrome.runtime.onMessage.addListener((message, sender, answer) => {
    if (message.type === 'read') {
      if (paused) watch();
      paused = false;
      report(true);
    } else if (message.type === 'off') {
      paused = true;
      observer.disconnect();
      unlook();
    } else if (message.type === 'look') {
      answer(look());
    } else if (message.type === 'limits') {
      answer(limits());
    } else if (message.type === 'unlook') {
      unlook();
    }
  });
  chrome.storage.local.get('off').then(({ off }) => {
    paused = Boolean(off);
    if (paused) return;
    watch();
    report(true);
    if (performance.now() < SETTLES) setTimeout(() => report(true), SETTLES - performance.now() + 50);
  });
})();
