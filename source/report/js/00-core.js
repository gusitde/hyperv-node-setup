  var D = JSON.parse(document.getElementById('report-data').textContent);
  var $ = function (id) { return document.getElementById(id); };
  function esc(s) { return String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }
  // A figure of the data as a number, read as the script's [double] reads it: a missing figure is 0.
  function num(x) { var n = Number(x); return isFinite(n) ? n : 0; }
  // "1 VM", "2 VMs".
  function plural(n, one, many) { return n + ' ' + (n === 1 ? one : (many || one + 's')); }
  // A text of the data with one full stop at the end; sentence() also gives it a capital first.
  function clause(s) {
    var t = String(s == null ? '' : s).trim();
    return t + (!t || /[.!?]$/.test(t) ? '' : '.');
  }
  function sentence(s) { var t = clause(s); return t.charAt(0).toUpperCase() + t.slice(1); }
