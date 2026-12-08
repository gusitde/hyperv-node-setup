  // ---------------------------------------------------------------- header
  $('title').textContent = hasCluster ? 'Does the cluster ' + CL.name + ' fit on ' + H.name + '?' : 'Sizing of ' + H.name;
  $('meta').textContent = (D.meta && D.meta.sample ? 'SAMPLE with made-up names and figures, to show the report. ' : '') +
    'Scanned ' + (D.meta || {}).scannedAt + ' by Setup-HyperVNode ' + (D.meta || {}).script +
    ((D.meta || {}).account ? ', as ' + D.meta.account : '') + '. Nothing was moved or changed.';
  document.title = (hasCluster ? CL.name + ' to ' + H.name : H.name) + ': sizing report';
  $('foot').textContent = 'Sizes are in GB and TB as Windows and Hyper-V show them (1 GB = 1,024 MB, 1 TB = 1,024 GB); ' +
    'rates are in MB/s of the same megabytes (1 Gbps = 119.209 MB/s). ' +
    'The figures are what the two sides reported at the scan; move times are estimates. ' +
    'A local file: nothing is loaded from the internet.';

