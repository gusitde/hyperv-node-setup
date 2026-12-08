  var vlanSetByUser = false;
  var A = {}; Q.forEach(function (q) { A[q.key] = q.def; });
  A.DiskNumber = '-1'; A.IsoPath = ''; A.SwitchName = ''; A.NetAdapterName = '';
  var cur = 0, bad = {};

