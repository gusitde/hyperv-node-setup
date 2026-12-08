  function chosenPorts() { return PORTS.filter(function (p) { return (A.NetAdapterName || '').split(', ').indexOf(p.t) >= 0; }); }
  function pad(s, n) { s = String(s); while (s.length < n) s += ' '; return s; }
  function storeItem(r) {
    return {
      id: r.k, on: (A.AsIs || A.DataTarget) === r.k,
      text: pad(r.k, 12) + ' ' + pad(r.size, 9) + ' ' + pad(r.what, 58) + ' ' + pad(r.now, 34) + ' ' + r.where
    };
  }
  function portItem(p, marked) {
    return {
      id: p.t, on: marked.indexOf(p.t) >= 0,
      text: pad(p.t, 6) + ' now ' + pad(p.now, 20) + ' ' + pad(p.st, 12) + ' ' + pad(p.sp, 9) + ' ' + pad(p.vl ? 'VLAN ' + p.vl : 'no VLAN', 9) +
        ' ' + pad(p.ip || '-', 15) + ' ' + p.card
    };
  }
  function pickerItems(store) {
    var marked = chosenPorts().map(function (p) { return p.t; });
    return store ? STORE.map(storeItem) : PORTS.map(function (p) { return portItem(p, marked); });
  }
  function pickerLabel(store) {
    if (!store) return 'Mark 1 or 2 ports for the switch (two make a teamed switch). The network on them drops for a few seconds.';
    return 'Mark the ONE place for the VMs; Hyper-V\'s folders go there. A \'keep\' line keeps its own drive letter; any other place gets ' +
      (A.Letter1 && A.AsIs ? A.Letter1 : A.DriveLetter) + ':. An existing volume keeps its data.';
  }
  function pickerRow(it) {
    return '<label class="prow"><input type="checkbox" data-id="' + esc(it.id) + '"' + (it.on ? ' checked' : '') + '> ' +
      esc(it.text) + '</label>';
  }
  function pickerHtml(title, label, items) {
    return '<div class="ptitle">' + esc(title) + '</div><div class="plabel">' + esc(label) + '</div><div class="plist">' +
      items.map(pickerRow).join('') +
      '</div><div class="pbtns"><button type="button" id="pok">OK</button><button type="button" id="pcancel">Cancel</button></div>';
  }
  function checkedBoxes(boxes) { return Array.prototype.filter.call(boxes, function (b) { return b.checked; }); }
  function okState(boxes, max) { var c = checkedBoxes(boxes).length; $('pok').disabled = !(c >= 1 && c <= max); }
  function pickedIds(boxes) { return checkedBoxes(boxes).map(function (b) { return b.getAttribute('data-id'); }); }
  function clearBad(q) { delete bad[q.n]; $('qb' + cur).classList.remove('bad'); }
  function taken() { $('verdict').textContent = 'Taken. The wizard goes on with the next question.'; paint(); }
  function onPickChange(q, store, max, boxes, b) {
    // One place: a new mark moves the old one, as in the script's window.
    if (store && b.checked) {
      Array.prototype.forEach.call(boxes, function (o) { if (o !== b) o.checked = false; });
    } else if (b.checked && checkedBoxes(boxes).length > max) {
      b.checked = false;
      renderConsole(q, { ok: false, window: true, why: 'At most 2 can be marked: unmark one first.' }, '');
    }
    okState(boxes, max);
  }
  function acceptStore(q, key) {
    var row = STORE.filter(function (r) { return r.k === key; })[0];
    if (row.kind === 'asis') {
      // In use: it keeps its letter; it becomes the data volume as it is.
      if (!A.AsIs) A.Letter1 = A.DriveLetter;
      A.AsIs = row.k; A.DriveLetter = row.letter; A.DataTarget = '';
    } else {
      if (A.AsIs) { A.DriveLetter = A.Letter1 || 'V'; A.AsIs = ''; }
      A.DataTarget = row.k;
    }
    clearBad(q);
    renderConsole(q, { ok: true, window: true, note: A.AsIs ? 'The VMs go to ' + A.DriveLetter + ':\\Hyper-V on ' + A.DriveLetter +
      ':, which keeps its letter.' : '' }, '');
    taken();
  }
  function acceptPorts(q, ids) {
    var pick = PORTS.filter(function (p) { return ids.indexOf(p.t) >= 0; });
    // The host's VLAN is that of the port with the host's address; else the highest of the ports.
    A.NetAdapterName = pick.map(function (p) { return p.t; }).join(', ');
    if (!vlanSetByUser) A.VMVlanId = String(portsVlan(pick));
    clearBad(q);
    renderConsole(q, { ok: true, window: true }, '');
    taken();
  }
  function wirePicker(q, store, max, boxes) {
    Array.prototype.forEach.call(boxes, function (b) {
      b.addEventListener('change', function () { onPickChange(q, store, max, boxes, b); });
    });
    okState(boxes, max);
    $('pok').addEventListener('click', function () {
      if (store) acceptStore(q, pickedIds(boxes)[0]); else acceptPorts(q, pickedIds(boxes));
    });
    $('pcancel').addEventListener('click', function () {
      renderConsole(q, { ok: false, cancel: true, window: true }, '');
      $('verdict').textContent = 'In the wizard the phase would end here (exit code 2).';
    });
  }
  function renderPicker() {
    var q = Q[cur], store = q.type === 'store', max = store ? 1 : 2, box = $('picker');
    var title = store ? 'Where the VMs go' : 'Ports for the virtual switch';
    box.setAttribute('aria-label', title);
    box.innerHTML = pickerHtml(title, pickerLabel(store), pickerItems(store));
    wirePicker(q, store, max, box.querySelectorAll('input[type=checkbox]'));
  }
