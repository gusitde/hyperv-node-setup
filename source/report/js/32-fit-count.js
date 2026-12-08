  // ---------------------------------------------------------------- the most that fit: the twin of Get-FitOrder and Get-FitCount
  // Get-FitOrder: each VM is sized by the largest share it takes of what is comfortable; equal sizes go
  // by the VM's id in lower case, compared code by code (the script sorts the same ids).
  function fitShare(part, cap) { return cap <= 0 ? 1e9 : part / cap; }
  function byScoreThenId(a, b) { return a.s - b.s || (a.id < b.id ? -1 : (a.id > b.id ? 1 : 0)); }
  function fitOrder(list, caps) {
    return list.map(function (v) {
      var d = v.usedGB == null ? 0 : num(v.usedGB);
      var s = Math.max(fitShare(num(v.memNeedGB), caps.mem), fitShare(num(v.cpu), caps.cpu), fitShare(d, caps.disk));
      return { v: v, d: d, s: s, id: String(v.id == null ? '' : v.id).toLowerCase() };
    }).sort(byScoreThenId);
  }
  // What one VM runs out of when it is added: memory first, then disk, then processors; '' when it fits.
  function leftOutBy(o, sum, caps) {
    if (sum.mem + num(o.v.memNeedGB) > caps.mem + EPS) return 'memory';
    if (sum.disk + o.d > caps.disk + EPS) return 'disk';
    if (sum.cpu + num(o.v.cpu) > caps.cpu + EPS) return 'processors';
    return '';
  }
  // Get-FitCount: a VM that does not fit is left out and the next is tried. limit: what the first VM
  // left out ran out of. list: the VMs that fit, in the order they were taken.
  function fitCount(order, t, caps) {
    var sum = { mem: t.memHost, cpu: t.cpuHost, disk: t.usedNow }, out = { count: 0, limit: '', list: [] };
    order.forEach(function (o) {
      var why = leftOutBy(o, sum, caps);
      if (why && !out.limit) out.limit = why;
      if (why) return;
      sum.mem += num(o.v.memNeedGB); sum.cpu += num(o.v.cpu); sum.disk += o.d;
      out.count++; out.list.push(o.v);
    });
    return out;
  }
  // Get-FitSummary: how the chosen VMs fill this host. When this host could not be read, nothing fits.
  function fitSummary(list) {
    var P = S.pol, t = fitTotals(list, P), f = fitRecord(t, list.length, fitLevels(t, P));
    f.unknown = fitUnknown(t);
    f.judged = f.unknown.length === 0;
    if (!f.judged) return f;
    var c = num(P.comfortPercent) / 100, caps = { mem: t.usable * c, cpu: num(H.logical) * num(P.cpuRatio), disk: t.size * c };
    var r = fitCount(fitOrder(list, caps), t, caps);
    f.fitCount = r.count; f.limit = r.limit; f.fitsAll = r.count === list.length; f.most = r.list;
    return f;
  }

