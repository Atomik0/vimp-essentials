// vimp-death's page: the death screen. Text is set as text.
const box = document.getElementById('death');
const title = document.getElementById('title');
const line = document.getElementById('line');

window.addEventListener('message', (e) => {
  const m = e.data || {};
  if (m.type === 'show') {
    title.textContent = m.title || 'WASTED';
    line.textContent = m.line || '';
    title.style.animation = 'none';
    void title.offsetWidth;
    title.style.animation = '';
    box.hidden = false;
  } else if (m.type === 'hide') {
    box.hidden = true;
  } else if (m.type === 'line') {
    line.textContent = m.line || '';
  } else if (m.type === 'pause') {
    box.classList.toggle('paused', !!m.paused);
  }
});
