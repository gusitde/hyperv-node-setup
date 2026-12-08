  // ---------------------------------------------------------------- path
  function stage(title, lines, slow) {
    return '<div class="stage' + (slow ? ' slow' : '') + '"><p class="t" title="' + esc(title) + '">' + esc(title) + '</p>' +
      lines.map(function (l) { return '<p class="m">' + esc(l) + '</p>'; }).join('') + '</div>';
  }
  function networkLines(p) {
    if (p.measured) return [fmt(p.downloadMBps) + ' MB/s from the node', fmt(p.uploadMBps) + ' MB/s to the node', 'SMB, TCP 445 and 6600'];
    var link = num(p.linkGbps) > 0 ? fmt(p.linkGbps, 1) + ' Gbps link' : 'link speed unknown';
    return [link, p.error ? 'the transfer test did not work' : 'not measured', 'SMB, TCP 445 and 6600'];
  }
  function diskLines(p) {
    var w = num(p.diskWriteMBps), write = 'write rate not measured';
    if (w > 0) write = (p.measured ? 'takes ' : 'the test wrote ') + fmt(w) + ' MB/s';
    else if (p.measured) write = 'write rate could not be measured';
    var free = num(VOL.sizeGB) > 0 ? gb(VOL.freeGB) + ' free' : 'the volume could not be read';
    return [write, free, (p.option || '') + (p.auth ? ', ' + p.auth : '')];
  }
  function pathNote(p) {
    if (p.measured) {
      var w = num(p.diskWriteMBps) > 0 ? '' : ' The write rate of ' + VOL.letter + ': could not be measured: the move time rests on the network rate alone.';
      return 'Measured with a ' + fmt(p.sizeMB) + ' MB test file between ' + p.node + ' and this host; the slowest stage has the thick border.' + w;
    }
    var wrote = num(p.diskWriteMBps) > 0 ? ' The write to ' + VOL.letter + ': reached ' + fmt(p.diskWriteMBps) + ' MB/s.' : '';
    if (p.error) return 'The transfer test did not work: ' + clause(p.error) + wrote + ' The move time rests on an assumption. ' + AGAIN;
    return 'Nothing was measured. ' + AGAIN;
  }
  function pathCard(p) {
    var slowDisk = p.measured && num(p.diskWriteMBps) > 0 && num(p.diskWriteMBps) < num(p.downloadMBps), slowNet = p.measured && !slowDisk;
    var who = CL.name || 'The cluster', arrow = '<span class="flow" aria-hidden="true">&rarr;</span>';
    return '<div class="card"><h2>The path a move takes</h2><p class="sub">From a cluster node, over the network, onto this host\'s data volume. ' +
      esc(pathNote(p)) + '</p><div class="stages" role="img" aria-label="The path of a move: cluster, network, this host\'s data volume">' +
      stage(who, [plural(NODES.length, 'node') + ', ' + plural(VMS.length, 'VM'), 'reads the VM\'s disks', '(not measured)'], false) + arrow +
      stage('Network', networkLines(p), slowNet) + arrow + stage(H.name + ' ' + VOL.letter + ':', diskLines(p), slowDisk) + '</div></div>';
  }
  function portState(x) { return x === 'open' ? badge('OK', 'open') : badge('FAIL', String(x || 'unknown')); }
  function inboundRows(inb, p) {
    var nets = inb.anyNetwork ? 'any network' : ((inb.networks || []).join(', ') || 'none named');
    return row2('Live migration into this host', inb.migrationOn ? badge('OK', 'on') : badge('FAIL', 'off')) +
      row2('TCP 6600 (live migration)', portState(inb.port6600)) + row2('TCP 445 (the VM\'s storage)', portState(inb.port445)) +
      row2('Takes live migrations on', esc(nets)) +
      row2('Sign-in, transport', esc((p.auth || '?') + ', ' + (p.option || '?'))) +
      row2('Moves at once', esc((p.maxMigrations || '?') + ' live, ' + (p.maxStorageMigrations || '?') + ' storage'));
  }
  // What a move from the cluster INTO this host needs of this host: it connects to this host's TCP 6600 and 445.
  function inboundCard(p) {
    var inb = H.inbound;
    var body = inb ? '<div class="tablewrap" data-wrap="inbound"><table><tbody>' + inboundRows(inb, p) + '</tbody></table></div>'
      : '<p class="sub">This scan holds no figures about it.</p>';
    return '<div class="card"><h2>What a move into this host needs</h2><p class="sub">A move from the cluster connects to this host on ' +
      'TCP 6600 (the live migration) and TCP 445 (the storage of the VM).</p>' + body + '</div>';
  }

