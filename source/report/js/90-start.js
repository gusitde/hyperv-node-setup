  // ---------------------------------------------------------------- start
  // A redraw keeps what has the keyboard focus and how far each table is scrolled sideways.
  function focusKey(el) {
    if (!el || el === document.body || !el.getAttribute) return null;
    if (el.getAttribute('data-vm') != null) return '[data-vm="' + el.getAttribute('data-vm') + '"]';
    if (el.getAttribute('data-sort') != null) return '[data-sort="' + el.getAttribute('data-sort') + '"]';
    return el.id ? '#' + el.id : null;
  }
  function wrapScrolls() {
    var out = {};
    Array.prototype.forEach.call(document.querySelectorAll('[data-wrap]'), function (w) { out[w.getAttribute('data-wrap')] = w.scrollLeft; });
    return out;
  }
  function keep(draw) {
    var key = focusKey(document.activeElement), scrolls = wrapScrolls();
    draw();
    Array.prototype.forEach.call(document.querySelectorAll('[data-wrap]'), function (w) {
      var x = scrolls[w.getAttribute('data-wrap')];
      if (x) w.scrollLeft = x;
    });
    var el = key && document.querySelector(key);
    if (el && el !== document.activeElement) el.focus({ preventScroll: true });
  }
  function drawAll() { renderOverview(); renderCapacity(); renderWorkloads(); renderTime(); renderPath(); renderChecks(); expose(); }
  function renderAll() { keep(drawAll); }
  // After a field's change event: Chrome fires it while the focus is on its way to the next field, so the
  // redraw waits until the focus has arrived there.
  function renderSoon() { window.setTimeout(renderAll, 0); }
  // The figures of the page as data, so that a test can compare them with the script's own sums.
  function expose() {
    var list = selected(), f = fitSummary(list);
    window.__report = { chosen: list.map(function (v) { return v.id; }), fit: f, estimate: estimate(list), rate: S.rate,
      basis: rateBasis(), policy: S.pol, verdict: verdictOf(list, f) };
  }
  renderAll();
  showTab('overview');
