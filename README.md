# Cluster Move Wizard for Azure Local

**Move the VMs of an old Azure Local cluster to a new one. The wizard makes a Dell server the place
between the two, scans and sizes both sides, builds the new cluster when there is none yet, and
moves the VMs, with every change shown and asked first.**

This is an independent tool, not a Microsoft product.

The kit is a wizard for Windows PowerShell 5.1 (`Setup-HyperVNode.ps1`) that runs on the server
itself, a guide, and three pages that show what it does before you run it. It has two chapters.

- **Chapter 1, steps 1 to 6: the loaner.** It sets this server up as a Hyper-V host with one test VM, links it
  with the old cluster in Active Directory, scans both sides, and writes a sizing report: do the VMs of the cluster fit on this
  server, and how long would the move take. Step 5 then moves the VMs you mark, in both directions.
- **Chapter 2, steps 7 to 18: the new cluster.** It frees one server, builds a new Azure Local cluster on it, and moves the
  VMs of the old cluster to it. **Step 16 does that move alone**, also to a new cluster that was built without the wizard.

**To use it, read [the guide](GUIDE.html) first**: `GUIDE.html` is in the zip and in this repository, and you open it in a
browser from the unzipped folder. When you only move VMs from one Azure Local cluster to another,
[MOVE-VMS.md](MOVE-VMS.md) is the one page for that day.

<p align="center">
  <img src="docs/img/first-page.svg" alt="The first page of the wizard in a console window, from a stored run: the helpers under their letters R, D, T, P, F, S, L, U, I, C and X, chapter 1 with steps 1 to 4 done and steps 5 and 6 not run yet, chapter 2 with steps 7 to 18 not run yet, and the line that explains the marks" width="100%">
  <br><sub>The first page, from a stored run on the stand-in server. All names are made up.</sub>
</p>

**At a glance** (`V 2.9.0`): eighteen steps in two chapters, chosen by number on one first page,
every change a task of its own with its command, a sizing report on one page that needs no internet, four pages to read
before the first run, thirteen stored end-to-end runs, 65 numbered lab checks (L1 to L65) and more
than 7,600 automated tests that need no server.

**On this page:** [Which way is yours](#which-way-is-yours) | [Why teams use it](#why-teams-use-it) | [What you get](#what-you-get) | [How it fits together](#how-it-fits-together) | [What it changes](#what-it-changes-and-what-it-never-does) | [See what you get](#see-what-you-get) | [Try it without a server](#try-it-without-a-server) | [On a server](#on-a-server) | [Step 5](#step-5-move-vms) | [What is in the box](#what-is-in-the-box) | [How it is checked](#how-it-is-checked) | [What is new](#what-is-new) | [Known limitations](#known-limitations-and-contributing) | [Licence](#licence)

> [!IMPORTANT]
> **This is a pre-release.** Version 2 has run on real servers in one lab only: one Dell server
> (with Windows Server 2022, then with 2025), one two-node Azure Local cluster, and two Dell servers
> that chapter 2 installed with Azure Local. "What is new" says which parts
> ran there; everything else is tested against stand-ins on PowerShell 7. Run it in a lab of your
> own first. The guide chapter "The lab run" lists, as numbered checks (L1 to L65), what only
> real machines can show and what to send back.

> [!WARNING]
> **What Microsoft supports.** The wizard says it on the page of step 5, every time: "Microsoft
> does not support live migration between Windows Server and Azure Local, in either direction. Onto
> Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no
> supported way at all." So each run of step 5 asks one yes before the first task that moves a
> running VM, and after a no every running VM of that run stays where it is. A VM that is off is
> moved as it is, without that question.

## Which way is yours?

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart TD
    A(["You want the VMs of an<br>old Azure Local cluster<br>on a new one"]):::mine
    A --> B{"Does the new cluster<br>stand already?"}
    B -->|"yes"| C{"Where are the VMs<br>that still have to move?"}
    C -->|"all on the old cluster"| W1["<b>Step 16 alone</b><br>no other step before it<br>or after it"]:::move
    C -->|"some are on the loaner,<br>a server between the two"| W2["<b>C, then 16, 5, 6 and 17</b><br>C reads what is there<br>and what is left"]:::move
    B -->|"no"| D{"Is there a loaner<br>with Hyper-V and a link<br>to the old cluster?"}
    D -->|"no"| W3["<b>Chapter 1, steps 1 to 6</b><br>it makes a Dell server<br>the loaner"]:::change
    D -->|"yes"| W4["<b>Chapter 2, steps 7 to 15</b><br>they build the new cluster"]:::change
    W3 --> W4 --> W5["<b>Then 16, 5, 6 and 17</b>"]:::move
    W1 --> P1["Read: MOVE-VMS.md"]:::mine
    W2 --> P2["Read: UPDATE.md, the part<br>From the old cluster to a new<br>one that is there already"]:::mine
    W5 --> P3["Read: DEPLOYMENT-GUIDE.md"]:::mine
    classDef change fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef move fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef mine fill:#f1f5f9,stroke:#475569,color:#0f172a
```

Do you only want a server with Hyper-V, linked with a cluster, and no new cluster at all? That is chapter 1: steps 1 to 6. The whole way
through the eighteen steps, a run of step 16, what happens to one VM, and what to do when something stops:
[docs/FLOW-CHARTS.md](docs/FLOW-CHARTS.md).

## Why teams use it

- **Every change is shown, explained, asked and read back.** Each change is a task of its own that
  says what it does, why, and the command behind it. It asks yes or no (the typed word yes before a
  disk is erased), and then reads the result back from the server: a task is done when the server
  shows it. A results table ends every step.
- **Steps 1 and 2 show a dry run first.** Their lines say what is so already (OK), what will be
  changed (TODO) and what stops the step (FAIL), and nothing is changed before you answer "Go
  through the tasks now?". In a session where nobody can answer they show the dry run only.
- **The path is proven before a VM that matters moves.** "Prove the path" makes a small test VM in
  the cluster, with a cluster role as the VMs of the cluster have one, and moves it to this server
  with the same tasks as any VM. Before that it says which rights this needs, in the domain, on the
  cluster and on this server, and reads your account against each of them: a right that is missing
  is named with its place and with how it is given. The proof is a rehearsal, not a condition: the
  flows that move VMs run without it, after one question.
- **A VM is never left without the cluster's care in silence.** When a run leaves a VM on a node
  without its cluster role, a WARN line and the end table say so. A VM that a failed or cut run left
  so is named at every start of step 5, with the way to put it back. A record of the moves is kept
  next to the script.
- **The sizing report says whether the VMs fit, and how long the move takes.** It counts memory,
  disk and processors against comfortable limits that you can change in the page, and works out the
  move time from a measured rate, or says "assumed" when no transfer test was made.
- **It says what it could not read or prove.** A node that could not be asked is left out and
  named, an unread node never reads as "everything fits", a proof that did not try the cluster's
  care says so, and this server says that it cannot see which VMs were made in Azure.

## What you get

| Step | What it does | What it changes |
| --- | --- | --- |
| 1 Set up this node | Port names, the volume for the VMs, firewall rules, the Hyper-V role, host settings, the virtual switch, the ISO, one test VM, the readiness list | This server only |
| 2 Link with the cluster | Constrained delegation between this host and every cluster node, both ways, one computer account per task, each read back; a record for an exact undo | Active Directory, and this host's Kerberos tickets; never a cluster node |
| 3 Scan both sides | Hardware, every VM with its size and state, storage health, the path between the two sides; a transfer test as a task of its own, only after a yes | Nothing (the transfer test writes two test files and deletes them) |
| 4 Create the report | The sizing report as one HTML page, made from the saved scan | Nothing |
| 5 Move VMs | First the path is proved with a test VM that the wizard makes in the cluster; then the VMs you mark move from the cluster to this server or back, one at a time, each checked, explained and asked (see [Step 5](#step-5-move-vms)) | The VMs you mark, on both sides, and the cluster role of each; after a yes, the Windows feature `RSAT-Clustering-PowerShell` on this server; never a VM that it knows as one of Azure Local itself |
| 6 Migration report | One page that says what step 5 moved, from the record of the moves | Nothing |
| 7 to 10 Get ready | The requirements, the rights, the names and addresses of the new cluster, and the plan: does everything fit at every stage | The tools on this server; after a yes for each, rights in Azure, in Active Directory and on the servers |
| 11 to 15 Build the new cluster | One node of the old cluster is paused and handed over, checked, installed anew through its iDRAC, and formed into a new cluster with Azure | The old cluster (one paused node), **the server that is erased for the new cluster**, Active Directory and Azure |
| 16 Move VMs to Azure Local | Scans the old and the new cluster, and moves the VMs you mark from the one to the other, by copy, one at a time: every task asked, or one typed yes for the whole list once a first VM has moved | The VMs you mark, and the cluster role of each on both clusters; the old disk files stay, unless you type yes |
| 17 Take down the old cluster | Says whether anybody still needs the old cluster, and lists what it leaves behind | Nothing in this version |
| 18 Add a server | Compares a server with the cluster that it is to join | Nothing in this version |

The first page also has helpers, each under a letter. **C, "Catch up"**, is for a new cluster that was built without the wizard: it reads
what is there and what is left. T, "Check the test VM", prints the readiness list of the test VM and only reads; P, "Prepare the test
VM for a move", takes the ISO out of it and sets its boot order. All of them are in the [guide](GUIDE.html), chapter "Start the wizard".

## How it fits together

This chart shows steps 1 to 5: what each works on, and what it changes there. The steps of chapter 2, and step 16 in detail, are in
[docs/FLOW-CHARTS.md](docs/FLOW-CHARTS.md).

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart LR
    subgraph WIZ["The wizard, run on this server"]
        direction TB
        P1["Step 1: set up this node"]:::change
        P2["Step 2: link with the cluster"]:::change
        P3["Step 3: scan both sides"]:::read
        P4["Step 4: create the report"]:::read
        P5["Step 5: move VMs"]:::move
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
    P1 -->|"sets it up, a yes for each task"| HV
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
test of step 3 writes two test files after a yes and deletes them); amber moves VMs; grey is what
the steps read or change. Step 2 asks the cluster and each node itself, over a connection that
demands Kerberos, before it writes anything, and it never changes a cluster node; on this server it
only refreshes the Kerberos tickets. The moves of step 5 use the delegation that step 2 set, and
the cluster commands of step 5 run on this server, never in a remote session.

## What it changes, and what it never does

This part is about chapter 1 (steps 1 to 6) and step 16. What the other steps of chapter 2 change is in the table above and in
[Chapter 2](#chapter-2-build-the-new-azure-local-cluster): they pause a node, erase and install a server, and form a cluster.

**What it changes.** Every change on a server, in Active Directory or on the cluster is a task of its
own, asked first:

- **This server** (step 1): the names of the ports, the data volume, two inbound firewall rules
  (TCP 6600 and TCP 445), the Hyper-V role with one restart of Windows, the host settings, the
  external virtual switch, a copy of the ISO, and the test VM. Task 1.5 prints the host settings it
  replaces before it changes them: the source of an exact undo. Step 5 offers to install the
  Windows feature `RSAT-Clustering-PowerShell` here.
- **Active Directory** (step 2): constrained delegation on the computer account of this host and
  of every node, for the file service (cifs) and the Microsoft Virtual System Migration Service, with
  "use any authentication protocol". Nothing is removed from an account. What was written is kept in
  `HyperV-Node.delegation-record.json`. On this host step 2 only refreshes the Kerberos tickets.
- **The cluster** (step 5): the VMs you mark, which move to this server or back, and the cluster
  role of each, after your yes for that VM.
- **Two clusters** (step 16): the VMs you mark, which move from the old cluster to the new one, and the cluster role of each on both. One
  typed yes can stand for a whole list, once a first VM has moved that way with every question. It never covers the end of old disk files.
- **Test files** (step 3): the transfer test, only after a yes, writes a 1 GB test file to the data
  volume of this server and one to the temp folder of a node, and deletes both.
- **Two events in the log of Hyper-V** (every test whether port 6600, the one for live migration, answers): the node
  that is asked notes 20400 and 22042 in `Microsoft-Windows-Hyper-V-VMMS-Admin`. They come from the test, not from a move.
- **Its own files** next to the script: the saved answers, the records of step 2 and step 5, the
  scan, the report page, and a log of every run.

**What it never does:**

- On the cluster it changes only what a move itself does (a VM and its files arrive on a node, or
  leave it) and the cluster role of each VM you mark, after your yes for that VM. It never changes a
  setting of a cluster node, of a cluster volume, of a switch or of the cluster itself. Step 1,
  step 5 and "Prepare the test VM for a move" do not run on a server that is itself a cluster node.
- It never moves a VM that it knows as one of Azure Local itself (the Arc resource bridge, AKS, the
  load balancer).
- It never sets delegation to or from a domain controller or a protected account.
- It never changes a server, Active Directory or the cluster in a session that cannot ask: steps 1
  and 2 show their dry run only, step 3 leaves out the transfer test, and step 5 reads and reports.
- It never deletes a file of a VM without your yes for it. Steps 5 and 16 ask for a typed yes before they
  delete the old disk files of a VM that moved by copy, and only after the copy was compared and is
  registered at the other side. Enter keeps the old files. A folder that a move leaves behind is named,
  and you remove it. No step promises a recovery: no text of the wizard says that a VM can be turned back
  into what it was.
- Step 1 does not join this server to a domain. It installs no operating system in a VM but its own test
  VM (task 1.9, which you can leave out).

The wizard has no undo command. The guide chapter "Undo, per step" says how to take each step back
by hand: step 5 first, then step 2, then step 1 from the last task to the first.

## See what you get

Four pages show the wizard before it touches a server. Each is one HTML file that opens in a
browser from the unzipped folder.

| Page | What it shows |
| --- | --- |
| [GUIDE.html](GUIDE.html) | The guide, task by task: what you need, each step and its tasks, step 5 with its flows and what stops a move, runs without a person, the files, the exit codes, what to do when something goes wrong, the undo of each step, and the lab run. Open it first |
| [DRY-RUN.html](DRY-RUN.html) | Every screen of every task, as the real code prints it on a stand-in server, built from thirteen stored runs |
| [WIZARD-MOCKUP.html](WIZARD-MOCKUP.html) | Every screen of the wizard, to look at before the first run. The screens of step 5 are built from the stored runs of today; the first page and the screens of steps 1 to 4 are older hand-made screens: they still say phase for step, show the first page of an earlier version and use other example values |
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
[DRY-RUN.html](DRY-RUN.html) in a browser: it shows every screen of every task, as the real code
prints it on the stand-in server.

## On a server

It runs on the server itself, as Administrator, in Windows PowerShell 5.1: it refuses to start in
PowerShell 7. What the server, the domain and the account need is in the guide chapter "What you need
before you start". On a server of another maker the wizard warns and works the same way; the iDRAC
tasks of the guide then mean that maker's remote console. The cluster can also be another Windows
failover cluster, but everything here is described and tested for Azure Local.

For the work in its order, one stage at a time, as it was run on real servers, read the
[deployment guide](DEPLOYMENT-GUIDE.md): what you do at each stage, what the wizard does, and how you
know the stage is done. Its chapter 1 prepares the loaner, scans the workloads and moves the first ones. Its chapter 2 builds the new
cluster, or takes one that stands already, and moves every VM to it. Its chapter 3 says what is left to do by hand. The rules that
chapter 2 keeps, and which of its tasks are real, are in
[Chapter 2: build the new Azure Local cluster](#chapter-2-build-the-new-azure-local-cluster) below.

1. Download `HyperV-Node-Setup-2.9.0.zip` from the
   [releases page](https://github.com/gusitde/hyperv-node-setup/releases). Each release holds
   `HyperV-Node-Setup-<version>.zip`, with its SHA-256 in the release notes. A version that has not
   yet run on a real server is marked as a pre-release there.
2. Compare the SHA-256 before you unzip. If it is not the same, do not use the file.

   ```powershell
   Get-FileHash .\HyperV-Node-Setup-2.9.0.zip -Algorithm SHA256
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
warns, and nothing that changes something starts from that folder: step 1, step 2, step 5, the RAID
page, "Prepare the test VM for a move" and the steps of chapter 2 that change something
(7, 8, 11, 13 to 16, 18).

### Update from an earlier release

You already use the wizard on a server, and a newer release is out. **Do not copy the new folder over
the old one by hand, and do not start again in an empty folder.** The wizard saved your answers, the
notes of the steps, the scan, the reports and the records next to the script. The update keeps
them, so the steps you have done stay done. It changes nothing on the server but the folder of the
wizard.

For the update from 2.8.1, 2.8.0, 2.7.0, 2.6.1, 2.6.0, 2.5.2, 2.5.1 or 2.5.0 to 2.9.0 there is a page of its own, with what the screen shows at each
task, how to go back, what to do when it stops, and how to go on when your new cluster was built without the wizard:
[UPDATE.md](UPDATE.md).

**You only move VMs from an old Azure Local cluster to a new one?** That is step 16 alone, and
[MOVE-VMS.md](MOVE-VMS.md) is the one page for that day.

**First, on the server**

1. Download `HyperV-Node-Setup-<new version>.zip` from the
   [releases page](https://github.com/gusitde/hyperv-node-setup/releases).
2. Compare its SHA-256 with the one in the release notes. If it is not the same, do not use the file.

   ```powershell
   Get-FileHash .\HyperV-Node-Setup-<new version>.zip -Algorithm SHA256
   ```

3. Read the version you run now: the wizard shows it in its first lines (`V` and a number). Its
   first page shows whether it has the helper **U) Update**.

**Way 1, from the wizard: you run 2.4.3 or newer (the first page has the helper U)**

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
  OK    C:\Program Files\HyperV-Node-Setup holds version 2.9.0 now: 483 file(s) of the wizard, each the same as in this folder (SHA-256).
  OK    97 other file(s) are as they were (SHA-256 before and after): HyperV-Node.answers.json, HyperV-Node.migration.html, HyperV-Node.moves.json, ..., and 84 log and support file(s).
```

Then start the wizard: its first lines show the new version, and the first page shows the same
steps as done as before the update. Remove the copy next to the folder once the new version has
run.

**When it stops**

- A no changes nothing: the wizard goes back to its first page (way 1), the update script ends with
  exit code 2 (way 2).
- It refuses, and changes nothing, when the folder holds no wizard, when it holds a newer version
  than the zip, and (way 2) when the update is started from a folder that the wizard itself used:
  start it from a folder unzipped fresh from the zip.
- When a task of the update fails, its FAIL line gives the reason. When the folder was changed by
  then, the next line gives the two commands that put it back as it was; when it was not, that line
  says "The folder was not changed."

**Way 3: keep the old folder as it is and go on in a new one**

Unzip the new version to a new folder under `C:\Program Files` (for example
`C:\Program Files\HyperV-Node-Setup-<new version>`), start the wizard there, type **I** on the first
page and choose the folder of the earlier install in the folder window. After your yes the wizard
copies what was saved there (answers, notes of the steps, scan, reports, records, logs) into the
new folder, compares each file by SHA-256, and ends with exit code 11; start it again. The folder of
the earlier install is not changed.

Every detail is in the guide, in the chapter on copying the folder to the server.

### The first page

```
-- First page ----------------------------------------------------------------
  INFO  Settings from: questions

  What would you like to do?

  Helpers
     R) Day 0: validate this server and this account before anything else (it only reads)
     D) Storage: make a RAID drive for the VMs (before step 1, only where it is needed)
     T) Check the test VM: is it ready to move?
     P) Prepare the test VM for a move (the ISO leaves it)
     F) Fix issues: helpers for what the report found on the VMs (each is explained and asked)
     S) Settings: show them, or have the questions asked again
     L) Logs: collect them in one zip for support (it only reads, and writes one zip file)
     U) Update: put a newer version of the wizard into this folder (what you have done stays)
     I) Import: bring what an earlier install saved into this folder (its folder is not changed)
     C) Catch up: read a cluster that was built without this wizard, and show what is left
     X) Exit

  Chapter 1 - The loaner: prepare it, scan the workloads, move the first workloads
     1) Step 1 - Set up this node            not run yet
     2) Step 2 - Link with the cluster       not run yet
     3) Step 3 - Scan both sides             not run yet
     4) Step 4 - Create the report           not run yet
     5) Step 5 - Move VMs                    not run yet
     6) Step 6 - Migration report            not run yet

  Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over
     7) Step 7 - Check the requirements      not run yet
     8) Step 8 - Give the rights             not run yet
     9) Step 9 - Set the parameters          not run yet
    10) Step 10 - Check the plan             not run yet
    11) Step 11 - Pause one node             not run yet
    12) Step 12 - Hand over the paused node  not run yet
    13) Step 13 - Check a server             not run yet
    14) Step 14 - Install a server           not run yet
    15) Step 15 - Form the cluster           not run yet
    16) Step 16 - Move VMs to Azure Local    not run yet
    17) Step 17 - Take down the old cluster  not run yet
    18) Step 18 - Add a server               not run yet

  Marks: √ done   ! not complete, stopped or failed   ~ has dry-run tasks   no mark: not run yet
  Status: chapter 1: 0 of 6 steps done; chapter 2: 0 of 12 steps done

    choice # [1]:
