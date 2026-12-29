# Deployment guide: one stage at a time

This guide takes you through the renewal of an Azure Local cluster with the wizard
`Setup-HyperVNode.ps1`, in the order of the work. A loaner, one Dell server, carries the workloads
while the cluster is made anew. The work has three chapters:

| Chapter | What happens | In this guide |
|---------|--------------|---------------|
| 1 | Prepare the loaner, scan the workloads, move the first workloads, write the migration report | stages 1 to 16, below |
| 2 | Set up the new cluster, or take one that stands already, and move every VM to it: from the old cluster, and from the loaner | stages 17 to 29 |
| 3 | Add servers to the new cluster, clean up the loaner and the old cluster | stage 30, and what is left to do by hand |

**You only move VMs from an old Azure Local cluster to a new one?** Then you need stages 25 and 26 alone. For that day there is one page
with a list to tick off: [MOVE-VMS.md](https://github.com/gusitde/hyperv-node-setup/blob/main/MOVE-VMS.md).

**The names.** This guide is a path of stages: a stage is what you do. The wizard has names of its
own: a chapter has steps, and a step has tasks. Chapter 1 is the steps 1 to 6 of the first page, chapter 2 the steps 7 to 18. A
task carries the number of its step: task 1.4 is the fourth task of step 1. The helpers of the first
page have a letter each.

The loaner is the server on which you run the wizard. The wizard, and the stages below, call it
"this server" or "the server".

The stages are the short way through: what you do at each stage, what the wizard does,
and how you know the stage is done. Every screen and every message is in [GUIDE.html](GUIDE.html),
and whole runs as the wizard printed them are in [DRY-RUN.html](DRY-RUN.html). Open these two pages in
a browser, from the unzipped folder.

DRY-RUN.html shows steps 1 to 5 and the two helpers of the test VM, from stored runs of the wizard as it is now. The storage helper
(stage 5), the migration report (stage 15) and the steps of chapter 2 are not in it.

The names in this guide are made up: the loaner is `HV-NODE-01`, the old cluster is `AZL-OLD` with
the nodes `AZL-N1` and `AZL-N2`, the domain is `corp.example`, and a VM is `APP-VM-01`.

## What was run on real servers

**Chapter 1.** Its stages were run in this order on real servers, at the console, in December 2026: a Dell
PowerEdge server with Windows Server 2022, later with Windows Server 2025, and a two-node Azure Local cluster (24H2).

- Run there: the RAID drive (stage 5), step 1 with the install of the Hyper-V role and its
  restart and the test VM built all the way to Windows with an address from DHCP (stages 6 and 7),
  steps 2, 3 and 4 (stages 8 to 10), the path proof (stage 11), VMs moved from the cluster to the
  server and back (stages 12 and 14), among them a VM in daily use, and the migration report
  (stage 15).
- Also run there, by hand: the undo of step 2 and of step 1 as the chapter "Undo, per step" of
  [GUIDE.html](GUIDE.html) gives it (the link in Active Directory, the test VM, the switch, the
  host settings, the role, the firewall rules and the port names; not the data volume).
- Not run on real servers yet: two repairs that the runs led to (the name for the cluster
  commands is picked again after their install; the window context is cleared before a Windows
  feature is installed: both are in "If something stops"), a fixed address for the test VM, a test VM with Linux,
  and a run from a settings file without a person.

**Chapter 2**, in the same lab:

- Stages 18 to 23 on two Dell PowerEdge servers. Step 14 installed both through their iDRACs, and on 22 December 2026 step 15 formed a cluster
  from them, in 2 hours and 42 minutes.
- Stages 24 to 27 with trial builds of version 2.8.0, on 23 and 24 December 2026: four VMs went from one cluster to the other, to the loaner
  and back, and their files were the same afterwards. Task 17.1 (stage 29) stopped, as it must, at a cluster that is still in use.
- Step 16 again on 28 December 2026: with version 2.8.1 five VMs by copy, one of them with Windows and 127 GB (off for 47 minutes, under the
  one yes); with version 2.9.0 four moves of VMs with Windows that were copied while they ran (option B), off for 36 to 62 seconds.
- Not run on real servers yet: the one yes for more than one VM (stage 26); option B with a VM of several TB or a busy database; an old cluster
  of version 22H2; a new cluster of one server; task 13.7; and step 18 (stage 30).

## How the wizard works with you

- It runs on the server itself, in Windows PowerShell 5.1 as Administrator. In chapter 1 use the console of the
  server or the virtual console of its iDRAC, not Remote Desktop: one task moves the network of the
  server. Steps 5 and 16 can run over Remote Desktop, when no policy ends a session that is idle or disconnected.
- A task that changes something says what it does and why, shows the command behind it, and asks.
  Enter means no. Nothing is changed without your yes.
- A task that erases something, or that can only turn a VM off, asks for the word `yes`, typed in
  full.
- After a change the wizard reads the server again. A task is OK only when the server shows the
  result.
- You can stop at any question. Choose the same step again later: the tasks that are done show as
  DONE and the step goes on where it stopped.
- Every run writes a log next to the script (`HyperV-Node_<time>.log`). The last lines of a step
  name it.

## Chapter 1: Prepare the loaner, scan the workloads, move the first workloads

An empty Dell server becomes a Hyper-V node with one test VM: the loaner. It is linked with the
old cluster. Both sides are scanned and a sizing report is written. Then the first workloads move
from the old cluster to the loaner. At the end of this chapter the loaner runs them, you know
from the report what fits where, and the migration report says what was moved.

### Chapter 1 on one page

| Stage | What you do | What it changes |
|------|-------------|-----------------|
| 1 | Collect what you need | nothing |
| 2 | Read the limits, plan the stop times | nothing |
| 3 | Put the kit on the server | a folder on the server |
| 4 | Start the wizard | nothing |
| 5 | Make the place for the VMs (only where the server has none) | the RAID controller of the server |
| 6 | Step 1, first part: until the restart | the server |
| 7 | Step 1, second part: switch, test VM, operating system | the server |
| 8 | Step 2: link the server with the cluster | computer accounts in Active Directory |
| 9 | Step 3: scan both sides | nothing (one optional test writes test files) |
| 10 | Step 4: the report, and your plan | nothing |
| 11 | Step 5: prove the path with the test VM | the test VM, on the server and on one node |
| 12 | Step 5: move VMs from the cluster to the server | the VMs you mark, and their cluster roles |
| 13 | Look at each VM that arrived | nothing |
| 14 | Step 5: move VMs from the server to the cluster (the way back) | the VMs you mark, and their cluster roles |
| 15 | Step 6: write the migration report | nothing (it writes one page next to the script) |
| 16 | At the end of chapter 1 | nothing |

---

### Stage 1. Collect what you need

Have all of this before you sit down at the server.

For the server:

- [ ] A way to its console: the screen and keyboard of the server, or the virtual console of its
      iDRAC.
- [ ] Windows Server 2022 or 2025 installed, and the server joined to the same Active Directory
      domain as the cluster.
- [ ] Virtualization switched on in the BIOS (System Setup, System BIOS, Processor Settings,
      Virtualization Technology: Enabled).
- [ ] A place for the VMs of at least 100 GB: a volume, free space on a disk, or an empty disk.
      If the server has none, you make a RAID drive in stage 5. For that you need the address of the
      iDRAC of this server and an iDRAC account with the role Administrator or Operator.
- [ ] The installation ISO of Windows Server for the test VM, on the server or on a share.
- [ ] Which network ports carry the virtual switch. The wizard shows the ports as Port1, Port2 and
      so on, and you mark them by number.

For the cluster:

- [ ] The name of the cluster as Failover Cluster Manager shows it, or the name of one node. Not
      its name in Azure, not an address.
- [ ] The exact name of the virtual switch on the cluster nodes (`Get-VMSwitch` on a node shows
      it). A moved VM is connected again by that name.
- [ ] A domain account that is an administrator of the server and of every cluster node. To write
      the link of step 2 it must be allowed to change computer accounts in Active Directory
      (members of Domain Admins may). The account must not be in the group Protected Users and
      must not be marked "sensitive and cannot be delegated".
- [ ] If that account may not change computer accounts: a domain administrator who can come to
      the console for step 2 (stage 8), or who runs the commands that the wizard saves.
- [ ] Windows Remote Management (TCP 5985) and file sharing (TCP 445) open from the server to the
      nodes.

For the VMs that will move:

- [ ] A backup of every VM that matters, and one restore of it that you have seen work.
- [ ] A time when each VM may be off. Stage 2 says how long.

### Stage 2. Read the limits, plan the stop times

Read this before you promise a date to anybody.

1. **A VM is off while it moves.** Windows does not move a VM directly between Windows Server and
   Azure Local, in either direction. The wizard asks Hyper-V first. Where Hyper-V refuses the pair
   of servers, the wizard moves a VM by copy: it shuts the VM down, copies its files, compares each
   copy with its file, registers the VM at the other side with the same identity, and starts it.
2. **How long.** On a network of 1 Gbps plan with about 35 minutes for each 100 GB of disk files (see "Planning the
   stop time of a VM" at the end of chapter 1). The first VM that you move shows the speed of your own network. The lists of the
   wizard show what the disks of each VM hold.
3. **The configuration version decides where a VM can go.** A VM moves to a server that runs its
   version or a newer one, never to an older one. A server with Windows Server 2022 takes VMs up to
   version 10.0. Azure Local 24H2 makes new VMs with version 12.0: they cannot come to a server
   with Windows Server 2022, not even shut down. Use Windows Server 2025 on the server if such VMs
   must move. The wizard lists each VM that cannot move, with the reason.
4. **VMs that were made in Azure.** Microsoft does not support moving an Azure Local VM (a VM made
   in Azure) out of its cluster, and such a VM cannot be made an Azure Local VM again. The server
   cannot see which VMs were made in Azure, so the wizard asks you for each VM, with the typed word
   `yes`. A VM that arrives on the cluster is a plain Hyper-V VM for Azure: Azure does not show it.
5. **The old files stay, unless you type yes.** Once the compared copy is registered, the wizard takes the VM off the source.
   From then on the copy is the VM. Its old disk files are deleted only after the typed word yes; Enter keeps them, and they are your
   way back. The backup of stage 1 comes first all the same.
6. **A MAC address that Hyper-V gave changes.** A network card with a dynamic MAC address gets
   another address when the VM starts on another server. A DHCP reservation or a licence that is
   tied to the address breaks. After each move the wizard prints, for each such card, the command
   that makes its address fixed. It does not run it. A fixed MAC address stays as it is.
7. **Checkpoints stop a move by copy.** A VM whose disk stands on another disk (a checkpoint or a
   differencing disk) is not moved by copy. Delete or merge its checkpoints first.
8. **Start small.** Move one VM that does not matter first, then a few simple ones. Keep VMs that
   depend on each other in the same sitting.

### Stage 3. Put the kit on the server

1. Download the zip of the release. Compare its SHA-256 with the one on the release page:

   ```powershell
   Get-FileHash .\HyperV-Node-Setup-<version>.zip -Algorithm SHA256
   ```

   If the two are not the same, do not use the file.
2. Right-click the zip, choose Properties, tick **Unblock** if Windows shows it, and choose OK.
3. Unzip it, and copy the whole folder to the server, to `C:\Program Files\HyperV-Node-Setup`.
   Copy the whole folder, not the script alone. Add no files of your own to the folder
   `HyperVNode`.

Done when: the folder on the server holds `Setup-HyperVNode.ps1`, the folder `HyperVNode` and
`REPORT-TEMPLATE.html`.

Why this folder: only administrators may write under Program Files, and the wizard trusts what it
finds next to its script. Started from a file share or a USB stick, it reads and reports but
changes nothing.

### Stage 4. Start the wizard

1. At the console of the server, sign in with the domain account of stage 1.
2. Open Windows PowerShell as Administrator (Start, type PowerShell, right-click, Run as
   administrator). It must be Windows PowerShell, not PowerShell 7.
3. Type:

   ```powershell
   cd "C:\Program Files\HyperV-Node-Setup"
   Set-ExecutionPolicy -Scope Process Bypass -Force
   .\Setup-HyperVNode.ps1
   ```

The wizard checks the server and shows its first page:

```
  Helpers
     R) Day 0: validate this server and this account before anything else (it only reads)
     D) Storage: make a RAID drive for the VMs (before stage 1, only where it is needed)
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
```

You choose a step by its number and a helper by its letter. Enter takes the number in brackets.
Step 5 and step 6 are never offered by Enter: you type 5 or 6. A step that is done shows the time it
was done. On the `chapter-2` branch the steps of chapter 2 (7 to 18) follow on the same page.

Done when: the lines above the first page show OK for the PowerShell modules and "Member of the
domain" with the name of your domain. A FAIL there names what is missing: fix it and start again.

**Validate on the first day, before anything else.** Type **R** on the first page. The wizard
answers two questions first: does your account have the rights in the domain that step 2 needs,
and do this server and the cluster fit together? For the second one it compares the configuration
version of every VM on the cluster with the versions the Windows of this server runs. If the
answer is NO, stop here: no later step can change it. Put a Windows Server on the server that
runs those versions (Windows Server 2022 runs up to 10.0; Windows Server 2025 runs up to 12.0),
then start again. After the two answers a table shows every right for every step. It only reads.
A row that is not PASS says what to do. NOT KNOWN means that it could not be tested yet: some
rights can be tested only after step 1 or in step 5, and the table says which.

### Stage 5. Make the place for the VMs (only where the server has none)

Skip this stage when the server already has a volume, free space or an empty disk of at least
100 GB for the VMs. Step 1 lists these places and you mark one there.

This stage is for a Dell server with a RAID controller (PERC) whose disks are not yet a RAID drive,
or hold a RAID drive that you want to make anew.

1. Choose **D** on the first page, then the line for the RAID drive in the controller of this
   server.
2. Type the address of the iDRAC of this server. If Windows cannot check the certificate of the
   iDRAC, the wizard shows its SHA-256 fingerprint and asks. Compare it with the certificate that a
   browser shows on the page of the iDRAC, then say yes.
3. Type the user name and the password of the iDRAC account. The password is not shown and not
   saved.
4. The wizard compares the Service Tag of the iDRAC with the one of this server, and goes on only
   when it is the iDRAC of this server. Then it shows the disks and the RAID drives.
5. To make a RAID drive, choose "Make a RAID drive from free disks", mark the disks by their
   numbers, and choose the RAID level from the list. The list says for each level how much room it
   gives and how many failed disks it survives. No level is taken by itself. Then give the drive a
   name (letters, digits, `-` and `_`; 15 at most).
6. Type `yes` when the wizard asks whether to make the drive. It waits for the job of the
   controller and reads the result back.
7. If Windows holds the new disk offline, choose "Bring an empty RAID drive online in Windows".

**Deleting a RAID drive erases everything on it.** The wizard shows the drive and its size and
asks for the typed word `yes`. Before you type it, be sure that nothing on that drive is the only
copy of anything. If you are not sure, stop here and ask the owner of the data.

Done when: the page shows the new RAID drive, and Windows shows a new empty disk. The drive is
left empty: step 1 makes the volume on it.

### Stage 6. Step 1, first part: until the restart

1. Choose **1** on the first page.
2. Answer the questions. Each shows its default in brackets and says why it is asked. The ones
   that matter most:

   | Question | What to answer |
   |----------|----------------|
   | Drive letter and label of the data volume | Where Hyper-V keeps the VMs. C: is never used. |
   | The place for the VMs | Mark one place of the list. Nothing on an existing volume is erased. |
   | Name of the virtual switch | Exactly the switch name on the cluster nodes. |
   | Ports for the switch | The numbers of the ports, for example `1` or `1,2`. |
   | Subnet for the live-migration traffic | A network kept for moves, or Enter for any network. |
   | Name, processors, memory and disk of the test VM | A small VM. It is not one of the workloads. |
   | Configuration version of the test VM | The oldest system the VM must still move to (stage 2, point 3). |
   | Full path of the installation ISO | The ISO of stage 1. |
   | Edition, computer name and address of the test VM | The edition from the list of the ISO; `dhcp` or a fixed address. |
   | Restart Windows by itself | `y` lets the wizard restart the server after the Hyper-V role. |

3. The wizard shows a dry run: every task with what it will do. Read it, then say yes to "Go
   through the tasks now?". Each task is still explained and asked on its own:

   | Task | What it does |
   |------|--------------|
   | 1.1 Ports | names the network ports Port1, Port2 and so on |
   | 1.2 Storage | makes the data volume on the place you marked |
   | 1.3 Firewall | adds or turns on the inbound firewall rules of the wizard, for the Domain and Private profiles |
   | 1.4 Hyper-V role | installs the role; Windows must restart once |

4. Let the server restart (by itself, or restart it yourself).

Done when: the results table shows tasks 1.1 to 1.4 as OK and says that a restart is needed. On a
server that has the Hyper-V role already there is no restart: the step goes on with the tasks of
stage 7.

Your answers are saved next to the script in `HyperV-Node.answers.json`. To change one later,
choose **S** on the first page.

### Stage 7. Step 1, second part: switch, test VM, operating system

1. After the restart, sign in at the console again, start the wizard as in stage 4, and choose
   **1** again. Tasks 1.1 to 1.4 show as DONE.
2. Go through the rest:

   | Task | What it does |
   |------|--------------|
   | 1.5 Host settings | sets what Hyper-V on this server needs to keep, send and receive VMs |
   | 1.6 Switch | makes the virtual switch on the ports you marked |
   | 1.7 ISO | copies the ISO to the data volume |
   | 1.8 Test VM | makes the test VM |
   | 1.9 Operating system | puts Windows from the ISO onto the disk of the test VM, starts it, gives it its address |
   | 1.10 Verify | reads everything back |

   **Task 1.6 moves the network of the server to the switch.** Where the server's own network is
   on the marked ports, the task is marked "THE NETWORK DROPS FOR SOME SECONDS". This is why you
   sit at the console. The task is refused over Remote Desktop or a remote PowerShell session.

   **Task 1.9 asks for the password of the administrator of the test VM.** You type it twice. It
   is not shown and not saved. Nothing is typed inside the VM: the wizard waits until Windows has
   finished its first start and the VM has its address.

Done when: task 1.10 is OK, and helper **T** of the first page ("Check the test VM: is it ready to
move?") shows no FAIL.

If you chose to install the operating system by hand instead, install it from the ISO in the
console of the VM, then choose **P** on the first page: the ISO must leave the VM before it can
move.

### Stage 8. Step 2: link the server with the cluster

Step 2 lets the server and the cluster nodes act for your account towards each other. It changes
computer accounts in Active Directory: the account of this server and of every node gets
constrained delegation. No cluster node is changed.

Think before you do it: after the link, whoever controls the server can act on every node as any
domain user that is not marked sensitive, and the other way round. Link only a cluster that you
trust as you trust this server.

1. Choose **2** on the first page.
2. Type the name of the cluster, or of one of its nodes.
3. The wizard finds the cluster and checks every node (tasks 2.1 and 2.2). It changes nothing yet.
4. Task 2.2a validates your account: what it may write in Active Directory on each computer
   account, and its rights on the nodes that the moves need. If it may write, nothing is asked.
   If it may not, you choose one of two ways. A domain administrator signs in at the console: the
   name and the password are typed there, the password is not shown and not saved, and only the
   changes of the next tasks are made as that account. Or the wizard saves the commands: a domain
   administrator runs them elsewhere, you press Enter, and the wizard reads back from Active
   Directory that every change was made.
5. For each computer account it shows the change and asks "Make this change on <account> in
   Active Directory?" (task 2.3 for this server, task 2.4 for each node). Say yes to each.
6. Task 2.5 refreshes the Kerberos tickets of this server. Task 2.6 reads every account back and
   checks every node again.

Done when: task 2.6 is OK. A change in Active Directory needs some minutes to reach every domain
controller. If task 2.6 says that a node does not see the change yet, wait ten minutes and choose
step 2 again.

If no account at the console may change computer accounts, the wizard saves the commands for a
domain administrator. Hand them over, then choose step 2 again.

If a task fails and the wizard asks "r = try this task again", type r to try it at once: the step
does not start again. After a refusal of Active Directory it asks for another account first.

### Stage 9. Step 3: scan both sides

Step 3 reads the server and every node of the cluster that is up. It changes nothing on either
side.

1. Choose **3** on the first page.
2. The tasks run without a question: 3.1 this server, 3.2 the cluster (hardware, VMs, storage
   health, volumes), 3.3 the path (the slowest link between the two sides).
3. Task 3.4, the transfer test, is optional and asked on its own. It writes test files to measure
   how fast data really travels between the two sides. Say yes if the cluster may take some load
   now.
4. Task 3.5 prints the VMs of both sides and saves the scan.

Done when: task 3.5 is OK. A node that could not be read is named in a WARN or FAIL line: its VMs
are then missing from the scan. Fix the cause and scan again.

### Stage 10. Step 4: the report, and your plan

1. Choose **4** on the first page. Step 4 touches no server: it makes the page
   `HyperV-Node.report.html` from the saved scan and opens it where the server has a desktop.
2. Read the report: whether the VMs fit on the server (processors, memory, storage), how long the
   moves are expected to take, and the checks that did not pass.
3. Write your plan: which VMs move, in which order, and when each may be off (stage 2). Keep VMs
   that depend on each other in the same sitting.

Done when: you have a list of VMs, in order, each with a time when it may be off, and the owner of
each VM has agreed.

The report and the VM list (`HyperV-Node.vms.csv`) hold the names of your VMs, nodes and switches.
Read them before you send them to anybody.

**Fix what the report found, with helper F.** The report names findings on single VMs: processor
compatibility off or in the cluster's own mode, an attached ISO, checkpoints. Type **F** on the
first page: the wizard reads the VMs now and offers one helper for each of these (12.1 to 12.4).
Each helper says what it changes and what the fix risks before it asks. Two of them need the
typed word yes: 12.1 and 12.2 shut a running VM down and start it again (minutes without its
guest), and 12.4 deletes checkpoints, which cannot be taken back. Plan the stop time with the
owner of each VM. Processor compatibility is needed only for a move while the VM runs; a move by
copy shuts the VM down anyway.

### Stage 11. Step 5: prove the path with a test VM

Before a VM that matters moves, a small test VM shows that the way and the rights are right. The wizard makes it in the cluster, with a cluster
role as your VMs have one, and moves it to this server with the same tasks. This is a rehearsal and not a condition: without it the wizard
asks one question before it moves VMs.

1. Choose **5** on the first page. The first time, the wizard asks to install the cluster commands
   on the server (the Windows feature `RSAT-Clustering-PowerShell`). Say yes. It needs no restart
   and does not make the server a cluster node.
2. Read the page. It says what Microsoft supports and what it does not, and what the wizard found
   on this cluster.
3. Choose **1) Prove the path: make a test VM in the cluster and move it to this server**. Read the rights that it needs: one that is
   missing is named, with how it is given.
4. Choose the node and the volume when the wizard asks. Azure Local keeps the volume
   `Infrastructure_1` for itself: it is not offered.
5. Go through the tasks. T.1 makes the test VM in the cluster. The tasks I.1 to I.5 then move it to this server, as in stage 12.

Done when: a line at the end says "The path is proven".

The test VM is empty. It shows the way and the rights, and not the speed. That is in the line "Copied ..." of the first real VM: add its two
times, the copy and the read back.

### Stage 12. Step 5: move VMs from the cluster to the server

Do this in the time you agreed for these VMs.

1. Choose **5** on the first page, then **2) Move VMs from the cluster to this server**.
2. The wizard reads the VMs of the cluster now and shows them: the VMs that can move, the ones
   among them that carry a warning, and the VMs that cannot move as they are, each with its reason.
3. Mark the VMs to move, in a window (or with keys, where the server has no desktop). The window
   lists every VM: a VM with a critical finding is faded and cannot be marked; a warning keeps no VM
   out. Under the list the wizard adds up the disks, the memory and the processors of the marked
   VMs against this server, and it does not take a mark that would overfill it. Mark only what your
   plan says for this sitting. They move one at a time, in the order of the list.
4. Answer "Shut running VMs down for their move?". A no leaves every running VM where it is.
   Then answer "Delete the old disk files at the source after each move?". Only the typed word
   yes deletes them: the old disk files on the cluster are removed after each move, and the copy
   on the server is then the only copy of the VM, apart from your backups. Any other answer, Enter
   too, keeps them as a second copy on the cluster until the VM is seen working: the record of the
   moves names them, and **Remove the old files that earlier moves kept** on the page of
   step 5 deletes them later, after the typed word yes for each VM. While they are there, the
   VM cannot be moved back into its old folder: remove them first.
5. On a cluster where the cloud layer of Azure Local runs, the wizard asks for each VM
   "<VM> was NOT made in Azure: move it?". Type `yes` only when you know that it was not (stage 2,
   point 4).
6. Go through the tasks of each VM:

   | Task | What it does |
   |------|--------------|
   | I.1 Check | reads the VM, its cluster role and the server; changes nothing |
   | I.2 Out of the cluster's care | removes the cluster role of the VM; the VM itself is not changed |
   | I.3 Check again | asks Hyper-V again, now that the role is gone |
   | I.4 Move | shuts the VM down, copies and compares its files, registers it here, starts it |
   | I.5 Verify | reads where the VM is now and what it did not keep by itself |

   A VM that takes no shut-down from outside (no operating system that answers, or its shut-down
   service is off) can only be turned off. The wizard says so at task I.4 and asks for the typed
   word `yes`.

   **Leave the window open during a copy.** If it closes, the VM stays at its source, whole and
   shut down: start it there again.

Done when: the list "THE VMS OF THIS RUN" at the end shows each VM as moved, with its time, and
"this server" as the place where it is now.

### Stage 13. Look at each VM that arrived

The wizard has compared every copied file with its source. Whether the VM does its work is for you
to see.

1. Sign in to the VM, or have its owner do it. Check that its services run and that it has its
   address.
2. Read the WARN lines of task I.5 for this VM:
   - **Start action.** On the cluster, the cluster started the VM. On the server a VM with the
     start action "Nothing" does not start by itself when the server restarts. The wizard prints
     the command that sets it.
   - **MAC address.** A card with a dynamic address has got another one (stage 2, point 6). The
     wizard prints the command that makes the old address fixed again; it needs the VM off.
   - **Network.** Where the VM answered a ping before the move, the wizard has asked it again. A
     VM that does not answer now most likely sits in a VLAN that the switch ports of the server do
     not carry.
3. If a VM does not work on the server, move it back with stage 14 before you change anything else.

Done when: the owner of each VM has seen it work.

### Stage 14. Step 5: move VMs from the server to the cluster

This is the way back to the old cluster, for a VM that should not stay on the loaner. The move
onto the new cluster is part of chapter 2.

1. Choose **5** on the first page, then **3) Move VMs from this server to the cluster**.
2. Mark the VMs. For a VM that came from the cluster, the list says where it came from.
3. Choose the node and the volume, once for all marked VMs. A VM goes back into the folder it came
   from, when the record of the moves names it and it lies on a workload volume; else into a new
   folder on the volume you chose. A folder that still holds files stops the move at task O.1.
