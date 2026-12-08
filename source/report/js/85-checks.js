  // ---------------------------------------------------------------- checks
  var CHECK_ORDER = { FAIL: 0, WARN: 1, INFO: 2, PASS: 3 };
  function checkKpis(count) {
    return '<div class="kpis k4">' +
      kpi('Fail', String(count.FAIL), 'stops VMs or the move') + kpi('Warn', String(count.WARN), 'needs a step or a decision first') +
      kpi('Info', String(count.INFO), 'worth knowing') + kpi('Pass', String(count.PASS), 'checked and fine') + '</div>';
  }
  function checkVms(c) {
    var vms = Array.isArray(c.vms) ? c.vms : [];
    if (!vms.length) return '';
    return '<details><summary>' + plural(vms.length, 'VM') + '</summary>' + esc(vms.join(', ')) + '</details>';
  }
  function checkItem(c) {
    return '<div class="check"><div>' + badge(c.level, c.level) + '</div><div><p class="ttl">' + esc(c.title) + ' <span class="chip">' +
      esc(c.area) + '</span></p><p class="det">' + esc(c.detail) + '</p>' + checkVms(c) + '</div></div>';
  }
  function checkRank(c) { return own(CHECK_ORDER, c.level) ? CHECK_ORDER[c.level] : 4; }
  // The findings are the scan's: what they were made for, and whether the reader has changed it since.
  function checksIntro() {
    var scan = VMS.filter(counted).length, list = selected();
    if (!VMS.length) return '<p class="sub">What the scan found, as it was made.</p>';
    var same = !policyChanged() && list.length === scan && list.every(counted);
    return '<p class="sub">The checks compare what the cluster\'s VMs need with what this host has, as scanned. The memory, disk and ' +
      'processor lines are for the ' + plural(scan, 'VM') + ' in the fit as scanned, at the scan\'s figures (' + esc(policyWords(scanPolicy())) +
      ').' + (same ? '' : ' You changed the choice or the figures since: the Overview and the Move time show your choice, these lines do not.') +
      '</p>';
  }
  function renderChecks() {
    var list = (D.checks || []).slice().sort(function (a, b) { return checkRank(a) - checkRank(b); });
    var count = { FAIL: 0, WARN: 0, INFO: 0, PASS: 0 };
    list.forEach(function (c) { if (own(count, c.level)) count[c.level]++; });
    $('tab-checks').innerHTML = checkKpis(count) + '<div class="card"><h2>What the scan found</h2>' + checksIntro() +
      list.map(checkItem).join('') + '</div>';
  }