```

**The names.** A chapter has steps, and a step has tasks. The steps are numbered straight through:
chapter 1 is the steps 1 to 6, chapter 2 the steps 7 to 18 (chapter 2 is on the `chapter-2` branch,
see below). A task carries the number of its step: task 14.3 is the third task of step 14. The
helpers stand around the work and have a letter each.

**What was used, when, and how it ended.** A step that has run says it in its line, and so does a
helper that was used, with the same marks:

```
  Helpers
 √   R) Day 0: validate this server          done (last run 2026-01-31 09:40 UTC+01:00)
     D) Storage: make a RAID drive for the VMs (before step 1, only where it is needed)
 !   T) Check the test VM                    not all OK (last run 2026-01-31 10:20 UTC+01:00)
```

A helper that was never used says what it is for.

Type a letter or a number and press Enter. Enter alone takes the first of the steps 1 to 4 that is not done
yet (step 4 when all four are done), and never step 5: you type its number. A step can be chosen again at any time: it reads the
server first and does only what is still to do. The settings come from the questions of step 1, or
from a file named with `-ConfigFile` (start from `HyperV-Node.example.json`); all settings, with
their limits, are in the guide chapter on the settings file.

**To start over** (on the `chapter-2` branch), choose `S` and answer y to "Start over: show every
step as not run yet?". What the wizard keeps next to the script (its notes, answers, parameters,
records and reports: the files named `HyperV-Node.<something>`) is copied into a folder of its own
first (`HyperV-Node.before-start-over-<date>-<time>`), each copy is proven, and only then the notes
on how the steps ended are taken away: every step of both chapters shows as not run yet, and
step 1 asks its questions again with the values of today in [brackets]. Nothing else is deleted and
nothing on any server is changed. The records of what the wizard changed stay where they are: the
VMs that were moved, the rights that were given. The logs of the runs are not copied: they stay
where they are, and nothing deletes them.

Run step 1 from the iDRAC virtual console or at the server: making the virtual switch moves the
server's own network for some seconds, and that task is refused over RDP or PowerShell remoting.

### The restart of step 1

Step 1 needs one restart of Windows for the Hyper-V role: the step ends with exit code 10. With
the setting `RestartIfNeeded` the wizard restarts Windows by itself 15 seconds after the results
table. After the restart, start the wizard again and choose step 1 again: the tasks that are done
show as DONE, and it goes on with task 1.5.

### Runs without a person

For a scheduled task there are two switches: `-Step 3` or `-Step 4` run one step without the
first page (unattended they only read: the transfer test is left out), and `-CheckReady` prints the
readiness list. Start PowerShell with `-NonInteractive` for such a run: the wizard then never asks.
A window that came over SSH with a terminal (`ssh -t`) is no such run: a person sits at it, and the
wizard asks there as it does at the console. It opens no windows there: you mark with the keys.
Move VMs at the console or over Remote Desktop: a window over SSH can end with its connection, and a
VM that is being copied then stays off.

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "C:\Program Files\HyperV-Node-Setup\Setup-HyperVNode.ps1" -Step 3
```

Steps 1 and 2 show their dry run only when nobody can answer. `-Step 5` in a session that cannot
ask reads, reports what was left half done and moves nothing. On a server without the cluster
commands it ends with exit code 0 before it reads what was left half done: choose step 5 once at
the console first, and it offers to install them. Every run writes
`HyperV-Node_<time>.log` next to the script (or in the TEMP folder when that cannot be written), and
its last line names the exit code: 0 done, 1 cannot go on or not complete, 2 stopped by you, 3 a task
failed, 10 Windows must restart.

## Step 5: move VMs

Step 5 is chosen by its number on the first page; Enter alone never takes it. It has no dry run:
its page shows what it found, and every flow asks before each task that changes something. Read the
warning at the top of this page and the guide chapter on step 5 before you choose it.

<p align="center">
  <img src="docs/img/step.svg" alt="Task I.2 of step 5, Out of the cluster's care, in a console window, from a stored run: what it does, why, its Remove-ClusterGroup command, the question answered y, and the check that the VM has no cluster role any more and still runs on its node" width="100%">
  <br><sub>One task of step 5, from a stored run on the stand-in server. ASK and TYPED mark the question and the answer that was typed; on a real console the answer follows the prompt.</sub>
</p>

| Choice on its page | What it does |
| --- | --- |
| Prove the path | The wizard reads the rights of your account, makes a test VM in the cluster and moves it to this server. The rehearsal: once for each cluster, before the first VM that matters |
| Move VMs from the cluster to this server | You mark the VMs in a list; they are never typed. Each one is checked, explained (what, why, the command) and asked on its own, and they move one at a time. Taking a VM out of the cluster's care (`Remove-ClusterGroup`) is a task of its own, with its exact command and a yes or no for each VM |
| Move VMs from this server to the cluster | The same way back. Putting the VM under the cluster's care (`Add-ClusterVirtualMachineRole`) is asked for each VM |
| Finish what was left | Offered when a run left a VM on a node without the cluster's care: it puts the VM back under the cluster's care, after your yes |

- **Two clusters.** Once a new cluster is noted as formed and the settings still name the old one, step 5
  asks first which of the two you mean: the VMs of the old cluster come to this server, and those of this
  server go to the new cluster.
- **A move by copy** (between Windows Server and Azure Local) reads the next block of a file while it writes
  the last one and counts it into the checksum. Between two servers of the lab, over one port of 1 Gbps, that
  copied 94 MB a second and read back 102 (59 and 96 up to 2.7.0). Every copy is read back and compared by its
  SHA-256 before the VM is registered.
- **Hyper-V is asked before every move** (`Compare-VM`), and the move runs on its answer
  (`Move-VM -CompatibilityReport`), with the disks.