4. Answer "Shut running VMs down for their move?". At "Delete the old disk files at the source after each move?" press Enter: they are your
   way back.
5. Go through the tasks of each VM:

   | Task | What it does |
   |------|--------------|
   | O.1 Check | reads the VM, the node and the room on the volume; changes nothing |
   | O.2 Move | shuts the VM down, copies and compares its files, registers it on the node, starts it |
   | O.3 Under the cluster's care | the cluster makes a role for the VM, with the name it had |
   | O.4 Verify | reads where the VM is now and what it did not keep by itself |

   Say yes to task O.3. A VM on a node without a cluster role is not restarted when its node
   fails, and an update run of the cluster does not take it along. The new role has the old name
   but not the rest of what the old role carried (its priority, its preferred owners): set those
   again in Failover Cluster Manager where you had changed them.

Done when: the list at the end shows each VM as moved and names the node, and Failover Cluster
Manager shows a role for each VM.

Then look at each VM as in stage 13.

### Stage 15. Step 6: write the migration report

Step 6 is the last step of this chapter. It writes one page that says what was moved, for your
records and for the owners of the workloads. It changes nothing.

1. Choose **6** on the first page.
2. The wizard goes through three tasks and asks nothing:

   | Task | What it does |
   |------|--------------|
   | 6.1 The record | reads the record of the moves that step 5 keeps (`HyperV-Node.moves.json`) |
   | 6.2 This server now | reads each VM of the record on this server: is it here, its state, its heartbeat, the size of its disk files |
   | 6.3 Report page | writes `HyperV-Node.migration.html` next to the script and, on a server with a desktop, opens it |

