import { Bench, CODES } from './bench.js';
import { decode } from './groove.js';
import { Shape, open } from './shape.js';

const $ = s => document.querySelector(s), root = document.documentElement;
const fromLink = () => { const m = location.hash.match(/^#g=([\w-]+)$/); return m && decode(m[1]); };
const sent = fromLink(), bench = new Bench({ seed: crypto.getRandomValues(new Uint32Array(1))[0], groove: sent }), shape = new Shape(bench.player);
const welcome = () => bench.say('Somebody sent you a groove', 'Their pegs, your sounds. Press Start.');
if (sent) welcome();
addEventListener('hashchange', () => { const g = fromLink(); if (g) { bench.setGroove(g); welcome(); scrollTo({ top: 0 }); } });

// ---------- controls ----------
// After a click the focus goes back to the page, so that space keeps meaning start and stop.
document.addEventListener('click', e => { const b = e.target.closest('button'); if (b && e.detail) b.blur(); });
$('#start').onclick = () => bench.toggle(); $('#bar-stop').onclick = () => bench.stop();
$('#new-sounds').onclick = () => bench.fill(); $('#new-groove').onclick = () => bench.newGroove();
let inView = true;
const showStop = () => { $('#bar-stop').hidden = !(bench.playing && !inView); };
bench.onPlay = on => { $('#start span').textContent = on ? 'Stop' : 'Start'; showStop(); };
new IntersectionObserver(es => { inView = es.at(-1).intersectionRatio > .3; showStop(); }, { threshold: [0, .3, .6] }).observe($('#bench'));

addEventListener('keydown', e => {
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.key === 'Escape') { bench.held ? bench.drop() : bench.stop(); return; }
  const at = e.target.closest?.('input,select,textarea,a,button'), onBench = at?.matches('.well,.hole,.lane');
  if (!inView || at?.matches('input:not([type=range]),select,textarea')) return;
  const key = CODES.indexOf(e.code);
  if (key >= 0 && !e.shiftKey) { e.preventDefault(); if (!e.repeat) bench.press(key); return; }
  if (at && !onBench) return;                                   // a focused button or link keeps its own space and return
  if (e.code === 'Space' && !at?.matches('.hole,.lane')) { e.preventDefault(); if (!e.repeat) bench.toggle(); }
  else if (e.key === 'Enter' && !onBench) { e.preventDefault(); if (!e.repeat) e.shiftKey ? bench.newGroove() : bench.fill(); }
});

// ---------- the lamp ----------
const lamp = $('#lamp'), showLamp = () => { lamp.lastElementChild.textContent = root.dataset.lamp === 'off' ? 'Lights on' : 'Lights off'; for (const m of document.querySelectorAll('meta[name=theme-color]')) m.content = root.dataset.lamp === 'off' ? '#23332E' : '#B0C0B7'; bench.wake(.1); shape.draw(); };
lamp.onclick = () => { root.dataset.lamp = root.dataset.lamp === 'off' ? 'on' : 'off'; try { localStorage.setItem('lamp', root.dataset.lamp); } catch {} showLamp(); };
showLamp();

// ---------- the disc ----------
$('#shape-play').onclick = () => shape.play();
$('#shape-next').onclick = () => { $('#to-bench').hidden = true; shape.another(); };
let own = null; const note = $('#own-note');
async function take(file) {
  if (!file) return; note.classList.remove('wrong');
  try { own = await open(file); shape.touched = true; shape.set(1); shape.show(own); $('#to-bench').hidden = false; note.textContent = 'Cut. It is only in this window, and gone when you close it.'; }
  catch (err) { note.textContent = err.message; note.classList.add('wrong'); }
}
$('#file').onchange = e => { take(e.target.files[0]); e.target.value = ''; };
$('#to-bench').onclick = () => { if (!own) return; bench.hold(own); $('#plate').scrollIntoView({ block: 'center', behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' }); };
let over = 0; const hasFile = e => [...(e.dataTransfer?.types || [])].includes('Files');
addEventListener('dragenter', e => { if (hasFile(e)) { over++; $('#drop').hidden = false; } });
addEventListener('dragleave', e => { if (hasFile(e) && --over <= 0) { over = 0; $('#drop').hidden = true; } });
addEventListener('dragover', e => { if (hasFile(e)) e.preventDefault(); });
addEventListener('drop', e => { if (!hasFile(e)) return; e.preventDefault(); over = 0; $('#drop').hidden = true; $('#shape').scrollIntoView({ block: 'center' }); take(e.dataTransfer.files[0]); });

// ---------- pictures of the app ----------
for (const b of document.querySelectorAll('.view-names button')) b.onclick = () => {
  for (const o of document.querySelectorAll('.view-names button')) o.setAttribute('aria-pressed', o === b);
  for (const f of document.querySelectorAll('.view-pictures figure')) f.hidden = f.dataset.view !== b.dataset.view;
};

// ---------- the link ----------
$('#copy').onclick = async () => {
  const link = bench.link(), field = $('#link');
  try { await navigator.clipboard.writeText(link); $('#copied').textContent = 'Copied. The link holds the pegs and the tempo, and no sound at all.'; field.hidden = true; }
  catch { field.hidden = false; field.value = link; field.select(); $('#copied').textContent = 'This browser won’t copy it for you, so here it is.'; }
};
window.rattletrap = { bench, shape };
