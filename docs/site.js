(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const field = $('demo-path'), crumbs = $('breadcrumbs'), list = $('file-list');
  const popup = $('suggestions'), play = $('demo-play'), feedback = $('demo-feedback');
  const folderSVG = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 6a2 2 0 0 1 2-2h6l2 3h8a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z"/></svg>';
  const data = {
    '/Users/Shared': ['Design', 'Documents', 'Projects'],
    '/Users/Shared/Projects': ['Brand Guidelines', 'Mobile App', 'Website Redesign'],
    '/Users/Shared/Projects/Website Redesign': ['Assets', 'Components', 'Research', 'Design notes.pdf'],
    '/Users/Shared/Documents': ['Invoices 2026', 'Notes'],
    '/Users/Shared/Documents/Invoices 2026': ['invoice-0142.pdf', 'invoice-0143.pdf']
  };
  let current = '/Users/Shared', selected = -1, matches = [], timer, running = !matchMedia('(prefers-reduced-motion: reduce)').matches;
  let interacting = false, step = 0, typed = 0;
  const target = '/Users/Shared/Projects/Website Redesign';
  function announce(message) { feedback.textContent = message; }
  function render(path, file) {
    current = path; $('folder-title').textContent = path.split('/').pop() || 'Macintosh HD';
    list.replaceChildren();
    (data[path] || ['Assets', 'Documents']).forEach(name => {
      const row = document.createElement('div'); row.className = 'demo-file' + (name === file ? ' selected' : '');
      row.innerHTML = folderSVG;
      const label = document.createElement('span'); label.className = 'file-name'; label.textContent = name;
      const type = document.createElement('span'); type.className = 'file-type'; type.textContent = name.includes('.') ? 'PDF-Dokument' : 'Ordner';
      row.append(label, type); list.append(row);
    });
    crumbs.replaceChildren();
    const parts = path.split('/').filter(Boolean);
    parts.forEach((part, i) => {
      if (i) { const sep = document.createElement('span'); sep.textContent = '›'; sep.setAttribute('aria-hidden', 'true'); crumbs.append(sep); }
      const button = document.createElement('button'); button.type = 'button'; button.textContent = part;
      button.title = '/' + parts.slice(0,i+1).join('/');
      button.addEventListener('click', e => { e.stopPropagation(); stop(); render(button.title); finish(); announce('Demo: Breadcrumb geöffnet.'); });
      crumbs.append(button);
    });
  }
  function edit(focus = true) {
    crumbs.hidden = true; field.hidden = false; field.value = current;
    if (focus) { field.focus({preventScroll:true}); field.select(); }
  }
  function finish() { field.hidden = true; crumbs.hidden = false; popup.hidden = true; selected = -1; }
  function complete() {
    const text = field.value, slash = text.lastIndexOf('/'), base = text.slice(0,slash) || '/', prefix = text.slice(slash+1).toLocaleLowerCase('de');
    matches = (data[base] || []).filter(name => name.toLocaleLowerCase('de').startsWith(prefix));
    popup.replaceChildren();
    matches.forEach((name,i) => {
      const button = document.createElement('button'); button.type = 'button'; button.className = 'suggestion-button' + (selected === i ? ' active' : '');
      button.setAttribute('role','option'); button.setAttribute('aria-selected', String(selected === i)); button.innerHTML = folderSVG;
      const text = document.createElement('span'); text.textContent = name + (name.includes('.') ? '' : '/'); button.append(text);
      button.addEventListener('mousedown', e => e.preventDefault());
      button.addEventListener('click', () => { stop(); accept(i); field.focus({preventScroll:true}); }); popup.append(button);
    });
    popup.hidden = !matches.length;
  }
  function accept(i) { const name = matches[i]; if (!name) return; field.value = field.value.slice(0,field.value.lastIndexOf('/')+1) + name + (name.includes('.') ? '' : '/'); selected = -1; complete(); field.setSelectionRange(field.value.length,field.value.length); }
  function navigate() {
    const input = field.value.replace(/\/$/,'');
    if (data[input]) { render(input); finish(); announce('Demo: Im selben Fenster zu ' + input.split('/').pop() + ' navigiert.'); }
    else {
      const slash = input.lastIndexOf('/'), parent = input.slice(0,slash), file = input.slice(slash+1);
      if (data[parent]?.includes(file)) { render(file.includes('.') ? parent : input, file); finish(); announce(file.includes('.') ? 'Demo: Ordner geöffnet und Datei markiert.' : 'Demo: Ordner geöffnet.'); }
      else { announce('Die Website ist eine Vorschau. Probiere /Users/Shared/Projects oder /Users/Shared/Documents/Invoices 2026/invoice-0142.pdf.'); }
    }
  }
  function stop() { running = false; interacting = true; clearTimeout(timer); updatePlay(); }
  function updatePlay() { play.textContent = running ? 'Animation pausieren' : 'Animation abspielen'; play.setAttribute('aria-pressed', String(!running)); }
  document.querySelector('.finder-demo').addEventListener('pointerdown', stop, {capture:true});
  $('address-area').addEventListener('click', e => { stop(); if (e.target === field || popup.contains(e.target) || e.target.closest('button')) return; edit(); announce('Demo-Pfad eingeben. Tab vervollständigt, Enter navigiert, Escape bricht ab.'); });
  field.addEventListener('input', () => { stop(); selected = -1; complete(); });
  field.addEventListener('keydown', e => {
    if (['Enter','Escape','Tab','ArrowDown','ArrowUp'].includes(e.key)) {
      if (e.key === 'Tab' && !matches.length) return;
      e.preventDefault(); stop();
      if (e.key === 'Escape') finish();
      if (e.key === 'Enter') { if (selected >= 0) accept(selected); navigate(); }
      if (e.key === 'Tab') accept(selected >= 0 ? selected : 0);
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { selected = Math.max(0,Math.min(matches.length-1,selected+(e.key === 'ArrowDown' ? 1 : -1))); complete(); }
    }
  });
  document.querySelector('.finder-demo').addEventListener('keydown', e => { if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'l') { e.preventDefault(); stop(); edit(); } });
  document.querySelector('.finder-demo').addEventListener('focusin', () => { if (!interacting) stop(); });
  play.addEventListener('click', () => { if (running) stop(); else { running = true; interacting = false; step = typed = 0; render('/Users/Shared'); finish(); updatePlay(); tick(); } });
  function tick() {
    if (!running || document.hidden) return;
    let delay = 1300;
    if (step === 0) { render('/Users/Shared'); finish(); step++; }
    else if (step === 1) { edit(false); field.value = ''; typed = 0; step++; delay = 300; }
    else if (step === 2) { typed++; field.value = target.slice(0,typed); selected = -1; complete(); delay = 45; if (typed >= target.length) { step++; delay = 1000; } }
    else if (step === 3) { render(target); finish(); step++; delay = 2300; }
    else { step = 0; delay = 400; }
    timer = setTimeout(tick,delay);
  }
  document.addEventListener('visibilitychange', () => { clearTimeout(timer); if (!document.hidden && running) tick(); });
  render(current); updatePlay();
  if (running) timer = setTimeout(tick,1600);
})();
