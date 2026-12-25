  // ---------------------------------------------------------------- path: node by node
  function answers(up, ok) { return up ? (ok ? badge('OK', 'answers') : badge('WARN', 'no answer')) : '-'; }
  // Constrained delegation in one direction. Between two editions of Windows a VM moves by copy, which needs none.
  function delegation(n, flag) {
    if (n.twoEditions) return badge('INFO', 'not needed');
    return flag ? badge('OK', 'set') : badge('FAIL', 'missing');
  }
  function signIn(n) {
    if (!n.auth) return '-';
    return n.auth === 'Kerberos' ? badge('OK', 'Kerberos') : badge(n.twoEditions ? 'INFO' : 'WARN', n.auth);
  }
  function nodeNetworks(n) {
    if (!n.auth) return '-';
    return n.anyNetwork ? 'any' : esc((n.networks || []).join(', ') || 'none named');
  }
  function checkNodeRow(n) {
    var up = n.state === 'Up';
    return '<tr><td>' + esc(n.name) + '</td><td>' + esc(n.state) + '</td><td>' + answers(up, n.port6600) + '</td><td>' + answers(up, n.port445) +
      '</td><td>' + delegation(n, n.delegationTo) + '</td><td>' + delegation(n, n.delegationFrom) + '</td><td>' + signIn(n) + '</td><td>' +
      nodeNetworks(n) + '</td><td class="num">' + (num(n.nicGbps) ? fmt(n.nicGbps, 1) + ' Gbps' : '-') + '</td><td class="num">' +
      (n.latencyMs == null ? '-' : fmt(n.latencyMs, 1) + ' ms') + '</td></tr>';
  }
  function nodeByNodeCard() {
    return '<div class="card"><h2>Node by node</h2><div class="tablewrap" data-wrap="pathnodes"><table><thead><tr><th>Node</th><th>State</th>' +
      '<th>TCP 6600 to the node</th><th>TCP 445 to the node</th><th>Delegation to it</th><th>Delegation from it</th><th>Sign-in there</th>' +
      '<th>Sends migrations on</th><th class="num">Link</th><th class="num">Round trip</th></tr></thead><tbody>' +
      (NODES.map(checkNodeRow).join('') || '<tr><td colspan="10">No cluster was scanned.</td></tr>') + '</tbody></table></div>' +
      '<p class="sub note-under">The two port columns are tried from this host to the node. They matter only for a move from this host ' +
      'back to the cluster: a move from the cluster to this host connects to this host\'s TCP 6600 and 445 (above), not to the node\'s.</p></div>';
  }
  function renderPath() {
    var p = D.path || {};
    $('tab-path').innerHTML = pathCard(p) + inboundCard(p) + nodeByNodeCard();
  }

