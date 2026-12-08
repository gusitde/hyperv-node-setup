  // ---------------------------------------------------------------- capacity
  function entry(name, value, text) { return { name: name, value: value, text: text }; }
  function sideBars(title, a, b, max) { return '<h3>' + title + '</h3>' + barList([a, b], max); }
  function clusterSums() {
    var s = { mem: 0, cpu: 0, disk: 0, max: 0 };
    VMS.forEach(function (v) {
      s.mem += num(v.memNeedGB); s.cpu += num(v.cpu);
      if (v.usedGB != null) { s.disk += num(v.usedGB); s.max += num(v.diskGB); }
    });
    return s;
  }
  function sidesIntro() {
    var inFit = VMS.filter(counted).length;
    return '<p class="sub">What all ' + plural(VMS.length, 'VM') + ' of the scan use today, also those that cannot move as they are, ' +
      'against what this host has. The fit counts ' + inFit + ' of them as scanned. Each pair of bars shares one scale.</p>';
  }
  function sidesCard() {
    var s = clusterSums(), who = 'All VMs of ' + (CL.name || 'the cluster'), mem = num(H.memoryGB), lg = num(H.logical), size = num(VOL.sizeGB);
    return '<div class="card"><h2>The two sides, side by side</h2>' + sidesIntro() +
      sideBars('Memory', entry(who, s.mem, gb(s.mem) + ' needed'), entry(H.name, mem, mem > 0 ? gb(mem) + ' installed' : 'could not be read'),
        Math.max(s.mem, mem)) +
      sideBars('Processors', entry(who, s.cpu, fmt(s.cpu) + ' virtual'),
        entry(H.name, lg, lg > 0 ? fmt(lg) + ' logical (' + fmt(H.cores) + ' cores)' : 'could not be read'), Math.max(s.cpu, lg)) +
      sideBars('Disk', entry(who, s.disk, gb(s.disk) + ' on disk, ' + gb(s.max) + ' if full'),
        entry(H.name + ' ' + VOL.letter + ':', size, size > 0 ? gb(size) + ' (' + gb(VOL.freeGB) + ' free)' : 'could not be read'),
        Math.max(s.disk, size)) + '</div>';
  }
  function hostRows() {
    var mem = num(H.memoryGB) > 0 ? gb(H.memoryGB) + ' (' + gb(H.memoryFreeGB) + ' free now)' : 'could not be read';
    var vol = num(VOL.sizeGB) > 0 ? gb(VOL.sizeGB) + ', ' + gb(VOL.freeGB) + ' free' : 'could not be read';
    return row2('Processor', esc(H.cpuModel || '?') + ' &times; ' + num(H.sockets)) +
      row2('Cores / logical processors', num(H.logical) > 0 ? fmt(H.cores) + ' / ' + fmt(H.logical) : 'could not be read') +
      row2('Memory', esc(mem)) + row2('Data volume', esc(VOL.letter + ': ' + (VOL.label || '')) + ' &middot; ' + esc(vol)) +
      row2('Runs VM versions', esc((H.versions || []).join(', ') || '?')) +
      row2('Virtual switches', esc((H.switches || []).join(', ') || 'none')) +
      row2('Fastest network link', num(H.nicGbps) > 0 ? fmt(H.nicGbps, 1) + ' Gbps' : '?') + row2('VMs here today', String(HOSTVMS.length));
  }
  function hostCard() {
    var sys = H.os ? H.os + ' (build ' + H.build + ')' : 'Windows could not be read' + (H.error ? ': ' + H.error : '');
    return '<div class="card"><h2>This host: ' + esc(H.name) + '</h2><p class="sub">' + esc(sys) + '</p>' +
      '<div class="tablewrap" data-wrap="host"><table><tbody>' + hostRows() + '</tbody></table></div></div>';
  }
  function nodeRow(n) {
    return '<tr><td>' + esc(n.name) + '</td><td>' + esc(n.state) + (n.scanned ? '' : ' ' + badge('WARN', 'not scanned')) + '</td>' +
      '<td class="num">' + (n.scanned ? esc(n.vms) : '-') + '</td><td class="num">' + (num(n.logical) ? fmt(n.logical) : '-') + '</td>' +
      '<td class="num">' + (num(n.memoryGB) ? gb(n.memoryGB) : '-') + '</td><td>' + esc(n.cpuModel || '-') + '</td>' +
      '<td>' + esc(n.os ? n.os + ' (' + n.build + ')' : '-') + '</td></tr>';
  }
  function nodesTable() {
    if (!NODES.length) return '<p class="sub">No node was scanned.</p>';
    return '<div class="tablewrap" data-wrap="nodes"><table><thead><tr><th>Node</th><th>State</th><th class="num">VMs</th>' +
      '<th class="num">Logical</th><th class="num">Memory</th><th>Processor</th><th>System</th></tr></thead><tbody>' +
      NODES.map(nodeRow).join('') + '</tbody></table></div>';
  }
  function volumeEntry(c) {
    return entry(String(c.name || '').replace(/^.*\\/, '') + (c.label ? ' (' + c.label + ')' : ''), num(c.sizeGB) - num(c.freeGB),
      gb(num(c.sizeGB) - num(c.freeGB)) + ' used of ' + gb(c.sizeGB));
  }
  function volumesBars() {
    if (!(D.volumes || []).length) return '';
    var biggest = Math.max.apply(null, D.volumes.map(function (c) { return num(c.sizeGB); }));
    return '<h3>Cluster volumes</h3>' + barList(D.volumes.map(volumeEntry), biggest);
  }
  function clusterCard(scanned) {
    var cMem = 0, cLog = 0, cCores = 0;
    scanned.forEach(function (n) { cMem += num(n.memoryGB); cLog += num(n.logical); cCores += num(n.cores); });
    return '<div class="card"><h2>The cluster' + (CL.name ? ': ' + esc(CL.name) : '') + '</h2><p class="sub">' +
      scanned.length + ' of ' + plural(NODES.length, 'node') + ' scanned &middot; ' + fmt(cCores) + ' cores, ' + fmt(cLog) +
      ' logical processors, ' + gb(cMem) + ' memory</p>' + nodesTable() + volumesBars() + '</div>';
  }
  function topList(key, text) {
    return VMS.slice().sort(function (a, b) { return num(b[key]) - num(a[key]); }).slice(0, 10).map(function (v) {
      return { name: v.name, value: num(v[key]), text: text(v) };
    });
  }
  function topCard(title, rows) {
    return '<div class="card"><h2>' + title + '</h2>' + barList(rows, rows.length ? rows[0].value : 0) + '</div>';
  }
  function busyText(v) { return v.running ? ', ' + num(v.cpuUsage) + ' % of its node' : ''; }
  function topGrid() {
    var tm = topList('memNeedGB', function (v) { return gb(v.memNeedGB); });
    var td = topList('usedGB', function (v) { return v.usedGB == null ? '?' : gb(v.usedGB) + ' of ' + gb(v.diskGB); });
    var tc = topList('cpu', function (v) { return v.cpu + ' vCPU' + busyText(v); });
    return '<div class="grid g3">' + topCard('Largest by memory', tm) + topCard('Largest by disk', td) +
      topCard('Largest by processors', tc) + '</div>';
  }
  function renderCapacity() {
    var scanned = NODES.filter(function (n) { return n.scanned; });
    $('tab-capacity').innerHTML = sidesCard() + '<div class="grid g2">' + hostCard() + clusterCard(scanned) + '</div>' + topGrid();
  }

