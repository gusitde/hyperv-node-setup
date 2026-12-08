  // ---------------------------------------------------------------- the fit: the twin of the script's Scan/Fit.ps1
  // Every function here does what the script's function of the same purpose does, in the same order,
  // so that the page and the console give the same figures for the same VMs.
  var EPS = 1e-9;
  // Get-ShownPercent: rounded up to one decimal, so that a figure over a limit never reads as the limit.
  function shownPercent(part, whole) {
    if (!(whole > 0)) return null;
    var p = 100 * part / whole;
    if (p <= 0) return 0;
    return Math.ceil((p - EPS) * 10) / 10;
  }
  // Get-VMWorstMemoryGB: its need, or its dynamic maximum when that is more, but never more than the host can give.
  function worstMemory(v, usable) {
    var need = num(v.memNeedGB), worst = need;
    if (v.dynamic && num(v.memMaxGB) > worst) worst = num(v.memMaxGB);
    if (usable > 0 && worst > usable) worst = Math.max(need, usable);
    return worst;
  }
  function addIncoming(t, v) {
    t.memIn += num(v.memNeedGB); t.cpuIn += num(v.cpu);
    t.memWorst += worstMemory(v, t.usable);
    if (v.usedGB == null) { t.noSize++; return; }
    t.diskIn += num(v.usedGB); t.diskMax += num(v.diskGB);
  }
  // Get-FitTotals: what is on this host now and what would come in, in GB.
  function fitTotals(list, P) {
    var t = { memHost: 0, cpuHost: 0, memIn: 0, cpuIn: 0, diskIn: 0, diskMax: 0, memWorst: 0, noSize: 0 };
    t.usable = Math.max(0, num(H.memoryGB) - num(P.hostReserveGB));
    t.size = num(VOL.sizeGB);
    t.usedNow = Math.max(0, t.size - num(VOL.freeGB));
    HOSTVMS.forEach(function (v) { t.memHost += num(v.memNeedGB); t.cpuHost += num(v.cpu); });
    list.forEach(function (v) { addIncoming(t, v); });
    return t;
  }
  // Get-FitUnknown: what of this host could not be read. The fit is not judged while it is not empty.
  function fitUnknown(t) {
    var u = [];
    if (!H.known || !(num(H.memoryGB) > 0)) u.push('memory');
    if (!(num(H.logical) > 0)) u.push('processors');
    if (!(t.size > 0)) u.push('data volume');
    return u;
  }
  // Get-FitLevel: FAIL over the whole, WARN over the comfortable share; judged on the raw share.
  function fitLevel(used, whole, comfort) {
    if (!(whole > 0)) return 'UNKNOWN';
    var share = used / whole;
    if (share > 1 + EPS) return 'FAIL';
    if (share > comfort + EPS) return 'WARN';
    return 'PASS';
  }
  // Get-FitLevels: the disk is also WARN when the virtual disks can grow past the volume.
  function fitLevels(t, P) {
    var c = num(P.comfortPercent) / 100, lg = num(H.logical), lv = { mem: fitLevel(t.memHost + t.memIn, t.usable, c) };
    lv.disk = fitLevel(t.usedNow + t.diskIn, t.size, c);
    if (lv.disk === 'PASS' && (t.usedNow + t.diskMax) > t.size + EPS) lv.disk = 'WARN';
    lv.cpu = 'UNKNOWN';
    if (lg > 0) lv.cpu = (t.cpuHost + t.cpuIn) / lg > num(P.cpuRatio) + EPS ? 'WARN' : 'PASS';
    return lv;
  }
  // New-FitRecord: the figures as the script's data and console show them. t keeps the sums before rounding.
  function fitRecord(t, count, lv) {
    var lg = num(H.logical);
    return { vms: count, memUsableGB: roundEven(t.usable, 1), memHostGB: roundEven(t.memHost, 1), memIncomingGB: roundEven(t.memIn, 1),
      memPercent: shownPercent(t.memHost + t.memIn, t.usable), memWorstPercent: shownPercent(t.memHost + t.memWorst, t.usable),
      cpuLogical: lg, cpuHost: t.cpuHost, cpuIncoming: t.cpuIn, cpuRatio: lg > 0 ? roundEven((t.cpuHost + t.cpuIn) / lg, 2) : null,
      diskSizeGB: roundEven(t.size, 1), diskUsedNowGB: roundEven(t.usedNow, 1), diskIncomingGB: roundEven(t.diskIn, 1),
      diskIncomingMaxGB: roundEven(t.diskMax, 1), diskPercent: shownPercent(t.usedNow + t.diskIn, t.size),
      diskWorstPercent: shownPercent(t.usedNow + t.diskMax, t.size), fitsAll: false, fitCount: 0, limit: '', judged: false, unknown: [],
      memLevel: lv.mem, diskLevel: lv.disk, cpuLevel: lv.cpu, noSize: t.noSize, most: [], t: t };
  }

