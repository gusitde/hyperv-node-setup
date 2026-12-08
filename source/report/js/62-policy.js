  // ---------------------------------------------------------------- what "comfortable" means
  function legendHtml() {
    return '<div class="legend"><span><i style="background:var(--host)"></i>already on this host</span>' +
      '<span><i style="background:var(--accent)"></i>the chosen VMs</span>' +
      '<span><i style="background:var(--fail)"></i>more than the host has (processors: more than the comfortable ratio)</span>' +
      '<span>dashed line: comfortable up to here</span></div>';
  }
  function policyControls(P) {
    return '<div class="controls">' +
      '<label>Memory and disk up to <input type="number" id="p-comfort" min="50" max="100" step="5" value="' + P.comfortPercent + '"> %</label>' +
      '<label>Virtual per logical processor <input type="number" id="p-ratio" min="1" max="16" step="0.5" value="' + P.cpuRatio + '"></label>' +
      '<label>Memory kept for the host <input type="number" id="p-reserve" min="0" max="512" step="1" value="' + P.hostReserveGB + '"> GB</label>' +
      '<button type="button" id="p-reset">Back to the scan\'s figures</button></div>';
  }
  function policyWords(P) {
    return 'memory and disk up to ' + plainNumber(P.comfortPercent) + ' %, ' + plainNumber(P.cpuRatio) + ' virtual processors per logical processor, ' +
      plainNumber(P.hostReserveGB) + ' GB of memory kept for the host';
  }
  function policyChanged() {
    var s = scanPolicy(), P = S.pol;
    return P.comfortPercent !== s.comfortPercent || P.cpuRatio !== s.cpuRatio || P.hostReserveGB !== s.hostReserveGB;
  }
  // The figures in force as a sentence: it is also what the paper shows, where the fields are left out.
  function policySentence() {
    var tail = policyChanged() ? ' (you changed them; the scan had ' + policyWords(scanPolicy()) + ').' : ': the scan\'s figures.';
    return '<p class="policy-now" id="policy-now">Comfortable here: ' + esc(policyWords(S.pol) + tail) + '</p>';
  }
  function policyAssumptions() {
    return '<ul class="assume"><li>A VM needs its start-up memory (with dynamic memory: what it holds now, when that is more), ' +
      'plus Hyper-V\'s own share for it. The worst case takes dynamic memory at its maximum, but never more than this host can give.</li>' +
      '<li>Disk counts what the virtual disks hold on disk today; "its size" is how far they can grow.</li>' +
      '<li>Tick VMs in the Workloads tab: the Overview and the Move time follow. The Checks tab and the side-by-side figures of the ' +
      'second tab stay as scanned.</li></ul>';
  }
  function policyCard() {
    return '<div class="card">' + legendHtml() + '<h3>What "comfortable" means here</h3>' + policySentence() + policyControls(S.pol) +
      policyAssumptions() + '</div>';
  }
  function numberField(id, lo, hi, old) {
    var x = parseFloat($(id).value);
    return isFinite(x) ? Math.min(hi, Math.max(lo, x)) : old;
  }
  function onPolicyChange() {
    S.pol.comfortPercent = numberField('p-comfort', 50, 100, S.pol.comfortPercent);
    S.pol.cpuRatio = numberField('p-ratio', 1, 16, S.pol.cpuRatio);
    S.pol.hostReserveGB = numberField('p-reserve', 0, 512, S.pol.hostReserveGB);
    renderSoon();
  }
  function bindPolicy() {
    ['p-comfort', 'p-ratio', 'p-reserve'].forEach(function (id) { $(id).addEventListener('change', onPolicyChange); });
    $('p-reset').addEventListener('click', function () { S.pol = scanPolicy(); renderAll(); });
  }

