  // The first page (Start/FirstPage.ps1): the five phases with the result of their last run, then what else the wizard does.
  var P = ['Set up this node', 'Link with the cluster', 'Scan both sides', 'Create the report', 'Move VMs'];
  var MORE = ['Check the test VM: is it ready to move?', 'Prepare the test VM for a move (the ISO leaves it)',
    'Settings: show them, or have the questions asked again', 'Exit'];
  var MORE_LINKS = ['#check', '#prepare', '#settings', ''];
  var SAVED = 'saved answers C:\\Program Files\\HyperV-Node-Setup\\HyperV-Node.answers.json';
  var NEW = 'not run yet';
  // What the page says after a phase name (Start/PhaseState.ps1): the word of the last result, and when.
  var STATES = [
    { name: 'New server', source: 'questions', next: 1, rows: [NEW, NEW, NEW, NEW, NEW] },
    { name: 'Waiting for the restart', source: SAVED, next: 1, rows: ['waits for the restart of Windows (2026-12-08 09:14)', NEW, NEW, NEW, NEW] },
    { name: 'Phase 1 done', source: SAVED, next: 2, rows: ['done (2026-12-08 09:31)', NEW, NEW, NEW, NEW] },
    { name: 'A step failed', source: SAVED, next: 2, rows: ['done (2026-12-08 09:31)', 'a step failed (2026-12-08 09:36)', NEW, NEW, NEW] },
    { name: 'Linked', source: SAVED, next: 3, rows: ['done (2026-12-08 09:31)', 'done (2026-12-08 09:40)', NEW, NEW, NEW] },
    { name: 'Scanned', source: SAVED, next: 4, rows: ['done (2026-12-08 09:31)', 'done (2026-12-08 09:40)', 'done (2026-12-08 09:48)', NEW, NEW] },
    { name: 'All done', source: SAVED, next: 4, rows: ['done (2026-12-08 09:31)', 'done (2026-12-08 09:40)', 'done (2026-12-08 09:48)',
      'done (2026-12-08 09:49)', NEW] },
    { name: 'Moves done', source: SAVED, next: 4, rows: ['done (2026-12-08 09:31)', 'done (2026-12-08 09:40)', 'done (2026-12-08 09:48)',
      'done (2026-12-08 09:49)', 'done (2026-12-08 10:05)'] },
    { name: 'A move failed', source: SAVED, next: 4, rows: ['done (2026-12-08 09:31)', 'done (2026-12-08 09:40)', 'done (2026-12-08 09:48)',
      'done (2026-12-08 09:49)', 'a step failed (2026-12-08 10:05)'] },
    { name: 'Phase 5 left with Back', source: SAVED, next: 4, rows: ['done (2026-12-08 09:31)', 'done (2026-12-08 09:40)',
      'done (2026-12-08 09:48)', 'done (2026-12-08 09:49)', 'stopped by you (2026-12-08 10:07)'] }];
