// Only the static host needs a download counter. The game owns all states,
// including startup errors. Stop updating when it changes the loading text.
(() => {
  if (!window.PerformanceObserver) return;
  const label = document.getElementById('loading');
  const total = Number(document.currentScript.dataset.images);
  const loaded = new Set();
  let last = label.textContent;
  const observer = new PerformanceObserver(list => {
    if (label.hidden || label.textContent !== last) return observer.disconnect();
    for (const entry of list.getEntries()) {
      if (entry.initiatorType === 'img' && /\/art\/[a-z0-9-]+\.(png|webp)$/.test(entry.name)) {
        loaded.add(entry.name);
      }
    }
    if (loaded.size && loaded.size <= total) {
      last = 'Preparing the campaign… ' + loaded.size + ' / ' + total;
      label.textContent = last;
    }
    if (loaded.size >= total) observer.disconnect();
  });
  observer.observe({entryTypes:['resource']});
})();
