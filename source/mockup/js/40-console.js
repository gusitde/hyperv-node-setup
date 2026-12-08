  function esc(s) { return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
  function $(id) { return document.getElementById(id); }

  // The value that Enter keeps in [brackets]. The cluster question never shows a name: Enter there always means none.
  function shown(q) { return q.key === 'ClusterName' ? '' : A[q.key]; }
  function line(kind, text) { return '<span class="t-' + kind + '">' + esc(text) + '</span>\n'; }
  function plain(text) { return esc(text) + '\n'; }
  function clusterFound(value) {
    var name = value.split('.')[0];
    return '  OK    Cluster ' + name.toUpperCase() + ' (' + name.toLowerCase() +
      '.corp.example): 3 node(s): AZL-N1 (Up), AZL-N2 (Up), AZL-N3 (Up)';
  }
  // A table as Format-Table prints it: one space between the columns, the header, a dashed line under it.
  function ftable(cols, rows) {
    var w = cols.map(function (c, i) { return Math.max.apply(null, [c.length].concat(rows.map(function (r) { return String(r[i]).length; }))); });
    function fmt(cells) { return cells.map(function (c, i) { return pad(c, w[i]); }).join(' ').replace(/\s+$/, ''); }
    return [fmt(cols), fmt(cols.map(function (c) { return rep('-', c.length); }))].concat(rows.map(fmt));
  }
  function pickTable(q) {
    if (q.type === 'store') {
      return ftable(['Key', 'Size', 'What happens', 'Now', 'Where'], STORE.map(function (r) { return [r.k, r.size, r.what, r.now, r.where]; }));
    }
    if (q.type !== 'adapters') return [];
    return ftable(['#', 'New name', 'Now', 'Status', 'Speed', 'VLAN', 'IPv4', 'Where', 'Card'], PORTS.map(function (p) {
      return [p.n, p.t, p.now, p.st, p.sp, p.vl ? p.vl : '-', p.ip, p.loc, p.card];
    }));
  }
  // What the wizard answers to what was typed, or marked in a window (result.window): a refusal is a WARN line and the question
  // is asked again; the other answers print nothing.
  function typedLines(q, result, typed) {
    var out = result.window ? '' : plain((result.prompt || promptText(q)) + (typed !== '' ? ' ' + typed : ''));
    if (result.cancel) return out + line('info', '  INFO  Cancelled. Nothing was changed.');
    if (!result.ok) return out + line('warn', '  WARN  ' + result.why);
    if (result.note) return out + line('info', '  INFO  ' + result.note);
    if (q.type !== 'cluster') return out;
    if (result.value === '') return out + line('info', '  INFO  No cluster is named: there is nothing to link. Phase 2 is not done.');
    var saved = '  INFO  Answers saved in C:\\Program Files\\HyperV-Node-Setup\\HyperV-Node.answers.json';
    return out + line('ok', clusterFound(result.value)) + line('info', saved);
  }
  function sectionHead(q) {
    if (q.n === 17) {
      return line('sec', '-- Phase 2 - Link with the cluster ' + rep('-', 43)) +
        line('dim', '  Lets this host and the Azure Local cluster move VMs to each other (shared-nothing live migration).') +
        line('dim', '  It changes Active Directory: the computer accounts of this host and of every node get constrained delegation.') +
        line('dim', '  On this host it only refreshes the Kerberos tickets. No cluster node is changed.') +
        line('dim', '  After it, this host and the nodes trust each other fully: whoever controls one of them can act on the others as any user.') +
        line('dim', '  It needs a domain account that may set delegation (Domain Admins may).');
    }
    return line('sec', '==== QUESTIONS ' + rep('=', 63)) +
      line('info', '  INFO  Enter keeps the value in [brackets]. Where there is none, Enter cancels; nothing is changed then.');
  }
  function questionLines(q) {
    var out = '';
    (q.pre || []).forEach(function (p) { out += line(p[0], p[1]); });
    out += '\n';
    if (q.type === 'store' || q.type === 'adapters') return out + pickTable(q).map(plain).join('');
    return out + line('hi', '  ' + q.prompt) + (q.why ? line('dim', '  ' + q.why) : '');
  }
  function renderConsole(q, result, typed) {
    var out = sectionHead(q) + questionLines(q);
    if (typed !== null && result) out += typedLines(q, result, typed);
    $('console').innerHTML = out;
  }
  // The answer line: two spaces, the ">", the value Enter keeps in [brackets], or "(Enter cancels)" where none can be kept,
  // then the ":" that Read-Host adds after its prompt text.
  function promptText(q) {
    var s = shown(q);
    return '  >' + (s !== '' ? ' [' + s + ']' : (q.required ? ' (Enter cancels)' : '')) + ':';
  }
