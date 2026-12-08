  // ---------------------------------------------------------------- move time
  var AGAIN = 'For a measured rate choose phase 3 again on the wizard\'s first page and say yes to the transfer test, then phase 4 for the report.';
  function assumedWords(p) {
    return 'not measured: ' + plainNumber(S.pol.assumedLinkPercent) + ' % of the ' + fmt(p.linkGbps, 1) + ' Gbps link ' +
      '(the fastest connected card of the slower side; 1 Gbps = 119.209 MB/s).';
  }
  function measuredWords(p) {
    var eff = plainNumber(S.pol.rateEfficiency) + ' %';
    if (!(num(p.diskWriteMBps) > 0)) {
      return 'measured with ' + p.node + ': what the network brings (' + fmt(p.downloadMBps) + ' MB/s), times ' + eff + '. The write rate of ' +
        VOL.letter + ': could not be measured, so the time rests on the network rate alone.';
    }
    return 'measured with ' + p.node + ': the slower of what the network brings (' + fmt(p.downloadMBps) + ' MB/s) and what ' + VOL.letter +
      ': takes (' + fmt(p.diskWriteMBps) + ' MB/s), times ' + eff + '.';
  }
  // Where the rate comes from, as one sentence.
  function rateWords(p) {
    var basis = rateBasis();
    if (basis === 'typed') return 'A rate you typed. The scan\'s rate is ' + (scanRate() > 0 ? rateText(scanRate()) + '.' : 'not known.');
    if (basis === 'measured') return sentence(measuredWords(p));
    var failed = p.error ? 'The transfer test did not work: ' + clause(p.error) + ' ' : '';
    if (basis === 'assumed') return failed + sentence(assumedWords(p)) + ' ' + AGAIN;
    return failed + 'No rate is known: type one. ' + AGAIN;
  }
  function timeKpis(list, e, p) {
    var windows = e.hours != null && e.dataGB > 0 && S.windowHours > 0 ? Math.ceil(e.hours / S.windowHours - 1e-9) : null;
    return '<div class="kpis">' +
      kpi('To transfer', gb(e.dataGB), plural(list.length, 'VM') + ': disks as they are on disk now, the memory of the running ones, ' +
        'the saved state of saved ones', 'dataGB') +
      kpi('Rate', S.rate > 0 ? rateText(S.rate) : 'unknown', S.rate > 0 ? fmt(gbpsOf(S.rate), 2) + ' Gbps on the wire' : 'type a rate below', 'rate') +
      kpi('Transfer time', timeShort(e), e.hours == null ? 'no rate known' : dur(e.hours) + ', one stream after another', 'hours') +
      kpi('Move windows', windows == null ? '-' : String(windows), 'of ' + plainNumber(S.windowHours) + ' hours each') +
      kpi('Moves at once', String(p.maxMigrations || '?') + ' / ' + String(p.maxStorageMigrations || '?'),
        'live / storage, this host\'s setting') + '</div>';
  }
  function rateCard(p) {
    return '<div class="card"><h2>The rate</h2><p class="sub" data-fig="basis" data-basis="' + esc(rateBasis()) + '">' + esc(rateWords(p)) +
      '</p><div class="controls"><label>Rate <input type="number" id="t-rate" min="1" max="20000" step="10" value="' +
      (S.rate > 0 ? Math.round(S.rate) : '') + '"> MB/s</label>' +
      '<label>One move window <input type="number" id="t-window" min="1" max="72" step="1" value="' + S.windowHours + '"> hours</label>' +
      '<button type="button" id="t-reset">Back to the scan\'s rate</button></div>' +
      '<ul class="assume"><li>The time is the data divided by the rate. Moves that run at the same time share the same path, ' +
      'so the total hardly changes.</li>' +
      '<li>A running VM also sends the memory pages it changes during the move: a busy VM takes longer than its size says.</li>' +
      '<li>Not in the time: the checks before each move, shutting a VM down where that is needed, and the tests after it.</li></ul></div>';
  }
  function moveRows(list) {
    return list.map(function (v) {
      var g = moveGB(v);
      return { name: v.name, value: g, text: gb(g) + (S.rate > 0 ? ', ' + dur(g * 1024 / S.rate / 3600) : '') };
    }).sort(function (a, b) { return b.value - a.value; });
  }
  function perVmCard(list) {
    var rows = moveRows(list), shown = rows.slice(0, 25);
    var sub = rows.length > shown.length ? 'The ' + shown.length + ' largest of ' + rows.length + ' chosen VMs.' : 'The chosen VMs, largest first.';
    return '<div class="card"><h2>Per VM</h2>' + (rows.length ? '<p class="sub">' + sub + '</p>' + barList(shown, shown[0].value) :
      '<p class="sub">No VM is chosen.</p>') + '</div>';
  }
  function onRate() {
    var x = parseFloat(this.value);
    S.rate = isFinite(x) && x > 0 ? x : 0;
    renderSoon();
  }
  function onWindow() {
    var x = parseFloat(this.value);
    S.windowHours = isFinite(x) && x > 0 ? x : 8;
    renderSoon();
  }
  function renderTime() {
    var list = selected(), e = estimate(list), p = D.path || {};
    $('tab-time').innerHTML = timeKpis(list, e, p) + rateCard(p) + perVmCard(list);
    $('t-rate').addEventListener('change', onRate);
    $('t-window').addEventListener('change', onWindow);
    $('t-reset').addEventListener('click', function () { S.rate = scanRate(); renderAll(); });
  }