3. Read the page. For each move it has one row: the VM, from where to where, when, how (by copy or
   live), how long the VM was away, where it is now, its network cards with switch and MAC
   address, and what to look at (for example a VM that does not start by itself when the server
   restarts). Entries of the record that do not say "moved" are listed apart, and so are the trips
   of the test VM.
4. Know what the page does not know. It asks no other server: for a VM that went to the cluster it
   says what the record says. A VM that you marked and then did not confirm is not in the record,
   so it is not on the page.
5. Run step 6 again after every round of moves: the page is written anew each time. A run
   without a person writes it too: `.\Setup-HyperVNode.ps1 -Step 6`.

With no move on record the wizard says so and writes no page. When this server cannot be read, the
page is written all the same and says so in each row, and the step ends as "not complete".

Done when: the page is there, every VM you moved has its row, and you have read the column "to
look at".

### Stage 16. At the end of chapter 1

1. Keep the folder of the wizard on the loaner. It holds the record of the moves
   (`HyperV-Node.moves.json`), which the next start reads, the migration report
   (`HyperV-Node.migration.html`) and the logs.
2. Keep the test VM of step 1, or delete it: the proof of a path makes a test VM of its own.
3. Do not clean up the loaner now: it carries workloads until chapter 3. Until the wizard has
   the stages of chapter 3, the chapter "Undo, per step" in [GUIDE.html](GUIDE.html) says how to
   take back by hand what the steps did. The order: the VMs first (step 5 brings them back, and
   it needs the link to do so), then the link of step 2, then step 1. Do not leave the link in
   place when the loaner goes: it is a trust between the loaner and the cluster.
