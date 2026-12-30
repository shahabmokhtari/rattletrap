// Runs before anything is drawn, so that the page never flashes the wrong colour.
(function () {
  var saved = null; try { saved = localStorage.getItem('lamp'); } catch (e) {}
  document.documentElement.dataset.lamp = saved || (matchMedia('(prefers-color-scheme: dark)').matches ? 'off' : 'on');
  document.documentElement.classList.add('js');
})();
