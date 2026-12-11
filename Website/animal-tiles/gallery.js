
(() => {
  const controls = document.querySelector('.devices');
  const grid = document.getElementById('gallery');
  const status = document.getElementById('gallery-status');
  const source = document.getElementById('gallery-data');
  if (!controls || !grid || !status || !source) return;
  let galleries;
  try { galleries = JSON.parse(source.textContent); } catch { return; }
  controls.hidden = false;
  controls.addEventListener('click', event => {
    const button = event.target.closest('button[data-device]');
    if (!button || !controls.contains(button)) return;
    const entries = galleries[button.dataset.device];
    if (!Array.isArray(entries) || entries.length === 0) return;
    const fragment = document.createDocumentFragment();
    entries.forEach(entry => {
      const figure = document.createElement('figure');
      const link = document.createElement('a');
      link.href = entry.src; link.target = '_blank'; link.rel = 'noopener';
      const image = document.createElement('img');
      image.src = entry.src; image.alt = entry.caption;
      image.width = entry.width; image.height = entry.height;
      image.loading = 'lazy'; image.decoding = 'async';
      const caption = document.createElement('figcaption');
      caption.textContent = entry.caption;
      link.append(image); figure.append(link, caption); fragment.append(figure);
    });
    grid.replaceChildren(fragment);
    grid.dataset.count = String(entries.length);
    controls.querySelectorAll('button[data-device]').forEach(item => item.setAttribute('aria-pressed', String(item === button)));
    status.textContent = `${button.textContent} · ${entries.length} ${status.dataset.countLabel}`;
  });
})();