4. Before you send a log, the scan, the VM list, the report or the migration report to anybody
   outside, replace the names of your servers, VMs and accounts, and every IP and MAC address,
   with made-up ones.

Done when: every VM of your plan for this chapter runs on the loaner, and its owner has seen it
work.

---

### If something stops

| What you see | What it means | What you do |
|--------------|---------------|-------------|
| FAIL lines at a check task (I.1, O.1), and the tasks after it show as not done | Something stops the move. Nothing was changed. | Read the reasons, fix them, and choose the flow again. |
| Task 1.4 (the Hyper-V role) or the cluster commands of step 5 stay at "Collecting data", and Windows repeats "The plug-in for Hyper-V is taking more time to load than expected" for more than five minutes | The feature installer of Windows waits in this PowerShell window and will not end there. Nothing was installed. Seen on a real server, after the wizard had shown its windows for the ports and the ISO in the same PowerShell window; the wizard now clears what those windows leave behind, but another program in the same window can cause the same. | Press Ctrl+C: the wizard ends. Close the PowerShell window, open a new one as Administrator, start the wizard again and choose the phase again. Your answers are saved, no window is shown, and the phase goes on at that step. |
| A task shows FAIL in the results table | The task did not reach its result. The table and the log say why. | Read the line under the task. Where the wizard asks "r = try this task again", type r to try it at once. Otherwise choose the phase again: it goes on with the steps that are not done. |
| The copy failed before the VM was registered at the other side | The wizard removed its copies and started the VM again where it was. Nothing was moved. | Fix the cause (room, network) and move the VM again. |
| The window closed during a copy | The VM is at its source, whole and shut down. | Start it there again. Delete the files copied until then from the folder the wizard named. |
| The step 5 page offers only "Finish what was left" | A VM is on a node without a cluster role, or an earlier run did not end. | Choose that line: the wizard puts the VM back under the care of the cluster. |
| A WARN says that a VM is registered on two servers | A twin. Two copies of one VM must never run. | Start neither. Look at both, and decide with the owner of the VM which one is the VM. |
| "The path is not proven" | No test VM has moved between this cluster and this server yet. | Do stage 11, or answer y to go on without. Then the first VM is the test of the path. |
| Right after the cluster commands were installed, "Prove the path" stops with "The shared volumes of the cluster could not be read (The name used to access to the cluster is not currently available ...)" | Version 2.1.1 picks the name for the cluster commands before it installs them. Nothing was moved. | Press Enter and choose step 5 again: its page then says that the commands go to a node. Later versions pick the name after the install. |
| Task 2.6 fails right after the link was written | Active Directory has not brought the change to every domain controller yet. | Wait ten minutes and choose step 2 again. |