- **VMs made in Azure.** On a cluster that runs Azure Local's cloud layer, this server cannot see
  which VMs were made in Azure. Each VM that moves to this server is confirmed with the typed word
  yes, with Microsoft's words about the risk. VMs that the wizard knows as Azure Local's own (by
  their name, or by their files on Azure Local's own volume) are never moved. Their real names have
  not been seen on a real cluster yet: check each VM before you mark it.
- **The cluster commands.** They come with the Windows feature `RSAT-Clustering-PowerShell`, which
  step 5 offers to install first (no cluster service, no restart, this server does not become a
  node). They run on this server, never in a remote session.
- **What the cluster loses.** A VM taken out of the cluster's care is not restarted when its node
  fails, and stops when its node restarts for updates. The wizard gives the role its old name when
  it makes it again, but not its priority, preferred owners, anti-affinity classes, failover
  threshold and period, or failback setting: the cluster's administrator sets those again.
- **Nothing is left in silence.** What a failed or cut run left half done is shown at the next
  start, and a VM that it left on a node without the cluster's care is offered as "Finish what was
  left". Two cases are not offered again: after your own no at task O.3 you make the role by hand,
  and while this server's Windows is older than the cluster's and the cluster's care was not proven,
  the line names the command to run on the node.
- **The record.** `HyperV-Node.moves.json` (and its `.bak`) belongs with the script: carry both into
  the folder of a new version. A record that another computer wrote is copied to
  `HyperV-Node.moves.<computer>.json` before this server writes its own.
- **What only real machines can show** stands in the guide chapter "The lab run". What each version ran
  on real servers is in its note below.

<p align="center">
  <img src="docs/img/moves.svg" alt="The end of a run of step 5 that moved two VMs from the cluster to this server, from a stored run: the Verify task of the last VM, its results table with three tasks, and the lines THE VMS OF THIS RUN with both VMs moved and now on this server" width="100%">
  <br><sub>The end of a run that moved two VMs, from a stored run on the stand-in server. The times are 00:00 because nothing really moves there.</sub>
</p>

## Chapter 2: build the new Azure Local cluster

> **Where it is.** Chapter 2 came in release 2.5.0, the first release that holds it. In this build 68
> of its 78 tasks do their work. Two more (18.3 and 18.4) are built and left out until a run on real servers has
> shown them, and eight are a dry run: the table below names them. This section is brought up
> to date with every change to chapter 2. Last change: 25 December 2026.

Chapter 1 gets a loaner server ready and moves the first VMs to it. Chapter 2 does the rest of a move
from an old cluster to a new Azure Local system: it frees one node of the old cluster, builds the new
cluster on that server, and brings the other servers over, one in one run. Once the new cluster is
formed, step 16 moves the VMs of the old cluster to it. It is on the same first
page, under the numbers 7 to 18, and a task is shown, explained and asked first, as in chapter 1.
The wizard does the work itself, from the loaner: on a server that becomes a node through a remote
session, and through that server's iDRAC. Nothing is typed by hand beside it.

```
  Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over
     7) Step 7 - Check the requirements      not run yet
     8) Step 8 - Give the rights             not run yet
     9) Step 9 - Set the parameters          not run yet
    10) Step 10 - Check the plan             not run yet
    11) Step 11 - Pause one node             not run yet
    12) Step 12 - Hand over the paused node  not run yet
    13) Step 13 - Check a server             not run yet
    14) Step 14 - Install a server           not run yet
    15) Step 15 - Form the cluster           not run yet
    16) Step 16 - Move VMs to Azure Local    not run yet
    17) Step 17 - Take down the old cluster  not run yet
    18) Step 18 - Add a server               not run yet
```

The steps stand in the order of the work: the new cluster is formed (15), the workloads move to it (16),
the old cluster is taken down (17), and its servers join the new one (18). Up to version 2.7.0, moving the
workloads was step 18 and adding a server was step 16; the marks of the first page follow their steps.

A task is **real** (it does its work) or a **dry run** (it shows what it will do and asks its
question, and changes nothing). The first page marks a step that still has dry tasks with `~`. In
this build 68 of the 78 tasks are real:

| Step | What it does | In this build |
| --- | --- | --- |
| 7 Check the requirements | Installs the PowerShell tools of Microsoft on the loaner after a yes, signs in to Azure for this window, lets you choose the subscription, the resource group and the place in Active Directory from lists, and reads whether the subscription and the person who does the work are ready | every task real: among them the rights of the account on this server and on the nodes of the old cluster, what else this server needs (its tools, the way to every node, iDRAC and address of Azure, its clock, the install image), and the last one, which writes what the step read as the page `HyperV-Node.rights.html` |
| 8 Give the rights | For the administrator: gives the person who does the work exactly the rights of a deployment, in Azure, in Active Directory and on the servers, each explained, asked, read back and recorded | every task real: the list of what will be given is a page, written before anything is given; the account of the work is made an administrator of this server and of the nodes of the old cluster where it is not one yet |
| 9 Set the parameters | Asks the names, the addresses and the time servers of the new cluster, writes them into one parameters file, and reads whether the names and addresses are free and the time servers answer | every task real: the last one writes every value and what was checked as the page `HyperV-Node.newcluster.html` |
| 10 Check the plan | Reads both sides as they are now (every node of the old cluster with its VMs, this server, and the server that starts the new cluster with its data drives) and makes three sums: can the first node be freed, do this server and the first server hold every VM, each whole on one of them, and can the first server start a cluster alone; then writes where each VM goes, and in which wave | every task real: the last one writes the plan as the page `HyperV-Node.plan.html`; it changes nothing, and a sum that does not fit stops nothing here |
| 11 Pause one node | Reads the old cluster, records what is on the node, pauses the node with drain after its name was typed, takes it out of the VM placement of Azure Local, verifies, and resumes it when the step is chosen again | every task real |
| 12 Hand over the paused node | Names the paused node as a server of the plan. The node stays a paused member of the old cluster | every task real: it reads that the old cluster holds without the node, finds its server by the service tag, and writes the name it is reached by today |
| 13 Check a server | Reads the server, lets Microsoft's own checker judge its hardware and its way to Azure, reads its cables by LLDP, and writes what it read as report pages: readiness, firewall, and the switch and cables. Optional, for storage through Dell switches with SmartFabric OS10: it signs in to the switches of the storage ports, reads what they have for them, and sends lines of these ports only after the name of the switch was typed | every task real; it erases nothing. The optional task (13.7) has not run against a real switch yet |
| 14 Install a server | Signs in to the iDRAC of the server, reads its settings and its boot mirror, shuts its old system down, builds its install image, installs it on the boot mirror and watches the install; then, in the new system, sets the first settings, clears the data drives, verifies, and registers the server with Azure Arc | every task real |
| 15 Form the cluster | Makes the unit and the deployment account in Active Directory with Microsoft's own tool; makes the vault, writes its secrets and gives the roles of a deployment in Azure, and makes the witness when the cluster starts with two servers; reads the ports of the servers and asks which of them the cluster uses; lets Azure validate the plan; and, on the typed name of the cluster, lets Azure form the cluster from one server or from two, showing each part as Azure reports it; then reads the formed cluster in Azure and on its servers, line by line, and keeps its volume for the workloads and its switch for the VMs in the parameters file | every task real |
| 16 Move VMs to Azure Local | Moves VMs from Azure Local to Azure Local, in the way of chapter 1: scans both clusters from the loaner, lets the place on the one that takes the VMs be chosen (a node and a workload volume), writes the report page, and moves the VMs that you mark, one at a time and by copy: each is shut down, copied straight from its node to the other cluster, compared, registered there with the same identity, put under the care of that cluster, and read back | every task real: the first installs the cluster commands on the loaner when they are missing; the scan and the report change nothing; the page is `HyperV-Node.cluster-move.html`, the record `HyperV-Node.cluster-moves.json` |
| 17 Take down the old cluster | Proves that nobody needs the old cluster any more, reads what is still stored on its servers and whether there is a backup, and lists what it leaves in Azure, in Active Directory and in the DNS, each with who takes it away; at the end it looks for all of it again. It ends the old cluster as a whole, once that is built | 4 of 9 real, and all four only read: 17.1, 17.2, 17.3 and 17.9. The five that take something away (17.4 to 17.8) are a dry run |
| 18 Add a server | Reads the cluster that gets the server (its nodes, its version, where it lives in Azure, its networks, its storage, its witness) and judges whether it can take one more; then reads the server that joins, and compares it with the cluster and with one of its nodes in ten lines (version, old membership, data drives, ports, ports for storage, address, name and time servers, the way between the two, Azure Arc, Active Directory); after a join it judges the storage | 3 of 8 real, and all three only read: 18.1, 18.2 and 18.7. The rights in Azure (18.3) and the storage network (18.4) of the new server are built, and left out until a run on real servers has shown them. The witness, the join itself and the last look (18.5, 18.6, 18.8) are a dry run |

**The rules that chapter 2 keeps.** Each comes from Microsoft's documentation of Azure Local or from
a server in the field, and each is a line that the wizard reads before it acts:

- **A VM goes from one Azure Local system to another by copy, shut down, and once.** Step 16 moves a
  VM the way that Microsoft names onto Azure Local: shut down. Its files go straight from its node to a
  volume of the other cluster, through the loaner and the administrative shares of the two nodes, and
  every copy is compared with what was read by its SHA-256. The VM is registered on the other cluster
  with the identity it had, and only then is it taken off the cluster it was on: until then nothing is
  moved, a copy that fails is removed, and the VM is started again where it was. The entry of a VM is
  written into the record before anything is changed for it. A VM whose cluster role was removed for a
  move that did not happen is offered its role back at once. On a cluster where Azure Local's cloud
  layer runs, each VM is confirmed with the typed word yes: a VM made in Azure can become
  unmanageable from Azure when it leaves its cluster, and on the other cluster a moved VM is a plain
  Hyper-V VM that Azure does not show. The step moves nothing between Windows Server and Azure Local:
  step 5 does that.
- **No node is taken out of an Azure Local system.** Microsoft removes no node for good. The node
  that step 11 pauses stays a member of the old cluster, paused, for the rest of the project; its
  server is what the new cluster is built on. The old cluster goes as a whole, in step 17.
- **A cluster whose storage is cabled server to server takes no further node.** A switchless system
  of two or more nodes is deployed again to grow, so step 18 reads such a cluster as MISSING and
  adds nothing. One node becomes two with or without a switch; from two on, only through switches.
- **One server in one run**, from the install image of the version that the cluster runs.
- **The plan is checked from what is true now.** Task 10.1 reads both sides in the run of step 10,
  and every sum of the step is made from that read: no figure comes from an earlier scan. Its sums
  use the same rules as the steps that act on them (the placement of step 11, the sums of the moves
  of chapter 1), every VM is placed whole, and it stops nothing itself.
- **A VM moves in a wave, and a domain controller alone.** The plan page of task 10.5 puts the VMs
  that go to the new cluster in wave 1 and those that go to the loaner in wave 2, each wave the
  largest first; from wave 3 on, each domain controller is a wave of its own, one at a time, last.
  No VM has a wave unless gate B placed every VM and the domain controllers are known, and the page
  never reads as ready on less than step 10 read.
- **A node is paused only when the others can carry everything.** Every running VM must fit whole on
  another node with memory to spare, every VM must be a role of the cluster, and the others must hold
  the cluster alone. One line that is MISSING stops the step before its question. A node that somebody
  else paused already is not paused again: it is taken as it is only when it owns no VM and no role.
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
  Drives that still carry the pool of that cluster are found through it, as Windows does not show them
  among its disks; each is listed with the name of the pool, and the pool goes with them.
- **A server that carries workloads is never prepared and never shut down**: a server with VMs, and
  a node of a running cluster that this wizard has not paused, fail the task. A system is asked to
  shut down and is never cut off, whether it could be read or not. A system that was read, carries
  nothing and is still on after ten minutes (a person signed in to it can hold the request) is shut
  down from inside after its service tag is typed again: Windows closes its programs without saving
  what is open in them, signs out who is signed in and shuts down, as from its own menu. Just before,
  the server proves once more that it has that service tag and no VM. One case alone ends in a
  hard switch-off: within the last day the wizard's own install on that server got as far as Windows
  Setup reading the system image, so its old system is gone and what runs there is the installer.
- **What Azure validated is what Azure deploys.** Task 15.4 sends the settings back as Azure holds
  them after the validation, with the mode changed and nothing else: no value is typed or built again
  between the two. What Azure added to the settings on its own (what it found of the hardware, its
  own packages) is Azure's and is not sent back. Without a validation that succeeded nothing is sent.
- **A deployment is watched, never repeated blindly.** Azure works alone for hours. The task reads
  where the deployment stands before it sends anything: a deployment that runs is watched, a formed
  cluster is left alone, and one that stopped at a part goes on from that part.
- **A word that names the target.** A task that pauses a node, shuts a server down or installs it is
  answered with the name of the node or the service tag of the server, typed.

**What changed, newest first**

- **28 December 2026 (2.9.0): step 16 can copy a VM while it runs.** Option B (task 16.5) keeps a VM on during its copy; it is off only for its
  last changes. Four moves on real servers, off for 36 to 62 seconds each. See "What is new" below.

- **25 December 2026, night: the pages.** Flow charts ("Which way is yours?" above, and [docs/FLOW-CHARTS.md](docs/FLOW-CHARTS.md)), a chapter of the
  guide on step 16, and the stages of chapter 2 in the [deployment guide](DEPLOYMENT-GUIDE.md). The code is the one of 2.8.1. The guide and
  the deployment guide in the zip of 2.8.1 are from before this change: read the newer ones here.

- **25 December 2026, evening (2.8.1): the first page says done only for what was done.** An independent reader of 2.8.0 found
  five cases in which it said more than that, and one more was found while they were repaired. See "What is new" below. No VM and no file depended on it.

- **24 and 25 December 2026: the wizard goes on from a cluster that was built without it, and step 17 begins.**
  - **Letter C on the first page, "Catch up".** It asks which cluster is the new one and which the old one, and
    reads both and this server (CU.1 to CU.4): the servers with their service tags, the version, the place in
    Azure, the networks, the storage, the witness and the time servers of the new cluster, and the VMs that are
    still to move. The page `HyperV-Node.catchup.html` shows what is done and what is left. Line K-4 adds up
    the memory of the VMs that run, and line K-5 the files of every VM that is still to move: both say whether
    the new cluster has that free, and name the VMs of this server that step 5 did not bring there, because they
    are in neither sum. After a yes task CU.5 writes what was read into the parameters file, and
    marks the steps that the finished cluster has settled: 7 to 10 and 12 to 15 (step 9 only when the file
    lacks nothing). A value that could not be read is said and never filled in: a finished cluster does not say
    which six addresses its services have. The files as they were stay beside the new ones, with
    "before-catchup" in their names. It changes no server, and can be run again at any time.
  - **The first page says of each helper when it was last used, and how that ended.** Its line then has the short name of
    the helper, `done`, `not all OK` (R and T found something), `not complete`, `stopped by you` or `a task failed`, the
    time, and the mark of a step. A helper that was opened and left again without doing anything keeps what it said
    before. The notes are in `HyperV-Node.helpers.json`, next to the script. Versions before 2.8.0 kept none: of what was
    used with them, the page shows only the update itself.
  - **A step that did its work reads done (step 16, letter C).** That the VMs do not all fit on the new cluster at once is
    said as before, as a warning with what to do (lines X-7, X-8, K-4 and K-5), and no longer makes a run "not complete"
    whose marked VMs all moved, or a catch-up that read everything. And the catch-up settles the steps of a cluster that
    stands also where an earlier run of such a step did not come to its end. A step that was run for a server which
    joins later keeps its own line.
  - **Step 17 reads and proves; it takes nothing down yet.** Task 17.1 stops, with the names, while a VM, a role,
    an open file, another computer or a move that did not end still needs the old cluster. Task 17.2 reads what is
    still stored on its servers and asks about the backup. Task 17.3 lists what the cluster leaves in Azure, in the
    directory and in the DNS, and says of each thing whether the wizard, a person or nobody may take it away; for a
    cluster that was deployed from Azure it names Microsoft Support first. Task 17.9 reads all of it again and
    writes the page `HyperV-Node.takedown.html`.
  - **How long a VM will be off (step 16).** The list, the page and the question before the moves say it for each VM,
    by the last five moves between the same two clusters. Before the first one they say that it is not known yet,
    and that one small VM should move first.
  - **A VM behind a stopped role is named (step 16, line X-9).** Hyper-V does not list the VM of a cluster role that
    was stopped, so no scan could show it. The line names each such role with its node. The other VMs can move.
  - **The server that was freed for the new cluster is known (step 16, line X-3).** The old cluster goes on listing it, as
    down, and it can have the same name in the new one. The wizard tells the two apart now: one of them is said with the
    name of its cluster ("AZL-N3 of AZL-OLD"), and so are the ends of a move that was cut off. When both clusters name the
    same service tag, the line is OK and says which server it is by now, and no VM waits for its answer. A name alone
    proves nothing: without that tag the line stays open.
  - **Old disk files are deleted only on a server that is still a node of the old cluster (step 16, task V.7).** Before the
    question, and again right before the delete, the wizard asks that server itself which cluster it is a node of. A server
    that was freed and installed again answers under its old name, and there the same path can be the disk that the VM runs
    on. When it names another cluster, or does not answer, nothing is deleted.
  - **Copies are faster (steps 5 and 16).** See "Step 5" above; the way of the files and their check are the same.
  - **An older copy never takes the place of its VM (steps 5 and 16).** A VM is off for hours while it is copied,
    and somebody can start it at its old place meanwhile, or a backup makes a checkpoint of it there. So the
    wizard reads it there once more before the copy is registered, and again before the VM is taken off its old
    place: its state, the files it stands on, and their size and time. When one of them is another one, the move
    ends, and the words say which of the two is the VM. When only the time of a disk changed, the disk is read once
    more, and then everything is looked at again, for that read can take hours. A server that is silent at that moment
    is asked again for some minutes, so that one lost answer does not cost the hours of a copy. 2.7.0 and earlier do
    not look again.
  - **An account whose sign-in ends after four hours is asked about (steps 5 and 16).** Windows gives a member of the
    group Protected Users 240 minutes at other servers and no new sign-in after them. A copy that still runs then breaks
    off, and the same session can neither start the VM again nor clean up. The wizard says so before the first VM, and
    copies with such an account only after a yes. Times of an hour or more are written with their hours (5:55:12).
  - **An old disk file that another VM uses stays (step 5).** After the typed yes, step 5 deleted the old disk files
    of a VM without asking whether another VM uses one of them: as a disk of its own, or as the one that its disk
    stands on, like a clone and its template. Windows says nothing when that VM is off. Now every VM of that side is
    read right before. The files stay, and a line says why, when one uses them, when not every VM could be asked, and
    when the VM that was moved does not answer at its new place although it did before. **With 2.7.0 and earlier press
    Enter at "Delete the old disk files at the source after each move?".**
  - **One guard for every server (steps 13 and 14).** Before a server is prepared, installed or cleared, the wizard
    asks whether it is a node of the new cluster, or one of the old cluster that step 17 has not released. Then it
    is refused, with the reason.
  - **The zip for support holds the record of step 16 (letter L).** It held nothing of chapter 2 but the logs. Now the
    record of the moves of step 16 and the parameters of the new cluster are in it, and after your yes to the VM list
    also the page of step 16 and the notes of steps 11 and 17. The guide lists these files too. The detail log of a run
    names the build of chapter 2 by its checksum, as it did for chapter 1.
- **23 December 2026: what two runs from end to end showed, and what was repaired.** In the lab four VMs
  went from a cluster to the loaner, from there to a second cluster, and with step 16 from one cluster to
  the other. Every file arrived as it had been (read inside the VMs, by SHA-256). What was wrong or unclear
  on the way:
  - **A move that was cut off is found again.** A window that closes while step 16 copies a VM leaves that
    VM off and without its cluster role. The first page now says so in the line of step 16 ("broken off: the
    move of <VM> did not end"), and the scan (task 16.2, also when no VM is left to mark), the page and the list
    say what is left of it, with the commands that put it right: start the VM, give it its role back, remove the
    part of the copy. That stays so until it is put right, or a later run has moved the VM between the same two
    clusters and left nothing open: a second try that fails, or that leaves the VM off, hides nothing. When it is
    known where the VM is, the scan asks whether such a move is settled as it is, for a VM that was deleted, say:
    a yes ends the warning. For a cluster that does not answer any more it asks that once the cluster is named. A
    VM that is not moved then is offered back to the care of its cluster. Before a copy starts, the task says what
    a closed window would leave behind.
  - **One VM never runs twice.** Version 2.7.0 looked for a VM only on the nodes that take part in a move, as they
    were at the scan. The VM of a move that was cut off could lie, and run, on a node that was paused or down
    then: the list offered it again, and a second copy of it could be started. Every node that is not down is asked
    now, a paused one too, and before a VM is moved the clusters are asked again which nodes are up. A cluster that
    has a role for the VM and shows it on no node counts too: a stopped role hides its VM. A node that could not
    be asked is named with its reason, by the scan, by the check and the last look at a VM, and over the question
    that starts one. While one was not asked, a VM of a move that was cut off is not offered, and no answer
    releases it: a node that is gone for good is taken out of its cluster first.
  - **Files are called a leftover only when they are nobody's.** The folder of a copy that was cut off can hold the
    disks of a VM by now: of the VM itself, or of one that somebody made from them. Every node of that cluster is
    asked which of its VMs uses something there, and that VM is named. While one node does not say it, the step says
    that it is not known whose the files are, and that nothing there is to be deleted. An old disk file that another
    VM still uses is not deleted by task V.7.
  - **What the old cluster role carried is written down.** A VM gets a new role on the new cluster. The task
    and the record name what the old one carried (priority, preferred owners, anti-affinity, failover
    settings), and the step says what is to be set again by hand.
  - **The volume that you choose is used.** In step 5 a VM that had come from another cluster went to the
    volume of the same name, not to the chosen one.
  - **A VM without an address.** After a move by copy the wizard waited without a word, and then named the
    VLAN although no DHCP service had answered. It says now what it waits for, and tells the two cases apart.
    The command that gives a network card its old MAC address back finds that card now.
  - **The network after a move between two clusters is looked at.** Step 16 read OK for a VM that ran and had no
    address any more. The check now notes the addresses of the VM, and the last check waits for one: it names
    the new address, or says that the VM runs without its network and why. The table then reads GAPS, and the
    question about the old disk files says to keep them. For a card with a dynamic MAC address the command
    stands there that gives it its old one back.
  - **Azure Local's own VM no longer makes the page of step 16 "not ready".** Every Azure Local has a control
    plane VM. Its line now reads OK and says that it stays where it is.
  - **A VM that a cut-off move had shut down** is not said to be "off before its move" by the next run.
  - **The proof of the file path** counts only for the cluster that it was made with. Between two editions of
    Windows the report does not call the delegation missing any more: VMs move by copy there and need none.
  - **Step 11 takes a node out of the VM placement, and puts it back.** On a real Azure Local system
    Microsoft's command for the first ended with "Access is denied", and the one for the second never ended,
    also not with Ctrl+C: both go on from one node to the other, which a remote session may not do. The tasks
    11.4 and 11.6 now ask for an account that is an administrator of both nodes, and its password (not shown,
    and not saved by the wizard), and run the command as a task of Windows, for 20 minutes at most. Windows
    holds the password while that task is there. The task takes itself away at its end, also when the window of
    the wizard was closed, and Windows removes one that is left, 25 minutes after its start.
    What an earlier try left on the node is cleared first. Without a password the node is paused or resumed all
    the same, and the row says what is open. **With 2.7.0 and earlier, answer no in task 11.4.**
  - **The names of the old cluster are not proposed for the new one.** When step 9 gets another cluster name,
    the OU, the account, the vault and the witness that carry the earlier name are made anew from it.
  - **The plan names the third way out for hard disks:** servers with hard disks next to flash drives can start
    a new cluster when two of them start together (task 9.2). One server alone takes flash drives only.
  - **Step 12 names a node that is paused in another cluster**, in place of saying that none is.
  - **"Remove the old files that earlier moves kept"** worked for a minute and a half without a line. It
    writes each move as soon as it is read, and says so when it did not look at the files.
  - **No password and no sign-in reaches a log of Windows.** A policy can make a server write down what every
    command of PowerShell is given (module logging), in two logs. Four secrets stood readable there: the password of
    another account (steps 2 and 11), the passwords and the key for the vault (step 15), and the Azure sign-in
    for the new server (task 14.9). A method of Windows gets them now, or they go protected; a test reads the
    whole code for it. **2.7.0 and earlier have the fault: UPDATE.md says how to look whether it concerns you.**
  - **Easier to read.** Step 16 writes a heading for each VM ("VM 2 OF 4: <VM>"), and its end names the reason
    for each VM that was not moved. Long lines and tables keep their words whole in a narrow window.
- **23 December 2026: the steps 16 to 18 stand in the order of the work.** Step 16 moves the VMs to the
  new cluster, step 17 takes down the old one, step 18 adds a server. Before, the first and the last of
  them stood the other way round: the notes below this one still use those numbers (step 16 was "Add a
  server", step 18 was "Move VMs to Azure Local"). The marks of the first page are read from the notes of
  an earlier version under the right step, and `-Entry 29` of the launcher starts step 18.
- **21 December 2026: production VMs are seen working, and nothing is deleted without a yes.** The
  owner's rules for moves of production VMs. In step 18 a VM that ran must run again on the node
  that took it, and answer (heartbeat) when it answered before the move, or task V.5 fails; a VM
  that was off is started only after a yes (task V.6); its old disk files stay on the node it came
  from until task V.7, which deletes them, with the folders of the VM there that they leave empty,
  only after the typed word yes and only once task V.5 saw the VM; any other answer keeps them,
  named in the line of the VM and in the record. In step 5 the question "Delete the old disk files
  at the source after each move?" deletes them only after the typed word yes: Enter keeps them now
  (up to 2.5.2 Enter removed them). Every question that removes, turns off or deletes something
  does nothing on Enter.
- **21 December 2026: step 18 moves VMs from Azure Local to Azure Local.** A new step, "Move VMs to
  Azure Local" on the first page, with four tasks that are all real. It does between two Azure Local systems what chapter 1 does between a
  cluster and the loaner: scan both sides, write the report, then move. Task 18.1 installs the cluster
  commands on the loaner when they are missing, after a yes. Task 18.2, the scan, asks which cluster
  the VMs leave and which cluster takes them, reads both from the loaner without a remote session,
  lets the place be chosen by number (a node and a workload volume of the cluster that takes them),
  and judges every VM against that place with the rules of chapter 1: eight lines for the two systems
  and the place, and the lists of the VMs that can move, that can be marked with a warning, and that
  cannot move as they are. Task 18.3 writes all of it as the page `HyperV-Node.cluster-move.html`.
  Task 18.4 lets you mark the VMs and moves them one at a time, each through tasks of its own that
  are explained and asked: check (V.1), out of the care of the cluster it leaves (V.2), the move by
  copy (V.3), under the care of the cluster that takes it (V.4), verify (V.5), start a VM that was
  off (V.6), and its old disk files (V.7). The move by copy is
  the one of chapter 1; its plan can now name two nodes, so the files go straight from one cluster to
  the other and the VM is away once. The record of the step is `HyperV-Node.cluster-moves.json`. The
  first real run, on two lab systems on 21 December 2026: one empty test VM moved from a four-node
  system to a two-node one and was away for 10 seconds; the run back was refused, because the storage
  pool of the four-node system had no room. What that run showed is fixed: a cluster whose own name
  refuses Kerberos (0x80090322) is read through one of its nodes, found next to its name in the
  directory or typed; task 18.4 is left out, and asks nothing, when no VM can move; a VM that the
  directory names a domain controller is marked in the list with a warning that it moves alone and last.
- **21 December 2026: `Setup-AzureLocalCluster.ps1` starts under Windows PowerShell 5.1.** In 2.5.0
  and 2.5.1 the launcher of chapter 2 ended at once there, with a switch or without one:
  `FAILED: Cannot find an overload for "Contains" and the argument count: "1".` and exit code 3. The
  module read which step was meant with a method that the table of a script's parameters does not
  have. The first page of `Setup-HyperVNode.ps1` was never affected: it started every step of chapter
  2 all along, and it is the way around the fault in those two releases. The module now reads the
  names of the parameters from the keys of the table. A test starts the launcher in a real Windows
  PowerShell 5.1, where one is on the computer: without a switch, with `-Step` and with `-Entry`.
- **20 December 2026: task 10.5 writes the plan page.** Task 10.5 was a dry run. It now writes
  `HyperV-Node.plan.html` next to the script, for the people who own the VMs: for every VM of the
  old cluster where task 10.3 placed it in the same run (the loaner or the new cluster), in which
  wave it moves, and at which place in the wave. Wave 1 is the VMs that go to the new cluster, wave
  2 those that go to the loaner, each wave the largest first (by the memory that a VM takes there,
  then by what its disks hold, then by name); from wave 3 on, each domain controller alone, one at
  a time, last. A domain controller is told by its name, as the directory of the domain names its
  controllers; the page lists the controllers whose name no VM has, because a VM that runs one
  under another name is not told. The page carries every line of tasks 10.2 to 10.4, and never
  reads as ready on less than the step read. A VM has a wave only when task 10.3 placed every VM
  whole and the directory named the domain controllers: else no VM has one, and each points to the
  line that says what sets it right. The task asks nothing and changes no server. With it every
  task of step 10 is real.
- **20 December 2026: step 12 hands over the paused node.** Step 12 was a dry run. Task 12.1 now
  reads, without a change, that the node that step 11 paused (its record) is still paused, owns no
  VM and no role that a drain moves, is out of the VM placement, that the other nodes hold the cluster (as task 11.1
  judges it), and that every volume is online; a volume that reads degraded is no gap, because with
  the node paused every volume has one copy less. A line that is MISSING stops the step there. Task
  12.2 reads the service tag of the node, finds the server of the parameters file that carries it,
  and writes under which name that server is reached today; steps 13 and 14 then know it as the
  paused node. Task 12.3 says what stays in the old cluster until step 17. Without a node that this
  wizard paused and that is still paused, every task is left out with that reason. A node of task
  7.6 that answers as another cluster than the one named fails task 12.1, and a service tag on no
  server of the plan, or on two, fails task 12.2.
- **20 December 2026: task 9.4 writes the parameters page.** Task 9.4 was a dry run. It now writes
  `HyperV-Node.newcluster.html` next to the script, for the people who own the addresses and the
  names: every value of the new cluster that the parameters file holds, as task 9.2 shows them, and
  the lines that task 9.3 read in the same run, each OK, MISSING or NOT CHECKED with what sets it
  right. When task 9.3 did not check in this run, the page says so in a line that reads NOT
  CHECKED, and it does not read as ready. The task reads no server and changes none. With it every
  task of step 9 is real.
- **20 December 2026: task 8.7 makes the account of the work an administrator of the servers.** Task
  8.7 was a dry run. It now reads, as task 7.6 does, whether the account of the person who does the
  work is an administrator of this server and of each node of the old cluster that task 7.6 named,
  and may manage that cluster. What is missing is listed above its question, one line per right
  (this server, each node with the name of its old cluster, and the cluster itself), and given after
  the sign-in name of the account is typed: the account goes into the group Administrators of each
  server where it is not one yet, and gets full control of the cluster by an entry of its own only
  when no entry of the cluster gives full control already (to the account, to one of its groups, or
  to the administrators of its nodes). Each change is noted at once in
  `HyperV-Node.rights-given.json`, and every right is read back from the servers and the cluster
  themselves. A server that does not answer or is down, a node that now answers as another cluster
  than the one task 7.6 named, and a cluster that refuses the account by an entry each stop the task
  before its question. For one account that gives the rights and does the work the task is left out,
  and the lines of task 7.6 then name an administrator of the servers instead of step 8. The page of
  task 8.3 says what this task gives, under "On the servers".
- **20 December 2026: task 7.7 reads the other requirements of the work.** Task 7.7 was a dry run.
  It now reads, and changes nothing: that the tools of the work are on this server; that this server
  reaches each node of the old cluster (port 5985), each iDRAC of the plan (on its port: 443 unless
  the plan names another) and the addresses of Microsoft's list for the region that can be tried by
  address and port (behind a proxy none: task 13.4 reads the way through it; the rows that cannot be
  tried are counted in the line); that its clock is at most 60 seconds off the first time server of
  the parameters that answers; and that the install image the parameters name is there, named as
  Microsoft's deployment media, and 4 GB or more. Its six lines stand in the page of step 7 under
  "Other requirements". What cannot be read, and what is not named yet (the old cluster before task
  7.6, the iDRACs, the time servers and the image before step 9), reads NOT CHECKED, never MISSING,
  and the line says why, or which task or step names it. With it every task of step 7 is real, so
  task 7.8 writes its page in every run of the step, also when the tools were declined; the page
  does not read as ready until steps 7.6 and 9 have run.
- **20 December 2026: task 14.9 does not wait for a registration that does not come by itself.** When
  Microsoft's command first brings the system to the version of the deployment, the server restarts
  for that update, and afterwards the registration does not go on by itself: Microsoft says to run
  the command again after the restart. The task waited up to 90 minutes for it all the same. It now
  reads the build of the system before the command, and ends its wait at the first look that reads
  that one state: the update installed and its new build up, the start script done with its
  registration not begun, and no agent of Azure Arc. It then fails with both builds and the way on:
  answer r, and Microsoft's command runs again; choose the version that is installed, and the
  registration runs. Every other state is waited for as before, a registration that goes on by
  itself after the update included. When the build cannot be read before the command, the task says
  so and waits as before. On a lab server the task had waited out its 90 minutes in that state.
- **19 December 2026: task 15.3 waits for Azure's four extensions after it adds the server.** On the
  lab, Azure installed the four extensions that Azure Local needs (LcmController,
  DeviceManagementExtension, TelemetryAndDiagnostics, EdgeRemoteSupport) within six minutes of the
  server's device record, and refused a plan sent before they were in: "Mandatory extensions not yet
  installed". Task 15.3 now waits after the device record until Azure lists all four as Succeeded,
  writing one line with its time and their states at every look, and only then makes the record of
  the cluster and sends the plan, as the order of Microsoft's template waits for the device record.
  A read of the extensions that fails is said with its time and looked at again, up to the limit
  of reads that may fail in a row. An extension that failed (said with its server on a line of its
  own), reads that keep failing, or four that are not in after 30 minutes, fail the task before
  the record of the cluster is made, each with a short reason that fits one line of the console
  (S-FORM-23, now in its own test file).
- **19 December 2026: task 15.3 adds the registered server and begins Azure's validation at once.**
  The registration of task 14.9 installs no extension of Azure Local on the server: Azure installs
  them once the server is added to a cluster. Task 15.3 waited for those extensions first, and so
  waited for something that never came. It now reads that the server is registered in the resource
  group and connected, that it holds its roles, that the vault holds the two secrets and that six
  addresses are free, and waits for nothing else. In the order of Microsoft's create-cluster
  template it adds the server (its device record, edgeDevices/default of the kind HCI, made when it
  is not there and noted in the record of what was made), makes the empty record of the cluster,
  and sends the plan in validate mode. Azure then installs its extensions and runs its own
  validation. The separate check of the server that the portal asks for is no longer sent: the
  template sends none, and Azure's validation reports what it finds (S-FORM-11, S-FORM-12 and
  S-FORM-23).
- **19 December 2026: every wait on Azure and every command of Microsoft show what happens, live.**
  The watch of a validation or a deployment writes one line at every look: the time in UTC, the
  minute of the watch, what Azure says, how many parts are done and which run now (S-FORM-24). The
  watch of the registration of task 14.9 writes one line at every look as well: the state that
  Microsoft's start script reports with its parts, the update of the system while it runs, and the
  agent of Azure Arc. The lines that Microsoft's own commands write (the registration of task 14.9,
  the tool of task 15.1) are shown as they come, each after "Microsoft:": a menu or a question of
  such a command is never hidden again (S-NEW-14, S-FORM-1). A look that gets no answer says so,
  never the state of an earlier look. No line is longer than the console allows: a Command line
  that would be falls back to a shorter text, and the Command of task 14.9 no longer names the
  example server.
- **19 December 2026: tasks 14.6 to 14.9 sign in to the new system under a name of that system.**
  They reach the new system as its local administrator. The wizard gave the bare name
  "Administrator". A server that runs the wizard and is a member of a domain sends a bare name
  with its own domain, and the new system, which is in no domain yet, refused it: "Access is
  denied", with the right password. The name is now said with the planned name of the new
  system before it, and is taken as an account of that system, before and after the system
  joins a domain. Task 14.7 also no longer shows the warning that Windows prints about cluster
  commands in a remote session, when it reads whether the system is a node of a cluster.
- **19 December 2026: a new system calls the wizard from its planned address.** At the end of the
  install the new system calls the wizard (the sign of life that ends task 14.5), and the wizard
  takes that call from the planned address of the server alone. A server often has a second port
  on the management network, and that port gets an address of its own by DHCP. Windows then chose
  that address for the call: on the lab thirty calls were dropped without an answer, and task 14.5
  waited although the new system was up, under its name and at its address. The call is now made
  on a connection that is bound to the planned address, so it leaves from that address whatever
  other addresses the server has. The log of the first start (C:\Windows\Temp\azl-first.log on the
  new system) names the address a failed call was sent from.
- **19 December 2026: task 14.4 uses the server of the image of its own version after an update.**
  The two small pieces of C# of the install (the server that hands the image to the iDRAC, and the
  writer of the image) are compiled by PowerShell, and a compiled class stays in its window until
  the window is closed. After U (Update) the wizard is started again in the same window, and it used
  the class of the older version by its name: on the lab the probe of task 14.4 reached this server
  and was answered by the server of the version before, which knew no probe, so the task said that
  the iDRAC did not ask for the file. Each piece is now compiled under a name that carries the start
  of the SHA-256 of its source: a newer version gets a class of its own, in the same window. A
  window that holds the older class needs no closing.
