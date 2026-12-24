// Everything here is an extra. The page is complete and readable without it.
(() => {
  const root = document.documentElement;
  const all = (selector, from = document) => [...from.querySelectorAll(selector)];

  // Storage can be blocked, for example in private windows.
  const saved = {
    get theme() { try { return localStorage.getItem('oo-theme'); } catch { return null; } },
    set theme(value) { try { localStorage.setItem('oo-theme', value); } catch { /* not remembered */ } },
  };

  // Runs before the page is drawn, so a saved theme never flashes.
  if (saved.theme) root.dataset.theme = saved.theme;

  function themeToggle() {
    const icon = (shape) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true">${shape}</svg>`;
    const sun = icon('<circle cx="12" cy="12" r="5"/><path d="M12 1v2M12 21v2M4.22 4.22l1.42 1.42M18.36 18.36l1.42 1.42M1 12h2M21 12h2M4.22 19.78l1.42-1.42M18.36 5.64l1.42-1.42"/>');
    const moon = icon('<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/>');
    const isDark = () => (root.dataset.theme || (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light')) === 'dark';

    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'theme-toggle';
    const draw = () => {
      button.innerHTML = isDark() ? sun : moon;
      button.title = isDark() ? 'Use light theme' : 'Use dark theme';
      button.setAttribute('aria-label', button.title);
    };
    button.addEventListener('click', () => {
      root.dataset.theme = saved.theme = isDark() ? 'light' : 'dark';
      draw();
    });
    draw();
    document.body.append(button);
  }

  function contractPanel() {
    const badge = document.querySelector('.version-badge');
    if (!badge) return;
    const panel = document.getElementById('contract-panel');
    badge.addEventListener('click', () => {
      panel.hidden = !panel.hidden;
      badge.setAttribute('aria-expanded', String(!panel.hidden));
    });
  }

  // Marks the section being read in the table of contents.
  function contentsHighlight() {
    const links = new Map(all('nav.toc a').map((link) => [link.hash.slice(1), link]));
    if (!links.size) return;
    const mark = (id) => links.forEach((link, key) => link.classList.toggle('active', key === id));
    const observer = new IntersectionObserver((entries) => {
      entries.filter((entry) => entry.isIntersecting).forEach((entry) => mark(entry.target.id));
    }, { rootMargin: '0px 0px -70% 0px' });
    all('#article h2[id]').forEach((heading) => observer.observe(heading));
    const target = decodeURIComponent(location.hash.slice(1));
    mark(links.has(target) ? target : links.keys().next().value);
  }

  function librarySearch() {
    const input = document.getElementById('search-input');
    const nothing = document.getElementById('no-results');
    if (!input || !nothing) return;
    const items = all('.card, #library tbody tr').map((item) => [item, item.textContent.toLowerCase()]);
    const filter = () => {
      const query = input.value.trim().toLowerCase();
      let found = 0;
      for (const [item, text] of items) {
        item.hidden = !text.includes(query);
        if (!item.hidden) found += 1;
      }
      nothing.hidden = found > 0;
      document.getElementById('library').hidden = found === 0;
    };
    input.addEventListener('input', filter);
    filter(); // a browser may restore the last search on reload
  }

  function librarySort() {
    const headers = all('#library th');
    const body = document.querySelector('#library tbody');
    const compare = new Intl.Collator(undefined, { numeric: true, sensitivity: 'base' }).compare;
    headers.forEach((header, column) => header.addEventListener('click', () => {
      const ascending = header.getAttribute('aria-sort') !== 'ascending';
      const value = (row) => row.cells[column].dataset.sort ?? row.cells[column].textContent;
      const rows = all('tr', body).sort((a, b) => compare(value(a), value(b)) * (ascending ? 1 : -1));
      headers.forEach((other) => other.setAttribute('aria-sort', 'none'));
      header.setAttribute('aria-sort', ascending ? 'ascending' : 'descending');
      body.append(...rows);
    }));
  }

  document.addEventListener('DOMContentLoaded', () => {
    for (const feature of [themeToggle, contractPanel, contentsHighlight, librarySearch, librarySort]) {
      try { feature(); } catch (error) { console.error(error); } // one failure must not stop the rest
    }
  });
})();
