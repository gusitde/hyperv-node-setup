# Hyper-V node setup

A wizard for Windows PowerShell 5.1 that turns a Dell server into a Hyper-V node with one test VM,
links it with an Azure Local cluster, scans both sides and writes a sizing report: do the VMs of
the cluster fit on this node, and how long would the move take. Phase 5 then moves the VMs, in
both directions, one at a time, each one only after your yes.
This is version 2.1.0; phase 5 is new in it.
Microsoft does not support live migration between Windows Server and Azure Local: read the guide
chapter on phase 5 before you choose it.

Nothing of version 2 has run on a real server, domain or cluster yet: every test ran against
stand-ins on PowerShell 7. The last version that ran on a real server is 1.3.2. Run version 2 in a
lab first: the guide chapter "The lab run" lists, as numbered checks (L1 to L65), what only real
machines can show.

It runs on the server itself, as Administrator, in Windows PowerShell 5.1: it refuses to start in PowerShell 7. Nothing is changed without showing you first and
asking: every change is a step of its own that says what it does, why, and the command behind it,
asks yes or no, and then reads the result back from the server.

## Download

Each release on the releases page holds `HyperV-Node-Setup-<version>.zip`, with its SHA-256 in the
release notes. A version that has not yet run on a real server is marked as a pre-release there.
Compare `Get-FileHash <zip> -Algorithm SHA256` with that SHA-256 before you unzip. Unzip it and copy the
whole folder to `C:\Program Files\HyperV-Node-Setup`: the script needs the folder `HyperVNode` next to it.
Under C:\ every user of the server may add files to a new folder; under Program Files only
administrators may. The wizard does not start when a file of `HyperVNode` is missing or a script was
added to it. When its folder is on a file share or on a drive that is not fixed, or when accounts other
than the administrators group, the system and the account that runs the wizard can change it, the wizard
warns, and phase 1, phase 2, phase 5 and "Prepare the test VM for a move" do not start from that folder.

| In the zip | What it is |
|---|---|
| `Setup-HyperVNode.ps1` | the wizard: start this one |
| `HyperVNode/` | its code, as a PowerShell module of small files, and `HyperVNode/Parts.psd1`, the list of those files |
| `HyperV-Node.example.json` | the settings as a file, for a run without the questions |
| `REPORT-TEMPLATE.html` | the page of the sizing report: the wizard fills it; keep it next to the script |
| `GUIDE.html` | the guide, step by step: open it in a browser first |
| `WIZARD-MOCKUP.html` | every screen of the wizard, to look at before the first run |
| `DRY-RUN.html` | every screen of every step, as the real code prints it on a stand-in server |
| `REPORT-SAMPLE.html` | a sample of the sizing report, made with a made-up cluster |

## In short

1. Copy the folder to the server (to `C:\Program Files\HyperV-Node-Setup`), open Windows PowerShell as Administrator, go to the folder and
   run `Set-ExecutionPolicy -Scope Process Bypass -Force`.
2. Start `.\Setup-HyperVNode.ps1`. The first page lists what the wizard does; you choose by number:

   ```
   1) Phase 1 - Set up this node
   2) Phase 2 - Link with the cluster
   3) Phase 3 - Scan both sides
   4) Phase 4 - Create the report
   5) Phase 5 - Move VMs
   6) Check the test VM: is it ready to move?
   7) Prepare the test VM for a move (the ISO leaves it)
   8) Settings: show them, or have the questions asked again
   9) Exit
   ```

   Enter alone never takes phase 5: you type its number.

3. A phase shows a dry run first, then goes through its steps. A phase can be chosen again at any
   time: it reads the server first and does only what is still to do.
4. Phase 1 needs one restart of Windows for the Hyper-V role. After the restart choose phase 1 again.
5. All settings, with their limits, are in guide chapter 6.

Run phase 1 from the iDRAC virtual console or at the server: making the virtual switch moves the
server's own network for some seconds, and that step is refused over RDP or PowerShell remoting.

## The five phases

