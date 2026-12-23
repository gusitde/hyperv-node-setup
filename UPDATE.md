# Update the wizard to 2.7.0 (from 2.6.1, 2.6.0, 2.5.2, 2.5.1 or 2.5.0)

This page is for you when the wizard (Setup-HyperVNode) already runs on a server in version 2.6.1,
2.6.0, 2.5.2, 2.5.1 or 2.5.0 and you want version 2.7.0 there. It takes about five minutes, most of it the
download. The update itself runs for about one minute.

**Why 2.7.0.** A new cluster can start with two servers. One new task is optional: 13.7 reads the switches
of the storage ports, when they are Dell switches with SmartFabric OS10. And two windows of the wizard wait
for each other when they write. See "What is different for you in 2.7.0" below. When you come from 2.6.0 or
older, read "What is different for you in 2.6.1" too: that version mended the two limits that the release
text of 2.6.0 names.

**What the update does.** It puts the files of the new version into the folder that you already use.
**What stays.** Everything that the wizard saved in that folder: your answers, the notes of the
steps, the scan, the reports, the record of the moves and the logs. The steps of the wizard that you have done
stay done. Nothing on the server is changed but that one folder: no VM, no switch, no setting of
Windows, nothing on the cluster.

Do not copy the new folder over the old one by hand, and do not start again in an empty folder: both
lose what the wizard saved.

## Before you start

- You are at the server on which the wizard runs, signed in as you always are for the wizard, in
  Windows PowerShell started as Administrator.
- No move is running. Do the update between two moves, and close every other window in which the
  wizard is open.
- You know the folder of the wizard. In this page it is `C:\Program Files\HyperV-Node-Setup`.
- The first lines of the wizard show `V 2.6.1`. With `V 2.6.0`, `V 2.5.2`, `V 2.5.1`, `V 2.5.0`, `V 2.4.3`, `V 2.4.4` or
  `V 2.4.5` the steps are the same: the screen names that version where this page says 2.6.1 (with 2.4.x
  the last line of helper U says "phases" where this page says "steps"). If they show an older version,
  go to "If your version is older than 2.4.3" below.

## Step by step