- **19 December 2026: tasks 13.1 and 14.3 count VMs in any language of Windows.** Both read the
  VMs of a server from Hyper-V. They counted the entries whose caption is "Virtual Machine", and
  that caption is in the language of Windows: a server in another language would have shown no VM
  while it had some. A VM is now an entry whose name is a GUID; the entry of the server itself has
  its computer name. Task 14.3 also tells a broken remote call from a shutdown that Windows was
  told to do: its row no longer says "after Windows was told to shut down from inside" when the
  call broke before it got there. A server that went off meanwhile (during the question, or
  before a second try) gets no request from task 14.3 (its iDRAC would refuse a shutdown of a
  server that is off), and what was read of its system is still kept for task 14.5. The script
  that shuts Windows down from inside is now run by the tests, as a copy whose call of shutdown is
  replaced; a copy that uses any command, method, type or variable beyond the few it needs is never
  run.
- **19 December 2026: task 14.4 proves that the iDRAC reaches this server before it builds the
  image.** On the lab the iDRAC of the server could not reach the server the wizard runs on: the
  network between them let nothing through, although the port was open on this server. The task
  learned it only after the five-minute build, from a request that got no answer in 30 seconds,
  and the iDRAC's own reason never showed. Now, before anything is built, the iDRAC is offered a
  file of this run that is not there; this server sees the request, which proves the way in
  seconds. Without it the task fails within about forty seconds and builds nothing: when the iDRAC
  gave no answer in time it names the iDRAC, the address and the port that the network must let
  through; when the iDRAC refused the offer itself (virtual media without its licence or detached, a
  drive in use) it shows the iDRAC's own words instead of blaming the network. The iDRAC's answer
  to the real image is waited for three minutes, so that its own reason shows.
- **19 December 2026: task 14.3 shuts a server down from inside when its iDRAC cannot.** On the
  lab, a server that was read with no VM and no role of a cluster did not act on the request of its
  iDRAC for ten minutes: a person was still signed in to it, and its screen was locked. The task
  now asks for the service tag once more, and then tells Windows through the same remote session to
  close its programs, sign out who is signed in and shut down (shutdown /s /f): a shutdown as from
  Windows' own menu, never a power cut. Without that second tag nothing more is done, as before.
  Ten minutes go by between the read and that shutdown, so the server first proves again, inside
  the same remote call, that it has the typed service tag and no VM: a server that does not is not
  shut down, and the task fails with the reason. A remote session that breaks as Windows goes down
  is said and is no failure: the power of the server decides. A second try of the task starts
  clean. On the lab the server did act on its iDRAC the second time, so this way was not needed
  there: it is proven by the tests, not yet on a real server.
- **19 December 2026: task 7.1 also installs the Group Policy commands.** Microsoft's tool that
  prepares Active Directory (task 15.1) makes its unit block the policies from above with the
  commands of the Windows feature GPMC. On a server without them it stopped halfway on the lab,
  and nothing was made. Task 7.1, the first task of chapter 2, now reads and installs GPMC with
  the other tools after its one yes, and task 15.1 is left out with that reason, before any
  password is asked, while GPMC is missing. Every command that chapter 2 runs on this server was
  counted again: with Hyper-V, which chapter 1 sets up, these nine tools (six modules, three
  Windows features) are all that a later step needs here. What a step runs on a node of the old
  cluster or on the new server comes with the system there.
- **18 December 2026: step 10 makes its sums for real.** Tasks 10.1 to 10.4 were a dry run.
  Task 10.1 now asks which cluster is the old one and which node is freed first (a node that
  this wizard paused is taken without a question), and reads every node, this server with its
  data volume (the one that chapter 1 moves VMs to; never the Windows drive), and the server
  that starts the new cluster with its data drives. That server is server 1 of the parameters,
  which starts the new cluster alone: it is the freed node when that node carries the service
  tag of server 1; else it is server 1 under the name that task 13.1 keeps for it, and it is
  proven by its service tag before a figure of it is used. Parameters that start the new cluster
  with more than one server are not summed in this version: those lines read NOT CHECKED. A node
  that is down, and that this wizard did not pause, is named, and no sum that would miss its VMs
  reads OK. The VMs of Azure Local itself (the Arc resource bridge, AKS) are left out of every
  sum, as in chapter 1, and named, so that the guess by their name can be checked; the VMs of a
  first server that is no node of the old cluster are counted.
  Gate A places the VMs of the node as step 11 does. Gate B holds every VM of the old cluster
  against this server and the first server together, with the sums of the moves of chapter 1:
  the memory of the VMs that run plus 2 GB, 4 virtual processors for each logical one (judged
  only when VMs that run add some), what the disks hold plus 5 percent plus 10 GB. It then places
  every VM whole on one of the two, the largest first by memory and then by disk space, with 2 GB
  of memory and 10 GB of disk space kept free on each, because a move carries a VM whole; a VM
  with more virtual processors than a server has logical processors does not go there. It says
  MISSING only where no placement can exist (a VM that fits on neither server alone, or sums that
  the two cannot hold), and NOT CHECKED when no placement was found but one may exist. A VM whose
  disks could not be read, or that has a disk that a guest cluster shares, is named with the
  reason (a guest cluster moves as a whole and is decided by hand). The first server gives its memory less 8 GB for its own system, and its flash drives as
  a two-way mirror less 250 GB for the infrastructure volume. The sums are a best case: they hold
  nothing back for the Arc resource bridge of the new cluster or for the repair reserve of its
  storage. Task 10.4 holds its data drives against Microsoft's rule for a system of one machine
  (one drive type, NVMe or SSD; two or more drives of 500 GB or more; no hard disk), so that a
  server that Microsoft's checker will refuse ("Expected all flash") is known before it is
  installed. The drives are those of the server's own storage node, found by its exact name and
  read in the view of it that names the most drives, each once, without the disk that the system
  started from, without USB or virtual disks, and without disks reached over iSCSI or Fibre Channel. A drive that says it is a hard disk is one on any bus; a drive behind a
  RAID controller, on another bus, or one that does not say what it is, is not known, and never
  makes a line OK or MISSING. A sum that does not fit, or that could not be made whole, stops
  nothing in this step: the row reads GAPS, and the step that depends on it judges it again
  before it changes anything. What could not be read is NOT CHECKED, never OK, and each such line
  says what to do for its own reason. Task 10.5, the plan page, is still a dry run.
