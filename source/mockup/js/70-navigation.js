  // the list of questions
  function groupButton(i) {
    var q = Q[i], b = document.createElement('button');
    b.type = 'button'; b.className = 'qbtn'; b.id = 'qb' + i;
    b.innerHTML = '<span class="num">' + q.n + '</span><span>' + esc(q.title) + '<small>' + esc(q.short) + '</small></span>';
    b.addEventListener('click', function () { show(i, true); });
    return b;
  }
  function buildGroups() {
    var groups = {}, order = [], gEl = $('groups');
    Q.forEach(function (q, i) {
      if (!groups[q.group]) { groups[q.group] = []; order.push(q.group); }
      groups[q.group].push(i);
    });
    order.forEach(function (g) {
      var d = document.createElement('div'); d.className = 'group';
      d.innerHTML = '<h2>' + esc(g) + '</h2>';
      groups[g].forEach(function (i) { d.appendChild(groupButton(i)); });
      gEl.appendChild(d);
    });
  }
  function defaultHtml(q) {
    if (q.key === 'DataTarget') return 'none: you mark one place';
    if (q.key === 'ClusterName') return 'empty = none: no link';
    if (q.key === 'VMVlanId') return 'the VLAN ID of the marked ports (on an existing switch: of the host\'s card), else <code>0</code>';
    if (q.def === '') return q.required ? '<span class="chip danger">none, required</span>' : 'empty = any network';
    return '<code>' + esc(q.def) + '</code>';
  }
  function whenText(q) {
    var pl = place();
    if (q.key === 'VolumeLabel' && pl && (pl.kind === 'volume' || pl.kind === 'asis')) {
      return q.when + ' Not asked now: ' + pl.k + ' is an existing volume.';
    }
    return q.when;
  }
  function renderInfo(q) {
    $('i-title').textContent = q.n + '. ' + q.title;
    $('i-key').textContent = 'JSON key: "' + q.key + '"';
    $('i-does').textContent = q.does;
    $('i-def').innerHTML = defaultHtml(q);
    $('i-when').textContent = whenText(q);
    $('i-check').textContent = q.check;
    $('i-step').innerHTML = q.step.map(function (s) { return '<span class="chip hit">' + esc(s) + '</span>'; }).join('');
    $('d-cap').textContent = 'What question ' + q.n + ' changes';
  }
  function show(i, focus) {
    cur = Math.max(0, Math.min(Q.length - 1, i));
    var q = Q[cur];
    var isPick = q.type === 'adapters' || q.type === 'store';
    $('promptline').hidden = isPick; $('picker').hidden = !isPick;
    if (isPick) renderPicker();
    Q.forEach(function (_, k) { $('qb' + k).setAttribute('aria-current', k === cur ? 'true' : 'false'); });
    $('prompt').textContent = promptText(q) + ' ';
    var inp = $('answer'); inp.value = '';
    inp.placeholder = q.type === 'iso' ? 'D:\\ISO\\WS2022.iso' : (shown(q) !== '' ? 'Enter keeps ' + shown(q) : 'type an answer');
    $('verdict').textContent = q.required && q.def === '' ? 'No default: Enter cancels, nothing is changed.' : 'Enter keeps the value in [ ].';
    renderConsole(q, null, null);
    renderInfo(q);
    hitOn(q.n); paint();
    if (focus && !isPick) inp.focus({ preventScroll: true });
  }
  function submit() {
    var q = Q[cur], typed = $('answer').value, r = check(q, typed);
    r.prompt = promptText(q);
    if (r.ok) { A[q.key] = r.value; if (q.key === 'VMVlanId' && !r.keep) vlanSetByUser = true; clearBad(q); }
    else if (!r.cancel) { bad[q.n] = true; $('qb' + cur).classList.add('bad'); }
    renderConsole(q, r, typed);
    $('prompt').textContent = promptText(q) + ' ';
    $('verdict').textContent = r.ok ? 'Accepted. The wizard goes on with the next question.' :
      (r.cancel ? 'In the wizard the phase would end here (exit code 2).' : 'The wizard asks again (up to 3 tries).');
    $('answer').value = '';
    paint();
  }
  function onKey(e) {
    if (e.target && e.target.id === 'answer') return;
    if (e.key === 'ArrowDown' || e.key === 'ArrowRight') { show(cur + 1, false); }
    if (e.key === 'ArrowUp' || e.key === 'ArrowLeft') { show(cur - 1, false); }
  }
  function toggleTheme() {
    var r = document.documentElement, dark = r.getAttribute('data-theme') === 'dark' ||
      (!r.getAttribute('data-theme') && window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches);
    r.setAttribute('data-theme', dark ? 'light' : 'dark');
  }
