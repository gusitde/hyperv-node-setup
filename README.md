# Hyper-V Node Setup Kit

**Turn a Dell server into a Hyper-V node, link it with an Azure Local cluster, scan and size both
sides, and move VMs between the cluster and the server in both directions, with every change shown
and asked first.**

The kit is a wizard for Windows PowerShell 5.1 (`Setup-HyperVNode.ps1`) that runs on the server
itself, a guide, and three pages that show what it does before you run it. The wizard sets the host
up with one test VM, writes constrained delegation into Active Directory, scans this server and the
cluster, and writes a sizing report: do the VMs of the cluster fit on this node, and how long would
the move take. Phase 5 then moves the VMs, one at a time, each one only after your yes. **To use it,
read [the guide](GUIDE.html) first**: `GUIDE.html` is in the zip and in this repository, and you open
it in a browser from the unzipped folder.

<p align="center">
  <img src="docs/img/first-page.svg" alt="The first page of the wizard in a console window, from a stored run: the banner with V 2.1.1, the SERVER lines of a Dell PowerEdge in a domain, and the numbered list with phases 1 to 4 done, phase 5 not run yet, the two entries for the test VM, Settings and Exit" width="100%">
  <br><sub>The first page, from a stored run on the stand-in server. All names are made up.</sub>
</p>

**At a glance** (`V 2.4.5`): six phases chosen by number on one first page, every change a step of
its own with its command, a sizing report on one page that needs no internet, four pages to read
before the first run, thirteen stored end-to-end runs, 65 numbered lab checks (L1 to L65) and more
than 5,900 automated tests that need no server.

