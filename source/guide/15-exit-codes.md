## Exit codes

| Code | Meaning |
|------|---------|
| 0 | Done. Phase 1 is complete, phase 2 is complete, phase 3 read both sides, phase 4 made the report. With `-CheckReady`: no FAIL. Phase 2 gives 0 also when a node has a WARN or a FAIL in step 2.6: the wizard says which nodes are not ready, and their administrator changes that. In a session that cannot ask, phases 1 and 2: the dry run is shown and there is nothing that stops it (phase 2 gives 0 for a dry run that has accounts to change, also when a node was left out as well). |
| 1 | The wizard cannot go on, or the phase is not complete. Read the FAIL or WARN line. Examples: Hyper-V does not run; a setting is missing; no saved scan; the cluster is not found; phase 2 has accounts that are still to change; phase 2 left out a node that could not be asked (a WARN line says why and what to do); phase 2 could not confirm the cluster (a FAIL line names what was asked and what answered); phase 3 could not scan a node that is up; `-CheckReady` has a FAIL. More examples: the start refuses (you are not an administrator, a PowerShell module is missing, this is PowerShell 7, this is a client Windows, the processor cannot run Hyper-V); the questions ran out of answers because the session cannot ask ("The questions were not answered to the end"); a step was declined because nobody can answer ("not done, nobody can answer"); phase 2 has no cluster name in a settings file or in a session that cannot ask; a value on the command line is refused ("The command line: ..."); phase 1 or "Prepare the test VM for a move" was started on a server that is a node of a failover cluster. |
| 2 | Stopped by you: you answered no to "Go through the steps now?" or to a step, you pressed Esc in a list, or you left a required question empty. Nothing was changed by the step you declined. |
| 3 | A step failed (its FAIL line says why), or the wizard itself failed (it prints "FAILED: ..."), or the folder `HyperVNode` is not next to the script. Fix the cause, then choose the phase again: the steps that are done show as DONE and are not done twice. |
| 10 | Windows must restart for Hyper-V. Restart, start the wizard again and choose phase 1 again. |

On the first page, the exit code of the wizard is the exit code of the last thing that ran, except that code 10 ends the wizard at once.

For phase 3 the codes mean:

| Code | Meaning |
|------|---------|
| 0 | Both sides were read. A node that is down is only a WARN. A transfer test that was declined, left out or failed does not change this. |
| 1 | A node that is up could not be scanned while others could, or Hyper-V does not run here. Then only the line "Phase 3 is not complete: ..." is printed, not "Phase 3 is complete". |
| 3 | A step failed: this host or the cluster could not be read at all. |
