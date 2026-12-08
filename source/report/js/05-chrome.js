  $('theme').addEventListener('click', function () {
    var r = document.documentElement, dark = r.getAttribute('data-theme') === 'dark' ||
      (!r.getAttribute('data-theme') && window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches);
    r.setAttribute('data-theme', dark ? 'light' : 'dark');
  });
  // On paper every list of VM names is open; the lists that were closed close again after printing.
  var printOpened = [];
  function openForPrint() {
    Array.prototype.forEach.call(document.querySelectorAll('details:not([open])'), function (d) { d.open = true; printOpened.push(d); });
  }
  function closeAfterPrint() {
    printOpened.forEach(function (d) { d.open = false; });
    printOpened = [];
  }
  window.addEventListener('beforeprint', openForPrint);
  window.addEventListener('afterprint', closeAfterPrint);
  $('print').addEventListener('click', function () { openForPrint(); window.print(); });
  var TEMPLATE_NOTE = '<div class="card empty"><h2>This page is the template of the sizing report</h2>' +
    '<p class="sub">It holds no data. On the Hyper-V host start <code>.\\Setup-HyperVNode.ps1</code> and choose on its first page ' +
    'phase 3 (it scans this host and the cluster), then phase 4 (it makes the report from that scan): ' +
    'phase 4 writes <code>HyperV-Node.report.html</code> next to the script, with the data inside.</p></div>';
  if (typeof D === 'string' || !D || !D.host) {
    $('panels').innerHTML = TEMPLATE_NOTE;
    return;
  }