- **18 December 2026: step 7 reads the rights on the servers.** Task 7.6 was a dry run. It now
  asks which cluster is the old one, keeps that answer in the parameters file, and reads three
  things for the account of the person who does the work: that it is an administrator of this
  server, that it is an administrator of every node of the old cluster, and that it may manage
  that cluster. An account counts when it is in the group Administrators of a server itself or
  through one of its groups of the directory. The group Administrators of one computer is never
  taken for that of another: the entry by which a cluster lets the administrators of its nodes
  manage it counts only for an account that was read as an administrator of one of its nodes.
  What cannot be read is NOT CHECKED, never OK and never MISSING, and the step reads on: a node
  that is down or does not answer, an old cluster that was not chosen or that refuses the
  account at the console, and an account that Active Directory does not have (nothing is asked,
  read or written for it). A right that is missing names who gives it. Task 8.7, which will
  give these rights, is still a dry run: the line then names an administrator of the servers,
  and promises nothing of step 8. The task changes nothing, on no server; its three lines stand
  in the page of step 7. In a run on real servers it read this server and both nodes in under
  a minute.
- **18 December 2026: steps 7 and 8 write their pages.** Two tasks that were a dry run do their
  work now, and both only write a page next to the script. Task 7.8, the result, writes what
  step 7 read in the run to `HyperV-Node.rights.html`: who does the work and where, and every
  line of the tools, of the subscription, of the roles in Azure and of the right in Active
  Directory, each OK, MISSING or NOT CHECKED with what sets it right. Every task of the step
  that judges something has its part in the page: a part that no task read in the run, and a
  part whose task is still a dry run in this version (the other requirements), stands in it
  as NOT CHECKED. So the page reads as ready only when all of
  step 7 was read and is OK, and in this version it does not. Task 8.3, what you are about to
  give, makes the reads of step 7 again for the two accounts before a right is given, and
  writes `HyperV-Node.rights-to-give.html`: every right with where it holds, what it lets the
  account do and which step needs it, what is there already, and what the step does not give.
  It is the page for the people who must agree. A right that could not be read is NOT CHECKED:
  the task then never says that there is nothing to give, and the step ends there, because no
  right is given on a list that is not whole. For one account that gives the rights and does
  the work, a right in Active Directory that is missing is named and not given: step 8 gives
  that account no right there, and the page of step 7, the list of step 8 and its last task
  all say that an administrator of the domain gives it. Each right is still given by its own
  task, after its own question, and is read back. Still a dry run in these two steps: the
  other requirements (7.7), and administrator on the servers (8.7). The texts of step 8 no longer promise a way back that this version does not have: the
  wizard does not take a right back itself yet. Everything it made or gave is in
  `HyperV-Node.rights-given.json`, each with the id that Azure gave it or its entry in the
  access list, and an administrator removes it by that record. Also set right: the sum of step
  11 that places the VMs of a node rounded the free memory of the other nodes to whole GB in
  Windows PowerShell, so a VM could read as fitting by half a GB that was not there.