More cases, each with the exact message, are in [GUIDE.html](GUIDE.html): the chapter "If something
goes wrong", and the part "What stops a move" of the chapter "Step 5: move VMs".

### Planning the stop time of a VM

A VM that moves by copy is away for the time it takes to shut it down, copy its files, read the
copies back to compare them, register it and start it. The copy and the compare take nearly all of
it, and they grow with the size of the disk files.

Measured between two servers of the lab in December 2026, with version 2.8.0 over one port of 1 Gbps: 94 MB a second to copy, and 102 to read the
copy back. From that, as a first estimate for a network of 1 Gbps, in either direction:

| Disk files | Away for about |
|------------|----------------|
| 20 GB | 10 minutes |
| 50 GB | 20 minutes |
| 100 GB | 35 minutes |
| 500 GB | 3 hours |
| 1 TB | 6 hours |
| 20 TB, all VMs together, one after the other | 5 days |

These are estimates. Your network, your disks and the load of the cluster change them. The times
of the first VM that you move yourself are the figures to plan with: add the two times in its line "Copied ...", the copy and the read back. Step 16 tells the times from its own last moves,
once it has made one.

What counts is what the disk files hold now, not the size the disk was made with: a dynamic disk
of 127 GB with 22 GB written is copied as 22 GB.

