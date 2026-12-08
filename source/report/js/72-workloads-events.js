  // ---------------------------------------------------------------- workloads: what the reader does
  function onFilter() {
    S.filter = this.value;
    var pos = this.selectionStart;
    keep(renderWorkloads);
    var el = $('w-filter');
    el.focus();
    el.setSelectionRange(pos, pos);
  }
  function onTableChange(e) {
    var i = e.target.getAttribute('data-vm');
    if (i == null) return;
    if (e.target.checked) S.sel[i] = true; else delete S.sel[i];
    renderAll();
  }
  function onTableClick(e) {
    var b = e.target.closest('button[data-sort]');
    if (!b) return;
    var key = b.getAttribute('data-sort');
    S.sort = { key: key, dir: S.sort.key === key ? -S.sort.dir : (key === 'name' || key === 'computer' ? 1 : -1) };
    keep(renderWorkloads);
  }
  // "The most that fit": of the VMs now chosen, those that fit comfortably, the smallest first (the script's count).
  function onBest() {
    selectOnly(fitSummary(selected()).most);
    renderAll();
  }
  function bindWorkloads() {
    $('w-filter').addEventListener('input', onFilter);
    $('w-scan').addEventListener('click', function () { selectScan(); renderAll(); });
    $('w-movable').addEventListener('click', function () { selectOnly(movableVms()); renderAll(); });
    $('w-best').addEventListener('click', onBest);
    $('w-none').addEventListener('click', function () { S.sel = {}; renderAll(); });
    $('w-table').addEventListener('change', onTableChange);
    $('w-table').addEventListener('click', onTableClick);
  }
  function renderWorkloads() {
    var rows = visibleRows(), list = selected(), f = fitSummary(list);
    $('tab-workloads').innerHTML = workloadsIntro(list, f) + vmTable(rows) + hostVmsCard();
    bindWorkloads();
  }