**On this page:** [Why teams use it](#why-teams-use-it) | [What you get](#what-you-get) | [How it fits together](#how-it-fits-together) | [What it changes](#what-it-changes-and-what-it-never-does) | [See what you get](#see-what-you-get) | [Try it without a server](#try-it-without-a-server) | [On a server](#on-a-server) | [Phase 5](#phase-5-move-vms) | [What is in the box](#what-is-in-the-box) | [How it is checked](#how-it-is-checked) | [What is new](#what-is-new) | [Known limitations](#known-limitations-and-contributing) | [Licence](#licence)

> [!IMPORTANT]
> **This is a pre-release.** Version 2 has run on real servers in one lab only: one Dell server
> (with Windows Server 2022, then with 2025) and one two-node Azure Local cluster. "What is new" says which parts
> ran there; everything else is tested against stand-ins on PowerShell 7. Run it in a lab of your
> own first. The guide chapter "The lab run" lists, as numbered checks (L1 to L65), what only
> real machines can show and what to send back.

> [!WARNING]
> **What Microsoft supports.** The wizard says it on the page of phase 5, every time: "Microsoft
> does not support live migration between Windows Server and Azure Local, in either direction. Onto
> Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no
> supported way at all." So each run of phase 5 asks one yes before the first step that moves a
> running VM, and after a no every running VM of that run stays where it is. A VM that is off is
> moved as it is, without that question.

## Why teams use it

- **Every change is shown, explained, asked and read back.** Each change is a step of its own that
  says what it does, why, and the command behind it. It asks yes or no (the typed word yes before a
  disk is erased), and then reads the result back from the server: a step is done when the server
  shows it. A results table ends every phase.
- **Phases 1 and 2 show a dry run first.** Their lines say what is so already (OK), what will be
  changed (TODO) and what stops the phase (FAIL), and nothing is changed before you answer "Go
  through the steps now?". In a session where nobody can answer they show the dry run only.
- **The path is proven before a VM that matters moves.** "Prove the path" makes a small test VM in
  the cluster, with a cluster role as the VMs of the cluster have one, and moves it to this server
  with the same steps as any VM. Before that it says which rights this needs, in the domain, on the
  cluster and on this server, and reads your account against each of them: a right that is missing
  is named with its place and with how it is given. The proof is a rehearsal, not a condition: the
  flows that move VMs run without it, after one question.
- **A VM is never left without the cluster's care in silence.** When a run leaves a VM on a node
  without its cluster role, a WARN line and the end table say so. A VM that a failed or cut run left
  so is named at every start of phase 5, with the way to put it back. A record of the moves is kept
  next to the script.
- **The sizing report says whether the VMs fit, and how long the move takes.** It counts memory,
  disk and processors against comfortable limits that you can change in the page, and works out the
  move time from a measured rate, or says "assumed" when no transfer test was made.
- **It says what it could not read or prove.** A node that could not be asked is left out and
  named, an unread node never reads as "everything fits", a proof that did not try the cluster's
  care says so, and this server says that it cannot see which VMs were made in Azure.

## What you get

| Phase | What it does | What it changes |
| --- | --- | --- |
| 1 Set up this node | Port names, the volume for the VMs, firewall rules, the Hyper-V role, host settings, the virtual switch, the ISO, one test VM, the readiness list | This server only |
| 2 Link with the cluster | Constrained delegation between this host and every cluster node, both ways, one computer account per step, each read back; a record for an exact undo | Active Directory, and this host's Kerberos tickets; never a cluster node |
| 3 Scan both sides | Hardware, every VM with its size and state, storage health, the path between the two sides; a transfer test as a step of its own, only after a yes | Nothing (the transfer test writes two test files and deletes them) |
| 4 Create the report | The sizing report as one HTML page, made from the saved scan | Nothing |
| 5 Move VMs | First the path is proved with a test VM that the wizard makes in the cluster; then the VMs you mark move from the cluster to this server or back, one at a time, each checked, explained and asked (see [Phase 5](#phase-5-move-vms)) | The VMs you mark, on both sides, and the cluster role of each; after a yes, the Windows feature `RSAT-Clustering-PowerShell` on this server; never a VM that it knows as one of Azure Local itself |

The first page also has two entries for the test VM: "Check the test VM", which prints its readiness
list and only reads, and "Prepare the test VM for a move", which takes the ISO out of it and sets its
boot order.

## How it fits together

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart LR
    subgraph WIZ["The wizard, run on this server"]
        direction TB
        P1["Phase 1: set up this node"]:::change
        P2["Phase 2: link with the cluster"]:::change
        P3["Phase 3: scan both sides"]:::read
        P4["Phase 4: create the report"]:::read
        P5["Phase 5: move VMs"]:::move
    end
    subgraph HOST["This server, the new Hyper-V node"]
        direction TB
        HV["Hyper-V, the switch, the data volume and the test VM"]:::mine
        FILES["Files next to the script: answers, records, scan, report, logs"]:::mine
    end
    subgraph AD["Active Directory"]
        ACC["Computer accounts of this server and of each node"]:::mine
    end
    subgraph AZL["Azure Local cluster"]
        direction TB
        CL["The cluster and the roles of its VMs"]:::mine
        NODES["The nodes and their VMs"]:::mine
    end
    P1 -->|"sets it up, a yes for each step"| HV
    P2 -->|"writes constrained delegation, both ways"| ACC
    P2 -->|"asks with Kerberos, changes nothing"| CL
    P3 -->|"reads"| HV
    P3 -->|"reads, and a transfer test only after a yes"| NODES
    P3 -->|"saves the scan"| FILES
    P4 -->|"reads the scan, writes the report page"| FILES
    P5 -->|"moves the VMs you mark, to this server and back"| NODES
    P5 -->|"receives the VMs you mark, and the cluster commands after a yes"| HV
    P5 -->|"removes or makes a VM's cluster role, after your yes"| CL
    P5 -->|"keeps the record of the moves"| FILES
    classDef change fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef read fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef move fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef mine fill:#f1f5f9,stroke:#475569,color:#0f172a
    style WIZ fill:#ffffff,stroke:#94a3b8,color:#0f172a
    style HOST fill:#ffffff,stroke:#94a3b8,color:#0f172a
    style AD fill:#ffffff,stroke:#94a3b8,color:#0f172a
    style AZL fill:#eff6ff,stroke:#60a5fa,color:#0f172a
```

Colours in this diagram: green changes something, each change asked first; blue reads (the transfer
test of phase 3 writes two test files after a yes and deletes them); amber moves VMs; grey is what
the phases read or change. Phase 2 asks the cluster and each node itself, over a connection that
demands Kerberos, before it writes anything, and it never changes a cluster node; on this server it
only refreshes the Kerberos tickets. The moves of phase 5 use the delegation that phase 2 set, and
the cluster commands of phase 5 run on this server, never in a remote session.

## What it changes, and what it never does

**What it changes.** Every change on a server, in Active Directory or on the cluster is a step of its
own, asked first:

- **This server** (phase 1): the names of the ports, the data volume, two inbound firewall rules
  (TCP 6600 and TCP 445), the Hyper-V role with one restart of Windows, the host settings, the
  external virtual switch, a copy of the ISO, and the test VM. Step 1.5 prints the host settings it
  replaces before it changes them: the source of an exact undo. Phase 5 offers to install the
  Windows feature `RSAT-Clustering-PowerShell` here.
- **Active Directory** (phase 2): constrained delegation on the computer account of this host and
  of every node, for the file service (cifs) and the Microsoft Virtual System Migration Service, with
  "use any authentication protocol". Nothing is removed from an account. What was written is kept in
  `HyperV-Node.delegation-record.json`. On this host phase 2 only refreshes the Kerberos tickets.
- **The cluster** (phase 5): the VMs you mark, which move to this server or back, and the cluster
  role of each, after your yes for that VM.
- **Test files** (phase 3): the transfer test, only after a yes, writes a 1 GB test file to the data
  volume of this server and one to the temp folder of a node, and deletes both.
- **Its own files** next to the script: the saved answers, the records of phase 2 and phase 5, the
  scan, the report page, and a log of every run.

**What it never does:**

- On the cluster it changes only what a move itself does (a VM and its files arrive on a node, or
  leave it) and the cluster role of each VM you mark, after your yes for that VM. It never changes a
  setting of a cluster node, of a cluster volume, of a switch or of the cluster itself. Phase 1,
  phase 5 and "Prepare the test VM for a move" do not run on a server that is itself a cluster node.
- It never moves a VM that it knows as one of Azure Local itself (the Arc resource bridge, AKS, the
  load balancer).
- It never sets delegation to or from a domain controller or a protected account.
- It never changes a server, Active Directory or the cluster in a session that cannot ask: phases 1
  and 2 show their dry run only, phase 3 leaves out the transfer test, and phase 5 reads and reports.
- Phase 5 never deletes a file: a folder that a move leaves behind is named, and you remove it. It
  promises no recovery: no text of the wizard says that a VM can be turned back into what it was.
- It does not join the domain and does not install the operating system inside the test VM.

The wizard has no undo command. The guide chapter "Undo, per phase" says how to take each phase back
by hand: phase 5 first, then phase 2, then phase 1 from the last step to the first.

## See what you get

Four pages show the wizard before it touches a server. Each is one HTML file that opens in a
browser from the unzipped folder.

| Page | What it shows |
| --- | --- |
| [GUIDE.html](GUIDE.html) | The guide, step by step: what you need, each phase and its steps, phase 5 with its flows and what stops a move, runs without a person, the files, the exit codes, what to do when something goes wrong, the undo of each phase, and the lab run. Open it first |
| [DRY-RUN.html](DRY-RUN.html) | Every screen of every step, as the real code prints it on a stand-in server, built from thirteen stored runs |
| [WIZARD-MOCKUP.html](WIZARD-MOCKUP.html) | Every screen of the wizard, to look at before the first run. The screens of phase 5 are built from the stored runs; the screens of phases 1 to 4 are older hand-made screens with other example values |
| [REPORT-SAMPLE.html](REPORT-SAMPLE.html) | A sample of the sizing report, made with a made-up cluster: the verdict, the two sides side by side, the workloads to tick on and off, the move time, the network path and the checks |

On GitHub these links show the HTML source. To see the pages, download the zip from the
[releases page](https://github.com/gusitde/hyperv-node-setup/releases), or clone the repository, and
open the files in a browser.

## Try it without a server

You need PowerShell 7 (`pwsh`), Pester 5 or later and Python 3, reachable as the command `python3`
(some tests and the second rule checker call it), on any computer. No Windows server is needed: in the
tests every Windows command is a stand-in.

```shell
git clone https://github.com/gusitde/hyperv-node-setup.git
cd hyperv-node-setup

# 1. Run the tests against the stand-in server and cluster
pwsh -NoProfile -Command "Invoke-Pester -Path ./tests"

# 2. Check the code rule over the module, the launcher, the tools, the tests and the page sources
pwsh -NoProfile -File ./tools/Test-CodeRules.ps1 ./HyperVNode ./AzureLocalCluster ./Setup-HyperVNode.ps1 ./Setup-AzureLocalCluster.ps1 ./Update-HyperVNode.ps1 ./tools ./tests
python3 tools/Test-SourceRules.py source tools
```

The whole suite takes about twelve minutes on a laptop. To try one part, give `Invoke-Pester` a single
file, for example `./tests/Scenario.EndToEnd.Tests.ps1`. Each rule checker prints one line per break
and ends with exit code 1 when there is any. Then open
[DRY-RUN.html](DRY-RUN.html) in a browser: it shows every screen of every step, as the real code
prints it on the stand-in server.

## On a server

It runs on the server itself, as Administrator, in Windows PowerShell 5.1: it refuses to start in
PowerShell 7. What the server, the domain and the account need is in the guide chapter "What you need
before you start". On a server of another maker the wizard warns and works the same way; the iDRAC
steps of the guide then mean that maker's remote console. The cluster can also be another Windows
failover cluster, but everything here is described and tested for Azure Local.

For the work in its order, one step at a time, as it was run on real servers, read the
[deployment guide](DEPLOYMENT-GUIDE.md): what you do at each step, what the wizard does, and how you
know the step is done. Its chapter 1 (prepare the loaner, scan the workloads, move the first
workloads) is what the wizard does today; chapters 2 and 3 (the new cluster, more nodes, the
clean-up) are coming.

1. Download `HyperV-Node-Setup-2.4.5.zip` from the
   [releases page](https://github.com/gusitde/hyperv-node-setup/releases). Each release holds
   `HyperV-Node-Setup-<version>.zip`, with its SHA-256 in the release notes. A version that has not
   yet run on a real server is marked as a pre-release there.
2. Compare the SHA-256 before you unzip. If it is not the same, do not use the file.

   ```powershell
   Get-FileHash .\HyperV-Node-Setup-2.4.5.zip -Algorithm SHA256
   ```

3. If Windows shows **Unblock** in the properties of the zip, check it before you unzip. Unzip it and
   copy the whole folder to `C:\Program Files\HyperV-Node-Setup`: the script needs the folder
   `HyperVNode` next to it. Under C:\ every user of the server may add files to a new folder; under
   Program Files only administrators may.
4. Open Windows PowerShell as Administrator and start the wizard:

   ```powershell
   cd "C:\Program Files\HyperV-Node-Setup"
   Set-ExecutionPolicy -Scope Process Bypass -Force
   .\Setup-HyperVNode.ps1
   ```

The wizard does not start when a file of `HyperVNode` is missing or a script was added to it. When
its folder is on a file share or on a drive that is not fixed, or when accounts other than the
administrators group, the system and the account that runs the wizard can change it, the wizard
warns, and phase 1, phase 2, phase 5 and "Prepare the test VM for a move" do not start from that
folder.

### Update from an earlier release

You already use the wizard on a server, and a newer release is out. **Do not copy the new folder over
the old one by hand, and do not start again in an empty folder.** The wizard saved your answers, the
notes of the phases, the scan, the reports and the records next to the script. The update keeps
them, so the phases you have done stay done. It changes nothing on the server but the folder of the
wizard.

For the update from 2.4.4 to 2.4.5 there is a page of its own, with what the screen shows at each
step, how to go back, and what to do when it stops: [UPDATE.md](UPDATE.md).

**First, on the server**

1. Download `HyperV-Node-Setup-<new version>.zip` from the
   [releases page](https://github.com/gusitde/hyperv-node-setup/releases).
2. Compare its SHA-256 with the one in the release notes. If it is not the same, do not use the file.

   ```powershell
   Get-FileHash .\HyperV-Node-Setup-<new version>.zip -Algorithm SHA256
   ```

3. Read the version you run now: the wizard shows it in its first lines (`V` and a number). Its
   first page shows whether it has the entry **U) Update**.

**Way 1, from the wizard: you run 2.4.3 or newer (the first page has the entry U)**

1. Start the wizard as you always do, and type **U** on the first page.
2. A file window opens: choose the zip you downloaded. On a server without a desktop the path is
   typed.
3. The wizard shows the version that the zip holds and its SHA-256. Compare the SHA-256 with the
   release page, then answer **y** to "Put version <new> into this folder?".
4. The wizard ends with exit code 11: the window still runs the old version. Start it again, and it
   runs the new one.

**Way 2, from the new zip: you run any version 2 (also one older than 2.4.3)**

1. Close the wizard when it is open.
2. Unzip the new zip to a new, empty folder. Not into the folder you use.
3. Open Windows PowerShell as Administrator in that new folder and run the update script with the
   folder you use:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass -Force
   .\Update-HyperVNode.ps1 -Folder 'C:\Program Files\HyperV-Node-Setup'
   ```

4. Answer **y** to its one question. It ends with exit code 0.
5. Start the wizard from the folder you use, as before.

**What both ways do, and how you know that it worked**

Both copy the folder you use, as it is, to a folder next to it
(`<folder>.before-<new version>-<date>-<time>`), replace only the files of the wizard, compare each
of them by SHA-256, and read every other file before and after to show that it was not changed. The
last lines say so. For example, on a server where the wizard had saved 97 files:

```
  OK    C:\Program Files\HyperV-Node-Setup holds version 2.4.5 now: 207 file(s) of the wizard, each the same as in this folder (SHA-256).
  OK    97 other file(s) are as they were (SHA-256 before and after): HyperV-Node.answers.json, HyperV-Node.migration.html, HyperV-Node.moves.json, ..., and 84 log and support file(s).
```

Then start the wizard: its first lines show the new version, and the first page shows the same
phases as done as before the update. Remove the copy next to the folder once the new version has
run.

**When it stops**

- A no changes nothing: the wizard goes back to its first page (way 1), the update script ends with
  exit code 2 (way 2).
- It refuses, and changes nothing, when the folder holds no wizard, when it holds a newer version
  than the zip, and (way 2) when the update is started from a folder that the wizard itself used:
  start it from a folder unzipped fresh from the zip.
- When a step of the update fails, its FAIL line gives the reason. When the folder was changed by
  then, the next line gives the two commands that put it back as it was; when it was not, that line
  says "The folder was not changed."

**Way 3: keep the old folder as it is and go on in a new one**

Unzip the new version to a new folder under `C:\Program Files` (for example
`C:\Program Files\HyperV-Node-Setup-<new version>`), start the wizard there, type **I** on the first
page and choose the folder of the earlier install in the folder window. After your yes the wizard
copies what was saved there (answers, notes of the phases, scan, reports, records, logs) into the
new folder, compares each file by SHA-256, and ends with exit code 11; start it again. The folder of
the earlier install is not changed.

Every detail is in the guide, in the chapter on copying the folder to the server.

### The first page

```
-- First page ----------------------------------------------------------------
  INFO  Settings from: questions

  What would you like to do?

     0) Storage - make a RAID drive for the VMs (before phase 1, only where it is needed)
     1) Phase 1 - Set up this node         not run yet
     2) Phase 2 - Link with the cluster    not run yet
     3) Phase 3 - Scan both sides          not run yet
     4) Phase 4 - Create the report        not run yet
     5) Phase 5 - Move VMs                 not run yet
     6) Phase 6 - Migration report         not run yet
     7) Check the test VM: is it ready to move?
     8) Prepare the test VM for a move (the ISO leaves it)
     9) Settings: show them, or have the questions asked again
    10) Exit

    choice # [1]:
```

Type the number and press Enter. Enter alone takes the first of the phases 1 to 4 that is not done
yet (phase 4 when all four are done), and never phase 5: you type its number. A phase can be chosen again at any time: it reads the
server first and does only what is still to do. The settings come from the questions of phase 1, or
from a file named with `-ConfigFile` (start from `HyperV-Node.example.json`); all settings, with
their limits, are in the guide chapter on the settings file.

Run phase 1 from the iDRAC virtual console or at the server: making the virtual switch moves the
server's own network for some seconds, and that step is refused over RDP or PowerShell remoting.

### The restart of phase 1

Phase 1 needs one restart of Windows for the Hyper-V role: the phase ends with exit code 10. With
the setting `RestartIfNeeded` the wizard restarts Windows by itself 15 seconds after the results
table. After the restart, start the wizard again and choose phase 1 again: the steps that are done
show as DONE, and it goes on with step 1.5.

### Runs without a person

For a scheduled task there are two switches: `-Phase 3` or `-Phase 4` run one phase without the
first page (unattended they only read: the transfer test is left out), and `-CheckReady` prints the
readiness list. Start PowerShell with `-NonInteractive` for such a run: the wizard then never asks.

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "C:\Program Files\HyperV-Node-Setup\Setup-HyperVNode.ps1" -Phase 3
```

Phases 1 and 2 show their dry run only when nobody can answer. `-Phase 5` in a session that cannot
ask reads, reports what was left half done and moves nothing. On a server without the cluster
commands it ends with exit code 0 before it reads what was left half done: choose phase 5 once at
the console first, and it offers to install them. Every run writes
`HyperV-Node_<time>.log` next to the script (or in the TEMP folder when that cannot be written), and
its last line names the exit code: 0 done, 1 cannot go on or not complete, 2 stopped by you, 3 a step
failed, 10 Windows must restart.

## Phase 5: move VMs

Phase 5 is chosen by its number on the first page; Enter alone never takes it. It has no dry run:
its page shows what it found, and every flow asks before each step that changes something. Read the
warning at the top of this page and the guide chapter on phase 5 before you choose it.

<p align="center">
  <img src="docs/img/step.svg" alt="Step I.2 of phase 5, Out of the cluster's care, in a console window, from a stored run: what it does, why, its Remove-ClusterGroup command, the question answered y, and the check that the VM has no cluster role any more and still runs on its node" width="100%">
  <br><sub>One step of phase 5, from a stored run on the stand-in server. ASK and TYPED mark the question and the answer that was typed; on a real console the answer follows the prompt.</sub>
</p>

| Choice on its page | What it does |
| --- | --- |
| Prove the path | The wizard reads the rights of your account, makes a test VM in the cluster and moves it to this server. The rehearsal: once for each cluster, before the first VM that matters |
| Move VMs from the cluster to this server | You mark the VMs in a list; they are never typed. Each one is checked, explained (what, why, the command) and asked on its own, and they move one at a time. Taking a VM out of the cluster's care (`Remove-ClusterGroup`) is a step of its own, with its exact command and a yes or no for each VM |
| Move VMs from this server to the cluster | The same way back. Putting the VM under the cluster's care (`Add-ClusterVirtualMachineRole`) is asked for each VM |
| Finish what was left | Offered when a run left a VM on a node without the cluster's care: it puts the VM back under the cluster's care, after your yes |

- **Hyper-V is asked before every move** (`Compare-VM`), and the move runs on its answer
  (`Move-VM -CompatibilityReport`), with the disks.
- **VMs made in Azure.** On a cluster that runs Azure Local's cloud layer, this server cannot see
  which VMs were made in Azure. Each VM that moves to this server is confirmed with the typed word
  yes, with Microsoft's words about the risk. VMs that the wizard knows as Azure Local's own (by
  their name, or by their files on Azure Local's own volume) are never moved. Their real names have
  not been seen on a real cluster yet: check each VM before you mark it.
- **The cluster commands.** They come with the Windows feature `RSAT-Clustering-PowerShell`, which
  phase 5 offers to install first (no cluster service, no restart, this server does not become a
  node). They run on this server, never in a remote session.
- **What the cluster loses.** A VM taken out of the cluster's care is not restarted when its node
  fails, and stops when its node restarts for updates. The wizard gives the role its old name when
  it makes it again, but not its priority, preferred owners, anti-affinity classes, failover
  threshold and period, or failback setting: the cluster's administrator sets those again.
- **Nothing is left in silence.** What a failed or cut run left half done is shown at the next
  start, and a VM that it left on a node without the cluster's care is offered as "Finish what was
  left". Two cases are not offered again: after your own no at step O.3 you make the role by hand,
  and while this server's Windows is older than the cluster's and the cluster's care was not proven,
  the line names the command to run on the node.
- **The record.** `HyperV-Node.moves.json` (and its `.bak`) belongs with the script: carry both into
  the folder of a new version. A record that another computer wrote is copied to
  `HyperV-Node.moves.<computer>.json` before this server writes its own.
- **Not seen on real machines yet.** The guide chapter "The lab run" lists what only a real server,
  domain and cluster can show.

<p align="center">
  <img src="docs/img/moves.svg" alt="The end of a run of phase 5 that moved two VMs from the cluster to this server, from a stored run: the Verify step of the last VM, its results table, and the table THE VMS OF THIS RUN with both VMs moved and now on this server" width="100%">
  <br><sub>The end of a run that moved two VMs, from a stored run on the stand-in server. The times are 00:00 because nothing really moves there.</sub>
</p>

## Chapter 2: build the new Azure Local cluster

> **Where it is.** Chapter 2 is on the `chapter-2` branch and is in no release yet: the newest
> release, 2.4.5, holds chapter 1 alone. This section is brought up to date with every change to that
> branch. Last change: 17 December 2026.

Chapter 1 gets a loaner server ready and moves the first VMs to it. Chapter 2 does the rest of a move
from an old cluster to a new Azure Local system: it frees one node of the old cluster, builds the new
cluster on that server, and brings the other servers over, one in one run. It is on the same first
page, under the numbers 20 to 30, and a step is shown, explained and asked first, as in chapter 1.
The wizard does the work itself, from the loaner: on a server that becomes a node through a remote
session, and through that server's iDRAC. Nothing is typed by hand beside it.

```
  Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over
    20) Requirements and rights: is everything there before the work starts?
    21) Give the person who does the work the rights for it (for an administrator)
    22) The parameters of the new cluster: names, addresses, the unit, where it lives in Azure
    23) Plan and fit: do the workloads fit at every stage? (it only reads)
    24) Pause one node of the old cluster and move its workloads to the other nodes
    25) Hand the paused node to the new cluster (it stays paused in the old one)
    26) Prepare a server for the new cluster (it reads: hardware, readiness, the way to Azure, cables)
    27) Install a server through its iDRAC and register it with Azure Arc
    28) Form the new cluster from one server
    29) Add a new server to an existing cluster (it reads the cluster first)
    30) Take down the old cluster and remove everything it left
