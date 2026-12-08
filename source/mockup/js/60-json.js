  var JSON_KEYS = ['DiskNumber', 'DiskUniqueId', 'DataTargetId', 'DataTarget', 'DriveLetter', 'VolumeLabel', 'MigrationNetwork',
    'MaxMigrations', 'SwitchName', 'NetAdapterName', 'VMName', 'CpuCount', 'MemoryGB', 'DiskGB', 'GuestOS', 'VMVlanId',
    'TargetVersion', 'IsoPath', 'RestartIfNeeded', 'ClusterName'];
  var JSON_NUMBERS = ['DiskNumber', 'MaxMigrations', 'CpuCount', 'MemoryGB', 'DiskGB', 'VMVlanId'];
  // The JSON text of one answer, as the script saves it.
  function jsonValue(k, v) {
    if (k === 'DiskUniqueId') return '""';
    if (k === 'DataTargetId') return '"' + (place() && !A.AsIs ? place().id : '') + '"';
    if (k === 'NetAdapterName') return '[' + (v ? v.split(', ').map(function (s) { return '"' + s + '"'; }).join(', ') : '') + ']';
    if (k === 'RestartIfNeeded') return v === 'y' ? 'true' : 'false';
    if (JSON_NUMBERS.indexOf(k) >= 0) return String(+v);
    return '"' + String(v).replace(/\\/g, '\\\\') + '"';
  }
  // An answer that is empty is not saved, except the migration network (empty = any network).
  function savedKeys() {
    return JSON_KEYS.filter(function (k) { return k === 'MigrationNetwork' || ['""', '[]'].indexOf(jsonValue(k, A[k])) < 0; });
  }
  function renderJson() {
    var q = Q[cur], keys = savedKeys();
    var lines = ['{', '  "_saved": "2026-12-08 09:14:00",',
      '  "_note": "Answers of the Setup-HyperVNode questions. Use them again with -ConfigFile, or edit them.",',
      '  "_computer": "HV-NODE-01",', '  "_serviceTag": "ABC1234",'];
    keys.forEach(function (k, i) {
      var txt = '  "' + k + '": ' + jsonValue(k, A[k]) + (i < keys.length - 1 ? ',' : '');
      lines.push(k === q.key ? '<span class="cur">' + esc(txt) + '</span>' : esc(txt));
    });
    lines.push('}');
    $('json').innerHTML = lines.join('\n');
  }
