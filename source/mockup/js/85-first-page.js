  function rep(ch, n) { var s = ''; while (n-- > 0) s += ch; return s; }
  function banner() {
    var g = rep('\u2591', 3) + rep('\u2592', 3) + rep('\u2593', 3) + rep('\u2588', 3);
    var r = rep('\u2588', 3) + rep('\u2593', 3) + rep('\u2592', 3) + rep('\u2591', 3);
    return '\n<span class="t-sec">  ' + g + '</span><span class="t-hi"> HYPER-V NODE SETUP </span><span class="t-sec">' + r + '</span>\n' +
      '<span class="t-sec">  Dell host to Hyper-V node, linked with Azure Local  </span>' + line('dim', 'V 2.1.1') +
      line('dim', '  set up \u2500 link \u2500 scan \u2500 report \u2500 move') +
      line('dim', '  Every run is logged next to the script  -  Ctrl+C exits at any time') +
      line('sec', '  ' + rep('\u2500', 70)) + '\n' +
      line('info', '  This walks you through one phase at a time. Nothing is changed without') + line('info', '  showing you first and asking.') + '\n';
  }
  // The lines of the SERVER section that every run prints first (Start/Preflight.ps1).
  function serverBlock() {
    return '\n' + line('sec', '==== SERVER ' + rep('=', 66)) +
      line('ok', '  OK    PowerShell modules present: Storage, NetAdapter, NetTCPIP, DnsClient, NetSecurity, NetConnection, CimCmdlets, ' +
        'ServerManager (PowerShell 5.1.20348.2849)') +
      line('info', '  INFO  Dell Inc. PowerEdge R740   Service Tag: ABC1234   Host: HV-NODE-01') +
      line('info', '  INFO  Windows Server 2022 Datacenter (build 20348)') + line('info', '  INFO  Storage controller: PERC H740P') +
      line('ok', '  OK    Member of the domain corp.example');
  }
  function menuRow(text, n, link) {
    var t = esc('     ' + n + ') ' + text);
    return (link ? '<a href="' + link + '">' + t + '</a>' : t) + '\n';
  }
  function renderMenu(i) {
    var s = STATES[i], out = banner() + serverBlock() + '\n' + line('sec', '-- First page ' + rep('-', 64)) +
      line('info', '  INFO  Settings from: ' + s.source) + '\n' + line('hi', '  What would you like to do?') + '\n';
    s.rows.forEach(function (r, n) { out += menuRow('Phase ' + (n + 1) + ' - ' + pad(P[n], 24) + ' ' + r, n + 1, '#phase' + (n + 1)); });
    MORE.forEach(function (m, n) { out += menuRow(m, n + 6, MORE_LINKS[n]); });
    $('menu').innerHTML = out + '\n' + esc('    choice # [' + s.next + ']:');
    Array.prototype.forEach.call($('states').children, function (b, k) { b.setAttribute('aria-pressed', k === i ? 'true' : 'false'); });
  }
