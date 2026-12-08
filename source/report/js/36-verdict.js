  // ---------------------------------------------------------------- the verdict: says what the script's Write-ReportFitVerdict says
  // Returns { kind: OK | WARN | FAIL | INFO (the console's), big, more: [sentences] }.
  function missingCount() { return CL.missingNodes != null ? num(CL.missingNodes) : MISSING.length; }
  function names(list) { return list.map(function (x) { return x.name; }).join(', '); }
  // The clauses the console adds to the Fit line: nodes missing from the scan, VMs counted without their disks.
  function verdictTails(list, f) {
    var out = [], m = missingCount(), noSize = list.filter(function (v) { return v.usedGB == null; });
    if (m > 0) {
      out.push(m + ' of ' + NODES.length + ' nodes ' + (m === 1 ? 'is' : 'are') + ' missing from the scan (' + names(MISSING) +
        '): ' + (m === 1 ? 'its' : 'their') + ' VMs are not in these figures, so this counts the scanned VMs only.');
    }
    if (f.noSize > 0) {
      out.push(plural(f.noSize, 'VM') + (f.noSize === 1 ? ' is counted without its disks' : ' are counted without their disks') +
        ' (size not readable): ' + names(noSize) + '. The real need is higher.');
    }
    return out;
  }
  function unjudgedVerdict(f) {
    var vol = f.unknown.indexOf('data volume') >= 0 ? 'For the data volume: check its drive letter (' + VOL.letter + ':) in the settings. ' : '';
    return { kind: 'FAIL', big: 'The fit cannot be judged: this host\'s ' + f.unknown.join(' and ') + ' could not be read.',
      more: ['Nothing is said to fit until it is read. ' + vol + 'Then choose phase 3 on the wizard\'s first page to scan again, and phase 4 ' +
        'for the report.'] };
  }
  function noClusterVerdict() {
    if (CL.error) {
      return { kind: 'INFO', big: 'The cluster ' + CL.name + ' could not be read, so no VM of it is in the fit.',
        more: [sentence(CL.error) + ' See the Checks tab.'] };
    }
    return { kind: 'INFO', big: 'No cluster is linked: only this host was scanned, so no VM of a cluster is in the fit.',
      more: ['On the wizard\'s first page choose phase 2 to link the cluster, then phase 3 to scan both sides and phase 4 for the report.'] };
  }
  function noneVerdict() {
    if (!hasCluster) return noClusterVerdict();
    if (!VMS.length) {
      return { kind: 'INFO', big: 'No VM was found on the cluster ' + CL.name + ', so no VM is in the fit.',
        more: [MISSING.length ? 'See the Checks tab for the nodes that could not be scanned.' : 'The cluster runs no VM.'] };
    }
    var can = movableVms().length;
    return { kind: 'INFO', big: 'No VM of the cluster is in the fit.',
      more: [can ? 'Tick VMs in the Workloads tab to size a move.' : 'None of the ' + plural(VMS.length, 'VM') + ' can move as it is: see the Checks tab.'] };
  }

  // The resources over the comfortable level, as words.
  function diskNote(f) {
    var t = f.t, over = (t.usedNow + t.diskIn) / t.size > num(S.pol.comfortPercent) / 100 + EPS;
    if (!over) return 'disk ' + pctText(f.diskWorstPercent) + ' if every virtual disk grows to its size';
    return 'disk ' + pctText(f.diskPercent) + (f.diskLevel === 'FAIL' ? ', more than the data volume holds' : '');
  }
  function overNotes(f) {
    var out = [];
    if (f.memLevel === 'FAIL' || f.memLevel === 'WARN') {
      out.push('memory ' + pctText(f.memPercent) + (f.memLevel === 'FAIL' ? ', more than this host can give' : ''));
    }
    if (f.diskLevel === 'FAIL' || f.diskLevel === 'WARN') out.push(diskNote(f));
    if (f.cpuLevel === 'WARN') out.push('processors ' + ratioText(f.cpuRatio));
    return out;
  }
  function figuresNote(f) {
    return 'Memory ' + pctText(f.memPercent) + ', disk ' + pctText(f.diskPercent) + ', ' + fmt(f.cpuRatio, 2) +
      ' virtual processors per logical processor.';
  }
  function someVerdict(list, f, tails) {
    var limit = f.limit + (/s$/.test(f.limit) ? ' run' : ' runs') + ' out first', over = overNotes(f), more = tails.slice();
    var big = f.fitCount + ' of the ' + plural(list.length, 'chosen VM') + (f.fitCount === 1 ? ' fits' : ' fit') + ' comfortably on ' +
      H.name + ', the smallest first; ' + limit + '.';
    if (over.length) more.push('Over the comfortable level: ' + over.join('; ') + '.');
    if (f.fitCount > 0) more.push('"The most that fit" in the Workloads tab ticks only ' + (f.fitCount === 1 ? 'that VM.' : 'those ' + f.fitCount + '.'));
    return { kind: 'WARN', big: big, more: more };
  }
  function allVerdict(list, f, tails) {
    var big = (list.length === 1 ? 'The 1 chosen VM fits' : 'All ' + list.length + ' chosen VMs fit') + ' comfortably on ' + H.name + '.';
    var over = overNotes(f), more = tails.concat([figuresNote(f)]);
    if (over.length) more.push('Watch: ' + over.join('; ') + '.');
    return { kind: tails.length ? 'WARN' : 'OK', big: big, more: more };
  }
  // The verdict for the chosen VMs, in the console's order: not judged, none in the fit, some fit, all fit.
  function verdictOf(list, f) {
    if (!f.judged) return unjudgedVerdict(f);
    if (!list.length) return noneVerdict();
    var tails = verdictTails(list, f);
    return f.fitsAll ? allVerdict(list, f, tails) : someVerdict(list, f, tails);
  }
  // The colour: the console's kind; red when the chosen VMs need more memory or disk than this host has.
  function verdictClass(v, f) {
    if (v.kind === 'WARN' && (f.memLevel === 'FAIL' || f.diskLevel === 'FAIL')) return 'fail';
    return { OK: 'ok', WARN: 'warn', FAIL: 'fail', INFO: 'info' }[v.kind] || 'info';
  }
  // What the scan left out of the choice: VMs that cannot move as they are, VMs of Azure Local itself.
  function scopeNotes(list) {
    var out = [], blocked = VMS.length - movableVms().length;
    var own = VMS.filter(function (v) { return v.movable && v.platform && list.indexOf(v) < 0; }).length;
    if (blocked > 0 && blocked < VMS.length) {
      out.push(plural(blocked, 'VM') + (blocked === 1 ? ' cannot move as it is' : ' cannot move as they are') + ': see the Checks tab.');
    }
    if (own === 1) out.push('1 VM looks like a VM of Azure Local itself and is left out: tick it in the Workloads tab if it is a workload of yours.');
    if (own > 1) out.push(own + ' VMs look like VMs of Azure Local itself and are left out: tick one in the Workloads tab if it is a workload of yours.');
    return out;
  }