1. **Download the zip to the server.** Take `HyperV-Node-Setup-2.7.0.zip` from the
   [release 2.7.0](https://github.com/gusitde/hyperv-node-setup/releases/tag/v2.7.0).

2. **Compare its SHA-256.** It must be the value below. If it is not, do not use the file: download
   it again.

   ```powershell
   Get-FileHash .\HyperV-Node-Setup-2.7.0.zip -Algorithm SHA256
   ```

   ```
   A9A6796EEF995EBB09C3E8154AD183B9FA0AE4E5012405426DC46B0FA4E51FB3
   ```

3. **Unblock the zip** if Windows shows **Unblock** in its properties (right-click, Properties).
   You do not unzip it: the wizard reads the zip itself.

4. **Start the wizard as you always do**, and type **U** on the first page:

   ```
        U) Update: put a newer version of the wizard into this folder (what you have done stays)
   ```

5. **Choose the zip.** A file window opens: go to the zip and choose it. On a server without a
   desktop the wizard asks for the path, and you type it.

6. **Read what the wizard found, and say yes.** It shows the version in the zip, the version in the
   folder, and the SHA-256 of the zip. Compare the SHA-256 with step 2 once more, then answer **y**:

   ```
     INFO  The zip C:\Users\you\Downloads\HyperV-Node-Setup-2.7.0.zip holds version 2.7.0. This folder (C:\Program Files\HyperV-Node-Setup) holds version 2.6.1.
     INFO  SHA-256 of the zip: A9A6796EEF995EBB09C3E8154AD183B9FA0AE4E5012405426DC46B0FA4E51FB3

     Put version 2.7.0 into this folder?
     ...
     > [y/N]:
   ```

   Where the three dots stand, the wizard says in four lines what the update does. A no, or
   Enter, changes nothing and takes you back to the first page.

7. **Wait for the last lines.** The wizard copies the folder as it is to a folder next to it, replaces
   its own files, compares each of them by SHA-256, and reads every file that you saved before and
   after:

   ```
     OK    The folder as it was is copied to C:\Program Files\HyperV-Node-Setup.before-2.7.0-<date>-<time> (<n> file(s)).
     OK    C:\Program Files\HyperV-Node-Setup holds version 2.7.0 now: 382 file(s) of the wizard, each the same as in this folder (SHA-256).
     OK    <n> other file(s) are as they were (SHA-256 before and after): HyperV-Node.answers.json, HyperV-Node.phases.json, ...
     INFO  Those are what the wizard saved (answers, notes of the steps, scan, reports, records, logs) and what is yours.
     INFO  Start the wizard in C:\Program Files\HyperV-Node-Setup as before: the first page shows the steps you have done.
     INFO  The folder as it was (version 2.6.1) stays in C:\Program Files\HyperV-Node-Setup.before-2.7.0-<date>-<time>: remove it once the new version has run.
     OK    This folder holds version 2.7.0 now. This window still runs version 2.6.1.
     INFO  The wizard ends now. Start it again: it runs the new version, and the first page shows the steps you have done.
     INFO  Exit code 11: this folder holds a new version of the wizard, or the files of an earlier install: start it again.
   ```

8. **Start the wizard again**, the same way as before.

## How you know that it worked

- The three OK lines of step 7 are there: the copy, "holds version 2.7.0 now: 382 file(s)", and
  "other file(s) are as they were".
- The first lines of the wizard now show `V 2.7.0`.
- The first page shows the same steps as done as before the update, with the same times.
- Step 13 lists a seventh task when you choose it: 13.7, "Storage ports on the switches".
- When you come from 2.5.2 or older: the first page now lists step 16, "Move VMs to Azure Local".

When the new version has run and you are content, remove the copy
`C:\Program Files\HyperV-Node-Setup.before-2.7.0-<date>-<time>`. Until then it is your folder exactly
as it was before the update.

## If something stops

| What you see | What it means | What to do |
|---|---|---|
| The first page has no helper U | The folder holds a version older than 2.4.3 | Use "If your version is older than 2.4.3" below |
| The SHA-256 is not the one of step 2 | The file is not the release zip | Do not use it. Download it again from the release page |
| The wizard refuses the zip and says why | It is not a zip of the wizard, or it is older than the folder | Choose `HyperV-Node-Setup-2.7.0.zip`. Nothing was changed |
| "FAIL  The update did not end: ..." and "The folder was not changed." | A step failed before any file was replaced | Read the reason, put it right, type U again |
| "FAIL  The update did not end: ..." and a line "To put the folder back as it was: ..." | A step failed after files were replaced | Run the two commands of that line, then start again at step 4 |

## Going back to the version you had

The copy of step 7 is the folder as it was. To go back, close the wizard and run, as Administrator,
with the name of your copy. Nothing is deleted: the folder with 2.7.0 is set aside under another
name.

```powershell
Rename-Item -LiteralPath 'C:\Program Files\HyperV-Node-Setup' -NewName 'HyperV-Node-Setup.with-2.7.0'
Rename-Item -LiteralPath 'C:\Program Files\HyperV-Node-Setup.before-2.7.0-<date>-<time>' -NewName 'HyperV-Node-Setup'
```

Start the wizard as before: it runs the version you had again. What the wizard saved after the update
(new logs, a move that you made with 2.7.0) is in the folder `HyperV-Node-Setup.with-2.7.0`, not in
the folder you went back to. Remove that folder only when you are sure that you need nothing from it.

## If your version is older than 2.4.3

Its first page has no helper U. The new zip brings its own update script, which does the same:

1. Close the wizard.
2. Unzip `HyperV-Node-Setup-2.7.0.zip` to a new, empty folder. Not into the folder you use.
3. Open Windows PowerShell as Administrator in that new folder and run:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass -Force
   .\Update-HyperVNode.ps1 -Folder 'C:\Program Files\HyperV-Node-Setup'
   ```

4. Answer **y** to its one question. Its last lines are the first three OK lines of step 7 (the
   copy, "holds version 2.7.0 now: 382 file(s)", "other file(s) are as they were"), and it ends with
   exit code 0. The lines about the window and about exit code 11 come only from helper U. A no ends
   the script with exit code 2 and changes nothing.
5. Start the wizard from the folder you use, as before.

## The other way: a new folder, and the old one stays as it is

If you would rather keep the old folder untouched: unzip the new version to a new folder under
`C:\Program Files` (for example `C:\Program Files\HyperV-Node-Setup-2.7.0`), start the wizard there,
type **I** on the first page, and choose the folder of the earlier install in the folder window.
After your yes the wizard copies what was saved there into the new folder, compares each file by
SHA-256, and ends with exit code 11. Start it again: the first page shows the steps you have done.
The old folder is not changed. From then on, start the wizard from the new folder.

## What is different for you in 2.7.0

Every task does what it did in 2.6.1, but for what these points name.

- **Step 15 forms a cluster from one server or from two.** The number of servers at the start (task 9.2)
  decides. With two, task 15.2 also makes a witness in Azure (a storage account) and keeps its key as a
  third secret, and task 15.5 reads an eighth line. A plan for one server is formed as before.
- **Task 15.3 says what Azure's validation does**: it joins the servers to the domain and restarts them,
  20 to 45 minutes in all. With ports for storage, tasks 15.3 and 15.4 take away the VLAN that Azure's
  own test left on them: those ports start again, a few seconds each.
- **Task 15.4 goes on with a stopped deployment only for the same servers and the same witness** that the
  parameters file names. Otherwise it is left out, and says what Azure began and what the file says now.
- **For tasks 15.3 and 15.4 use one window.** When another window sent a plan while this one waited, this
  one sends and changes nothing more, and says so. Two that send right after each other are not kept apart:
  Azure can show the old state for a moment.
- **Task 15.4 shows the plan before you type the name of the cluster**, also in a window that is not signed
  in to Azure yet: that window asks for the sign-in first. A value that you change in task 9.2 after task
  15.3 is not in that plan: as long as no deployment has begun, choose task 15.3 again for it. A deployment
  that stopped keeps the values it began with.
- **Task 13.7, "Storage ports on the switches" (new, optional).** It is asked after task 13.6, and a no
  leaves it out. It is only for storage through Dell switches with SmartFabric OS10. It signs in to the
  switches of the two storage ports with the OpenSSH client of Windows, reads what they have for these
  ports, and lists every setting as OK, DIFFERENT, MISSING or NOT READ. It sends lines of these two ports
  and their storage VLAN only after the name of the switch was typed, and nothing else ever. When a
  switch could not be read, after a mistyped password for example, the task fails and r tries it again
  at once. Once the task runs, a setting that does not read OK marks step 13 as not complete on the first
  page. It has not run against a real switch yet.
- **Two windows of the wizard wait for each other** when they write into the parameters file, the record
  of the rights or the record of the paused nodes, ten seconds at most. No note of a server gets lost
  there any more, and none stands under another server. Both windows must run 2.7.0: an older one does
  not wait.
- **What steps 12 to 14 note of a server stands under its service tag** in the file
  `HyperV-Node.newcluster.json`, and no longer under its number. You need to do nothing: the first write
  changes it. An older version does not find these notes. So do not copy this file from the folder of
  2.7.0 into the folder of an older version: it would offer to install a finished server again.
- **Step 14 says when it could not note something**, and what follows from it.
- **A new system takes no address by DHCP on its other ports (step 14)**, once its management port has its
  address: Azure's own check refuses one. A system that you installed with 2.6.1 or older is not changed:
  task 15.3 names such a port, and the command that takes the address away.
- **Tasks 15.5 and 15.6 sign in as ASBuiltInAdmin**: the deployment gives the local administrator of the
  servers this name, and leaves the password. They ask you for the same password as before.
- **A free address is not called taken because of a second port** of the server that the wizard runs on
  (tasks 9.3 and 15.3).

## What is different for you in 2.6.1

This is for you when you come from 2.6.0 or older.

Every task does what it did in 2.6.0, but for what these points name.

- **Tasks 9.3 and 15.3 take longer to say that an address is free**, up to sixteen seconds an address. They
  wait until Windows knows whether a machine is there that answers no ping. You no longer need to run
  task 9.3 again shortly before step 15 for that reason.
- **Two windows for steps 9, 13 and 14 no longer mix up the servers.** What steps 13 and 14 note of a
  server stays with that server, also when task 9.2 changes the plan in another window. One window for
  these steps is still the simpler way: when two windows write in the same moment, what one of them wrote
  can get lost, or stand under the number of another server. While task 9.2 is answered again, let no
  other window run steps 12 to 14.
- **A server counts by its place in the list of the parameters file.** What its number "order" says no
  longer matters. This is of interest only if you changed the file `HyperV-Node.newcluster.json` by hand:
  then choose steps 12 and 13 again before step 14, while the old system of the server still runs. If it
  no longer runs, look at the old cluster yourself before task 14.7: it must not need the drives of this
  server any more.
- **A resume whose answer got lost (step 11)** is seen: the task reads that the node is up, says so and
  goes on. Before, it failed, and the node stayed out of the VM placement of Azure Local. Version 2.6.1
  does not find a node that an earlier version left like that. Pause and resume it once more with step 11.
- **The texts of steps 13 and 14 say who paused a node**, also when it was not the wizard.

## What was new in 2.6.0, when you come from 2.5.2, 2.5.1 or 2.5.0

Chapter 1, the update, the helpers of the first page and every task of chapter 2 up to step 17 do
what they did in 2.5.2, but for what the points below name: the old disk files in step 5, the
examples and the confirmations of the typed questions, the new checks of task 9.3, an OU and an
account made beforehand (tasks 7.2 to 15.1), the names in Azure, the time zone, a node that is
paused already (step 11), data drives that come out of an old cluster (task 14.7), and an account that
has its rights in Azure on the resource group alone (tasks 7.4, 8.5, 9.2, 9.3 and 15.2).

- **"Move VMs to Azure Local" (new; step 18 then, step 16 now).** It scans the cluster that the VMs leave and the one
  that takes them, writes the page `HyperV-Node.cluster-move.html`, and moves the VMs that you mark
  one at a time, straight from one cluster to the other, by copy and shut down. Each VM goes through
  tasks of its own, each explained and asked: check (V.1), out of the care of the cluster it leaves
  (V.2), the move by copy (V.3), under the care of the cluster that takes it (V.4), verify (V.5),
  start a VM that was off (V.6), and its old disk files (V.7). The record of the step is
  `HyperV-Node.cluster-moves.json`.
- **Seen on real machines:** on two lab systems, one empty test VM moved from a four-node system to a
  two-node one and was away for 10 seconds; the run back was refused, because the storage pool of
  the four-node system had no room.
- **Production VMs are seen working.** A VM that ran must run again on the node that took it, and
  answer (heartbeat) when it answered before the move, or task V.5 fails. A VM that was off is
  started only after a yes.
- **Nothing is deleted without the typed word yes.** In that step the old disk files stay on the node
  that the VM came from until task V.7, which deletes them only after the typed word yes, and only
  once task V.5 saw the VM on the new node. In step 5 the question is now "Delete the old disk files
  at the source after each move?": only the typed word yes deletes them, and Enter keeps them. In
  2.5.2 and before the question was "Keep the old disk files at the source after each move?", and
  Enter removed them. A run that is not asked keeps them too, and "Prove the path" never asks: its test
  VM holds nothing, and its old copy goes. Files that stayed, kept or still there after a yes, are named
  in the record and in the migration report, and are removed later with "Remove the old files that
  earlier moves kept" on the page of step 5, as before.
- **Data drives of an old cluster are emptied in one run (task 14.7).** Windows does not show a
  drive among its disks while the pool of an old cluster is still on it, and up to 2.5.2 the task
  looked only there. Now it lists such drives with the name of their old pool and empties them all
  after the typed service tag. What is on them is gone for good, as before. A disk that another
  system lends (iSCSI, Fibre Channel) is left alone.
- **The notes of a server follow the server.** When task 9.2 puts another server into a place of the
  plan, what steps 12 to 14 noted of the first one moves with it by its service tag, and is never read
  as a note of the new one.
- **An account with rights on the resource group alone can do the work.** Azure can refuse such an
  account what is asked of the whole subscription: whether a name is free, and the definition of a role.
  The wizard now reads a role and an existing vault or storage account at the resource group. A new name
  that the account may not ask about reads NOT CHECKED in task 9.3, and task 15.2 makes the vault: Azure
  itself refuses a name that is taken. This has not run with such an account on a real Azure yet.
- **Every typed question shows what to type, and every answer is confirmed.** The questions of step 9,
  and the other questions of chapter 2 where a value is typed, carry an example of their form, like
  `10.10.50.60` for the first of the six addresses (one address: the wizard takes it and the five after
  it). An answer of step 9 that is taken is shown at once as the wizard keeps it, like
  `OK  Taken: 10.10.50.60, so the six addresses are 10.10.50.60 to 10.10.50.65`; an answer in a form
  that cannot be used is said with the reason and asked again, as before.
- **Task 9.3 checks the network around the new cluster.** Three more lines: the gateway answers (P-12;
  one that refuses pings reads NOT CHECKED), every DNS server answers and knows the domain controllers
  of the domain (P-13), every iDRAC answers on its port (P-14). An address that answers nobody reads OK
  only when this server stands in its network, and NOT CHECKED from another one (P-4 and P-5; task 15.3
  says the same of the six addresses); a time server that does not answer reads NOT CHECKED with the
  reason, MISSING only when none is named (P-11).
  The question of the OU says what it is: a new OU for the cluster alone, not the cluster; to have it
  inside the OU of the old cluster, choose that OU as the place in task 7.2.
- **An OU and a deployment account that are there already can be used.** Task 7.2 asks, for the OU
  that is reached, whether it is a place for a new OU (Enter, as before) or the OU of the new
  cluster, made for it beforehand. For such an OU, steps 7 and 8 need and give no right to make an
  OU, and task 9.2 takes it without a question. An OU that holds a computer account or OUs of its
  own is never taken, and step 15 never runs Microsoft's tool on one that holds a computer. Task 9.2
  lists the OUs in the place of task 7.2 and, for the one chosen, the accounts in it, each "(there
  already)", and last "A new OU" or "A new account", typed as before. The typed name of an OU that
  is there takes that OU; the name of one that cannot be taken is refused with the reason and asked
  again. Task 9.3 then reads the chosen OU and account as Microsoft's own tool prepares them (lines
  P-15 to P-17): the OU holds no computer and no OU of its own, the account lies in it, is enabled
  and its password never expires, it holds its three rights on the OU (create and delete computer
  objects, read every property, full control of the BitLocker recovery information), and the OU
  blocks the policies from above. What is missing, step 15 adds with Microsoft's tool after its
  question; it keeps the OU and the account, and makes nothing in place of one that has gone. An OU
  that holds accounts of other people is taken, and task 9.3 and task 15.1 say how many: the
  policies from above stop for them too. An OU that is there is completed by a domain administrator,
  or by an account that the access list of that OU gives the rights for it; for an OU that is still
  to be made the right of task 8.6 is not enough for the account in it; for anybody else the
  commands are written for a domain administrator. An entry on the OU that denies one of the three
  rights stops step 15 before its question. What your account may not see in Active Directory reads
  NOT CHECKED, never free, and an OU that it cannot look into is asked again in task 7.2. Read on a
  real OU that Microsoft's tool prepared: its account holds all three rights. The password of an
  account that is there is asked once, and stays: it is proven once before Microsoft's tool runs,
  and a mistyped one makes nothing. When task 7.2 is answered again after task 9.2, task 9.3 and
  step 15 say so, and task 9.2 is answered again first.
- **Names in Azure are checked when they are typed.** Step 9 lists the vaults (and, from two servers on,
  the storage accounts) that lie in the resource group of the new cluster already, and takes a new name
  typed. A typed name is asked of Azure at once: one that somebody else holds, or that a deleted vault
  still holds, is said with the reason and asked again. Without the sign-in of the window, the line says
  that task 9.3 asks Azure. Nothing is made in Azure in step 9. A vault that gives its rights by access
  policies is not offered, and task 9.3 reads it MISSING: step 15 needs one that gives its rights by
  roles. A vault that is closed to the public network reads NOT CHECKED there, never OK. A storage
  account that is there already and refuses its access key reads MISSING (the witness signs in with that
  key); one that is closed to the public network reads NOT CHECKED.
- **Step 11 takes a node that is paused already.** A node that somebody else paused is not paused
  again: task 11.1 reads that it owns no VM and no role, the record notes it as found paused, and
  the step and step 12 go on with it. One that still holds a VM or a role stops the step, which
  names them. When such a node is resumed later (the step chosen again), it is resumed without
  failback: the wizard moves back only what it moved away, and the question says so. A run that was
  cut short goes on from its record; when that holds only the start of a pause, task 11.1 asks who
  paused the node. A pause that never ran is never read as the wizard's own.
- **The time zone is typed by its letters.** EST, CST, MST, PST, UTC and the like (or the name of
  Windows, in any case); the line of the answer names the zone in full, like "Eastern Standard Time,
  (UTC-05:00) Eastern Time (US & Canada)".

If you come from 2.5.1 or 2.5.0, read also what changed in 2.5.2, in its
[release notes](https://github.com/gusitde/hyperv-node-setup/releases/tag/v2.5.2): the launcher of
chapter 2 starts under Windows PowerShell 5.1. If you come from 2.5.0, read also the
[release notes of 2.5.1](https://github.com/gusitde/hyperv-node-setup/releases/tag/v2.5.1): seven more
tasks of chapter 2 do their work, and task 8.7 changes servers. If you come from 2.4.5 or older, read
also the [release notes of 2.5.0](https://github.com/gusitde/hyperv-node-setup/releases/tag/v2.5.0):
the first release with chapter 2, where a phase became a step and a step became a task.
