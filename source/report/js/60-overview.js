  // ---------------------------------------------------------------- overview
  function verdictCard(v, f) {
    return '<div class="card verdict ' + verdictClass(v, f) + '" id="verdict"><p class="big">' + esc(v.big) + '</p>' +
      v.more.map(function (m) { return '<p>' + esc(m) + '</p>'; }).join('') + '</div>';
  }
  function memoryKpiNote(f) {
    if (fitUnknownOfHost('memory')) return 'this host\'s memory could not be read';
    return gb(f.memUsableGB) + ' usable on this host';
  }
  function diskKpiNote() {
    if (!(num(VOL.sizeGB) > 0)) return VOL.letter + ': could not be read';
    return gb(VOL.freeGB) + ' free on ' + VOL.letter + ':';
  }
  function fitUnknownOfHost(what) { return fitUnknown({ size: num(VOL.sizeGB) }).indexOf(what) >= 0; }
  // The VMs that can move as they are. A VM of Azure Local itself is none of them: it stays where it is.
  function movableNote() {
    var can = movableVms().filter(function (v) { return !v.platform; }).length;
    return plural(can, 'VM') + (can === 1 ? ' can move as it is' : ' can move as they are');
  }
  function kpiRow(list, f, e) {
    return '<div class="kpis">' +
      kpi('VMs chosen', list.length + ' of ' + VMS.length, movableNote(), 'chosen') +
      kpi('Virtual processors', fmt(f.cpuIncoming),
        f.cpuLogical > 0 ? fmt(f.cpuLogical) + ' logical on this host' : 'this host\'s processors could not be read', 'cpuIncoming') +
      kpi('Memory needed', gb(f.memIncomingGB), memoryKpiNote(f), 'memIncomingGB') +
      kpi('On disk today', gb(f.diskIncomingGB), diskKpiNote(), 'diskIncomingGB') +
      kpi('Transfer time', timeShort(e), gb(e.dataGB) + (S.rate > 0 ? ' at ' + rateText(S.rate) : ', no rate known'), 'time') + '</div>';
  }
  function figs(a, b) { return '<div class="figs"><span>' + a + '</span><span>' + b + '</span></div>'; }
  function unreadText(what) { return '<p class="sub">' + esc(what) + ' could not be read: nothing is said to fit.</p>'; }
  function memoryBody(f, P) {
    var t = f.t;
    if (fitUnknownOfHost('memory')) return unreadText('This host\'s memory');
    if (!(t.usable > 0)) return '<p class="sub">' + esc('No memory is left for VMs: ' + plainNumber(P.hostReserveGB) + ' GB of ' + gb(H.memoryGB) +
      ' are kept for the host.') + '</p>';
    return meter(t.memHost, t.memIn, t.usable, t.usable * P.comfortPercent / 100, gb);
  }
  function memoryCard(f, P) {
    return resourceCard('Memory', f.memLevel, memoryBody(f, P) +
      figs('Used after the move: ' + figure('memPercent', pctText(f.memPercent)) + (f.memPercent == null ? '' : ' of what this host can give'),
        'worst case: ' + figure('memWorstPercent', pctText(f.memWorstPercent)) + ' (dynamic memory at its maximum, at most what this host can give)'));
  }
  function diskCard(f, P) {
    var t = f.t, body = t.size > 0 ? meter(t.usedNow, t.diskIn, t.size, t.size * P.comfortPercent / 100, gb)
      : unreadText('The data volume ' + VOL.letter + ':');
    return resourceCard('Disk on ' + VOL.letter + ':', f.diskLevel, body +
      figs('Full after the move: ' + figure('diskPercent', pctText(f.diskPercent)),
        'if every virtual disk grows to its size: ' + figure('diskWorstPercent', pctText(f.diskWorstPercent))));
  }
  function vcpu(x) { return fmt(x) + ' vCPU'; }
  function cpuCard(f, P) {
    var t = f.t, cap = num(H.logical) * P.cpuRatio;
    var body = num(H.logical) > 0 ? meter(t.cpuHost, t.cpuIn, cap, cap, vcpu) : unreadText('This host\'s processors');
    return resourceCard('Processors', f.cpuLevel, body +
      figs('Virtual to logical: ' + figure('cpuRatio', ratioText(f.cpuRatio)), 'counts what is assigned, not what is used'));
  }
  function resourceGrid(f) { return '<div class="grid g3">' + memoryCard(f, S.pol) + diskCard(f, S.pol) + cpuCard(f, S.pol) + '</div>'; }
  function renderOverview() {
    var list = selected(), f = fitSummary(list), v = verdictOf(list, f);
    if (hasCluster && VMS.length) v.more = v.more.concat(scopeNotes(list));
    $('tab-overview').innerHTML = verdictCard(v, f) + kpiRow(list, f, estimate(list)) + resourceGrid(f) + policyCard();
    bindPolicy();
  }

