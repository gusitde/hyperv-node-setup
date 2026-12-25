# Contributing

You do not need write access to make this kit better. Everything useful can be done from the issue
tracker or from a fork.

## The three things most worth reporting

**A result from a real machine.** Version 2 has run on real servers in one lab only (one Dell
server, with Windows Server 2022 and then with 2025, one two-node Azure Local cluster, and two Dell servers that
chapter 2 installed with Azure Local); every other test ran against stand-ins. So a result from another real lab is the most valuable help there is. The guide chapter "The lab run" (in [GUIDE.html](GUIDE.html)) lists, as numbered checks (L1 to
L65), what only real machines can show. Run one, and
[report a lab result](https://github.com/gusitde/hyperv-node-setup/issues/new?template=lab-result.yml) with the number of the check, the
exact command or the choice you made in the wizard, and what it printed, copied and not retyped. A
result that is as the guide says counts too, and a guess of the guide that proves wrong is a result.

**A correction.** A line that the wizard prints, a sentence of the guide or a page of this
repository that says something a server, a cluster or Active Directory does not do, or a task that
did something it did not say. [Open a correction](https://github.com/gusitde/hyperv-node-setup/issues/new?template=correction.yml). Say
what you ran and what happened; a link to Microsoft's documentation that shows the right behaviour
is welcome but not required.

**A gap.** Something you needed and did not find: a case the wizard does not handle, a question the
guide does not answer, a check that is missing. [Open a gap](https://github.com/gusitde/hyperv-node-setup/issues/new?template=gap.yml).

## Before you post a log

A log (`HyperV-Node_<time>.log`), the record of the moves (`HyperV-Node.moves.json`), the scan, the
VM list and the report page hold the names of your servers, nodes, cluster, VMs and accounts. Clean
them before you post anything: replace every name, the domain, the Service Tag, and every IP and MAC
address with made-up ones, as the guide does (`HV-NODE-01`, `AZL-OLD`, `corp.example`). Use the same
made-up name for the same thing everywhere, and keep the rest of each line as it was, so that it can
still be compared with the code.

## If you want to change the code yourself

Fork, change, and open a pull request. The house rules:

1. **ASCII only.** The code of the wizard and the test files hold no other character. A special
   character is built from its number (`[char]0x202E`) or written as an escape inside a pattern,
   never typed.
2. **The code rule.** Files under 300 lines, functions under 30 lines, nesting at most 3 levels,
   lines at most 160 characters. The code runs in Windows PowerShell 5.1: no ternary, no `??`, no
   `&&` in PowerShell code, no `-Parallel`. After a part file of `HyperVNode/` or of
   `AzureLocalCluster/` is added or removed, run `python3 -B tools/build_release.py --parts`: it
   writes the list of parts of both folders.
3. **A console text changes together with its test and its page.** A test takes every expected text
   from the code or from a run, never from memory. When a line on the console changes, change in the
   same pull request the tests that expect it, the guide (`source/guide/`), the stored runs
   (`source/dryrun/runs/`), and the pages and the pictures built from them. The stored runs are
   written again by the two end-to-end test files alone, with `HV_SCENARIO_OUT` set to that folder:
   `HV_SCENARIO_OUT="$PWD/source/dryrun/runs" pwsh -NoProfile -Command "Invoke-Pester -Path ./tests/Scenario.EndToEnd.Tests.ps1, ./tests/Scenario.EndToEndMoves.Tests.ps1"`.
   Then build the dry-run page (`python3 source/build_dryrun.py`) and the pictures of the README
   (`python3 -B tools/build_readme_pictures.py`). Never make a test weaker to get it green.
4. **A task that changes something is explained, asked and read back.** It says what it does, why,
   and the command behind it, asks yes or no, and is done only when a read of the server shows the
   result.
5. **Nothing is changed in a session that cannot ask.** No server, no account in Active Directory
   and no cluster: there a step shows its dry run, or reads and reports, and ends.

## Running the tests and the checkers

You need PowerShell 7, Pester 5 or later and Python 3, reachable as the command `python3` (some
tests and the second checker call it). From the root of the repository:

```shell
pwsh -NoProfile -Command "Invoke-Pester -Path ./tests"
pwsh -NoProfile -File ./tools/Test-CodeRules.ps1 ./HyperVNode ./AzureLocalCluster ./Setup-HyperVNode.ps1 ./Setup-AzureLocalCluster.ps1 ./Update-HyperVNode.ps1 ./tools ./tests
python3 tools/Test-SourceRules.py source tools
```

The tests run against a stand-in server and cluster (`tests/Helpers/`), with every Windows command
stubbed, so they run wherever PowerShell 7 runs. Each checker prints one line per break and ends
with exit code 1 when there is any. Build the pages again with `python3 source/build_guide.py`,
`python3 source/build_report.py`, `python3 source/build_mockup.py` and `python3 source/build_dryrun.py`.

Contributions are welcome under the licence of the kit, MIT (see [LICENSE](LICENSE)).
