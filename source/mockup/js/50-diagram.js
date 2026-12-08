  function hitOn(qn) {
    var svg = $('svg'); svg.classList.add('focus');
    svg.querySelectorAll('[data-q]').forEach(function (el) {
      var list = el.getAttribute('data-q').split(' ');
      el.classList.toggle('hit', list.indexOf(String(qn)) >= 0);
    });
    document.querySelectorAll('.stepchip').forEach(function (el) {
      var list = (el.getAttribute('data-q') || '').split(' ');
      el.classList.toggle('hit', list.indexOf(String(qn)) >= 0);
    });
  }
  function setText(id, t) { var el = $(id); if (el) { el.textContent = t; el.setAttribute('data-full', t); } }
  // Cuts every text of the drawing that would run past the right edge of its box.
  function fitAll() {
    var svg = $('svg');
    var rects = Array.prototype.map.call(svg.querySelectorAll('rect.box'), function (r) { return r.getBBox(); });
    Array.prototype.forEach.call(svg.querySelectorAll('text'), function (t) {
      if (!t.hasAttribute('data-full')) t.setAttribute('data-full', t.textContent);
      var full = t.getAttribute('data-full'); t.textContent = full;
      var b = t.getBBox();
      var host = rects.filter(function (r) { return b.x >= r.x - 1 && b.y >= r.y - 1 && b.x <= r.x + r.width && b.y <= r.y + r.height; })
        .sort(function (a, c) { return a.width * a.height - c.width * c.height; })[0];
      if (!host) return;
      var max = host.x + host.width - 8 - b.x, cut = full;
      while (cut.length > 4 && t.getComputedTextLength() > max) { cut = cut.slice(0, -1); t.textContent = cut + '...'; }
    });
  }
  function isoName() { return A.IsoPath ? A.IsoPath.split(/[\\\/]/).pop() : 'WS2022.iso'; }
  // The VLAN of the host's card: that of the port with the host's address, else the highest of the ports.
  function portsVlan(ports) {
    var withIp = ports.filter(function (p) { return p.ip; })[0];
    return withIp ? withIp.vl : Math.max.apply(null, ports.map(function (p) { return p.vl; }).concat([0]));
  }
  function volText(pl) {
    if (pl && pl.kind === 'volume') return pl.label + ' (was ' + pl.k + ')';
    if (pl && pl.kind === 'asis') return pl.label + ' (as it is)';
    return A.VolumeLabel;
  }
  function volFsText(pl) {
    if (pl && pl.kind === 'volume') return 'NTFS as it is, its data kept';
    if (pl && pl.kind === 'asis') return 'NTFS as it is, in use';
    return pl && pl.kind === 'disk' ? 'GPT, NTFS, 64 KB clusters' : 'NTFS, 64 KB clusters';
  }
  function placeText(pl) {
    if (!pl) return 'The place you mark';
    if (pl.kind === 'volume') return pl.k + ' existing volume';
    if (pl.kind === 'asis') return pl.letter + ': as it is';
    return pl.kind === 'free' ? 'Free space' : 'RAW disk';
  }
  function actText(pl) {
    if (!pl) return 'question 2';
    if (pl.kind === 'volume') return 'gets ' + A.DriveLetter + ':, data stays';
    if (pl.kind === 'asis') return 'keeps ' + pl.letter + ':, VMs on it';
    return pl.kind === 'free' ? 'new volume, rest stays' : 'ERASED after a typed yes';
  }
  function paintStorage(pl) {
    setText('t-vol', A.DriveLetter + ':  ' + volText(pl));
    setText('t-volfs', volFsText(pl));
    setText('t-place', placeText(pl));
    setText('t-act', actText(pl));
    setText('t-key', pl ? (pl.kind === 'asis' ? 'DriveLetter ' + A.DriveLetter : 'DataTarget ' + pl.k) : 'STORAGE list');
    $('r-place').setAttribute('class', 'box' + (pl && pl.kind === 'disk' ? ' erase' : ''));
    setText('t-f1', A.DriveLetter + ':\\Hyper-V\\' + A.VMName + '\\');
    setText('t-f2', A.DriveLetter + ':\\ISO\\' + isoName());
    setText('t-disk', pl ? pl.size + ' on ' + pl.disk + ', bus RAID' : '~7 TB, bus RAID');
  }
  function paintHost() {
    setText('t-restart', A.RestartIfNeeded === 'y' ? 'restart: by itself after 15 s' : 'restart: you, then choose 1 again');
    setText('t-max', 'on, ' + A.MaxMigrations + ' at the same time');
    setText('t-net', A.MigrationNetwork ? 'network: ' + A.MigrationNetwork : 'network: any');
    setText('t-net2', A.MigrationNetwork ? A.MigrationNetwork + ' only' : 'any network of the host');
  }
  function paintVm() {
    setText('t-vm', 'VM  ' + A.VMName);
    setText('t-cpu', A.CpuCount + ' virtual processors, compatibility for migration on');
    setText('t-mem', A.MemoryGB + ' GB memory (static)');
    setText('t-vhd', A.DiskGB + ' GB system disk, dynamic VHDX on ' + A.DriveLetter + ':');
    setText('t-sb', 'Secure Boot: ' + (A.GuestOS === 'Linux' ? 'Microsoft UEFI CA template (Linux)' : 'Microsoft Windows template'));
    setText('t-ver', 'configuration version ' + A.TargetVersion);
    setText('t-dvd', 'DVD drive: ' + isoName() + ', first in boot order');
  }
  function paintSwitch() {
    var sw = A.SwitchName ? "'" + A.SwitchName + "'" : "'<your switch name>'";
    setText('t-sw1', sw);
    // a long switch name takes two lines in the host's box, which then grows a little
    var swLong = sw.length > 26, swCut = swLong ? (sw.indexOf('(') > 8 && sw.indexOf('(') < 27 ? sw.indexOf('(') : 26) : sw.length;
    setText('t-sw', sw.slice(0, swCut)); setText('t-swb', swLong ? sw.slice(swCut) : '');
    $('t-team').setAttribute('y', swLong ? 378 : 364); $('t-hvlan').setAttribute('y', swLong ? 396 : 382);
    $('r-sw').setAttribute('height', swLong ? 104 : 92);
    $('w-sw').setAttribute('d', swLong ? 'M485,404 L485,408 M589,404 L589,408' : 'M485,392 L485,408 M589,392 L589,408');
  }
  function hostVlanText(ch) {
    var vlp = portsVlan(ch), hostOn = ch.some(function (p) { return p.ip; });
    if (!ch.length) return 'port VLAN goes to host card';
    if (vlp && hostOn) return 'VLAN ' + vlp + ' moves to host card';
    return vlp ? 'VLAN ' + vlp + ' off the drivers' : 'no VLAN on the ports';
  }
  function paintPorts() {
    var nics = A.NetAdapterName ? A.NetAdapterName.split(', ') : [];
    setText('t-team', nics.length > 1 ? 'teamed on ' + nics.length + ' ports (SET)' : '1 port, no team');
    var ch = chosenPorts();
    setText('t-hvlan', hostVlanText(ch));
    setText('t-nic1', ch[0] ? ch[0].t : 'Port1'); setText('t-nic2', ch[1] ? ch[1].t : 'Port2');
    setText('t-nic1s', 'was ' + (ch[0] ? ch[0].short : 'NIC 1'));
    setText('t-nic2s', ch[1] ? 'was ' + ch[1].short : 'not used');
    var vl = +A.VMVlanId > 0 ? 'VLAN ' + A.VMVlanId : '';
    setText('t-vlan', vl ? 'network card: ' + vl + ' (access)' : 'network card: untagged (no VLAN)');
    setText('t-dvl1', vl ? 'must carry ' + vl + ' for the VM' : 'the script checks it on every node');
  }
  function paintCluster() {
    setText('t-dver', 'every node must run version ' + A.TargetVersion);
    setText('t-cname', A.ClusterName ? 'CLUSTER ' + A.ClusterName.split('.')[0].toUpperCase() : 'AZURE LOCAL CLUSTER');
    setText('t-link', A.ClusterName ? '3 nodes found and mapped' : "phase 2 asks the cluster's name");
    ['AZL-N1', 'AZL-N2', 'AZL-N3'].forEach(function (nm, i) {
      setText('t-n' + (i + 1), A.ClusterName ? nm : 'Node ' + (i + 1));
      setText('t-n' + (i + 1) + 'v', A.ClusterName ? [7, 6, 6][i] + ' VMs' : 'its VMs');
    });
  }
  function paint() {
    paintStorage(place());
    paintHost();
    paintVm();
    paintSwitch();
    paintPorts();
    paintCluster();
    fitAll();
    renderJson();
  }
