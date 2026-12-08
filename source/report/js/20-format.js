  // ---------------------------------------------------------------- numbers, as the script writes them
  // [math]::Round of the script: a half goes to the even neighbour.
  function roundEven(x, digits) {
    var p = Math.pow(10, digits), s = x * p, r = Math.round(s);
    if (r - s === 0.5 && r % 2 !== 0) r -= 1;
    return r / p;
  }
  // A figure rounded to d decimals as Windows PowerShell 5.1 rounds it for its N formats: first to 15
  // significant digits, then a half rounds away from zero (310.5 gives 311, 100.05 gives 100.1).
  function roundShown(v, d) {
    var s = Math.abs(v).toPrecision(15);
    if (s.indexOf('e') >= 0) return Math.abs(v);
    var dot = s.indexOf('.'), ip = dot < 0 ? s : s.slice(0, dot), fp = (dot < 0 ? '' : s.slice(dot + 1)) + '000';
    return (Number(ip + fp.slice(0, d)) + (fp.charAt(d) >= '5' ? 1 : 0)) / Math.pow(10, d);
  }
  // Format-Number: thousands separators and a point, whatever the language of the browser.
  function fmt(x, decimals) {
    var d = decimals || 0, v = num(x), r = roundShown(v, d);
    return (v < 0 && r > 0 ? '-' : '') + r.toLocaleString('en-US', { minimumFractionDigits: d, maximumFractionDigits: d });
  }
  // Format-GB: 1 TB = 1,024 GB; ? when the size is not known.
  function gb(x) {
    if (x == null) return '?';
    return num(x) >= 1024 ? fmt(num(x) / 1024, 2) + ' TB' : fmt(x) + ' GB';
  }
  // A figure the reader typed, with no more decimals than it has (as the script writes $Policy figures).
  function plainNumber(x) { return num(x).toLocaleString('en-US', { maximumFractionDigits: 3 }); }
  // A shown percentage (already rounded up to one decimal), or "unknown" when its base is not known.
  function pctText(p) { return p == null ? 'unknown' : fmt(p, 1) + ' %'; }
  function ratioText(r) { return r == null ? 'unknown' : fmt(r, 2) + ' to 1'; }
  function dur(hours) {
    if (hours == null || !isFinite(hours)) return 'unknown';
    var m = Math.round(hours * 60);
    if (m < 1) return 'under 1 min';
    if (m < 60) return m + ' min';
    var d = Math.floor(m / 1440), h = Math.floor((m % 1440) / 60), mm = m % 60;
    if (d > 0) return d + ' d ' + h + ' h';
    return h + ' h ' + (mm < 10 ? '0' : '') + mm + ' min';
  }

