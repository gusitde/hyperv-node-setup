  // ---------------------------------------------------------------- the move: the twin of the script's Scan/Estimate.ps1
  // 1 Gbps carries 119.209 MB per second in the binary megabytes of Windows and of this page.
  var MB_PER_GBPS = 119.209;
  // Get-VMMoveGB: the disks as they are on disk now, the memory of a running VM, the saved state of a saved one.
  function moveGB(v) {
    var g = 0;
    if (v.usedGB != null) g += num(v.usedGB);
    if (v.running) g += num(v.memAssignedGB);
    else if (String(v.state) === 'Saved') g += num(v.memoryGB);
    return g;
  }
  // Get-MoveEstimate with the rate of S.rate (the scan's rate before rounding, or one the reader typed).
  function estimate(list) {
    var g = 0;
    list.forEach(function (v) { g += moveGB(v); });
    var hours = S.rate > 0 ? g * 1024 / S.rate / 3600 : null;
    return { gb: g, dataGB: roundEven(g, 1), hours: hours, hoursShown: hours == null ? null : roundEven(hours, 1) };
  }
  // Get-ReportTimeText: the time of the move as the console says it.
  function timeText(e) {
    if (e.dataGB <= 0) return 'nothing to transfer';
    if (e.hoursShown == null) return 'time unknown';
    if (e.hoursShown < 0.1) return 'a few minutes of transfer';
    return 'about ' + fmt(e.hoursShown, 1) + ' hours of transfer';
  }
  // The same, short, for a key figure.
  function timeShort(e) {
    if (e.dataGB <= 0) return 'nothing';
    if (e.hoursShown == null) return 'unknown';
    if (e.hoursShown < 0.1) return 'a few minutes';
    return 'about ' + fmt(e.hoursShown, 1) + ' h';
  }
  function rateTyped() { return Math.abs(S.rate - scanRate()) > 1e-9; }
  // Where the rate comes from: measured, assumed, none (as the script's estimate.basis), or typed by the reader.
  function rateBasis() {
    if (rateTyped()) return S.rate > 0 ? 'typed' : 'none';
    return String((D.estimate || {}).basis || 'none');
  }
  function gbpsOf(mbps) { return mbps / MB_PER_GBPS; }
  // A rate as the console writes it: rounded to 0.1 MB/s first (the script's rateMBps), then shown whole.
  function rateText(r) { return fmt(roundEven(r, 1)) + ' MB/s'; }

