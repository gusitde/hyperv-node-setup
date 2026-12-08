  // ---------------------------------------------------------------- pieces
  var BADGE_CLASS = { PASS: 'ok', OK: 'ok', WARN: 'warn', FAIL: 'fail', INFO: 'info' };
  function badge(level, text) {
    return '<span class="state ' + (own(BADGE_CLASS, level) ? BADGE_CLASS[level] : 'info') + '">' + esc(text || level) + '</span>';
  }
  // The level of one resource (the script's memLevel, diskLevel, cpuLevel) as a badge.
  var LEVEL_WORDS = { PASS: ['OK', 'comfortable'], WARN: ['WARN', 'tight'], FAIL: ['FAIL', 'does not fit'], UNKNOWN: ['INFO', 'unknown'] };
  function levelBadge(level) {
    var w = own(LEVEL_WORDS, level) ? LEVEL_WORDS[level] : ['INFO', level];
    return badge(w[0], w[1]);
  }
  // A bar from 0 to its capacity: what the host's own VMs take, what the chosen VMs add, and a dashed mark at "comfortable".
  function meter(hostPart, inPart, capacity, comfortAt, unit) {
    var total = hostPart + inPart, scale = Math.max(capacity, total, 0.0001);
    var a = 100 * Math.min(hostPart, scale) / scale, b = 100 * Math.min(inPart, Math.max(0, capacity - hostPart)) / scale;
    var over = total > capacity ? 100 * (total - Math.max(capacity, hostPart)) / scale : 0;
    var mark = 100 * comfortAt / scale;
    return '<div class="meter"><div class="track" role="img" aria-label="' + esc(unit(total) + ' of ' + unit(capacity)) + '">' +
      '<div class="seg host" style="width:' + a + '%"></div><div class="seg in" style="width:' + b + '%"></div>' +
      (over > 0 ? '<div class="seg over" style="width:' + over + '%"></div>' : '') +
      '<div class="mark" style="left:' + mark + '%" title="comfortable up to here"></div></div>' +
      '<div class="scale"><span>0</span><span>comfortable up to ' + esc(unit(comfortAt)) + '</span><span>' + esc(unit(scale)) +
      '</span></div></div>';
  }
  function resourceCard(title, level, body) {
    return '<div class="card"><h2>' + esc(title) + ' ' + levelBadge(level) + '</h2>' + body + '</div>';
  }
  function barRow(r, max, cls) {
    var width = max > 0 ? Math.max(1, 100 * r.value / max) : 0;
    return '<span class="name" title="' + esc(r.name) + '">' + esc(r.name) + '</span>' +
      '<span class="bar"><i class="' + (cls || '') + '" style="width:' + width + '%"></i></span>' +
      '<span class="v">' + esc(r.text) + '</span>';
  }
  function barList(rows, max, cls) {
    if (!rows.length) return '<p class="sub">Nothing to show.</p>';
    return '<div class="bars">' + rows.map(function (r) { return barRow(r, max, cls); }).join('') + '</div>';
  }
  // A key figure. fig names the figure for a test that compares the page with the script.
  function kpi(label, value, note, fig) {
    return '<div class="kpi"><p class="lbl">' + esc(label) + '</p><p class="val"' + (fig ? ' data-fig="' + fig + '"' : '') + '>' + esc(value) +
      '</p><p class="note">' + esc(note) + '</p></div>';
  }
  function figure(name, text) { return '<b data-fig="' + name + '">' + esc(text) + '</b>'; }
  function row2(a, b) { return '<tr><th scope="row">' + a + '</th><td>' + b + '</td></tr>'; }