```

A step is **real** (it does its work) or a **dry run** (it shows what it will do and asks its
question, and changes nothing). The first page marks an entry that still has dry steps with `~`. In
this build 35 of the 68 steps are real:

| Entry | What it does | In this build |
| --- | --- | --- |
| 20 Requirements and rights | Installs the PowerShell tools of Microsoft on the loaner after a yes, signs in to Azure for this window, lets you choose the subscription, the resource group and the place in Active Directory from lists, and reads whether the subscription and the person who does the work are ready | 5 of 8 steps real |
| 21 Give the rights | For the administrator: gives the person who does the work exactly the rights of a deployment, in Azure and in Active Directory, each explained, asked, read back and recorded | 6 of 8 real |
| 22 The parameters | Asks the names and addresses of the new cluster, writes them into one parameters file, and reads whether the names and addresses are free | 3 of 4 real |
| 23 Plan and fit | Reads whether the workloads fit at every stage of the move | dry run |
| 24 Pause one node | Reads the old cluster, records what is on the node, pauses the node with drain after its name was typed, takes it out of the VM placement of Azure Local, verifies, and resumes it when the entry is chosen again | all 6 real |
| 25 Hand the paused node over | Names the paused node as a server of the plan. The node stays a paused member of the old cluster | dry run |
| 26 Prepare a server | Reads the server, lets Microsoft's own checker judge its hardware and its way to Azure, and reads its cables by LLDP | all 5 real; it erases nothing |
| 27 Install a server | Signs in to the iDRAC of the server, reads its settings and its boot mirror, shuts its old system down, builds its install image, installs it on the boot mirror and watches the install; then, in the new system, sets the first settings, clears the data drives, verifies, and registers the server with Azure Arc | all 9 real |
| 28 Form the new cluster | Forms the new Azure Local system from one server | dry run |
| 29 Add a new server to an existing cluster | Reads the cluster that gets the server (its nodes, its version, where it lives in Azure, its networks, its storage, its witness) and judges whether it can take one more | 1 of 6 real |
| 30 Take down the old cluster | Removes the old cluster as a whole, and everything it left, when it carries nothing any more | dry run |

**The rules that chapter 2 keeps.** Each comes from Microsoft's documentation of Azure Local or from
a server in the field, and each is a line that the wizard reads before it acts:

- **No node is taken out of an Azure Local system.** Microsoft removes no node for good. The node
  that entry 24 pauses stays a member of the old cluster, paused, for the rest of the project; its
  server is what the new cluster is built on. The old cluster goes as a whole, in entry 30.
- **A cluster whose storage is cabled server to server takes no further node.** A switchless system
  of two or more nodes is deployed again to grow, so entry 29 reads such a cluster as MISSING and
  adds nothing. One node becomes two with or without a switch; from two on, only through switches.
- **One server in one run**, from the install image of the version that the cluster runs.
- **A node is paused only when the others can carry everything.** Every running VM must fit whole on
  another node with memory to spare, every VM must be a role of the cluster, and the others must hold
  the cluster alone. One line that is MISSING stops the entry before its question.
- **The system goes on the boot mirror and nowhere else.** The boot card (BOSS, of any kind) must
  hold two healthy drives in a mirror (RAID 1) that is whole: only the iDRAC tells that from one
  drive alone. The answer file names that one disk, and a script in the installer proves it by its
  model before anything is written: another disk is refused, and nothing is changed. No data drive is
  touched by the install.
- **The boot mirror is cleaned before Windows Setup starts.** Windows Setup asks a question that no
  script can answer when its disk still holds a system, and no answer file takes it away.
- **The data drives are cleared after the install, in the new system**, as Microsoft's page orders
  it, and only in a system that was just installed. For a server that was the paused node of an old
  cluster, that cluster is read first: nothing is cleared unless its volumes are online elsewhere.
- **A server that carries workloads is never prepared and never shut down**: a server with VMs, and
  a node of a running cluster that this wizard has not paused, fail the step. A system is asked to
  shut down and is never forced, whether it could be read or not. One case alone ends in a hard
  switch-off: within the last day the wizard's own install on that server got as far as Windows
  Setup reading the system image, so its old system is gone and what runs there is the installer.
- **A word that names the target.** A step that pauses a node, shuts a server down or installs it is
  answered with the name of the node or the service tag of the server, typed.

**What changed, newest first**

- **17 December 2026: the registration with Azure Arc (step 27.9).** Microsoft's own command runs
  on the new system with the sign-in of the wizard's window; the step waits until the server says
  that it succeeded, and reads in Azure that the machine is connected. That command does not fail
  aloud, so its end is never taken for a success.
- **17 December 2026: the steps in the new system (27.6, 27.7, 27.8).** The first settings as
  Microsoft's page orders them (Windows Update locked, remote management encrypted only, the time
  sources), the clearing of the data drives after the typed service tag, and a verification in six
  lines. The clearing moved here from entry 26: Microsoft clears the drives after the install and
  before the registration. For a paused node the old cluster is read first, and nothing is cleared
  unless its volumes are online on its other nodes. Chosen again after an install, the entry leaves
  the install steps out and goes on in the new system. After the clearing the disk of the system is
  read again and must be as it was before. A system that started from another disk than the boot
  mirror loses its note "installed", so choosing the entry again installs the server again.
- **17 December 2026: the install through the iDRAC (steps 27.3, 27.4, 27.5).** The old system is
  asked to shut down. The install image of the server is built on the loaner: Microsoft's image, an
  answer file that names the boot mirror, a script in its installer that proves and cleans that disk
  before Windows Setup, and a first-start script. It is offered to the iDRAC as a virtual drive, over
  one port that is opened for the iDRAC and the new address alone. The server starts once from it
  and is watched from outside, with a picture of its screen every minute, until the new system calls
  under its planned name. When the entry ends, the image, which holds a password, is deleted and the
  port is closed. The password of the local administrator must be as Azure Local wants it: 14
  characters or more.
- **17 December 2026: entry 26 in the order of the work**, with the readiness check before the way
  to Azure and the data drives last. A node of a running cluster is prepared only when this wizard
  paused it and its cluster says so.
- **17 December 2026: entry 24 is real, and entry 25 says what Azure Local allows.** The pause with
  drain, the VM placement, the verification and the resume are done by the wizard. Entry 25 no longer
  takes the node out of its cluster: it stays paused there.
- **17 December 2026: entry 29 adds a new server to an existing cluster**, its second, its third and
  so on, and reads that cluster first.
- **16 December 2026: the server before the install.** The way to Azure through the firewall
  (Microsoft's checker and the addresses of the region), the cables read by LLDP, the mirror of the
  boot card and the firmware of every part read through the iDRAC.
- **16 December 2026: the start of chapter 2.** The first page in two chapters with marks, the kit
  that carries chapter 2, and entries 20 to 22: the tools, who and where, the Azure subscription, the
  rights in Azure and in Active Directory, and the parameters file.

## What is in the box

The zip `HyperV-Node-Setup-<version>.zip` holds one folder, `HyperV-Node-Setup`, with exactly what
the server needs:

| In the zip | What it is |
| --- | --- |
| `Setup-HyperVNode.ps1` | The wizard: start this one |
| `HyperVNode/` | Its code, as a PowerShell module of small files, and `HyperVNode/Parts.psd1`, the list of those files |
| `AzureLocalCluster/` | Chapter 2 (the new cluster): its code and the steps of its entries 20 to 30, and `AzureLocalCluster/Parts.psd1`, the list of its part files. It stays next to `HyperVNode/`: the first page starts its entries from there |
| `Setup-AzureLocalCluster.ps1` | Chapter 2 alone, without the first page. A step of chapter 2 is real or a dry run: a dry step shows what it will do and asks its question, and changes nothing. Which steps are real is in "Chapter 2" above |
| `Update-HyperVNode.ps1` | Puts this version into the folder of the wizard you already use, and keeps what the wizard saved there (way 2 above) |
| `HyperV-Node.example.json` | The settings as a file, for a run without the questions |
| `REPORT-TEMPLATE.html` | The page of the sizing report: the wizard fills it; keep it next to the script |
| `GUIDE.html` | The guide, step by step: open it in a browser first |
| `WIZARD-MOCKUP.html` | Every screen of the wizard, to look at before the first run |
| `DRY-RUN.html` | Every screen of every step, as the real code prints it on a stand-in server |
| `DEPLOYMENT-GUIDE.md` | Chapter 1 one step at a time, as the wizard works in this version: read it where it differs from the pages above |
| `REPORT-SAMPLE.html` | A sample of the sizing report, made with a made-up cluster |
| `LICENSE` | The licence (MIT) |

The repository holds the same files and what makes and checks them. The tests, the tools, the
sources of the pages and this README are not in the zip.

| In the repository | What it is |
| --- | --- |
| `HyperVNode/` | The module: `Start` (first page, phases), `Flow` (the step engine), `Phases`, `Setup`, `Storage`, `Network`, `HostRole`, `VM`, `Cluster`, `Move`, `Scan`, `Report`, `Readiness`, `Settings`, `Wizard`, `UI`, `Core` |
| `AzureLocalCluster/` | The module of chapter 2: `Start` (its own page), `Flow` (how a step is shown and asked), `Steps` (one data file per entry, `Entry20.psd1` to `Entry30.psd1`), and one folder for each subject of the real steps (`Tools`, `Who`, `Subscription`, `Give`, `Parameters`, `Server`, `Firewall`, `Cables`, `Idrac`, `Install`, `Drain`, `Cluster` and others). How a line is written, a question asked and a step logged is the code of `HyperVNode/`, loaded from there and not copied |
| `tests/` | Pester tests by subject, with every Windows cmdlet stubbed and a stand-in server, so they run wherever PowerShell 7 runs |
| `tools/` | `Test-CodeRules.ps1` and `Test-SourceRules.py` check the code rule; `Test-MockupRuns.py` checks that every console line of the phase 5 screens of the mock-up is a line of a stored run; `build_readme_pictures.py` builds the pictures of this page from the stored runs; `build_release.py` makes the release zip, and `build_release.py --parts` writes `HyperVNode/Parts.psd1` and `AzureLocalCluster/Parts.psd1` (run it after a part file is added or removed) |
| `source/` | The sources of the four pages, `guide/`, `report/`, `mockup/` and `dryrun/` (with the stored runs in `dryrun/runs/`), and their build scripts `source/build_*.py`; `readme/pictures.json` names the lines of each picture of this page |
| `docs/img/` | The console pictures of this page, built from the stored runs |
| `.github/ISSUE_TEMPLATE/` | The issue forms: a lab result, a correction, a gap |
| `kit.json`, `CONTRIBUTING.md`, `LICENSE` | The kit manifest, the page for contributors, the licence |

Build the pages: `python3 source/build_guide.py`, `python3 source/build_report.py`,
`python3 source/build_mockup.py`, `python3 source/build_dryrun.py`. Make the release zip:
`python3 tools/build_release.py`; it prints the SHA-256. Ignored by git: the files that the wizard
writes next to the script when it is run from this folder, and the release zip, which is published
with the release.

## How it is checked

- **Tests against stand-ins.** The tests are Pester 5 tests on PowerShell 7. Every Windows command
  is replaced by a stand-in that answers as the documentation says, with a stand-in server and
  cluster. That finds faults in the wizard; it cannot show what Windows, Hyper-V, the cluster and
  the network really do. The guide chapter "The lab run" holds the checks for that.
- **Stored runs, compared with the code.** Thirteen end-to-end runs on the stand-in are stored in
  `source/dryrun/runs/`. `tests/Scenario.EndToEnd.Tests.ps1` and
  `tests/Scenario.EndToEndMoves.Tests.ps1` compare them with what the code prints; with
  `HV_SCENARIO_OUT` set to that folder, these two files write them again (the command is in
  [CONTRIBUTING.md](CONTRIBUTING.md)). The dry-run page, the phase 5 screens
  of the mock-up and the pictures on this page are built from them.
- **One code rule.** Files under 300 lines, functions under 30 lines, nesting at most 3 levels,
  lines at most 160 characters, checked by the two rule checkers over the module, the tests, the
  tools and the page sources. The wizard itself is written for Windows PowerShell 5.1 on Windows
  Server 2022 and 2025.
- **What each release was checked with** is listed in its release notes, with the known points that
  remain.
- **A zip that can be made again.** The zip of a release is made from its tag with
  `python3 tools/build_release.py`. The same files give the same zip on the same Python, byte for
  byte, so the SHA-256 in the release notes can be made again from the repository at the tag.

## What is new

**2.4.5: the window to mark VMs shows every VM, only a critical finding blocks one, and the marked VMs are added up against the server**

Found at a site: the window listed only the VMs that had no finding at all, so most VMs of the cluster
were missing from it. How a VM is moved is the same as in 2.4.4. To put this version into the folder
you use, see "Update from an earlier release" above: type U on the first page and choose the new zip.

- **Every VM is in the list.** The window, and the console list where the server has no desktop,
  holds every VM of the cluster. A VM that cannot be marked is still there, faded, with its reason,
  and its box takes no tick.
- **Only a critical finding keeps a VM from being marked:** an entry that an earlier run left open,
  a VM of Azure Local itself, a configuration version this server does not run, a pass-through disk,
  an assigned device or a GPU partition, a shared virtual disk, a twin or a name or a fixed MAC
  address that is here already, and a VM that does not fit on this server even alone. Everything
  else is a warning: the VM can be marked, the list says the warning, and the check of the VM judges
  it again before anything is changed for it.
- **The marked VMs are added up.** Under the list one line shows what the marked VMs take of this
  server: their disks, the memory of the ones that run, and their virtual processors. A mark that
  would overfill the server is not taken, and the line says why, with the figures.
- **The processors do not stop a move by copy.** Between Windows Server and Azure Local a VM is shut
  down, copied and started again, so the processors of the two sides are no longer judged for it.
  Until now a running VM with processor compatibility off was kept out of the list on such a pair.
- **Run on real machines before this release:** what the final build ran is in the release notes.

**2.4.4: the proof of the path starts in the cluster, the rights of your account are named, and no domain administrator is needed**

Phase 5 changes in three ways. How a VM is moved is the same as in 2.4.3. To put this version into
the folder you use, see "Update from an earlier release" above: type U on the first page and choose
the new zip.

- **"Prove the path" starts in the cluster.** The wizard makes a small test VM on a node of the
  cluster, on a workload volume that you choose, gives it a cluster role and moves it to this server
  with the steps of any VM. That proves what a move needs: the cluster lets a VM go, and this server
  takes it. The test VM of phase 1 is no longer used for the proof.
- **The rights of your account, said and then read.** The wizard says what a move needs, place by
  place: two rights in the domain, four on the cluster, one on this server. Then it reads the
  signed-in account against each of them: at "Prove the path" and at the start of each of the two
  flows that move VMs. A right that it does not find is named with its place, with what was found
  and with how it is given, and the log of the run holds the groups of the account. No right needs
  a domain administrator.
- **A check ends no move by itself.** A right that the scan did not find is a warning and one
  question: a no changes nothing, a yes goes on. The scan reads every node, so one node that does
  not answer no longer stops the moves from the others. The row "Full control of the cluster" says
  to join the Administrators group of the nodes when the cluster's access list gives full control
  to that group.
- **The proof names the account that made it.** The row "The file path between the two sides" is a
  PASS only for that account; for another account it says who made the proof.
- **The guide counts the entries of the first page as the page does**, and a test compares the two.
- **Run on real machines before this release:** the proof of the path ran from a two-node Azure
  Local cluster to a server with Windows Server 2025, as a domain administrator and as an account
  that is no domain administrator. That account was a plain domain user in the Administrators group
  of the server and of each node: every right was a PASS, the test VM was made in the cluster and
  moved to the server, 5 steps done and 0 failed. It needed no right in the domain and no entry of
  its own in the cluster's access list. With the account in the Administrators group of one node
  only, the wizard named the other node for every right that it did not find, and made nothing.
  With no right on the cluster at all, phase 5 stopped at its gate with the list of the seven
  rights. Those runs used earlier builds of this release; what the final build ran is in the
  release notes.

**2.4.3: VMs can be moved without the proof of the path, and a newer version goes into the folder you use**

Until now the trip of the test VM ("Prove the path") was a condition: without it, the flows that
move VMs stopped. A site that cannot make that trip could not move any VM. The proof is now a
rehearsal, not a condition. And a newer version of the wizard can be put into the folder you
already use, so the phases you have done stay done. How a VM is moved is the same as in 2.4.2.

- **Update without losing your progress.** The zip holds `Update-HyperVNode.ps1`: unzip the new
  version to a new folder and run it there with the folder you use
  (`.\Update-HyperVNode.ps1 -Folder 'C:\Program Files\HyperV-Node-Setup'`). It copies that folder
  aside, replaces only the files of the wizard, compares each by SHA-256, and reads every other file
  before and after to show that it was not changed: your answers, the notes of the phases, the scan,
  the reports and the records stay. From this version on, the first page has the entry **U) Update**:
  choose the zip in a file window, compare the SHA-256 it shows, say yes, and start the wizard again.
- **Or import into a new folder.** The first page also has **I) Import**: start the new version in
  a new folder, choose the folder of the earlier install in a folder window, and the wizard copies
  what was saved there into the new folder. The old folder is not changed. Nothing is taken from a
  folder that others than administrators can change, and saved files of two installs are never mixed.
  A settings file of your own (`HyperV-Node.json`) is not taken, and the wizard says so: copy it
  yourself.

- **A move without the proof.** Without a proof for this cluster, "Move VMs from the cluster to this
  server" and "Move VMs from this server to the cluster" say so in a WARN line and ask once: "Move
  VMs although the path is not proven?". The flow from the cluster asks the same after a proof that
  found the cluster's care failing.
  After a yes the flow goes on as always: each VM is checked, shown and asked on its own, and the
  first VM you move is the test of the path. Begin with one VM that matters least. A no changes
  nothing (exit code 2).
- **The way of the run is read from the editions.** Between Windows Server and Azure Local a run
  without a proof moves by copy, as a proven run does: the shut-down question and the question
  whether the old disk files stay at the source are asked.
- **Hyper-V's answer under the cluster's care is checked again.** In a run without the proof,
  between two servers of one edition, what Hyper-V says about a VM that still has its cluster role
  no longer stops that VM at step I.1: the plan shows it as a line, and step I.3 asks Hyper-V again
  once the role is gone.
- **A proof belongs to one cluster.** A proof made for another cluster gives nothing to this one.
- **Run on real servers before this release:** with no proof in the record, four VMs were moved
  from a two-node Azure Local cluster to a server with Windows Server 2025, one per run, each with
  5 steps done and 0 failed. Two of them were running: each was shut down, copied, compared,
  registered with the same identity and started again at the server, and answered on its address
  afterwards. Three runs kept the old disk files at the source. Those four moves ran on the first
  build of this release; a later build was started on that server again and went as far as the
  list of the VMs, where it was cancelled, and what moves a VM did not change after it. The lines
  about two servers of one edition are covered by tests only.
- **The update and the import ran on that server too.** Its folder held version 2.4.2 with all six
  phases done. `Update-HyperVNode.ps1` put 2.4.3 into it: 201 files of the wizard replaced and
  compared, 62 other files with the same SHA-256 before and after, and the first page showed the
  same six phases as done. Entry U then put a later build into the folder from its zip, chosen in
  the file window. Entry I, started in a freshly unzipped folder, took the 62 saved files of the old
  folder, chosen in the folder window, and the first page of the new folder showed its phases. That
  run found two faults of the update, both fixed in this release: its question did not name the
  folder, and the log that the running wizard holds open stopped the update before any change.
- **The final build ran there last.** A review of this release found two more points, fixed before
  it went out: the import took a settings file of your own named `HyperV-Node.json`, and entry U
  started the update with the program of the window, which is wrong in a window that is not a
  console PowerShell. The final build then put itself into the folder by its own entry U (202 files
  of the wizard replaced and compared, 77 other files with the same SHA-256 before and after), and
  its entry I, from a freshly unzipped folder, took 76 saved files from a copy of the old folder,
  left `HyperV-Node.json` there and said so. The start from a window that is not a console
  PowerShell is covered by tests only.

**2.4.2: a second move after a failed one, a card that comes back, and clearer lines in phase 5**

Release 2.4.1 was run at the console of a server with Windows Server 2025 again, moving VMs to a
two-node Azure Local cluster and back. This release fixes what that run found. How a VM is moved is
the same as in 2.4.1.

- **Fixed: a second move of a VM in the same run.** After a move that failed, or after the wizard
  discarded a planned VM, a second move of that VM in the same run failed with "Deleting '<VM>'
  failed". The wizard now discards a planned VM through Hyper-V's own module, so the run that
  discarded it can move that VM again; it no longer needs a new PowerShell window.
- **A card comes back to its switch.** A VM whose card was left not connected when it left this
  server is asked, on its way back, whether that card goes back on the switch it was on before;
  that is the default.
- **What a phase needs is read before it starts**, each module, feature and program, with the step
  that installs what is missing. One OK line says what is present; the detail log names each one.
- **The repairs of a broken copy come in the order they can be done.** When the copy of a VM whose
  cluster role was taken off breaks, the role comes back first (step R.1); right after it, the same
  pass offers to start the VM and then to remove the files of the broken copy. The removal question
  has its What, Why and Command lines like every other question.
- **Clearer lines in phase 5:** times carry their zone; step times leave out the time spent waiting
  for an answer, and say so; the first page says that a phase's time is when it ended; a step you
  declined counts as "stopped by an answer"; each VM's line says what happened to it in plain words
  (off for, copied and registered in, moved in) and names its card; the lines name both computers;
  the empty folder a moved VM leaves behind is not removed, and a line says how to remove it by hand
  with a command that refuses a folder that still holds anything.
- **Run on real servers before this release:** the second move after a discarded planned VM, the
  card that comes back to its switch, the read of what a phase needs, a broken copy repaired after
  its role came back, and the support zip were run at the console of the lab server. The order of
  the repairs of a broken copy and the clearer lines of the last bullet, except the zones of the
  times, are covered by the automated tests only; their run at the console follows.

**2.4.1: what a run at the console of 2.4.0 found, and a log for support**

Release 2.4.0 was run from start to end at the console of a server with Windows Server 2025, moving
VMs to a two-node Azure Local cluster and back with an account that is no domain administrator.
The moves worked. This release fixes the places where the wizard said too little or something that
was not so, and adds a log that support can read afterwards. How a VM is moved is the same as in
2.4.0, except for the two fixes of the move by copy below.

- **A log for support.** Each run writes a detail log next to its log (every line, question,
  answer, step and error, with its time) and the Windows events of the run in a file of their own.
  Entry **L** on the first page collects them in one zip; its first file, `CONTENTS.txt`, lists
  what it holds. No password or key is written to any of them. A look-up that expects "not there"
  no longer leaves an error line in the log.
- **A move by copy of a VM whose card is on a private or internal switch** asks what becomes of
  that card at the destination. The default leaves it not connected; such a card is never placed
  on another switch without your answer. Before, the card went to the switch of the destination.
- **Fixed in the move by copy:** a card that is to stay not connected is disconnected before the
  import (before, Hyper-V refused the copy with message 33012); and a copy that Hyper-V read and
  did not import no longer leaves a planned VM at the destination. One that an earlier run left is
  named before the shut-down and discarded after your yes.
- **A copy that is broken off** (Ctrl+C, a closed window, a lost link) is written down before the
  VM is shut down. The next start names it on the first page, and phase 5 offers to start the VM
  again where it was and to remove the files of that copy, and only those.
- **A check that finds what stops a move reads STOP**, not FAIL; the end table says "not moved"
  with the reason, and each reason that keeps a VM from moving says what you can do about it. A VM
  with checkpoints is refused before you pick it.
- **Clearer lines:** the pool warning says what a move adds now and up to what its disks can grow;
  a move between two editions says that it is by copy; step M.2 of a running test VM reads SKIP;
  the first page reads whether the test VM is still there; the start action of the test VM is put
  back after a proof, and asked after a move back to this server.
- **Run on real servers before this release:** the first page, entry 8, the page of phase 5, the
  list of VMs that cannot move and the pool warning read as above; the switch question came as
  above. The fixed move of a card that stays not connected, the discard of a planned VM, the
  repairs of a broken copy and the support zip were being run on the lab server when this release
  was published; the automated tests cover them.

**2.4.0: moves without the link, and a server with Windows Server 2025**

What the first run at a customer's site asked for. Each part below was run on real servers (a
two-node Azure Local cluster and one server with Windows Server 2025) before this release, except
where a line says otherwise.

- **Phase 5 moves VMs between Windows Server and Azure Local without the link of phase 2.**
  Windows does not move a VM directly between the two editions, so such a pair moves by copy: the
  VM is shut down, copied, compared by SHA-256 and registered with the same identity, with the
  rights of your own account on each side (a local administrator of this server and of the
  nodes). That needs no constrained delegation, no domain administrator and no change of how the
  nodes sign in to live migration. The page of phase 5, the validation of the first day and the
  readiness list of the test VM say so. Before, phase 5 ended with "No node ... can be used".
- **A move by copy no longer stops on a file that Hyper-V still writes.** The size of a copy is
  compared with what was read, not with what the folder lists, and a configuration file that
  changed while it was copied is copied again. Before, the move back of the path proof could end
  with "the copy of <id>.VMRS has another size than the file".
- **Step 1.9 writes the boot files of the test VM on a server with Windows Server 2025.** With an
  ISO of Windows Server 2022, the step could end with "bcdboot ended with 193". It now writes the
  boot files as for the disk of another computer (`bcdboot /offline`) and has two more ways
  behind that one. When none works, the FAIL line names each way and what bcdboot said. A step
  1.9 that failed is offered again in the next run: phase 1 no longer reads as complete while the
  disk of the test VM is empty.
- **Step 1.4 on Windows Server 2025.** Where Windows runs a hypervisor before the Hyper-V role is
  there, the step now waits for the restart instead of ending with "the state of the Hyper-V
  role is NoModule".
- **Not run on real servers yet:** the second and the third way of step 1.9 inside the wizard
  (on the lab server the first way worked; the other two were run by hand there); the case of
  step 1.4 above; what a move by copy says to a VM that it must refuse (a checkpoint, a virtual
  TPM, two disks of one name), and a copy that is cut while it runs. The automated tests cover
  them.
- **Not in step yet:** `DEPLOYMENT-GUIDE.md` and the guide still say in places that phase 5 needs
  the link of phase 2 (between Windows Server and Azure Local it does not), and the guide's
  chapter on the test VM still says that you install its operating system yourself (step 1.9
  does it after your yes). As in 2.3.0, `GUIDE.html`, `DRY-RUN.html`, the mock-up and the
  pictures of this README show version 2.1.1, and a part of the automated tests still expects
  older texts.

**2.3.0: validate on the first day, fix what the report finds, keep a second copy**

What the first run with a customer asked for. Each part below was run on real servers (a
two-node cluster and one server) before this release, except where a line says otherwise.

- **A move by copy can keep the old disk files at the source.** A run of phase 5 that moves by
  copy asks once "Keep the old disk files at the source after each move?". Enter means no, as
  before. After a yes the files stay as a second copy: the copies are still compared by SHA-256,
  a WARN line and the record of the moves name each kept file, and the migration report shows
  them. A move back into a folder that holds them is refused before the VM is shut down. The
  new choice "Remove the old files that earlier moves kept" on the page of phase 5 deletes them
  later: only the files the record names, only while the VM is at the other side alone, and
  after the typed word yes for each VM.
- The first page has the entry **12**, "Fix issues": helpers for what the report finds on the
  VMs. 12.1 turns processor compatibility on, 12.2 takes a VM out of the cluster's own mode,
  12.3 takes an attached ISO out, 12.4 deletes checkpoints. Each says what the fix risks (a
  restart of the VM, something that cannot be taken back) before it asks, and the report names
  the helper and the risk next to each finding.
- The first page has the entry **R**, the validation of the first day. It answers two questions
  before anything is set up: does your account have the rights in the domain, and do this server
  and the cluster fit together (the Windows of the server against the configuration versions of
  the cluster's VMs)? Then it shows every right for every phase. It only reads.
- Phase 2 validates the account before it writes (step 2.2a), also for the rights that the moves
  need. If your account may not change the computer accounts, there are two more ways: a domain
  administrator signs in at the console (the password is not shown and not saved, and only the
  changes are made as that account), or the wizard saves the commands, a domain administrator
  runs them elsewhere, and the wizard reads back that they were made.
- A failed step can be tried again in place: answer `r`. The phase does not start again. It is
  offered for a step that only reads and for a step whose change can be repeated as it is.
- **Not run on real servers yet:** the way of phase 2 that saves the commands for a domain
  administrator to run elsewhere; and, for the kept files, a second try of a removal that stopped
  half way and the two cases where the clean-up holds back (a node that phase 5 does not use, a
  VM that uses a kept file). The automated tests cover them.
- **Not in step yet, as in 2.2.0:** `GUIDE.html`, `DRY-RUN.html`, the mock-up and the pictures of
  this README show version 2.1.1. A part of the automated tests still expects older texts.

**2.2.0: chapter 1**

Chapter 1 of the work (prepare the loaner, scan the workloads, move the first workloads, write the
migration report) as it was run on real servers. [DEPLOYMENT-GUIDE.md](DEPLOYMENT-GUIDE.md) takes
you through it one step at a time.

- **Storage (number 0 on the first page).** A RAID drive for the VMs, made through the server's own
  iDRAC, where the server has no place for them yet.
- **Phase 1** builds the test VM all the way: Windows goes from the ISO onto its disk without the
  pages of Setup, and the VM gets its address.
- **Phase 5 moves by copy** where Windows moves no VM directly (Windows Server and Azure Local are
  two editions): the VM is shut down, its files are copied and compared by SHA-256, it is
  registered at the other side with the same identity and started; only then is it taken off the
  source, and its old disk files are removed there.
- **Phase 6, the migration report (new).** One page, `HyperV-Node.migration.html`: what was moved,
  from where to where, when, how long each VM was away, where it is now, and what to look at.
  It changes nothing. `-Phase 6` writes it without the first page.
- **The first page has new numbers:** 0 Storage, 1 to 6 the phases, 7 Check the test VM, 8 Prepare
  the test VM, 9 Settings, 10 Exit.
- **Repairs from the runs on real servers:** the link of phase 2 with a cluster whose network name
  refuses Kerberos; the cluster commands go to a node where the cluster's name does not answer,
  also right after they were installed; a role install that stayed at "Collecting data" after a
  window of the wizard was shown.
- **Not in step yet:** `GUIDE.html`, `DRY-RUN.html`, the mock-up and the pictures of this README
  show version 2.1.1 (five phases, the old numbers). A part of the automated tests still expects
  that version too.

**2.1.1**

- Three small faults in rare paths of phase 5 are mended. A path proof that is resumed with a test
  VM that does not run: step T.5 now refuses with nothing changed, and no longer notes the care of
  the cluster as failed. A move of the test VM that ends with an error after it has moved: the end
  line and the record now say where the test VM is. A server whose Windows is older than the
  cluster's: a proof made for another cluster no longer counts, and the step that puts a VM back
  under the care of the cluster leaves itself out.
- The licence file (MIT) is in the zip.
- The stored runs and the dry-run page show the folder `C:\Program Files\HyperV-Node-Setup` that
  the guide recommends.
- This README is new, with console pictures built from the stored runs. There is a kit manifest
  (`kit.json`), a page for contributors and issue forms.
- A measuring test counts the changing commands of the three move flows.

**2.1.0**

- **Phase 5, Move VMs.** The first page gets a fifth phase, and the entries after it move down by one
  number. A run without a person can be `-Phase 5`: it reads and reports and moves nothing.
- **New files:** `HyperV-Node.moves.json` and `HyperV-Node.moves.json.bak`, the record of the moves,
  and, once, `HyperV-Node.moves.<computer>.json` when the record of another computer was found.
- **Mended since 2.0.1.** A cluster whose own list of nodes holds its own name is refused, and each
  node says which computer it is. Phase 2 stops at a cluster account that is a domain controller or
  a protected account before any node is asked. A commands file for a domain administrator from an
  earlier run is set aside as `.old` by the next run of phase 2 that reaches the cluster's identity
  check.

Coming from 1.3.2: the saved answers (`HyperV-Node.answers.json`) are read as before, and what
phase 1 finds done on the server is shown as DONE and not done again. Earlier versions, and the
notes of each release: [the releases page](https://github.com/gusitde/hyperv-node-setup/releases).

## Known limitations and contributing

**Before you move VMs:** right before each move the wizard looks at the folder that takes the VM's
files once more, but it cannot watch that folder during the move. Until a later version makes and
locks the folder itself, let only administrators sign in to this server and to the cluster nodes
while VMs move. The other known points of each version are in the notes of its release, on
[the releases page](https://github.com/gusitde/hyperv-node-setup/releases).

How to help is in
[CONTRIBUTING.md](CONTRIBUTING.md): you need no write access to report a result, a correction or a
gap. The most valuable help is a result from a real lab: a check of the guide chapter "The lab
run", with its number, run on a real server, domain or cluster.

## Licence

MIT: you may use the kit, change it and share it, free of charge, in your own work too. It comes
without warranty: see [LICENSE](LICENSE).

Copyright (c) 2026 Gus IT LLC. Contributions are welcome under the same licence.

This repository is a free Community kit of the Luca Delivery Kits; [kit.json](kit.json) is its kit manifest.
