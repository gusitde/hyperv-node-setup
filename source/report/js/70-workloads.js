  // ---------------------------------------------------------------- workloads
  var COLS = [['name', 'VM', ''], ['computer', 'Node', ''], ['state', 'State', ''], ['cpu', 'vCPU', 'num'], ['memNeedGB', 'Memory', 'num'],
    ['usedGB', 'On disk', 'num'], ['diskGB', 'Disk size', 'num'], ['version', 'Version', ''], ['flags', 'Notes', '']];
  // A configuration version as numbers: 9.0 before 10.0 before 11.0.
  function versionParts(s) { return String(s == null ? '' : s).split('.').map(function (p) { return parseInt(p, 10) || 0; }); }
  function compareVersions(a, b) {
    var x = versionParts(a), y = versionParts(b);
    for (var i = 0; i < Math.max(x.length, y.length); i++) {
      if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0);
    }
    return 0;
  }
  function compareKey(a, b, k) {
    if (k === 'version') return compareVersions(a.version, b.version);
    var x = a[k], y = b[k];
    if (x == null) x = -1;
    if (y == null) y = -1;
    return typeof x === 'number' && typeof y === 'number' ? x - y : String(x).localeCompare(String(y));
  }
  function byNameThenId(a, b) {
    var x = String(a.name).toLowerCase(), y = String(b.name).toLowerCase(), i = String(a.id), j = String(b.id);
    return x < y ? -1 : (x > y ? 1 : (i < j ? -1 : (i > j ? 1 : 0)));
  }
  function compareVms(k, dir) { return function (a, b) { return compareKey(a, b, k) * dir || byNameThenId(a, b); }; }
  // What the Find field searches: the row as it is shown, with the notes in their words and the text under them.
  function searchText(v) {
    var labels = flagsOf(v).map(function (fl) { return flagOf(fl)[1]; }).join(' ');
    return [v.name, v.computer, v.state, v.version, v.flags, labels, v.otherSide, v.switches, v.blockers].join(' ').toLowerCase();
  }
  function visibleRows() {
    var q = S.filter.toLowerCase().trim();
    return VMS.filter(function (v) { return !q || searchText(v).indexOf(q) >= 0; }).sort(compareVms(S.sort.key, S.sort.dir));
  }
  function fitBadge(list, f) {
    if (!f.judged) return badge('FAIL', 'cannot be judged');
    if (!list.length) return badge('INFO', 'none chosen');
    if (f.fitsAll) return verdictTails(list, f).length ? badge('WARN', 'all fit, see the Overview') : badge('OK', 'all fit comfortably');
    return badge(f.memLevel === 'FAIL' || f.diskLevel === 'FAIL' ? 'FAIL' : 'WARN', f.fitCount + ' of ' + list.length + ' fit comfortably');
  }
  function bestButton(list, f) {
    var off = !f.judged ? 'the fit cannot be judged' : (!list.length ? 'no VM is chosen' : (f.fitsAll ? 'every chosen VM fits already' : ''));
    return '<button type="button" id="w-best"' + (off ? ' disabled title="' + off + '"' : ' title="keeps the ' + f.fitCount + ' that fit"') +
      '>The most that fit</button>';
  }
  function workloadsIntro(list, f) {
    return '<div class="card"><h2>The VMs of the cluster</h2><p class="sub">Tick the VMs to count. The Overview and the Move time follow; ' +
      'the Checks tab and the side-by-side figures stay as scanned. "The most that fit" keeps, of the VMs now ticked, those that fit ' +
      'comfortably, the smallest first, as the console counts them.</p><p class="sub">Now: ' + plural(list.length, 'VM') + ' chosen, ' +
      gb(f.memIncomingGB) + ' memory, ' + gb(f.diskIncomingGB) + ' on disk, ' + fmt(f.cpuIncoming) + ' vCPU &middot; ' + fitBadge(list, f) + '</p>' +
      '<div class="controls"><label>Find <input type="text" id="w-filter" placeholder="name, node, note" value="' + esc(S.filter) + '"></label>' +
      '<button type="button" id="w-scan">Back to the scan\'s choice</button><button type="button" id="w-movable">All that can move</button>' +
      bestButton(list, f) + '<button type="button" id="w-none">None</button></div>';
  }
  function sortHeader(c) {
    var k = S.sort.key, dir = S.sort.dir, arrow = k === c[0] ? ' <span class="arrow">' + (dir > 0 ? '&uarr;' : '&darr;') + '</span>' : '';
    return '<th class="' + c[2] + '" aria-sort="' + (k === c[0] ? (dir > 0 ? 'ascending' : 'descending') : 'none') + '">' +
      '<button type="button" data-sort="' + c[0] + '">' + c[1] + arrow + '</button></th>';
  }
  function chipsOf(v) {
    return flagsOf(v).map(function (fl) {
      var d = flagOf(fl);
      return '<span class="chip ' + d[0] + '">' + esc(d[1]) + '</span>';
    }).join(' ');
  }
  function countBox(v, i) {
    var why = v.platform ? ' title="looks like a VM of Azure Local itself: left out of the fit unless you tick it"' : '';
    if (!v.movable) why = ' disabled title="' + esc(v.blockers) + '"';
    return '<input type="checkbox" data-vm="' + i + '" aria-label="Count ' + esc(v.name) + '"' + (S.sel[i] ? ' checked' : '') + why + '>';
  }
  function vmRow(v) {
    var other = v.otherSide && v.otherSide !== 'ok' ? '<div class="other">' + esc(v.otherSide) + '</div>' : '';
    return '<tr class="' + (v.movable ? '' : 'blocked') + '"><td>' + countBox(v, VMS.indexOf(v)) + '</td><td>' + esc(v.name) + '</td><td>' +
      esc(v.computer) + '</td><td>' + esc(v.state) + '</td><td class="num">' + esc(v.cpu) + '</td><td class="num">' + gb(v.memNeedGB) +
      '</td><td class="num">' + gb(v.usedGB) + '</td><td class="num">' + gb(v.diskGB) + '</td><td>' + esc(v.version) + '</td><td>' +
      (chipsOf(v) || '<span class="chip">no note</span>') + other + '</td></tr>';
  }
  function emptyRow() {
    var text = VMS.length ? 'No VM matches.' : (hasCluster ? 'No VM was found on the cluster.' : 'No VM of a cluster was scanned.');
    return '<tr><td colspan="10">' + text + '</td></tr>';
  }
  function vmTable(rows) {
    return '<div class="tablewrap" data-wrap="vms"><table id="w-table"><thead><tr><th><span class="sr">Count</span></th>' +
      COLS.map(sortHeader).join('') + '</tr></thead><tbody>' + (rows.map(vmRow).join('') || emptyRow()) + '</tbody></table></div></div>';
  }
  function hostVmRow(v) {
    return '<tr><td>' + esc(v.name) + '</td><td>' + esc(v.state) + '</td><td class="num">' + esc(v.cpu) + '</td><td class="num">' +
      gb(v.memNeedGB) + '</td><td class="num">' + gb(v.usedGB) + '</td><td>' + esc(v.version) + '</td></tr>';
  }
  function hostVmsCard() {
    if (!HOSTVMS.length) return '';
    return '<div class="card"><h2>Already on ' + esc(H.name) + '</h2><p class="sub">These VMs keep their share of the host: ' +
      'they are counted in every figure.</p><div class="tablewrap" data-wrap="hostvms"><table><thead><tr><th>VM</th><th>State</th>' +
      '<th class="num">vCPU</th><th class="num">Memory</th><th class="num">On disk</th><th>Version</th></tr></thead><tbody>' +
      HOSTVMS.map(hostVmRow).join('') + '</tbody></table></div></div>';
  }