- **18 December 2026: a step that its own check stopped is not "stopped by you".** In a run on
  real servers the first page said "stopped by you" for step 11, though nobody had stopped it:
  its first task had read that the VMs of the node do not fit on the other node, and ended the
  step there. The steps of chapter 2 now tell the two apart, as the steps of chapter 1 do: a
  step that an answer stopped reads "stopped by you" (or, as before, "has dry-run tasks" while
  the step still has tasks that are a dry run); a step that a check of one of its tasks stopped
  reads "not complete", and the line of that task says what the check found ("STOP checked:
  ..."). A step whose question nobody could answer ends with exit code 1, not 2; the first page
  keeps what it showed before, because such a run writes no note. The last line of a run with
  exit code 1 now names the STOP line too: "see the FAIL, WARN or STOP line".
- **18 December 2026: the switch report is written for Azure Local.** The page
  `HyperV-Node.switch-<server>.html` now has three parts. What every port hears, as before.
  Then "What the switch must be set to for Azure Local": every setting of a top-of-rack switch,
  with the values of this plan: the storage VLANs (one on each switch, tagged, with no address
  on the switch), the ports to the storage adapters, the largest frame (9216), priority flow
  control for the storage priority only, the shares of a port (storage at least 50 percent, the
  heartbeat of the cluster 1 percent at 25 Gbps or more and 2 percent below), congestion
  notification, what LLDP must say, and the Dell switches of Microsoft's list with their first
  version. The settings are Microsoft's, copied into the kit with the day they were read. Then
  "What each port heard from its switch, against these settings": one row for each setting of
  each port: OK, NOT AS STORAGE NEEDS, LOOK, OLDER THAN THE LIST or NOT SAID. For this the
  wizard now also reads the VLANs that a switch names and the share it gives each priority. A
  setting that a switch does not say is NOT SAID, never OK. A share counts only when the storage
  has a class of its own: a switch on which nothing is set gives all traffic one class, and
  that is not a share of the storage. The switch itself reads OK only when it names a model of
  Microsoft's list and a version that is not older than the list's. The same storage VLAN on
  two switches is for a person to weigh. The rows have a line of their own, so the page reads
  ready only when every row reads OK. Where the plan names no switch for the storage (it goes
  over cables between the servers, or the cluster has one server), nothing is asked of the
  switch for it. What a switch sends never stops the task. **The
  page prints no command of a switch**, and the wizard signs in to none: the commands are the
  maker's, and the page names Dell's guide. The part about the switch stays optional.
- **18 December 2026: after the install the wizard names the drivers that are missing.** A
  system from Microsoft's image answers without the maker's drivers. Task 14.8 now shows, after
  its lines, every device that Windows cannot run, by name, with what Windows says of it (no
  driver is installed, and so on) and whose device it is; and the driver of every network
  adapter and of the Intel chipset: who gave it, its version, its date. A new line, V-7, reads
  MISSING when a network adapter runs on the driver that came with Windows: Azure Local takes no
  such driver, and its validation stops on one hours later. **This version installs no
  driver.** Lines V-5 and V-7 point to the maker's page, Dell's support matrix for Azure Local
  (one page for the 14G, 15G, 16G and 17G servers and their drivers,
  `https://dell.github.io/azurestack-docs/docs/hci/supportmatrix/`): download the drivers
  there, install them on the server by hand, and choose the step again. Drivers that cannot be
  read are NOT CHECKED, never OK. The task writes all of it as **the drivers report**,
  `HyperV-Node.drivers-<server>.html` next to the script, for the person who fetches the
  drivers: lines V-5 and V-7, every device in error, every network adapter and the chipset with
  their driver, and the address of the maker's page. The page reads ready only when the drivers
  were read and are right.
- **18 December 2026: the firewall report is written for the people of the firewall.** The
  page `HyperV-Node.firewall-<server>.html` now has three parts. The lines of the way to Azure,
  as before. Then "What the firewall must allow": the rules for this cluster, with the
  addresses of the plan as the source (every server and the six addresses of the cluster's
  services), the two lists as the destination with the ports their rows name, no inspection of
  HTTPS on the way, the time service, the ports between the servers, and what holds for a
  proxy. Then "Every address, with its port and its answer": one row for every row of
  Microsoft's list for the region and of the maker's list, with the line it belongs to, what it
  is for, when it is needed, the address, the port, and what the server got when it tried:
  answers, DOES NOT ANSWER with the reason, or not tried and why (a star or a placeholder
  stands in it and the firewall must allow it; the server goes out through a proxy). A row that
  was not tried is never written as one that answers. The list of tasks of step 13 now says of
  task 13.6 that it writes files of its own, not that it reads.
- **18 December 2026: the assessment ends with reports.** Step 13 has a sixth task, "The
  reports". It writes what the tasks of the step read in that run as pages next to the script,
  one set per server of the plan: `HyperV-Node.readiness-<server>.html` (the hardware and
  Microsoft's own checker, every check with its result and what the checker says),
  `HyperV-Node.firewall-<server>.html` (the way to Azure, line by line, with the two lists and
  their dates) and `HyperV-Node.switch-<server>.html` (what every network port hears, and what
  the switch says). Each line reads OK, MISSING or NOT CHECKED, with what was found and what
  sets it right; the page opens with the verdict. A page is written for what was read: the part
  about the switch is not mandatory, and a run that leaves it out gets no page about it. The
  readiness page has two parts: when only one was read, the other stands in it as a line that
  reads NOT CHECKED and the page reads open, never ready. The task reads no server and changes
  none.
- **18 December 2026: the time servers are asked once, in step 9.** A new server needs a time
  source before anything else: Azure and Active Directory refuse a server whose clock is off.
  Until now the wizard asked for it in the middle of step 14 and proposed the DNS servers. Now
  task 9.1 reads the clocks of the domain from its directory (the domain controller with the PDC
  emulator role first), task 9.2 asks "The time servers" with them in [brackets] (other names or
  addresses can be typed), the parameters file keeps them (`network.timeServers`), task 9.3 asks
  each one for the time and says which does not answer (line P-11, eleven lines now), and task
  14.6 gives them to the new system without asking again. A parameters file of an earlier
  version names none: task 9.3 then says so, and task 14.6 still asks as before.
- **17 December 2026: the dry-run page, the pictures and the step 5 screens show the wizard of
  today.** The thirteen stored runs are captured again from the code as it is now: the first page
  with its helpers and two chapters, step 1 with ten tasks (1.9 is the operating system of the
  test VM, 1.10 the verification), step 2 with the validation of the account (2.2a), and step 5
  with the proof of the path as it is done today: a test VM is made in the cluster (T.1) and
  moved to this server by the tasks of every move (I.1 to I.5). `DRY-RUN.html`, the three
  pictures of this README and the step 5 screens of `WIZARD-MOCKUP.html` are built from these
  runs, and the two end-to-end test files compare them with the code again (16 tests that had
  gone stale since version 2.1.1 pass). In the scenario the operator installs the system of the
  test VM himself: the stand-in ISO holds no Windows image, so the page does not show task 1.9
  at work. The first page and the screens of steps 1 to 4 in the mock-up are still the older
  hand-made ones.
- **17 December 2026: the deployment guide speaks the names of today.** Its sixteen units are now
  stages, so that a step is a step of the wizard and nothing else; a task is a task; the first page
  and its keys are the ones of today (D for the storage helper, S for the settings, T and P for the
  test VM, F for the fixes); and its part on chapter 2 lists the steps 7 to 17 as they are built.
- **17 December 2026: start over, in the settings helper.** `S` on the first page now also asks
  "Start over: show every step as not run yet?". After a yes what the wizard keeps next to the
  script (notes, answers, parameters, records, reports; not the logs, which stay) is copied
  into a dated folder next to the script, each copy is proven by its SHA-256, and the notes on the
  steps are taken away; the questions are asked again with the values of today as proposals. It is
  for a run that is done once more from step 1. No record of a change is lost, and no server is
  touched.
- **17 December 2026: step 15 is whole: the formed cluster is verified (tasks 15.5 and 15.6).** Task
  15.5 reads seven lines, each OK, MISSING or NOT CHECKED: in Azure, the deployment says Succeeded,
  the cluster is connected, its place for VMs and its bridge to Azure are there; on the server, every
  node is up, the pool and every volume are healthy. A line that could not be read is never taken
  for a good one. Task 15.6 reads the volume for the workloads that Azure made at the deployment and
  the virtual switch for the VMs, and keeps both in the parameters file for the move of the VMs. It
  makes nothing on the cluster. Every task of step 15 now does its work for real.
- **17 December 2026: step 15 validates and deploys (tasks 15.3 and 15.4).** Task 15.3 reads the
  ports of the new system and asks which of them carry management and the VMs, and whether two
  carry storage through switches. It reads that all a deployment needs is there (the roles, the two
  secrets, Azure's extensions on the server, six free addresses), lets Azure check the server as its
  portal does, makes the empty record of the cluster, and sends the deployment settings in validate
  mode, in the shape of Microsoft's own template. Each part of Azure's validation is shown as Azure
  reports it, and what Azure refuses in Azure's own words. Task 15.4 sends the settings that Azure
  validated, unchanged, in deploy mode, on the typed name of the cluster, and watches the
  deployment: Azure reports it as one part with about fifty parts of its own, and each is shown when
  it starts and when it ends. A window that is closed does not stop Azure: the task finds the
  deployment again, and a yes to watching never sends one. In this version a cluster is formed from
  one server, without a witness; more servers join in step 16.
- **17 December 2026: step 15 begins: the directory and Azure (tasks 15.1 and 15.2).** Task 15.1
  lets Microsoft's own tool make the unit of the new cluster and its deployment account, and reads
  them back. Task 15.2 makes in Azure what Microsoft's template for a deployment makes: the vault,
  its two secrets, three roles for the identity of each server and one for Azure Local's own
  service. Each password is proven before it is stored: Active Directory takes the one, the
  server takes the other. The directory now comes before Azure, because the account must exist
  before its password is kept. Task 7.1 installs one more tool of Microsoft for it.
- **17 December 2026: one naming for the whole wizard.** A chapter has steps and a step has tasks:
  no screen says "phase" or "entry" any more. The steps are numbered straight through, chapter 1 as
  1 to 6 and chapter 2 as 7 to 17 (they were 20 to 30), and a task carries the number of its step
  (27.3 became 14.3). The first page shows three groups: the helpers under letters (R, D, T, P, F, S,
  L, U, I, X), then chapter 1, then chapter 2, and every step line says how its last run ended. The
  notes of an earlier version are read under the new numbers. `-Step` names a step on the command
  line (`-Phase` still works for chapter 1, and `-Entry 20` to `30` for chapter 2). `DRY-RUN.html`, the three pictures of this
  README and the step 5 screens of the mock-up followed on the same day (see above); the other
  screens of `WIZARD-MOCKUP.html` still carry the earlier names.
- **17 December 2026: the registration with Azure Arc (task 14.9).** Microsoft's own command runs
  on the new system with the sign-in of the wizard's window; the task waits until the server says
  that it succeeded, and reads in Azure that the machine is connected. That command does not fail
  aloud, so its end is never taken for a success.
- **17 December 2026: the tasks in the new system (14.6, 14.7, 14.8).** The first settings as
  Microsoft's page orders them (Windows Update locked, remote management encrypted only, the time
  sources), the clearing of the data drives after the typed service tag, and a verification in six
  lines. The clearing moved here from step 13: Microsoft clears the drives after the install and
  before the registration. For a paused node the old cluster is read first, and nothing is cleared
  unless its volumes are online on its other nodes. Chosen again after an install, the step leaves
  the install tasks out and goes on in the new system. After the clearing the disk of the system is
  read again and must be as it was before. A system that started from another disk than the boot
  mirror loses its note "installed", so choosing the step again installs the server again.
- **17 December 2026: the install through the iDRAC (tasks 14.3, 14.4, 14.5).** The old system is
  asked to shut down. The install image of the server is built on the loaner: Microsoft's image, an
  answer file that names the boot mirror, a script in its installer that proves and cleans that disk
  before Windows Setup, and a first-start script. It is offered to the iDRAC as a virtual drive, over
  one port that is opened for the iDRAC and the new address alone. The server starts once from it
  and is watched from outside, with a picture of its screen every minute, until the new system calls
  under its planned name. When the step ends, the image, which holds a password, is deleted and the
  port is closed. The password of the local administrator must be as Azure Local wants it: 14
  characters or more.
- **17 December 2026: step 13 in the order of the work**, with the readiness check before the way
  to Azure and the data drives last. A node of a running cluster is prepared only when this wizard
  paused it and its cluster says so.
- **17 December 2026: step 11 is real, and step 12 says what Azure Local allows.** The pause with
  drain, the VM placement, the verification and the resume are done by the wizard. Step 12 no longer
  takes the node out of its cluster: it stays paused there.
- **17 December 2026: step 16 adds a new server to an existing cluster**, its second, its third and
  so on, and reads that cluster first.
- **16 December 2026: the server before the install.** The way to Azure through the firewall
  (Microsoft's checker and the addresses of the region), the cables read by LLDP, the mirror of the
  boot card and the firmware of every part read through the iDRAC.
- **16 December 2026: the start of chapter 2.** The first page in two chapters with marks, the kit
  that carries chapter 2, and steps 7 to 9: the tools, who and where, the Azure subscription, the
  rights in Azure and in Active Directory, and the parameters file.

## What is in the box

The zip `HyperV-Node-Setup-<version>.zip` holds one folder, `HyperV-Node-Setup`, with exactly what
the server needs:

| In the zip | What it is |
| --- | --- |
| `Setup-HyperVNode.ps1` | The wizard: start this one |
| `HyperVNode/` | Its code, as a PowerShell module of small files, and `HyperVNode/Parts.psd1`, the list of those files |
| `AzureLocalCluster/` | Chapter 2 (the new cluster): its code and the tasks of its steps 7 to 18, and `AzureLocalCluster/Parts.psd1`, the list of its part files. It stays next to `HyperVNode/`: the first page starts its entries from there |
| `Setup-AzureLocalCluster.ps1` | Chapter 2 alone, without the first page. A task of chapter 2 is real or a dry run: a dry task shows what it will do and asks its question, and changes nothing. Which tasks are real is in "Chapter 2" above |
| `Update-HyperVNode.ps1` | Puts this version into the folder of the wizard you already use, and keeps what the wizard saved there (way 2 above) |
| `HyperV-Node.example.json` | The settings as a file, for a run without the questions |
| `REPORT-TEMPLATE.html` | The page of the sizing report: the wizard fills it; keep it next to the script |
| `GUIDE.html` | The guide, task by task: open it in a browser first |
| `WIZARD-MOCKUP.html` | Every screen of the wizard, to look at before the first run |
| `DRY-RUN.html` | Every screen of every task, as the real code prints it on a stand-in server |
| `DEPLOYMENT-GUIDE.md` | Chapter 1 one stage at a time, as the wizard works in this version: read it where it differs from the pages above |
| `REPORT-SAMPLE.html` | A sample of the sizing report, made with a made-up cluster |
| `LICENSE` | The licence (MIT) |

The repository holds the same files and what makes and checks them. The tests, the tools, the
sources of the pages and this README are not in the zip.

| In the repository | What it is |
| --- | --- |
| `HyperVNode/` | The module: `Start` (first page, steps), `Flow` (the task engine), `Steps`, `Setup`, `Storage`, `Network`, `HostRole`, `VM`, `Cluster`, `Move`, `Scan`, `Report`, `Readiness`, `Settings`, `Wizard`, `UI`, `Core` |
| `AzureLocalCluster/` | The module of chapter 2: `Start` (its own page), `Flow` (how a task is shown and asked), `Steps` (one data file per step, `Step7.psd1` to `Step18.psd1`), and one folder for each subject of the real tasks (`Tools`, `Who`, `Subscription`, `Give`, `Parameters`, `Server`, `Firewall`, `Cables`, `Idrac`, `Install`, `Drain`, `Cluster` and others). How a line is written, a question asked and a task logged is the code of `HyperVNode/`, loaded from there and not copied |
| `tests/` | Pester tests by subject, with every Windows cmdlet stubbed and a stand-in server, so they run wherever PowerShell 7 runs |
| `tools/` | `Test-CodeRules.ps1` and `Test-SourceRules.py` check the code rule; `Test-MockupRuns.py` checks that every console line of the step 5 screens of the mock-up is a line of a stored run; `build_readme_pictures.py` builds the pictures of this page from the stored runs; `build_release.py` makes the release zip, and `build_release.py --parts` writes `HyperVNode/Parts.psd1` and `AzureLocalCluster/Parts.psd1` (run it after a part file is added or removed) |
| `source/` | The sources of the four pages, `guide/`, `report/`, `mockup/` and `dryrun/` (with the stored runs in `dryrun/runs/`), and their build scripts `source/build_*.py`; `readme/pictures.json` names the lines of each picture of this page |
| `docs/FLOW-CHARTS.md` | The flow charts: the whole way, a run of step 16, one VM, and what to do when something stops |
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
  [CONTRIBUTING.md](CONTRIBUTING.md)). The dry-run page, the step 5 screens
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

**2.9.0: a VM is copied while it runs, and is off for about a minute**

- **Option B of step 16: a VM is copied while it runs.** Up to now a VM was off for as long as its copy took: 47 minutes for
  127 GB in our lab. In option B (task 16.5) it runs on while its disks are copied, and is off only for its last changes. Six
  moves of Windows VMs with 23 and 27 GB on real servers, two of them in one run: off for 36 to 62 seconds. A VM that writes
  a lot while it is copied is off for longer, and the question says for about how long. You mark the VMs, they are copied one
  after the other without a question, and then you say for each when it is cut over.
- **When something fails in a cut-over, the VM is started again where it was,** and the copy is taken away. That happened once in
  the lab, and the VM was back after 33 seconds.
- **Option A, the move by copy, is as it was** (task 16.4). Answer `n` there, and option B is asked next.
- **Step 16 refuses to run on a node of one of the two clusters.** A move from there went wrong at its end.

**2.8.1: one yes for a whole list of VMs, and a first page that says done only for what was done**

- **One typed yes can move all marked VMs (step 16).** Up to now somebody had to answer four or five questions for each VM, for
  days with large ones. Once the step has moved a first VM from the one cluster to the other with every question, it offers one
  yes for the whole list. A table says from about when each VM is off and for how long. The VMs then move one after the other,
  each checked right before it is shut down. The run stops at the first VM that fails, or that comes back without its network
  or its cluster role. That yes never deletes an old disk file, starts a VM that was off (unless an earlier run of the step took
  it down), turns a VM off that takes no shut-down, or moves a VM that the directory names a domain controller. S in the window
  ends the run after the VM that is moving.
- **A VM that ran does not stay off because one thing went wrong once (steps 5 and 16).** When it cannot be started again, at its
  old place after a copy that failed or at its new one, the order is given again every minute: for some minutes with a person
  at the window, for three days in a run with one yes. It is never started while one of the same id or name runs elsewhere. In
  step 16 a VM gets an hour to shut down, and six hours in such a run, for its updates.
- **The network of a VM that answers no ping is looked at too (step 16).** Before and after the move the wizard tries whether it
  takes a connection on one of six ports. When it did neither before, its line says that its network is not proven.
- **Step 16 works alone, on any server that is a node of neither cluster.** It needs no step before it. On a node of one of
  the two clusters 2.8.1 did not stop you, and a move went wrong there; 2.9.0 stops. When a server lacks the commands of
  Hyper-V, because it is no Hyper-V host, task 16.1 installs them after your yes, as it does with those for clusters.
- **Step 16** read `done` when its list was opened and left without a mark, and when VMs were there and none of them could
  move as it is. It reads `not complete` then.
- **The helpers D, F and C** could read `done` for a RAID drive that nobody made, for a fix that failed before another one was
  looked at, and for a catch-up whose question was answered with no. **U** could read `done` for an update by an older
  version that broke off. A look at a list changes nothing now of what was done before it.
- **Old disk files stay in sight (step 16).** When the server that held them is a node of the new cluster by now, and does
  not have them, they are still named on the old cluster, and the move is not called settled.
- Everything else is as in 2.8.0.

**2.8.0: the wizard goes on from a cluster that was built without it, and moves large VMs faster**

To put this version into the folder you use, see "Update from an earlier release" above, or
[UPDATE.md](UPDATE.md). That page also holds the
way from an old cluster to a new one that is there already, step by step.

- **New: letter C on the first page, "Catch up".** For a new cluster that was built without this wizard, in the
  portal of Azure for example. It reads the new cluster, the old one and this server, shows what is done and what
  is left, says whether the new cluster has room for every VM that is still to move, and takes the real names and
  addresses over after your yes. The steps after it then work as if the wizard had built the cluster. It changes
  no server.
- **The first page shows which helpers ran.** Each one that was used says when that was and how it ended, with the same
  marks as the steps.
- **A move by copy takes less time (steps 5 and 16).** Between two servers of the lab, over one port of 1 Gbps:
  94 MB a second for the copy and 102 for reading it back, where it was 59 and 96. For 12 TB that is about a day
  less. Every copy is still read back and compared by its SHA-256.
- **You see how long each VM will be off (step 16)**, by the moves between the same two clusters that this server has
  made. So move one small VM first.
- **No VM is overlooked (step 16, line X-9).** A VM whose cluster role was stopped is in no list of Hyper-V. The scan
  names it now.
- **The server that you freed for the new cluster leaves no open line (step 16, line X-3).** The old cluster still lists
  it as down. When both clusters name the same service tag for it, the line says which server it is by now, also when
  it has the same name in both.
- **Step 5 asks which cluster you mean** once a new one is noted: the VMs of this server can go straight to the new
  cluster.
- **A no settles step 2 when no move needs it.** Between Windows Server and Azure Local VMs move by copy, and the
  rights of step 2 are not used. Answer its question with no: the first page marks it as not needed, says why, and
  counts it apart from the steps that ran.
- **Step 17 begins its work, and takes nothing down yet.** It proves that nobody needs the old cluster any more, and
  lists what it leaves. The tasks that take something away are a dry run.
- **Step 18 compares a server with the cluster that it is to join, and does not join it yet.** Azure has no way back
  from a join, so its tasks come once a run on real servers has shown them.
- **The last three steps stand in the order of the work:** 16 moves the VMs, 17 takes down the old cluster, 18 adds a
  server. Up to 2.7.0 step 16 was "Add a server" and step 18 was "Move VMs to Azure Local". The marks go with their
  steps.
- **Repairs that matter if you run 2.7.0 or older.** Each is told in full above, under 23, 24 and 25 December 2026:
  - Task 11.4 could end with "Access is denied" and leave the paused node half taken out of the VM placement of
    Azure Local. With 2.7.0 and older, answer no there.
  - After a move that was cut off, a second copy of the same VM could be started when its node was down or paused.
    Now every node is asked before a VM is offered.
  - A VM that was started at its old place while it was copied, or got a checkpoint there, was replaced by its older
    copy. Now such a move ends with nothing moved.
  - Old disk files were offered for deletion, and deleted after the typed yes of step 5, without asking whether another
    VM uses them. Now every VM of that side is asked first. With 2.7.0 and older, press Enter at those questions.
  - In step 5 a VM that came from another cluster went to the volume of the same name, and not to the chosen one.
- **Seen on real machines.** Trial builds of this version ran on 23 and 24 December 2026, with a Windows Server 2025 server
  between two Azure Local clusters of two servers each (versions 2606 and 2611). Letter C read both clusters and took the
  real values over. Four VMs went from one cluster to the other, to that server and back with steps 5 and 16, and their
  files were the same afterwards, read inside the VMs. Task 17.1 stopped, as it must, at a cluster that is still in use.
- **Not seen on real machines yet:** the final build from the first step to the last in one go, an old cluster of version
  22H2, and a new cluster of one server. For these there are tests against stand-ins alone. So move one small VM first.

**2.7.0: a cluster can start with two servers, and an optional look at the switches of the storage ports**

To put this version into the folder you use, see "Update from an earlier release" above, or
[UPDATE.md](UPDATE.md).

- **Step 15 forms a cluster from one server or from two.** Until now it took the first server alone.
  With "2" as the number of servers at the start (task 9.2), the same six tasks work on both. Task 15.2
  also makes the witness that two servers need: a storage account in Azure, and its key as the third
  secret of the vault. Task 15.3 takes only ports that both servers have under the same name, reads
  whether the ports for storage can be used, and brings Azure's extensions to the same version on both:
  Azure refuses a plan in which they differ. Task 15.5 reads an eighth line, the witness.
- **Seen on real machines.** A build of this version formed a cluster from two real servers on 22 December
  2026 with tasks 15.1 to 15.6. The deployment took 2 hours and 42 minutes, and every line of tasks 15.5
  and 15.6 read OK. What this version got after that run is tested against stand-ins alone: the line of
  the witness, the look for the plan of another window, the sign-in that a window without one asks for
  before it shows the plan, and the look at Azure right before task 15.2 writes the secrets. The same is
  true of the lines of the first start that turn DHCP off (step 14): both servers were installed before
  these lines were written.
- **What Azure's validation does to the servers is said, and what it leaves is mended (tasks 15.3 and
  15.4).** The validation joins the servers to the domain, restarts them and tests once more: 20 to 45
  minutes in all. With ports for storage, Azure's own test leaves its VLAN on them, and Azure then
  refuses the next validation for that. The task takes this VLAN away before it sends a plan: those ports
  start again, a few seconds each. A server that is a node of a running cluster keeps its VLANs.
- **Step 15 can be chosen again at any time.** A deployment that Azure works on is found and watched,
  and a formed cluster is left as it is. Azure is asked again right before a plan is sent: when another
  window sent one meanwhile, this window sends and changes nothing more, and says what Azure has taken.
  Azure can show the old state for a moment after it took a plan, so two windows that send right after
  each other are not kept apart: use one window for tasks 15.3 and 15.4. A plan that Azure validated,
  and a deployment that stopped, go on only when the parameters file still names the same servers and
  the same witness. Another value that you change in task 9.2 after the validation is not in that plan:
  as long as no deployment has begun, choose task 15.3 again for it. A deployment that stopped keeps the
  values it began with. To start over, remove the cluster in Azure, switch the server off at its iDRAC and
  choose step 14 again: that step leaves a server that still answers as it is.
- **Task 15.4 sends only the plan that it has shown.** The name of the cluster that you type counts for
  the plan on your screen: when Azure holds another one by then, nothing is sent. A window that is not
  signed in to Azure yet first asks only for the sign-in, shows the plan after it, and then asks for
  the name.
- **Optional task 13.7, "Storage ports on the switches".** Only for storage through Dell switches with
  SmartFabric OS10. After your yes it signs in to the switches of the two storage ports of the server
  and reads what they have for these ports: every setting of the switch report (task 13.6) reads OK,
  DIFFERENT, MISSING or NOT READ. The sign-in is that of the OpenSSH client of Windows: ssh shows the
  fingerprint of the switch and asks the password itself, and the wizard never sees it. The switch must
  then name the identity that the storage port hears by LLDP: another switch at a mistyped address is
  not read. Where only lines of a port or its storage VLAN are missing, or its frame size is too small,
  the task shows the lines and sends them after the name of the switch was typed, one at a time and each
  only inside its own port. What the switch showed is saved first; lines that did not hold are taken
  back. When the connection breaks in between, or the task is stopped with Ctrl+C, it says that lines may
  be left on the switch, and names the file with the lines that take them back. A setting of the switch
  as a whole, and a port that also serves something else (another VLAN, a port channel, an address, any
  line that the task does not know), are never touched: they are named in a file for the people of the
  network. A no leaves the task out, and no other task waits for it; once it runs, a setting that does
  not read OK marks step 13 as not complete. **It has not run against a real switch yet:** its tests
  answer in place of one, and the whole way was run with the ssh of Windows against a made-up switch.
- **Two windows of the wizard wait for each other (steps 7 to 15).** When both write into the parameters
  file, the record of the rights or the record of the paused nodes in the same moment, the second waits
  until the first is done, ten seconds at most, and goes on from what the file says by then. The entry
  of 2.6.1 below names this as its limit: a note could get lost, or stand under another server. Two real
  windows wrote against each other in 3,048 rounds: every note was there, under its own server. Task
  14.7 waits in the same way before it reads which node is paused. A window of an older version does
  not wait: use the same version in both.
- **A note stays with its server when you change the list by hand (steps 12 to 14).** What these steps
  note of a server stands in the parameters file under its service tag now, and no longer under its
  number. The first write of this version changes the notes of an older file. The advice of 2.6.1, to
  choose steps 12 and 13 again after a change by hand, is no longer needed for a file that 2.7.0 wrote.
- **A note that could not be written is said (step 14).** Before, the install went on without a word,
  and the next run could offer to install a finished server again. Now a line says what is not noted,
  what follows from it, and why.
- **A new system takes no address by DHCP on its other ports (step 14).** A server that stands in one
  network with two ports got a second address at its first start, and Azure's own check of the network
  refuses that. When the management port has its address, the first start now turns DHCP off on the other
  ports and takes away what it gave. The port of the iDRAC inside the server stays as it is. When Windows
  refuses the address of the management port, no other port is changed: the server would have no address
  at all. A system that 2.6.1 or older installed is not changed: task 15.3 names such a port, and the
  command that takes the address away.
- **Tasks 15.5 and 15.6 sign in to a formed cluster.** The deployment of Azure gives the local
  administrator of the servers another name, ASBuiltInAdmin, and leaves the password. Both tasks use that
  name first, then "Administrator", for a server that was given its old name back.
- **A free address is not called taken because of a second port (tasks 9.3 and 15.3).** When the server
  of the wizard stands in one network with two ports, Windows keeps an old entry for an address on the
  port that the look did not use. Now the entry of the port that was used counts, and one of another port
  only when it says that the machine is there at this moment. The release text of 2.6.1 names this as a
  limit.
- **The end of an earlier run is not taken as the end of this one (tasks 15.3 and 15.4).** Azure can show
  the last end for a moment after a new plan was sent. When the run itself cannot be read in that moment,
  the task waits until Azure shows it at work, or for four looks: about four minutes.

Every other task does what it did in 2.6.1.

**2.6.1: the two known limits of 2.6.0 are mended, and small fixes**

- **An address that is in use is not called free (tasks 9.3 and 15.3).** A machine that is there and
  answers no ping shows in Windows only after about five seconds. Task 15.3 looked once, and could miss
  it. Now both tasks use the same look, and it goes on until Windows has decided, for at most sixteen
  seconds an address. Measured on a real network on 22 December 2026: a machine that answers no ping was
  found after 5.1 seconds, and an address that nobody uses read free after 8.0 seconds. This closes a
  limit that the release text of 2.6.0 names.
- **Two windows no longer mix up what is noted of the servers (steps 9, 13 and 14).** What steps 13 and
  14 note of a server goes to that server, also when task 9.2 gives its place in the plan to another
  server in a second window. Tasks 13.3 to 13.5 and 14.2 then still compare the server with the other
  one, never with itself. And a server keeps its notes when another window changes the plan while the
  questions of task 9.2 are open. The release text of 2.6.0 names this as its other limit. The
  parameters file is looked at again when another window is just writing it, and a write that meets
  another window is done again, so that the whole file can no longer get lost. One window for these
  steps is still the simpler way: when two windows write in the same moment, what one of them wrote can
  get lost, or stand under the number of another server. While task 9.2 is answered again, let no other
  window run steps 12 to 14.
- **A server counts by its place in the list (steps 9 to 15).** In a parameters file that somebody
  changed by hand, the number "order" of a server can be wrong. Task 12.2 went by it, and could note the
  paused node under the number of another server: task 14.7 then cleared its drives without asking the
  old cluster. Now every step counts the servers of the list. A file that the wizard alone wrote was
  never affected. After you changed the list of the servers by hand, choose steps 12 and 13 again before
  step 14, while the old system of the server still runs. If it no longer runs, look at the old cluster
  yourself before task 14.7: it must not need the drives of this server any more.
- **A resume whose answer got lost is seen (step 11).** The cluster can resume a node while the
  connection to it breaks. Task 11.6 then failed, each further try failed with "The cluster node is not
  paused.", and the node stayed out of the VM placement of Azure Local. Now the task reads the state of
  the node: it is up, so the task says so and goes on, and a later run offers what is still open.
- **The texts say who paused a node (steps 13 and 14).** Step 11 also takes a node that somebody else had
  paused. The texts of the later steps no longer say that the wizard did it, and task 14.7 names who
  paused the node, and when.
- **No box of Microsoft's own module stays over the page.** Its progress box came back over the page when
  chapter 2 was left after step 11 or 12.
- **The guards around deleting have tests of their own**: nine looks right before the clearing of task
  14.7 and in the undo of a move by copy. Each was taken out once to see its test turn red.

Every other task does what it did in 2.6.0.

**2.6.0: step 18 moves VMs from one Azure Local system to another, and production VMs move with care**

- **Step 18, "Move VMs to Azure Local".** It does between two Azure Local systems what chapter 1 does
  between a cluster and the loaner: it scans both clusters, writes the page
  `HyperV-Node.cluster-move.html`, and moves the VMs that you mark, one at a time and straight from one
  cluster to the other, each by copy and shut down, the way that Microsoft names for a move onto Azure
  Local. Every task that changes something asks first. The record of the step is
  `HyperV-Node.cluster-moves.json`.
- **Seen on real machines.** On two lab systems on 21 December 2026, at the console of the loaner: one
  empty test VM moved from a four-node system to a two-node one and was away for 10 seconds; the run
  back was refused, because the storage pool of the four-node system had no room. What that run
  showed is fixed: a cluster whose own name refuses Kerberos (0x80090322) is read through one of its
  nodes, task 18.4 asks nothing when no VM can move, and a domain controller is named in the list with
  a warning.
- **Production VMs are seen working, and nothing is deleted without a yes.** A VM that ran must run
  and answer again after its move, or task V.5 fails; a VM that was off is started only after a yes
  (task V.6); its old disk files stay on the node it came from until the typed word yes deletes them
  (task V.7), once task V.5 saw the VM on the new node. The new parts (the answer that task V.5 reads,
  tasks V.6 and V.7) have not run on real machines yet: their tests use the stand-ins of the tests.
- **Step 5 asks the same way.** "Delete the old disk files at the source after each move?" deletes
  them only after the typed word yes; Enter keeps them (up to 2.5.2 Enter removed them). A run that is
  not asked (a pair of servers that moves VMs live, or a run that does not know yet how it moves) keeps
  them too, should a VM still move by copy; only "Prove the path" never asks and removes the old copy
  of its test VM, which is the wizard's own and holds nothing. The lines of a move that kept them say
  "as no yes was typed to delete them", asked or not. A file that is still at the source after a yes
  (it could not be deleted, the copies were compared by their size only, or the VM did not start at the
  other side) is named in the record and in the migration report as well, and so is one that could not
  be looked at any more, for the source did not answer: it is never said to be removed. "Remove the old
  files that earlier moves kept" on the page of step 5 removes all of them later, as before.
- **The old disk files are named truly.** Task V.7 leaves out a file that it cannot look at, with
  nothing asked and nothing deleted; after a delete that fails halfway, the line and the record name
  only the files that are still there; a move that fails once the VM is off its node still names the
  files that it kept. A file reads as gone only when the folder above it can be read without it.
  Task V.1 stops a VM that was started after the scan when the run said no to shutting running VMs
  down, and task V.6 is left out for a VM that task V.1 read running.
- **Drives that come out of an old cluster are found, and emptied in one run (task 14.7).** On a
  system that was just installed, Windows does not show a drive among its disks while the pool of an
  old cluster is still on it. Up to 2.5.2 task 14.7 looked for the drives there: it asked to clear 0
  data drives, removed the pool and left a partition on each drive, so that it had to run again. Now
  it finds them through their pool, lists each with its number, its model and the name of that pool,
  clears each by its unique id, and names a drive that is not empty afterwards with what Windows
  said. The drives are listed before the question and read again after the typed service tag: a pool
  that lies on another disk as well, a drive without an id of its own, or a read that fails stops
  the task, and nothing is cleared. A disk that another system lends (iSCSI, Fibre Channel) is named
  and left alone, and task 14.8 does not judge it. A system on which no data drive shows is said as
  that: up to 2.5.2 the task called its "0 data drive(s)" empty. Seen on 22 December 2026 in virtual
  machines with Windows Server 2025, where the two scripts of the task (the read and the clearing)
  were run by hand, not the whole task: the pool of a cluster with six drives, given to a new system
  with two, three and all six of its drives, was gone after one run each time, every drive was
  empty, and the disk of the system was untouched.
- **An account with rights on the resource group alone can do the work.** Step 8 gives the person
  who does the work eight roles on the resource group of the new cluster, and nothing on the
  subscription. Azure can refuse such an account what is asked of the whole subscription, and up to
  2.5.2 task 15.2 would have stopped there. Now a role that is refused at the subscription, by its
  name or by its id, is read at the resource group (tasks 7.4, 8.5 and 15.2). A vault or a storage
  account that lies in the resource group is found without the question whether its name is free. A
  new name that the account may not ask about is taken, reads NOT CHECKED in task 9.3 and says what
  to do; task 15.2 then makes the vault, and stops with Azure's own words when the name is taken.
  The lines of task 7.3 about the providers, the region and the locks can still read NOT CHECKED for
  such an account. The tests use stand-ins: no such account has run the steps on a real Azure yet.
- **Every typed question shows what to type, and every answer is confirmed.** The questions of step 9,
  and the other questions of chapter 2 where a value is typed, carry an example of their form, like
  `10.10.50.60` for the first of the six addresses (one address: the wizard takes it and the five after
  it). An answer of step 9 that is taken is shown at once as the wizard keeps it, like
  `OK  Taken: 10.10.50.60, so the six addresses are 10.10.50.60 to 10.10.50.65`; an answer in a form
  that cannot be used is said with the reason and asked again, as before.
- **Task 9.3 checks the network around the new cluster.** Three more lines: the gateway answers
  (P-12; one that refuses pings reads NOT CHECKED), every DNS server answers and knows the domain
  controllers of the domain (P-13), every iDRAC answers on its port (P-14). What this server cannot
  see is said, and never read as right: an address that should be free and answers nobody reads OK
  only when this server stands in the network of that address, for from another network a machine
  that answers no ping does not show (P-4 and P-5; task 15.3 says the same of the six addresses
  before the plan goes to Azure); and a time server that does not answer reads NOT CHECKED with the
  reason, MISSING only when none is named (P-11). The question of the OU says what it is: a new OU
  for the cluster alone, not the cluster; to have it inside the OU of the old cluster, choose that
  OU as the place in task 7.2.
- **An OU and a deployment account that are there already can be used.** Task 7.2 asks, for the OU
  that is reached, whether it is a place for a new OU (Enter, as before) or the OU of the new
  cluster, made for it beforehand. For such an OU, tasks 7.5, 8.3 and 8.8 read that it is there and
  need no right to make an OU, task 8.6 gives none, and task 9.2 takes it without a question. An OU
  that holds a computer account is never taken: Microsoft's tool would block the policies from above
  on it and give the deployment account rights on those computers; task 9.2 does not list one
  either, and step 15 stops before the tool when the OU of the plan holds one. An OU that holds OUs
  of its own, or whose name breaks the rule of the name of a unit, is refused in the same way, by
  the same read in tasks 7.2 and 9.2. Task 9.2 lists the OUs in the place of task 7.2 and, for the
  one chosen, the accounts in it, each "(there already)", and last "A new OU" or "A new account",
  typed as before. The typed name of an OU that is there takes that OU; the name of one that cannot
  be taken is refused with the reason and asked again. Task 9.3 then reads the chosen OU and account
  as Microsoft's own tool prepares them (lines P-15 to P-17): the OU holds no computer and no OU of
  its own, the account lies in it, is enabled and its password never expires, it holds its three
  rights on the OU (create and delete computer objects, read every property, full control of the
  BitLocker recovery information), and the OU blocks the policies from above. What is missing, step
  15 adds with Microsoft's tool after its question; it keeps the OU and the account, and makes
  nothing in place of one that has gone. An OU that holds accounts of other people is taken, and
  line P-15 and task 15.1 say how many there are: the policies from above stop for them too. An OU
  that is there is completed by a domain administrator, or by an account that the access list of
  that OU gives the rights for it (whoever owns the OU may change its access list, and nothing more
  by that alone): for anybody else the commands are written for a domain administrator, and for a
  new account in such an OU line P-17 says beforehand what the account of the window may not do. An
  OU that is still to be made needs more than the right of task 8.6, which makes the OU and gives
  nothing in it: a domain administrator, or an account to which the place also hands down the rights
  in the units below it; task 15.1 says so before its question. Read on a real OU that Microsoft's
  tool prepared: its account holds all three rights. A right counts only as Microsoft's tool writes
  it: an entry for one kind of object, one that reaches only below the OU, or one that a deny takes
  away, does not. An entry that denies one of the three rights counts also when it is meant for
  everyone or for a group of the account; one on the OU itself stops step 15 before its question:
  only a person can take it out, in Active Directory (it often comes from the protection of an
  object from accidental deletion). What your account may not see in Active Directory reads NOT
  CHECKED in task 9.3, never free, and step 15 makes nothing on it; task 7.2 says so of an OU that
  it cannot look into, and asks for the place again. The password of an account that is there is
  asked once, and stays: it is proven once before Microsoft's tool runs, and a mistyped one makes
  nothing and is not tried again (an account can be locked after a few). A new account in an OU that
  is there reads its name free in the whole directory (P-7). When task 7.2 is answered again after
  task 9.2 and the two no longer name the same OU (its place, its name and its path are compared),
  task 9.3 says so in line P-1 and step 15 makes nothing until task 9.2 is answered again. In a
  domain of more than one domain controller, Microsoft's tool can end before each of them has the
  new OU: the task then waits 30 seconds and runs it once more. Seen on a real domain and a real
  subscription on 21 December 2026, at the console of the loaner, with the version before the fixes
  of the second review: an OU and its account that Microsoft's tool had made, and a vault and a
  storage account made in Azure beforehand, were chosen from the lists of tasks 7.2 and 9.2, and
  task 9.3 read its 15 lines OK. On 22 December 2026 step 9 ran there again, with later fixes and
  without a sign-in to Azure: it listed the OUs and the accounts of the same domain, 12 of its 15
  lines read OK, and the other three could not be checked in that run. Step 15 has not run on real
  machines with objects made beforehand: its tests use stand-ins.
- **Names in Azure are checked when they are typed.** Step 9 lists the vaults (and, from two servers on,
  the storage accounts) that lie in the resource group of the new cluster already, and takes a new name
  typed. A typed name is asked of Azure at once: one that somebody else holds, or that a deleted vault
  still holds, is said with the reason and asked again. Without the sign-in of the window, the line says
  that task 9.3 asks Azure. Nothing is made in Azure in step 9. A vault that gives its rights by access
  policies is not offered and is refused when typed, and task 9.3 reads it MISSING: step 15 gives the
  servers a role on the vault, and a role holds only where rights go by roles. A vault that is closed to
  the public network (its public network access is off, or its firewall refuses every network that it
  does not name) reads NOT CHECKED in line P-8, never OK: whether step 15 and the servers reach it
  cannot be read from here. A storage account that is there already is read in the same way (P-9): one
  that refuses its access key reads MISSING, for the witness of the cluster signs in with that key, and
  one that is closed to the public network reads NOT CHECKED.
- **Step 11 takes a node that is paused already.** A node that somebody else paused is found by task
  11.1, which reads that it owns no VM and no role (line D-6, in place of the lines of a drain);
  task 11.2 notes it in the record as found paused, it is not paused again, and the step and step 12
  go on with it. A node found paused that still holds a VM or a role stops the step, which names
  them; one whose VMs could not be read is not called empty, and is not taken. When the step is
  chosen again for such a node and "resume" is answered, the node is resumed without failback, and
  the question says so: the wizard moves back only what it moved away. The record notes each part of
  the way as it runs: the start of the pause, the pause, the resume, the return into the VM
  placement of Azure Local, and the end of the wait for the storage. A run that was cut short goes
  on from that record. When the record holds only the start of a pause, task 11.1 asks who paused
  the node: this wizard (a resume brings its workloads home), or somebody else (a resume moves
  nothing back to it). The wait for the storage alone is not taken up again: the next run reads the
  storage as it is then. A pause that never ran (task 11.3 was answered no, or the pause failed) is
  never read as the wizard's own. A node whose return into the VM placement is still open is asked
  about first: put it back now, or leave that open and choose a node; it is then asked again the
  next time.
- **The notes of a server follow the server.** When task 9.2 puts another server into a place of the
  plan, what steps 12 to 14 noted of the first one (the name it had before, what was read of it, its
  install) moves with it by its service tag, and is never read as a note of the new one. An install
  that ends in a second window while the questions of task 9.2 stand open stays noted as ended.
- **The text of a real task speaks of your machines.** The real tasks of chapter 2 no longer name
  the servers and clusters of the examples (AZL-N1, AZN-01, AZL-OLD): only a dry-run task does. On a
  small screen, the pages keep the mark NOT CHECKED in one piece.
- **The time zone is typed by its letters.** EST, CST, MST, PST, UTC and the like (or the name of
  Windows, in any case); the line of the answer names the zone in full, like "Eastern Standard Time,
  (UTC-05:00) Eastern Time (US & Canada)".

Chapter 1 and every other task of chapter 2 do what they did in 2.5.2.

**2.5.2: the launcher of chapter 2 starts under Windows PowerShell 5.1**

One fix, nothing else. To put this version into the folder you use, see "Update from an earlier
release" above, or [UPDATE.md](UPDATE.md).

- **`Setup-AzureLocalCluster.ps1` starts.** In 2.5.0 and 2.5.1 it ended at once under Windows
  PowerShell 5.1, with a switch or without one: `FAILED: Cannot find an overload for "Contains" and
  the argument count: "1".` and exit code 3. It was reported from a real server. The module read
  which step was meant with a method that the table of a script's parameters does not have; it now
  reads the names of the parameters from the keys of that table. The first page of
  `Setup-HyperVNode.ps1` was never affected: it started every step of chapter 2 all along, and it is
  the way around the fault in 2.5.0 and 2.5.1.
- **Seen on a real server.** On the loaner of the lab, at its console: the 2.5.0 kit failed with the
  line above; after the update with this fix the same command showed the page of chapter 2, and `-Step 17` started
  step 17.
- **A test starts the launcher itself.** `tests/Launcher.ChapterTwoStart.Tests.ps1` hands the module a
  table of the kind a script gets, and starts the launcher in a real Windows PowerShell 5.1 where one
  is on the computer: without a switch, with `-Step` and with `-Entry`. Both tests failed on the code
  of 2.5.1.

Chapter 1 and every task of chapter 2 do what they did in 2.5.1.

**2.5.1: seven more tasks of chapter 2 do their work, and every task of steps 7 to 15 is real**

Chapter 1 does what it did in 2.5.0. To put this version into the folder you use, see "Update from an
earlier release" above, or [UPDATE.md](UPDATE.md).

- **56 of the 69 tasks of chapter 2 do their work** (2.5.0: 49). New: tasks 7.7, 8.7, 9.4 and 10.5,
  and the three tasks of step 12. Still a dry run in this release: five of the six tasks of step 16,
  and step 17.
- **Task 7.7 reads the other requirements of the work**, and changes nothing: the tools of this
  server, its way to every node of the old cluster, to the iDRAC of every server of the plan and to
  those addresses of Microsoft's list that can be tried by address and port (none behind a proxy:
  task 13.4 reads the way through it), its clock, and the install image. It reads the nodes of the
  cluster that task 7.6 named, and of no other. Until step 9 has named the iDRACs, the time servers
  and the install image it reads them as NOT CHECKED, so step 7 run before step 9 ends as not
  complete (!), where 2.5.0 marked it ~.
