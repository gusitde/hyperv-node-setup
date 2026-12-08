  // ---------------------------------------------------------------- tabs
  var failCount = (D.checks || []).filter(function (c) { return c.level === 'FAIL'; }).length;
  var TABS = [['overview', 'Overview'], ['capacity', 'CPU, memory, disk'], ['workloads', 'Workloads'], ['time', 'Move time'],
    ['path', 'Network path'], ['checks', 'Checks']];
  // The Checks tab carries the number of findings that fail, and the number of nodes whose VMs are missing.
  function checkCounts() {
    var out = failCount ? '<span class="count" title="findings that fail" aria-label=", ' + failCount + ' fail">' + failCount + '</span>' : '';
    if (MISSING.length) {
      out += '<span class="count warn" title="nodes not scanned: their VMs are missing" aria-label=", ' +
        plural(MISSING.length, 'node') + ' not scanned">' + plural(MISSING.length, 'node') + ' not scanned</span>';
    }
    return out;
  }
  function tabButton(t) {
    return '<button type="button" role="tab" id="tabbtn-' + t[0] + '" aria-controls="tab-' + t[0] +
      '" aria-selected="false" tabindex="-1">' + t[1] + (t[0] === 'checks' ? checkCounts() : '') + '</button>';
  }
  function tabPanel(t) {
    return '<section class="panel" role="tabpanel" id="tab-' + t[0] + '" aria-labelledby="tabbtn-' + t[0] + '" hidden></section>';
  }
  $('tablist').innerHTML = TABS.map(tabButton).join('');
  $('panels').innerHTML = TABS.map(tabPanel).join('');
  function showTab(id, focus) {
    S.tab = id;
    TABS.forEach(function (t) {
      var on = t[0] === id, b = $('tabbtn-' + t[0]);
      b.setAttribute('aria-selected', on ? 'true' : 'false'); b.tabIndex = on ? 0 : -1;
      $('tab-' + t[0]).hidden = !on;
      if (on && focus) b.focus();
    });
  }
  function onTabClick(e) {
    var b = e.target.closest('button[role=tab]');
    if (b) showTab(b.id.replace('tabbtn-', ''));
  }
  function onTabKey(e) {
    var i = TABS.map(function (t) { return t[0]; }).indexOf(S.tab);
    if (e.key === 'ArrowRight') { showTab(TABS[(i + 1) % TABS.length][0], true); e.preventDefault(); }
    if (e.key === 'ArrowLeft') { showTab(TABS[(i + TABS.length - 1) % TABS.length][0], true); e.preventDefault(); }
  }
  $('tablist').addEventListener('click', onTabClick);
  $('tablist').addEventListener('keydown', onTabKey);