| Phase | What it does | What it changes |
|---|---|---|
| 1 Set up this node | port names, the volume for the VMs, firewall rules, the Hyper-V role, host settings, the virtual switch, the ISO, one test VM, the readiness list | this server only |
| 2 Link with the cluster | constrained delegation between this host and every cluster node, both ways, one computer account per step, each read back; a record for an exact undo | Active Directory, and this host's Kerberos tickets; never a cluster node |
| 3 Scan both sides | hardware, every VM with its size and state, storage health, the path between the two sides; a transfer test as a step of its own, only after a yes | nothing (the transfer test writes two test files and deletes them) |
| 4 Create the report | the sizing report as one HTML page, made from the saved scan | nothing |
| 5 Move VMs | first the path is proved with the test VM (to a cluster node and back); then VMs move from the cluster to this server and back, running (Hyper-V's `Move-VM` with their disks) or shut down. Each VM is marked in a list, checked, explained and asked on its own. It may take a VM out of the cluster's care (`Remove-ClusterGroup`) and put it back (`Add-ClusterVirtualMachineRole`), each after your yes, with the command shown. A record of the moves is kept in `HyperV-Node.moves.json` | the VMs you mark, on both sides, and the cluster role of each; nothing else on the cluster; never a VM that it knows as one of Azure Local itself |

For a scheduled task there are two switches: `-Phase 3` or `-Phase 4` run one phase without the
first page (unattended they only read: the transfer test is left out), and `-CheckReady` prints the
readiness list. Phases 1 and 2 show their dry run only when nobody can answer. `-Phase 5` in a
session that cannot ask reads, reports what was left half done and moves nothing.

## Phase 5: move VMs (new in 2.1.0)

- **What Microsoft supports.** Microsoft does not support live migration between Windows Server
  and Azure Local, in either direction. Onto Azure Local it supports the move of a VM that is shut
  down; away from Azure Local it names no supported way at all. The page of phase 5 always says so.
  Each run asks one yes before the first step that moves a running VM; a VM that is off is moved as
  it is.
- **VMs made in Azure.** On a cluster that runs Azure Local's cloud layer, this server cannot see
  which VMs were made in Azure. Each VM that moves to this server is confirmed with the typed word
  yes, with Microsoft's words about the risk. VMs that the wizard knows as Azure Local's own (by
  their name, or by their files on Azure Local's own volume) are never moved. Their real names
  have not been seen on a real cluster yet: check each VM before you mark it.
- **Prove the path first.** The test VM goes to a cluster node and back; the wizard notes whether
  the cluster lets a VM go without stopping it. Moves need this proof for the cluster of the link.
- **The cluster commands.** They come with the Windows feature `RSAT-Clustering-PowerShell`, which
  phase 5 offers to install first (no cluster service, no restart, this server does not become a
  node). They run on this server, never in a remote session.
- **What the cluster loses.** A VM taken out of the cluster's care is not restarted when its node
  fails and stops when its node restarts for updates. The wizard gives the role its old name when
  it makes it again, but not its priority, preferred owners, anti-affinity classes, failover
  threshold and period, or failback setting: the cluster's administrator sets those again.
- **Nothing is left in silence.** What a failed or cut run left half done is shown at the next
  start, and a VM that it left on a node without the cluster's care is offered as "Finish what was
  left". Two cases are not offered again: after your own no at step O.3 you make the role by hand,
  and while this server's Windows is older than the cluster's and the cluster's care was not
  proven, the line names the command to run on the node. The record `HyperV-Node.moves.json` (and
  its `.bak`) belongs with the script: carry both into the folder of a new version. A record that another computer wrote is
  copied to `HyperV-Node.moves.<computer>.json` before this server writes its own.
- **Not seen on real machines yet.** Guide chapter "The lab run" lists what only a real server,
  domain and cluster can show.

## New in 2.1.0

- **Phase 5, Move VMs.** See the section above and the guide chapter on phase 5. The first page
  gets a fifth phase, and the entries after it move down by one number.
- **A run without a person** can be `-Phase 5` (1 to 5 now): it reads and reports and moves nothing.
- **New files:** `HyperV-Node.moves.json` and `HyperV-Node.moves.json.bak`, the record of the moves,
  and, once, `HyperV-Node.moves.<computer>.json` when the record of another computer was found.
- **Mended since 2.0.1.** A cluster whose own list of nodes holds its own name is refused, and each
  node says which computer it is. Phase 2 stops at a cluster account that is a domain controller or
  a protected account before any node is asked. A commands file for a domain administrator from an
  earlier run is set aside as `.old` by the next run of phase 2 that reaches the cluster's identity
  check.

## New in 2.0.1

After a check of the security and of the production use of 2.0.0:

- **Safer to start.** The wizard refuses PowerShell 7, warns on a Windows Server older than 2022, and
  warns when its folder is not on the server's own disk (a path that starts with two backslashes, or
  a drive that is not fixed, such as a mapped drive or a USB stick). It also warns when accounts other
  than the administrators group, the system and the account that runs the wizard can change the
  folder or a file or folder in it (hidden ones too): an owner of that kind, or permissions that let
  others write. From such a folder phase 1, phase 2, phase 5 and "Prepare the test VM for a move" do not start;
  phases 3 and 4 and the checks go on. The warning says what to do: copy the folder from the zip again to
  `C:\Program Files\HyperV-Node-Setup` and take a saved file along only after reading it. The wizard
  loads only the files named in `HyperVNode/Parts.psd1` and stops when one is missing or one was
  added, a hidden one too.
- **Names are checked.** What a cluster or Active Directory answers is used only when it is a
  computer name, and the commands file for a domain administrator writes every name as quoted
  text. A sign that only looks like a letter (the Kelvin sign) is no letter of a name. Every control
  character that a name could carry, and every character that reorders or hides text, is shown as
  `?` on the screen: in lines, tables, marked lists, questions and the last FAILED line.
- **Phase 2 says what the link means.** After it, this host and the nodes trust each other fully.
  Each account step shows every name it writes and what it allows in effect. A link that would
  reach a domain controller or a protected account is refused. The commands file says: read every line first. The guide's
  undo of phase 2 calls the commands with the values of the record, first with `-WhatIf`.
- **The ISO, the folders on the data volume and the VM list.** A copy of the ISO that is already
  there is kept only when its content is the same (SHA-256) and nobody but the administrators can
  change it. An ISO that you give at its place on the data volume gets the same checks. The copy is
  made under a name nobody can foresee, and a copy that fails or is stopped is removed again: the
  error says what is left. A folder that phase 1 puts files into (`V:\ISO`, `V:\Hyper-V`, the folder
  of the test VM, its disk folder and its folder `Virtual Machines`) is not used when it is there
  already with an owner other than the administrators group, the system or the account that runs the
  wizard. In the VM list a text that starts like a formula, also after
  spaces or with a wide sign, has an apostrophe in front; a dash alone stays a dash.
- **The cluster is asked itself.** Phase 2 looks up the computer account of the cluster in Active
  Directory and asks the cluster over a connection that demands Kerberos. It must be the cluster that
  you named, and its own list of nodes is the list of the link. Each node must say itself that it
  belongs to it (Kerberos too). A node that cannot be asked is left out: nothing is written for it,
  the others are written, and the phase ends with exit code 1. A node that the cluster does not show as
  Up and that says it has no failover cluster is left out the same way. When Kerberos failed, the line
  says what to check. A cluster that Active Directory does not know, or that is not the one you named,
  ends the link before any node is asked.
- **Step 1.3 says** that its two rules allow their ports from any address in the Domain and Private
  profiles.
- **Better for a run on its own.** With `-NonInteractive` in the console window the wizard never
  asks; an editor that starts its own console that way can still ask. Every log ends with the line
  "Exit code n: ...", and a second log in the same second gets `-2`.
- **Step 1.5 prints "Before this step: ..."** with the host settings it replaces: the source of an
  exact undo.
- **Phase 3 and 4.** A node that is up but does not answer on TCP 5985 is said so once and left out
  (exit code 1). A line comes every 25 VMs while a node is read. Phase 4 warns when the scan is a
  day old, and the report names the version that made the scan.
- **The question about the migration network** now says that a move is not encrypted unless SMB
  encryption is on.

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
| `tools/` | `Test-CodeRules.ps1` and `Test-SourceRules.py` check the code rule over the module, the tests and the page sources; `build_release.py` makes the release zip, and `build_release.py --parts` writes `HyperVNode/Parts.psd1` (run it after a part file is added or removed) |
| `source/` | the sources of the four pages: `guide/`, `report/`, `mockup/`, `dryrun/`, each with its build script |

Run the tests: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests"` (Pester 5 or later).
Check the rule: `pwsh -NoProfile -File ./tools/Test-CodeRules.ps1 ./HyperVNode ./Setup-HyperVNode.ps1 ./tools ./tests`
and `python3 tools/Test-SourceRules.py source tools`.
Build the pages: `python3 source/build_guide.py`, `python3 source/build_report.py`,
`python3 source/build_mockup.py`, `python3 source/build_dryrun.py`.
The dry run page is built from the console text of thirteen runs on the stand-in server, stored in
`source/dryrun/runs/`. `tests/Scenario.EndToEnd.Tests.ps1` and `tests/Scenario.EndToEndMoves.Tests.ps1`
compare them with what the code prints; with `HV_SCENARIO_OUT` set to that folder they write them again.
Make the release zip: `python3 tools/build_release.py`. It packs the launcher, the module, the example
settings file and the pages under one folder, and prints the SHA-256.

The tests run against stand-ins on PowerShell 7. The wizard itself is written for Windows
PowerShell 5.1 on Windows Server 2022 and 2025.