- **Task 8.7 makes the account of the work an administrator of the servers**, after its sign-in name
  was typed: of this server and of each node of the old cluster where it is not one yet, with full
  control of that cluster. Every right is read back and recorded.
- **Task 9.4 writes the parameters page** `HyperV-Node.newcluster.html`: every value of the new
  cluster, and what task 9.3 checked of it in the same run.
- **Task 10.5 writes the plan page** `HyperV-Node.plan.html`: for every VM where task 10.3 placed
  it, and in which wave it moves. Wave 1 is the VMs that go to the new cluster, wave 2 those that go
  to the loaner, each wave the largest first; from wave 3 on, each domain controller alone, last. No
  VM has a wave unless task 10.3 placed every VM and the domain controllers are known.
- **Step 12 hands over the paused node**: it reads that the old cluster holds without the node,
  finds its server by the service tag, and writes under which name it is reached today.
- **Checked against stand-ins, not yet on real machines.** The seven new tasks were not run on real
  hardware before this release. What 2.5.0 ran on real machines is in its note below.

**2.5.0: chapter 2, the new Azure Local cluster, as steps 7 to 17 of the first page**

The first release with chapter 2. Chapter 1 does what it did in 2.4.5; its screens now say step and
task (2.4.5 said phase and step), and the helpers of the first page have letters. To put this version
into the folder you use, see "Update from an earlier release" above, or [UPDATE.md](UPDATE.md).

