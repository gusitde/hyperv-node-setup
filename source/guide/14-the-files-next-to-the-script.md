## The files next to the script

The wizard writes its files in the folder of `Setup-HyperVNode.ps1`. Only the log may go to the TEMP folder (see below).

| File | Written by | What it holds |
|------|------------|---------------|
| `HyperV-Node.answers.json` | Phase 1 (after the questions) and phase 2 (the cluster name) | The answers of way 1, with a note of when, and the computer name and Service Tag of this server. Used again in the next run. Answers saved by another server are not used. You can copy it to use it as a settings file (way 2). |
| `HyperV-Node.port-names.json` | Step 1.1 | The old and new name of each port that was renamed, with its MAC address and card. Used for the undo. |
| `HyperV-Node.phases.json` | Every phase | The result of the last run of each phase, for the first page. A note only. |
| `HyperV-Node.delegation-record.json` | Phase 2, one entry after each account that was written | The account, the names that were added, whether "any authentication protocol" was switched on, the time, the account that signed in and the domain controller. The exact undo of phase 2 uses it. |
| `HyperV-Node.delegation-commands.txt` | Phase 2, only when Active Directory refuses | The commands for a domain administrator, with only the changes that are still open. |
| `HyperV-Node.scan.json` | Phase 3, step 3.5 | Everything the scan found. Phase 4 reads it. |
| `HyperV-Node.vms.csv` | Phase 3, step 3.5 | The VM list of both sides, for Excel. |
| `HyperV-Node.report.html` | Phase 4, step 4.4 | The sizing report. One page, no internet needed. |
| `HyperV-Node_<time>.log` | Every run | The log of the run, from the start to the end. It is written next to the script, or to the TEMP folder when that is not writable. A second run in the same second gets `-2` after the time (`-3` and so on). The last line is "Exit code n: ...", with the words for the code. A run that was cut (Ctrl+C, a closed window) has no such line. The wizard never removes a log. |

Other files:

- `HyperVNode\Parts.psd1` is the list of the files of the wizard, in the folder `HyperVNode`. The wizard loads these files and no other, and stops when one is missing or one was added (see the chapter on copying the folder). Do not edit it.
- `HyperV-Node.json` (the name is up to you) is your own settings file of way 2. The wizard only reads it.
- Phase 1 copies the ISO to `V:\ISO` on the data volume.
- The transfer test of phase 3 (step 3.4) writes test files for a short time and deletes them (see the chapter on phase 3).

Keep `HyperV-Node.delegation-record.json` and the logs as long as the link of phase 2 exists. You need them to undo it exactly.
