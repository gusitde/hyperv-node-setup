  // ---------------------------------------------------------------- data
  var H = D.host, VOL = H.volume || { letter: '?', label: '', sizeGB: 0, freeGB: 0 }, CL = D.cluster || {};
  var hasCluster = !!(CL.name && !CL.error);
  var VMS = (D.vms || []).filter(function (v) { return v.side === 'cluster'; });
  var HOSTVMS = (D.vms || []).filter(function (v) { return v.side === 'host'; });
  var NODES = D.nodes || [];
  var MISSING = NODES.filter(function (n) { return !n.scanned; });
  // A VM of the cluster is in the fit unless the reader decides otherwise: it can move as it is and is
  // not a VM of Azure Local itself (the script's "counted").
  function counted(v) { return v.counted == null ? !!(v.movable && !v.platform) : !!v.counted; }
  function scanPolicy() {
    var p = D.policy || {};
    return { comfortPercent: num(p.comfortPercent) || 80, cpuRatio: num(p.cpuRatio) || 4, hostReserveGB: num(p.hostReserveGB),
      rateEfficiency: num(p.rateEfficiency), assumedLinkPercent: num(p.assumedLinkPercent) };
  }
  // The rate of the scan in MB/s before it was rounded (older data has only the rounded one).
  function scanRate() {
    var e = D.estimate || {};
    return num(e.rateExactMBps != null ? e.rateExactMBps : e.rateMBps);
  }
  // S.sel holds the chosen VMs by their place in VMS: a VM ID is not needed to be unique there.
  var S = { pol: scanPolicy(), sel: {}, rate: scanRate(), windowHours: 8, sort: { key: 'memNeedGB', dir: -1 }, filter: '', tab: 'overview' };
  function selectOnly(list) {
    S.sel = {};
    list.forEach(function (v) { S.sel[VMS.indexOf(v)] = true; });
  }
  function selectScan() { selectOnly(VMS.filter(counted)); }
  function selected() { return VMS.filter(function (v, i) { return S.sel[i]; }); }
  function movableVms() { return VMS.filter(function (v) { return v.movable; }); }
  selectScan();

  // The flags the script sets on a VM: [kind, label]. A flag the page does not know shows as it is.
  var FLAGS = { version: ['fail', 'version'], passthrough: ['fail', 'pass-through disk'], device: ['fail', 'device'],
    shared: ['fail', 'shared disk'], toobig: ['fail', 'larger than this host'], platform: ['warn', 'Azure Local VM'],
    'switch': ['warn', 'switch name'], vendor: ['warn', 'other CPU maker'], compat: ['warn', 'CPU compatibility off'],
    compatmode: ['warn', 'cluster CPU mode'], tpm: ['warn', 'virtual TPM'], iso: ['warn', 'ISO attached'], checkpoint: ['warn', 'checkpoints'],
    replica: ['warn', 'replica'], nosize: ['warn', 'size unknown'], off: ['', 'off'], saved: ['', 'saved'], dynamic: ['', 'dynamic memory'],
    clustered: ['', 'cluster role'] };
  function own(map, key) { return Object.prototype.hasOwnProperty.call(map, key); }
  function flagsOf(v) { return String(v.flags || '').split(',').filter(Boolean); }
  function flagOf(fl) { return own(FLAGS, fl) ? FLAGS[fl] : ['', fl]; }