- **Chapter 2 builds the new cluster from the loaner.** It checks the requirements and gives the
  rights of a deployment (steps 7 and 8), asks and checks the parameters (9), checks the plan (10),
  pauses one node of the old cluster (11), checks a server with Microsoft's own checkers (13),
  installs Azure Local on it through its iDRAC and registers it with Azure Arc (14), and forms the
  cluster through Microsoft's own deployment: the directory, Azure, validate, deploy, verify (15).
- **49 of its 69 tasks do their work.** Still a dry run in this release: tasks 7.7, 8.7, 9.4 and
  10.5, step 12, five of the six tasks of step 16, and step 17. A dry task shows what it will do,
  asks its question and changes nothing; the first page marks its step with ~.
- **Every step marks itself on the first page** with the time it ended: a check mark when it is
  done, ! when it is not complete, was stopped or failed, ~ when it still has dry-run tasks.
- **A task that waits on Azure writes a line every minute**, with the time and the state of each
  part, and Microsoft's own lines are shown as they come, the question of its update included.
- **Task 15.3 keeps the order of Microsoft's deployment**: it adds each server as a device of Azure
  Local, waits for the four extensions that Azure installs then, makes the record of the cluster
  and sends the plan in validate mode.
- **A server whose clock is hours off is still reached.** The first start of a new system makes its
  certificate of remote management valid from two days before its own clock. A server whose
  hardware clock holds UTC while Windows reads it as local time starts hours off, and its
  certificate was refused by task 14.6 until then.
- **Task 14.9 does not wait for a registration that does not come by itself.** After Microsoft's
  update of the system and the restart for it, the registration does not go on by itself. The task
  now ends its wait in that one state, names the build before and after, and r runs Microsoft's
  command again. Every other state is waited for as before.
- **Run on real machines before this release:** steps 7 to 15, in a lab with one two-node cluster
  and two Dell PowerEdge servers. Step 14 installed Azure Local on both servers through their
  iDRACs and registered both with Azure Arc. On the second it first met the clock above; with the
  fix it ran again from the install, and task 14.9 brought the system to 12.2611.1004.13 with
  Microsoft's update and its restart. The wizard there, from before the change of task 14.9 above,
  waited out its 90 minutes after it; r then ran the command again, and Azure listed the machine as
  Connected in its resource group four minutes later. Step 15 ran on the first server up to
  Azure's validation, which refused its drives: SSDs and hard disks in one server, where Microsoft
  takes SSD or NVMe alone for a cluster of one server.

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

Step 5 changes in three ways. How a VM is moved is the same as in 2.4.3. To put this version into
the folder you use, see "Update from an earlier release" above: type U on the first page and choose
the new zip.

- **"Prove the path" starts in the cluster.** The wizard makes a small test VM on a node of the
  cluster, on a workload volume that you choose, gives it a cluster role and moves it to this server
  with the tasks of any VM. That proves what a move needs: the cluster lets a VM go, and this server
  takes it. The test VM of step 1 is no longer used for the proof.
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
  moved to the server, 5 tasks done and 0 failed. It needed no right in the domain and no entry of
  its own in the cluster's access list. With the account in the Administrators group of one node
  only, the wizard named the other node for every right that it did not find, and made nothing.
  With no right on the cluster at all, step 5 stopped at its gate with the list of the seven
  rights. Those runs used earlier builds of this release; what the final build ran is in the
  release notes.

**2.4.3: VMs can be moved without the proof of the path, and a newer version goes into the folder you use**

Until now the trip of the test VM ("Prove the path") was a condition: without it, the flows that
move VMs stopped. A site that cannot make that trip could not move any VM. The proof is now a
rehearsal, not a condition. And a newer version of the wizard can be put into the folder you
already use, so the steps you have done stay done. How a VM is moved is the same as in 2.4.2.

- **Update without losing your progress.** The zip holds `Update-HyperVNode.ps1`: unzip the new
  version to a new folder and run it there with the folder you use
  (`.\Update-HyperVNode.ps1 -Folder 'C:\Program Files\HyperV-Node-Setup'`). It copies that folder
  aside, replaces only the files of the wizard, compares each by SHA-256, and reads every other file
  before and after to show that it was not changed: your answers, the notes of the steps, the scan,
  the reports and the records stay. From this version on, the first page has the helper **U) Update**:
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
  no longer stops that VM at task I.1: the plan shows it as a line, and task I.3 asks Hyper-V again
  once the role is gone.
- **A proof belongs to one cluster.** A proof made for another cluster gives nothing to this one.
- **Run on real servers before this release:** with no proof in the record, four VMs were moved
  from a two-node Azure Local cluster to a server with Windows Server 2025, one per run, each with
  5 tasks done and 0 failed. Two of them were running: each was shut down, copied, compared,
  registered with the same identity and started again at the server, and answered on its address
  afterwards. Three runs kept the old disk files at the source. Those four moves ran on the first
  build of this release; a later build was started on that server again and went as far as the
  list of the VMs, where it was cancelled, and what moves a VM did not change after it. The lines
  about two servers of one edition are covered by tests only.
- **The update and the import ran on that server too.** Its folder held version 2.4.2 with all six
  steps done. `Update-HyperVNode.ps1` put 2.4.3 into it: 201 files of the wizard replaced and
  compared, 62 other files with the same SHA-256 before and after, and the first page showed the
  same six steps as done. Helper U then put a later build into the folder from its zip, chosen in
  the file window. Helper I, started in a freshly unzipped folder, took the 62 saved files of the old
  folder, chosen in the folder window, and the first page of the new folder showed its steps. That
  run found two faults of the update, both fixed in this release: its question did not name the
  folder, and the log that the running wizard holds open stopped the update before any change.
- **The final build ran there last.** A review of this release found two more points, fixed before
  it went out: the import took a settings file of your own named `HyperV-Node.json`, and helper U
  started the update with the program of the window, which is wrong in a window that is not a
  console PowerShell. The final build then put itself into the folder by its own helper U (202 files
  of the wizard replaced and compared, 77 other files with the same SHA-256 before and after), and
  its helper I, from a freshly unzipped folder, took 76 saved files from a copy of the old folder,
  left `HyperV-Node.json` there and said so. The start from a window that is not a console
  PowerShell is covered by tests only.

**2.4.2: a second move after a failed one, a card that comes back, and clearer lines in step 5**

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
- **What a step needs is read before it starts**, each module, feature and program, with the task
  that installs what is missing. One OK line says what is present; the detail log names each one.
- **The repairs of a broken copy come in the order they can be done.** When the copy of a VM whose
  cluster role was taken off breaks, the role comes back first (task R.1); right after it, the same
  pass offers to start the VM and then to remove the files of the broken copy. The removal question
  has its What, Why and Command lines like every other question.
- **Clearer lines in step 5:** times carry their zone; task times leave out the time spent waiting
  for an answer, and say so; the first page says that a step's time is when it ended; a task you
  declined counts as "stopped by an answer"; each VM's line says what happened to it in plain words
  (off for, copied and registered in, moved in) and names its card; the lines name both computers;
  the empty folder a moved VM leaves behind is not removed, and a line says how to remove it by hand
  with a command that refuses a folder that still holds anything.
- **Run on real servers before this release:** the second move after a discarded planned VM, the
  card that comes back to its switch, the read of what a step needs, a broken copy repaired after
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
  answer, task and error, with its time) and the Windows events of the run in a file of their own.
  Helper **L** on the first page collects them in one zip; its first file, `CONTENTS.txt`, lists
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
  VM is shut down. The next start names it on the first page, and step 5 offers to start the VM
  again where it was and to remove the files of that copy, and only those.
- **A check that finds what stops a move reads STOP**, not FAIL; the end table says "not moved"
  with the reason, and each reason that keeps a VM from moving says what you can do about it. A VM
  with checkpoints is refused before you pick it.
- **Clearer lines:** the pool warning says what a move adds now and up to what its disks can grow;
  a move between two editions says that it is by copy; task M.2 of a running test VM reads SKIP;
  the first page reads whether the test VM is still there; the start action of the test VM is put
  back after a proof, and asked after a move back to this server.
- **Run on real servers before this release:** the first page, the helper that prepares the test VM, the page of step 5, the
  list of VMs that cannot move and the pool warning read as above; the switch question came as
  above. The fixed move of a card that stays not connected, the discard of a planned VM, the
  repairs of a broken copy and the support zip were being run on the lab server when this release
  was published; the automated tests cover them.

**2.4.0: moves without the link, and a server with Windows Server 2025**

What the first run at a customer's site asked for. Each part below was run on real servers (a
two-node Azure Local cluster and one server with Windows Server 2025) before this release, except
where a line says otherwise.

- **Step 5 moves VMs between Windows Server and Azure Local without the link of step 2.**
  Windows does not move a VM directly between the two editions, so such a pair moves by copy: the
  VM is shut down, copied, compared by SHA-256 and registered with the same identity, with the
  rights of your own account on each side (a local administrator of this server and of the
  nodes). That needs no constrained delegation, no domain administrator and no change of how the
  nodes sign in to live migration. The page of step 5, the validation of the first day and the
  readiness list of the test VM say so. Before, step 5 ended with "No node ... can be used".
- **A move by copy no longer stops on a file that Hyper-V still writes.** The size of a copy is
  compared with what was read, not with what the folder lists, and a configuration file that
  changed while it was copied is copied again. Before, the move back of the path proof could end
  with "the copy of <id>.VMRS has another size than the file".
- **Task 1.9 writes the boot files of the test VM on a server with Windows Server 2025.** With an
  ISO of Windows Server 2022, the task could end with "bcdboot ended with 193". It now writes the
  boot files as for the disk of another computer (`bcdboot /offline`) and has two more ways
  behind that one. When none works, the FAIL line names each way and what bcdboot said. A task
  1.9 that failed is offered again in the next run: step 1 no longer reads as complete while the
  disk of the test VM is empty.
- **Task 1.4 on Windows Server 2025.** Where Windows runs a hypervisor before the Hyper-V role is
  there, the task now waits for the restart instead of ending with "the state of the Hyper-V
  role is NoModule".
- **Not run on real servers yet:** the second and the third way of task 1.9 inside the wizard
  (on the lab server the first way worked; the other two were run by hand there); the case of
  task 1.4 above; what a move by copy says to a VM that it must refuse (a checkpoint, a virtual
  TPM, two disks of one name), and a copy that is cut while it runs. The automated tests cover
  them.
- **Not in step yet:** `DEPLOYMENT-GUIDE.md` and the guide still say in places that step 5 needs
  the link of step 2 (between Windows Server and Azure Local it does not), and the guide's
  chapter on the test VM still says that you install its operating system yourself (task 1.9
  does it after your yes). As in 2.3.0, `GUIDE.html`, `DRY-RUN.html`, the mock-up and the
  pictures of this README show version 2.1.1, and a part of the automated tests still expects
  older texts.

**2.3.0: validate on the first day, fix what the report finds, keep a second copy**

What the first run with a customer asked for. Each part below was run on real servers (a
two-node cluster and one server) before this release, except where a line says otherwise.

- **A move by copy can keep the old disk files at the source.** A run of step 5 that moves by
  copy asks once "Keep the old disk files at the source after each move?". Enter means no, as
  before. After a yes the files stay as a second copy: the copies are still compared by SHA-256,
  a WARN line and the record of the moves name each kept file, and the migration report shows
  them. A move back into a folder that holds them is refused before the VM is shut down. The
  new choice "Remove the old files that earlier moves kept" on the page of step 5 deletes them
  later: only the files the record names, only while the VM is at the other side alone, and
  after the typed word yes for each VM.
- The first page has the helper "Fix issues" (**F** today, 12 then): helpers for what the report finds on the
  VMs. 12.1 turns processor compatibility on, 12.2 takes a VM out of the cluster's own mode,
  12.3 takes an attached ISO out, 12.4 deletes checkpoints. Each says what the fix risks (a
  restart of the VM, something that cannot be taken back) before it asks, and the report names
  the helper and the risk next to each finding.
- The first page has the helper **R**, the validation of the first day. It answers two questions
  before anything is set up: does your account have the rights in the domain, and do this server
  and the cluster fit together (the Windows of the server against the configuration versions of
  the cluster's VMs)? Then it shows every right for every step. It only reads.
- Step 2 validates the account before it writes (task 2.2a), also for the rights that the moves
  need. If your account may not change the computer accounts, there are two more ways: a domain
  administrator signs in at the console (the password is not shown and not saved, and only the
  changes are made as that account), or the wizard saves the commands, a domain administrator
  runs them elsewhere, and the wizard reads back that they were made.
- A failed task can be tried again in place: answer `r`. The step does not start again. It is
  offered for a task that only reads and for a task whose change can be repeated as it is.
- **Not run on real servers yet:** the way of step 2 that saves the commands for a domain
  administrator to run elsewhere; and, for the kept files, a second try of a removal that stopped
  half way and the two cases where the clean-up holds back (a node that step 5 does not use, a
  VM that uses a kept file). The automated tests cover them.
- **Not in task yet, as in 2.2.0:** `GUIDE.html`, `DRY-RUN.html`, the mock-up and the pictures of
  this README show version 2.1.1. A part of the automated tests still expects older texts.

**2.2.0: chapter 1**

Chapter 1 of the work (prepare the loaner, scan the workloads, move the first workloads, write the
migration report) as it was run on real servers. [DEPLOYMENT-GUIDE.md](DEPLOYMENT-GUIDE.md) takes
you through it one stage at a time.

- **Storage (number 0 on the first page).** A RAID drive for the VMs, made through the server's own
  iDRAC, where the server has no place for them yet.
- **Step 1** builds the test VM all the way: Windows goes from the ISO onto its disk without the
  pages of Setup, and the VM gets its address.
- **Step 5 moves by copy** where Windows moves no VM directly (Windows Server and Azure Local are
  two editions): the VM is shut down, its files are copied and compared by SHA-256, it is
  registered at the other side with the same identity and started; only then is it taken off the
  source, and its old disk files are removed there.
- **Step 6, the migration report (new).** One page, `HyperV-Node.migration.html`: what was moved,
  from where to where, when, how long each VM was away, where it is now, and what to look at.
  It changes nothing. `-Step 6` writes it without the first page.
- **The first page has new numbers:** 0 Storage, 1 to 6 the steps, 7 Check the test VM, 8 Prepare
  the test VM, 9 Settings, 10 Exit.
- **Repairs from the runs on real servers:** the link of step 2 with a cluster whose network name
  refuses Kerberos; the cluster commands go to a node where the cluster's name does not answer,
  also right after they were installed; a role install that stayed at "Collecting data" after a
  window of the wizard was shown.
- **Not in task yet:** `GUIDE.html`, `DRY-RUN.html`, the mock-up and the pictures of this README
  show version 2.1.1 (five steps, the old numbers). A part of the automated tests still expects
  that version too.

**2.1.1**

- Three small faults in rare paths of step 5 are mended. A path proof that is resumed with a test
  VM that does not run: task T.5 now refuses with nothing changed, and no longer notes the care of
  the cluster as failed. A move of the test VM that ends with an error after it has moved: the end
  line and the record now say where the test VM is. A server whose Windows is older than the
  cluster's: a proof made for another cluster no longer counts, and the task that puts a VM back
  under the care of the cluster leaves itself out.
- The licence file (MIT) is in the zip.
- The stored runs and the dry-run page show the folder `C:\Program Files\HyperV-Node-Setup` that
  the guide recommends.
- This README is new, with console pictures built from the stored runs. There is a kit manifest
  (`kit.json`), a page for contributors and issue forms.
- A measuring test counts the changing commands of the three move flows.

**2.1.0**

- **Step 5, Move VMs.** The first page gets a fifth step, and the lines after it move down by one
  number. A run without a person can be `-Step 5`: it reads and reports and moves nothing.
- **New files:** `HyperV-Node.moves.json` and `HyperV-Node.moves.json.bak`, the record of the moves,
  and, once, `HyperV-Node.moves.<computer>.json` when the record of another computer was found.
- **Mended since 2.0.1.** A cluster whose own list of nodes holds its own name is refused, and each
  node says which computer it is. Step 2 stops at a cluster account that is a domain controller or
  a protected account before any node is asked. A commands file for a domain administrator from an
  earlier run is set aside as `.old` by the next run of step 2 that reaches the cluster's identity
  check.

Coming from 1.3.2: the saved answers (`HyperV-Node.answers.json`) are read as before, and what
step 1 finds done on the server is shown as DONE and not done again. Earlier versions, and the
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