---

## Chapter 2: Set up the new cluster and move the workloads to it

A server is made the first node of a new Azure Local cluster: a node of the old cluster that is freed for it, or a server that is new.
Then every VM moves to the new cluster, those of the old cluster and those that the loaner carries since chapter 1. At the end of this
chapter nothing that you need runs on the old cluster or on the loaner.

The whole way as a chart, a run of step 16, and what to do when it stops:
[docs/FLOW-CHARTS.md](https://github.com/gusitde/hyperv-node-setup/blob/main/docs/FLOW-CHARTS.md).

### Chapter 2 on one page

| Stage | What you do | What it changes |
|------|-------------|-----------------|
| 17 | Choose your way: does the new cluster stand already? | nothing |
| 18 | Steps 7 and 8: the requirements and the rights | the tools on the loaner; rights in Azure, in Active Directory and on the servers |
| 19 | Steps 9 and 10: the parameters and the plan | nothing (they write files next to the script) |
| 20 | Steps 11 and 12: free one node of the old cluster | one node is paused; its VMs move to the others while they run |
| 21 | Step 13: check the server | almost nothing (LLDP is on for a minute; one optional task sets two ports of a switch) |
| 22 | Step 14: install the server | **the server is erased** and installed anew |
| 23 | Step 15: form the cluster | Active Directory, Azure and the server |
| 24 | C, "Catch up": the new cluster stands already | nothing (it writes the parameters file) |
| 25 | Step 16: the first VM | one small VM |
| 26 | Step 16: the other VMs of the old cluster | the VMs you mark |
| 27 | Step 5: the VMs of the loaner | the VMs you mark |
| 28 | Step 6 and C: what was moved, and what is left | nothing |
| 29 | Step 17: does anybody still need the old cluster? | nothing in this version |

---

### Stage 17. Which way is yours?

- **The new cluster does not stand yet.** Do the stages 18 to 23: the wizard builds it. Then go on with stage 25.
- **It stands already**, built in the portal of Azure for example. Go to stage 24.
- **You only move VMs from the old cluster to the new one.** Go to stage 25. For that day there is a page with a list to tick off:
  [MOVE-VMS.md](https://github.com/gusitde/hyperv-node-setup/blob/main/MOVE-VMS.md).

### Stage 18. Steps 7 and 8: the requirements and the rights

Two people share this stage: the administrator who gives the rights, and the person who does the work. When no right is
missing, step 8 is not needed.

1. The administrator chooses **7**. After a yes the wizard installs the PowerShell tools of Microsoft on the loaner. It signs in to Azure for
   this window, and lets you choose the subscription, the resource group and the place in Active Directory from lists. Task 7.2 asks who you
   are: answer that you are the administrator, and name the two accounts of the person who does the work. One person who is both answers "Both".
2. The administrator chooses **8**. The step first writes the list of what it is about to give, as a page. Then it asks for each right, with the
   name of the account typed, and reads each one back.
3. The person who does the work chooses **7** with their own account. It reads whether the subscription, the accounts and the loaner are ready,
   and writes the page `HyperV-Node.rights.html`, which names every right that is missing.

Done when: no line of step 7 reads MISSING.

### Stage 19. Steps 9 and 10: the parameters and the plan

1. Choose **9**. It asks once for the names, the addresses and the time servers of the new cluster. Every question shows an example, and what
   is known already is offered.
2. Task 9.3 reads whether the names and the addresses are free. Let the person who owns the network read the page
   `HyperV-Node.newcluster.html`.
3. Choose **10**. It reads both sides and makes three sums: can the first node be freed, do the loaner and the first server hold every VM,
   and can the first server start a cluster alone. The page `HyperV-Node.plan.html` says where each VM goes, and in which wave.

Done when: the plan page reads as ready. When a sum does not fit, make room first: going on does not make it fit. With two servers at the
start some of its sums read NOT CHECKED, and the page never reads as ready: read its lines yourself.

### Stage 20. Steps 11 and 12: free one node of the old cluster

Leave this stage out when the new cluster starts on servers that are no nodes of the old one.

1. Choose **11**. The step reads the old cluster, and stops before its question when the other nodes cannot carry everything.
2. Type the name of the node. The cluster moves its VMs to the other nodes while they run, and the step reads that none is left on it.
3. Choose **12**. The paused node becomes a server of the plan. It stays a member of the old cluster, paused: Microsoft takes no node out of an
   Azure Local system.

Done when: step 11 has read that the node owns no VM and no role, and step 12 has found its server by the service tag.

The way back until stage 22: choose **11** again. It offers to resume the node.

### Stage 21. Step 13: check the server

1. Choose **13**, and the server.
2. The step reads the server, lets Microsoft's own checker judge its hardware and its way to Azure, and reads its cables. It erases nothing.
3. Read the report pages, and mend what reads MISSING before you go on: a firewall rule, a port, a driver.
4. Task 13.7 is optional, and only for storage through Dell switches with SmartFabric OS10. It has not run against a real switch yet.

Done when: every task is OK, or you know why a line is open and that it can stay so.

### Stage 22. Step 14: install the server

**This stage erases the server.** Its old system and what is on its data drives are gone for good.

1. Look once more: nothing that you need is on this server, and there is a backup of every VM.
2. Choose **14**. The step signs in to the iDRAC of the server, reads its settings and its boot mirror, and shuts its old system down.
3. The step asks for the service tag three times: before it shuts the old system down (14.3), before it installs the new one (14.5: from here
   on there is no way back), and before it clears the data drives (14.7). Then it registers the server with Azure Arc.
4. When the cluster starts with two servers, do the stages 21 and 22 for the second one too.

Done when: the last task reads the server as connected in Azure.

### Stage 23. Step 15: form the cluster

1. Choose **15**. It makes the unit and the deployment account in Active Directory, and in Azure the vault with its secrets and the roles.
2. Task 15.3 lets Azure validate the plan. On the way Azure joins the servers to the domain and restarts them: 20 to 45 minutes.
3. Task 15.4 asks for the name of the cluster, typed. Then Azure works alone for two to three hours. You may close the window: choose **15**
   again later, and the task finds the deployment.
4. Tasks 15.5 and 15.6 read the finished cluster, and the places for the VMs.

Done when: tasks 15.5 and 15.6 are OK. Go on with stage 25.

### Stage 24. C, "Catch up": the new cluster stands already

1. Choose **C**, then the new cluster and the old one. It reads both and the loaner, and changes no server.
2. Answer y. The wizard takes over the names and addresses that it read, and marks the steps that the finished cluster has settled.
3. Read the lines K-4 and K-5 at the end. They say whether the new cluster has the memory and the room for every VM that still has to move.
   When one reads MISSING, make room first or move fewer VMs.
4. **Before the first VM moves, write down the names of all VMs** of the old cluster, those on the loaner too: one name in each line, in a text file
   `HyperV-Node.vms-before.txt` in the folder of the wizard. Stage 29 asks for them. A scan of step 3 from before the first move does the same.

Done when: the page `HyperV-Node.catchup.html` is there, and you have read what is left to do.

### Stage 25. Step 16: the first VM

1. Tick off the list "Before the first move" in [MOVE-VMS.md](https://github.com/gusitde/hyperv-node-setup/blob/main/MOVE-VMS.md).
2. Choose **16**, the old cluster, the new one, and there a node and a volume. Read the list: it says for every VM whether it can move, and what
   is held against it.
3. Mark one small VM of 1 GB or more that runs and that nobody misses for ten minutes. Answer each question. At its old disk files press
   Enter: they are your way back. A network card with a dynamic MAC address gets another one, and with DHCP often another IP address.
4. Look at the VM yourself: does it run, has it its address, does its program answer?
5. Do the same with one VM of each VLAN. A VLAN that the switch ports of the new server do not carry shows only there.

Done when: these VMs work at their new place, and you have seen it.

### Stage 26. Step 16: the other VMs of the old cluster

1. Plan what may be off, and when: see "Planning the stop time of a VM" at the end of chapter 1.
2. Choose **16** again and mark the list. One typed yes can stand for all of it now: a table says from about when each VM is off, and for how
   long. Then they move one after the other without a question. S in the window ends the run after the VM that is moving.
3. Leave the window open, and look at it every morning and every evening. When its last line says that a VM is off and is tried again, or that a
   server does not answer, act at once: [MOVE-VMS.md](https://github.com/gusitde/hyperv-node-setup/blob/main/MOVE-VMS.md) says what to do.
   Never close the window to end a run. The table at the end has a line for every VM.
4. Domain controllers move last, one at a time, with every question, and only while another one runs.

Done when: the list of step 16 shows no VM any more that has to move, its lines X-3 and X-9 read OK (a VM whose role was stopped, or that is on a
node that is down or paused, is in no list), and no name of your list is missing.

### Stage 27. Step 5: the VMs of the loaner

1. Choose **5**. The wizard asks which of the two clusters you mean: the new one. Then choose **3) Move VMs from this server to the cluster**.
2. The path to the new cluster is not proven yet. Prove it with the test VM as in stage 11, or answer y to go on without, and move one small VM
   first.
3. Go on as in stage 14, with the new cluster in the place of the old one.

Done when: no VM that you need is left on the loaner.

### Stage 28. Step 6 and C: what was moved, and what is left

1. Choose **6**. Its page says what step 5 moved. What step 16 moved is not on it: that stands in the table at the end of each run, and in the
   record `HyperV-Node.cluster-moves.json`.
2. Choose **C** once more. It reads both clusters and the loaner again, and says what is still open.

Done when: every VM of your list has its place on the new cluster, and its backup runs there.

### Stage 29. Step 17: does anybody still need the old cluster?

1. Choose **17**. Task 17.1 reads in twelve lines whether anybody needs the old cluster any more. One of the first nine that does not hold stops
   the step, and says what still runs there. One of them compares with the names from before the first move (stage 24).
2. Tasks 17.2 and 17.3 list what is still stored on its servers, and what it leaves in Azure, in Active Directory and in the DNS, each with who
   takes it away.

In this version the step takes nothing down: the tasks that take something away (17.4 to 17.8) are a dry run. Keep the old cluster until
the VMs have worked for some days. The old disk files on it are the way back.

---

## Chapter 3: Add servers to the new cluster, clean up the loaner and the old cluster

**This version does only a part of this chapter.** The rest is work by hand, as Microsoft describes it, until the wizard has the tasks.

### Stage 30. Step 18: compare a server with the cluster

Choose **18**. It reads the new cluster through one of its nodes, and the server that is to join it, and compares the two in ten lines. After
a join it judges the storage. In this version it joins no server.

Done when: every one of the ten lines is OK, or you know what has to be made right before the join.

### What stays to be done by hand

- **Before a server is taken out of the old cluster:** end every run of step 16, and settle the moves that a run left open. Once that server
  is a node of the new cluster, the path of an old disk file there can be the disk that a VM runs on. So never delete old disk files by
  the name of a server alone.
- **The old cluster, and the join of its servers to the new one:** as Microsoft describes it for Azure Local.
- **The loaner:** the chapter "Undo, per step" in [GUIDE.html](GUIDE.html) says how to take back what steps 1, 2 and 5 did. The link of step 2 goes when
  the loaner goes: it is a trust between the loaner and the cluster.
