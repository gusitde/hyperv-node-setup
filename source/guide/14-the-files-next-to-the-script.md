## The files next to the script

The wizard writes its files in the folder of `Setup-HyperVNode.ps1`. Only the log may go to the TEMP folder (see below).

| File | Written by | What it holds |
|------|------------|---------------|
| `HyperV-Node.answers.json` | Phase 1 (after the questions) and phase 2 (the cluster name) | The answers of way 1, with a note of when, and the computer name and Service Tag of this server. Used again in the next run. Answers saved by another server are not used. You can copy it to use it as a settings file (way 2). |
| `HyperV-Node.port-names.json` | Step 1.1 | The old and new name of each port that was renamed, with its MAC address and card. Used for the undo. |
| `HyperV-Node.phases.json` | Every phase | The result of the last run of each phase, for the first page. A note only. |
| `HyperV-Node.delegation-record.json` | Phase 2, one entry after each account that was written | The account, the names that were added, whether "any authentication protocol" was switched on, the time, the account that signed in and the domain controller. The exact undo of phase 2 uses it. |
| `HyperV-Node.delegation-commands.txt` | Phase 2, only when Active Directory refuses | The commands for a domain administrator, with only the changes that are still open. Its top names the time, the host, the cluster and the nodes that confirmed in that run. It holds for that run only: the next run of phase 2 that checks the cluster renames it to `HyperV-Node.delegation-commands.txt.old` (see the chapter on phase 2). Never run the `.old` file. |
| `HyperV-Node.moves.json` | Phase 5, from the first move on | The record of the moves: the proof of the path (cluster, node, time, how the cluster's care went, Hyper-V's answer under the cluster's care) and one entry for each move (VM and its id, way, from, to, folders, state, start action, the time of your yes to a live move, the facts of its cluster role, its cards with their MAC addresses, the result and the time; for a move by copy that kept the old disk files at the source, their full paths in `kept` and, once they were removed, the time in `keptGone`). It keeps the last 400 entries. Later runs steer by it: where a VM came from, what was left half done. A file that another computer wrote is not used: before the first move or change of a cluster role, phase 5 copies it to `HyperV-Node.moves.<computer>.json`, byte for byte, and then writes the record of this computer in its place; when that copy cannot be made, nothing is changed. A file that cannot be read stops phase 5 and is never written over. |
| `HyperV-Node.moves.<computer>.json` | Phase 5, once, when it finds the record of another computer | A copy of that record, named after the computer that wrote it (`another-computer` when the record names none that fits; a number is added when the name is taken). It is never written over. Keep it or delete it by hand. |
| `HyperV-Node.moves.json.bak` | Phase 5, at every save after the first | The record as it was before the last save. The wizard writes the new record to a temporary file in the same folder and then replaces the record with it, so that a cut write never leaves a broken record. A temporary file that stays after a cut can be deleted. |
| `HyperV-Node.scan.json` | Phase 3, step 3.5 | Everything the scan found. Phase 4 reads it. |
| `HyperV-Node.vms.csv` | Phase 3, step 3.5 | The VM list of both sides, for Excel. |
| `HyperV-Node.report.html` | Phase 4, step 4.4 | The sizing report. One page, no internet needed. |
| `HyperV-Node.migration.html` | Phase 6, step 6.3 | The migration report: what phase 5 moved, and where each of those VMs is on this server now. One page, no internet needed. |
| `HyperV-Node_<time>.log` | Every run | The log of the run, from the start to the end. It is written next to the script, or to the TEMP folder when that is not writable. A second run in the same second gets `-2` after the time (`-3` and so on). The last line is "Exit code n: ...", with the words for the code. A run that was cut (Ctrl+C, a closed window) has no such line. The wizard never removes a log. |
| `HyperV-Node_<time>.detail.log` | Every run, next to its log | The detail log of the run, for support. One line per entry: the time in UTC, the time since the start, the kind of the entry, the text. It starts with the facts of the server and of the kit (the version, a checksum of the wizard's files, Windows, the hardware, the domain, the account, the Hyper-V role, Secure Boot, the free space, a restart that is pending), one line each; a fact that cannot be read says "not read" and why. Then the settings and where each comes from, every line of the console, every question with its answer (a password is "(not shown)"), the begin and the end of every step with its result and its seconds, the full error of a failure, and the last line: the exit code and the total time. When it cannot be written, one WARN says so and the run goes on without it. |
| `HyperV-Node_<time>.events.csv` | Every run, at its end (and before a support zip) | The Windows events of the run: every event since the start of the run in the event logs named by the setting `EventLogs`, one row each (TimeUtc, Log, Provider, Id, Level, Machine, Message). A log that is not on this server, or is switched off, is left out and named once in the detail log. |
| `HyperV-Node-support_<time>.zip` | Entry L of the first page | The logs and the wizard's files, for support (see the chapter on the first page). The files with the VM list go in only after your yes. |

Other files:

- `HyperVNode\Parts.psd1` is the list of the files of the wizard, in the folder `HyperVNode`. The wizard loads these files and no other, and stops when one is missing or one was added (see the chapter on copying the folder). Do not edit it.
- `HyperV-Node.json` (the name is up to you) is your own settings file of way 2. The wizard only reads it.
- Phase 1 copies the ISO to `V:\ISO` on the data volume.
- The transfer test of phase 3 (step 3.4) writes test files for a short time and deletes them (see the chapter on phase 3).

Keep `HyperV-Node.delegation-record.json` and the logs as long as the link of phase 2 exists. You need them to undo it exactly.

Keep `HyperV-Node.moves.json` and its `.bak` with the script, and carry them into the folder of a new version: the way back of a VM, the proof of the path and what was left half done are read from them. Without the record, a VM that goes back to the cluster gets the folder and the switches that you choose, not those it had, and the proof must be made again.
