# Hyper-V node setup

A wizard for Windows PowerShell 5.1 that turns a Dell server into a Hyper-V node with one test VM,
links it with an Azure Local cluster, scans both sides and writes a sizing report: do the VMs of
the cluster fit on this node, and how long would the move take. The wizard moves no VM.

It runs on the server itself, as Administrator. Nothing is changed without showing you first and
asking: every change is a step of its own that says what it does, why, and the command behind it,
asks yes or no, and then reads the result back from the server.

## Download

Each release on the releases page holds `HyperV-Node-Setup-<version>.zip`, with its SHA-256 in the
release notes. A version that has not yet run on a real server is marked as a pre-release there.
Unzip it and copy the whole folder to the server: the script needs the folder `HyperVNode` next to it.

| In the zip | What it is |
|---|---|
| `Setup-HyperVNode.ps1` | the wizard: start this one |
| `HyperVNode/` | its code, as a PowerShell module of small files |
| `HyperV-Node.example.json` | the settings as a file, for a run without the questions |
| `REPORT-TEMPLATE.html` | the page of the sizing report: the wizard fills it; keep it next to the script |
| `GUIDE.html` | the guide, step by step: open it in a browser first |
| `WIZARD-MOCKUP.html` | every screen of the wizard, to look at before the first run |
| `REPORT-SAMPLE.html` | a sample of the sizing report, made with a made-up cluster |

## In short

1. Copy the folder to the server, open Windows PowerShell as Administrator, go to the folder and
   run `Set-ExecutionPolicy -Scope Process Bypass -Force`.
2. Start `.\Setup-HyperVNode.ps1`. The first page lists what the wizard does; you choose by number:

   ```
   1) Phase 1 - Set up this node
   2) Phase 2 - Link with the cluster
   3) Phase 3 - Scan both sides
   4) Phase 4 - Create the report
   5) Check the test VM: is it ready to move?
   6) Prepare the test VM for a move (the ISO leaves it)
   7) Settings: show them, or have the questions asked again
   8) Exit
   ```

3. A phase shows a dry run first, then goes through its steps. A phase can be chosen again at any
   time: it reads the server first and does only what is still to do.
4. Phase 1 needs one restart of Windows for the Hyper-V role. After the restart choose phase 1 again.

Run phase 1 from the iDRAC virtual console or at the server: making the virtual switch moves the
server's own network for some seconds, and that step is refused over RDP or PowerShell remoting.

## The four phases

| Phase | What it does | What it changes |
|---|---|---|
| 1 Set up this node | port names, the volume for the VMs, firewall rules, the Hyper-V role, host settings, the virtual switch, the ISO, one test VM, the readiness list | this server only |
| 2 Link with the cluster | constrained delegation between this host and every cluster node, both ways, one computer account per step, each read back; a record for an exact undo | Active Directory, and this host's Kerberos tickets; never a cluster node |
| 3 Scan both sides | hardware, every VM with its size and state, storage health, the path between the two sides; a transfer test as a step of its own, only after a yes | nothing (the transfer test writes two test files and deletes them) |
| 4 Create the report | the sizing report as one HTML page, made from the saved scan | nothing |

For a scheduled task there are two switches: `-Phase 3` or `-Phase 4` run one phase without the
first page (unattended they only read: the transfer test is left out), and `-CheckReady` prints the
readiness list. Phases 1 and 2 show their dry run only when nobody can answer.

## New in 2.0.0

- **A first page and four phases.** The switches `-Apply`, `-Report`, `-SpeedTest` and
  `-PrepareMove` are gone. You start the wizard and choose a phase by number.
- **Every change is a step.** What, why, the command, yes or no (the typed word yes before a disk
  is erased), then a check that reads the server again. A results table ends the phase.
- **Link with an Azure Local cluster (phase 2).** The wizard finds the cluster by its name, maps
  its nodes and sets constrained delegation in Active Directory, both ways, for the file service
  and the Microsoft Virtual System Migration Service, with "use any authentication protocol". What
  it wrote is kept in `HyperV-Node.delegation-record.json`. When Active Directory refuses, the
  commands for a domain administrator are saved in `HyperV-Node.delegation-commands.txt`.
- **Scan and sizing report (phases 3 and 4).** How many of the cluster's VMs fit comfortably on
  this node, processors, memory and disk side by side, the workloads with a what-if selection, an
  estimate of the move time, the network path, and what stops a VM or needs a step first.
- **A team of two ports is tested port by port**, so a physical switch port that does not carry
  the host's network is found at once and not at the first failover.
- **The code is a module of small files** under one rule: files under 300 lines, functions under
  30 lines, nesting at most 3 levels.
- **The command line is checked like a settings file.** One settings table checks both, so
  `-DriveLetter V:` and `-DataTarget D` are taken the same way as in a JSON file.

Coming from 1.3.2: the saved answers (`HyperV-Node.answers.json`) are read as before. What phase 1
finds done on the server is shown as DONE and not done again.

## Earlier versions

- **1.3.2** Two marked ports always make one teamed switch (SET); a second address moves to its
  own host card; the undo gives each port its VLAN and address back.
- **1.3.1** Storage Spaces disks are listed; a volume can keep its letter ("keep E:"); "Not
  listed" lines say why a disk is left out.
- **1.3.0** The STORAGE list: an existing volume gets the drive letter and nothing on it is
  erased, or a new volume is made in free space, or a RAW disk is set up. The place is marked,
  never typed, and is found again by its identity.
- **1.2.0** Ports renamed Port1, Port2 ... in hardware order and marked in a window; the host's
  VLAN moves to its virtual card, with an undo when the network does not come back.

## Code, tests and sources

| Folder | What it is |
|---|---|
| `HyperVNode/` | the module: `Start` (first page, phases), `Flow` (the step engine), `Phases`, `Setup`, `Storage`, `Network`, `HostRole`, `VM`, `Cluster`, `Scan`, `Report`, `Readiness`, `Settings`, `Wizard`, `UI`, `Core` |
| `tests/` | Pester tests by subject, with every Windows cmdlet stubbed and a stand-in server, so they run wherever PowerShell 7 runs |
| `tools/` | `Test-CodeRules.ps1` and `Test-SourceRules.py` check the code rule over the module, the tests and the page sources; `build_release.py` makes the release zip |
| `source/` | the sources of the three pages: `guide/`, `report/`, `mockup/`, each with its build script |

Run the tests: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests"` (Pester 5 or later).
Check the rule: `pwsh -NoProfile -File ./tools/Test-CodeRules.ps1 ./HyperVNode ./Setup-HyperVNode.ps1 ./tools ./tests`
and `python3 tools/Test-SourceRules.py source tools`.
Build the pages: `python3 source/build_guide.py`, `python3 source/build_report.py`,
`python3 source/build_mockup.py`.
Make the release zip: `python3 tools/build_release.py`. It packs the launcher, the module, the example
settings file and the four pages under one folder, and prints the SHA-256.

The tests run against stand-ins on PowerShell 7. The wizard itself is written for Windows
PowerShell 5.1 on Windows Server 2022 and 2025.
