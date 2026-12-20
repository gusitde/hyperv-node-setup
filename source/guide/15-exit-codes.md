## Exit codes

| Code | Meaning |
|------|---------|
| 0 | Done. Step 1 is complete, step 2 is complete, step 3 read both sides, step 4 made the report. With `-CheckReady`: no FAIL. Step 2 gives 0 also when a node has a WARN or a FAIL in task 2.6: the wizard says which nodes are not ready, and their administrator changes that. In a session that cannot ask, steps 1 and 2: the dry run is shown and there is nothing that stops it (step 2 gives 0 for a dry run that has accounts to change, also when a node was left out as well). |
| 1 | The wizard cannot go on, or the step is not complete. Read the FAIL, WARN or STOP line. Examples: a check of a task stopped its step (its line "STOP checked: ..." says what it found: in step 11 the VMs of the node do not fit on another node, in step 13 the server still has VMs); Hyper-V does not run; a setting is missing; no saved scan; the cluster is not found; step 2 has accounts that are still to change; step 2 left out a node that could not be asked (a WARN line says why and what to do); step 2 could not confirm the cluster (a FAIL line names what was asked and what answered); step 3 could not scan a node that is up; `-CheckReady` has a FAIL. More examples: the start refuses (you are not an administrator, a PowerShell module is missing, this is PowerShell 7, this is a client Windows, the processor cannot run Hyper-V); the questions ran out of answers because the session cannot ask ("The questions were not answered to the end"); a task was declined because nobody can answer ("not done, nobody can answer"); step 2 has no cluster name in a settings file or in a session that cannot ask; a value on the command line is refused ("The command line: ..."); step 1 or "Prepare the test VM for a move" was started on a server that is a node of a failover cluster. |
| 2 | Stopped by you: you answered no to "Go through the tasks now?" or to a task, you pressed Esc in a list, or you left a required question empty. Nothing was changed by the task you declined. |
| 3 | A task failed (its FAIL line says why), or the wizard itself failed (it prints "FAILED: ..."), or the folder `HyperVNode` is not next to the script. Fix the cause, then choose the step again: the tasks that are done show as DONE and are not done twice. |
| 10 | Windows must restart for Hyper-V. Restart, start the wizard again and choose step 1 again. |

On the first page, the exit code of the wizard is the exit code of the last thing that ran, except that code 10 ends the wizard at once. So does code 11: helper U put a newer version of the wizard into this folder, and the window still runs the old one. Start the wizard again. Helper U ends with 1 when the zip was refused or the update did not end (the lines say why, and how to put the folder back), and with 2 after a no or when no zip was named. Helper I ends with 11 as well once the saved files of the earlier install are in this folder (the saved answers are read when the wizard starts), with 1 when it took nothing or the import did not end, and with 2 after a no or when no folder was named.

`Update-HyperVNode.ps1`, the update script of the zip, has its own codes: 0 the folder holds the new version; 1 a check stopped it or a task failed; 2 you said no.

For step 3 the codes mean:

| Code | Meaning |
|------|---------|
| 0 | Both sides were read. A node that is down is only a WARN. A transfer test that was declined, left out or failed does not change this. |
| 1 | A node that is up could not be scanned while others could, or Hyper-V does not run here. Then only the line "Step 3 is not complete: ..." is printed, not "Step 3 is complete". |
| 3 | A task failed: this host or the cluster could not be read at all. |

For step 5 the codes mean:

| Code | Meaning |
|------|---------|
| 0 | Done: every marked VM was moved, or the path was proven. In a session that cannot ask: step 5 read and reported and found nothing left half done. |
| 1 | A gate stopped it (this server is a cluster node, the folder is open, Hyper-V is missing, no cluster is named, the link has an error, no usable node, the record cannot be read, the account cannot be delegated for this flow, the path is not proven or a right was not found and the session cannot ask, nothing to mark, no node or workload volume to choose from, the VMs cannot be read). Or a VM was not moved because something stops it, or a VM is left on a node without the cluster's care. Also: the proof was not written although no task failed, and "Finish what was left" found the VM or its node unusable (its task was left out). In a session that cannot ask: something was left half done. |
| 2 | Stopped by you: a no to the cluster commands, to "Move VMs although the path is not proven?", to "Go on with ... although the scan did not find these rights?", to a task, to the live question ("Move running VMs although Microsoft does not support it?") or to the confirmation "not made in Azure", you cancelled the marking, you chose "Back to the first page", or no usable answer came to a choice. |
| 3 | A task failed for at least one VM after something was changed for it (the end table says at which task and why). The next VMs of the list were not started. Also: a task of the cluster commands failed, or the task that makes the test VM of the proof failed (task T.1). |

In flows I and O the exit code of the flow is worked out from the end table: 3 when a task failed for any VM after something was changed for it; else 1 when a VM was not moved because something stops it (a task that failed before anything was changed counts so), or is left on a node without the cluster's care; else 2 when you said no to a VM; else 0.

In flow K ("Remove the old files that earlier moves kept") the exit code is 3 when a removal failed; else 1 when the old files of a VM were not offered (the WARN line says why); else 2 when you did not type yes for a VM; else 0.
