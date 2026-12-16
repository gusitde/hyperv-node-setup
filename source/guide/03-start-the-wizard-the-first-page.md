## Start the wizard: the first page

Start the wizard from the folder, in the PowerShell window that you opened as Administrator:

```powershell
.\Setup-HyperVNode.ps1
```

There is no dry-run switch. A phase that changes something shows a dry run first, and the wizard asks before it changes anything.

### What you see first

1. A banner with the version (V 2.4.5).
2. A SERVER section: the PowerShell modules, the server model and Service Tag, the Windows version, the storage controller, and whether the server is a member of a domain. Without a domain it shows a WARN: Kerberos live migration needs both hosts in Active Directory. The run stops here, with a FAIL and exit code 1, when you are not Administrator, when this is PowerShell 7, when a module is missing, when this is a client Windows, or when the processor cannot run Hyper-V. Two things only warn, and the run goes on: a Windows Server older than 2022 (build below 20348), and a folder of the wizard that is not on the server's own disk (a file share, a drive that is not fixed) or that accounts other than the administrators group, the system and the account that runs the wizard can change. For that folder the WARN says the place, or who and what, and that phase 1, phase 2, phase 5 and "Prepare the test VM for a move" do not start from it. Phases 3 and 4 and the checks go on. A phase that does not start says so with a FAIL (see the chapter on copying the folder). The PowerShell 7 line says: "This is PowerShell 7.x (pwsh). The wizard is made for Windows PowerShell 5.1: start "Windows PowerShell" as administrator (powershell.exe) and run it there. Nothing was changed."
3. The first page:

```
-- First page ----------------------------------------------------------------
  INFO  Settings from: questions

  What would you like to do?

  Chapter 1 - The loaner: prepare it, scan the workloads, move the first workloads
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

  Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over
    20) Requirements and rights: is everything there before the work starts?
    21) Give the person who does the work the rights for it (for an administrator)
    22) The parameters of the new cluster: names, addresses, the unit, where it lives in Azure
    23) Plan and fit: do the workloads fit at every stage? (it only reads)
    24) Pause one node of the old cluster and move its workloads to the other nodes
    25) Take the paused node out of the old cluster
    26) Prepare a server for the new cluster (its readiness; its data drives are cleared after the typed word)
    27) Install a server through its iDRAC and register it with Azure Arc
    28) Form the new cluster from one server
    29) Add a server to the new cluster
    30) Take down the old cluster and remove everything it left

     R) Day 0: validate this server and this account before anything else (it only reads)
    12) Fix issues: helpers for what the report found on the VMs (each is explained and asked)
     L) Logs: collect them in one zip for support (it only reads, and writes one zip file)
     U) Update: put a newer version of the wizard into this folder (what you have done stays)
     I) Import: bring what an earlier install saved into this folder (its folder is not changed)

  Marks: √ done   ! not complete, stopped or failed   ~ has dry-run steps   no mark: not run yet
  Status: chapter 1: 0 of 6 phases done; chapter 2: 0 of 11 entries done

    choice # [1]: 
```

The page has two chapters. Chapter 1 is the work on the loaner, under the numbers it always had. Chapter 2 is the new cluster, under the numbers 20 to 30: in this version its entries are a dry run that shows each step and asks its question, and changes nothing. Nine steps are real already: the first four of entry 20, and steps 21.1, 21.2, 21.4, 21.5 and 21.6 of entry 21. Step 20.1, the tools of this server, reads which PowerShell modules of Microsoft (Az.Accounts, Az.Resources, Az.KeyVault, Az.Storage, the readiness checker for Azure Local) and which Windows features (the commands for Active Directory and DNS) are on this server, and when one is missing it asks once and installs the missing ones, then reads that each module carries a valid signature of Microsoft. Step 20.2, who and where, signs in to Azure with a code: it names a page and a code, you open the page in a browser on any device, type the code and sign in there, and the window waits. That sign-in is for this PowerShell window only: nothing of it is kept on the server. Then you choose by number, each from a list that was read: the subscription, the resource group (or a new one, with its name), and the place in Active Directory where the unit of the new cluster will be made, going down through the units below a place without typing a path. This version works in one region of Azure, East US: it is told, not asked. Then it asks who you are in this work, because two people take part: the administrator, who gives the rights, and the person who does the work, on an account that is no administrator. As a rule they are two accounts. An administrator types the two accounts of the other person, the one in Active Directory and the one in Azure, and each is read where it lives: it is there, it is enabled, and it is not the administrator's own account, however its name is typed. The person who does the work types nothing: the account that runs the wizard and the account that signed in are taken. A third answer is for one person who is both, with one account: "Both: I give the rights and I do the work, with this one account". Nothing is typed then either; the accounts of this window are the administrator's and the worker's, and entry 21 gives that one account only what it still lacks (an owner of the subscription, for example, still lacks the role for the secrets of the vault). Two accounts stay the safer way: what was given for the work can be taken back without touching the administrator's own rights. The answers go into the file `HyperV-Node.newcluster.json` next to the script, which holds no password. Step 20.3, the Azure subscription, reads with that sign-in whether the subscription is ready for a new Azure Local system, as six lines: the subscription is enabled; the 13 resource providers that Microsoft names are registered; East US takes Azure Local, read from the list of Azure itself; the resource group is there, or its name is free; no policy refuses the kinds of resource that a deployment makes (Azure itself is asked, the wizard judges no policy); no lock refuses new resources. Each line reads OK, MISSING or NOT CHECKED, and a line that is not OK says what gives it and who can. NOT CHECKED is never taken for OK. The step changes nothing and asks nothing. A line that is not OK does not stop the entry: the row of the step then reads GAPS in the results table, never OK, the totals count it on its own, and the first page marks the entry as not complete. When step 20.2 did not run, step 20.3 is left out: a sign-in that happens to be on the server is never used without step 20.2. Step 20.4, the rights of the Azure account, reads the roles that hold for the account in Azure of the person who does the work: its own, those of the groups it is in, and those that come down from the subscription. It shows eight lines, one per role that Microsoft names for a deployment, on the resource group of the new cluster. A role is held when it is given, or when the roles that are given cover every right of it: an owner of the group holds most of them without their names, but not the role for the secrets of the vault, which is a right on data; a contributor does not hold the roles that let the account give roles. While the resource group is not made yet, the roles are read at the subscription. When the person who does the work sits at the console, the rights of the account that signed in are read. The step changes nothing: entry 21 gives what is missing. Entry 21 is the administrator's: as a rule one account, an administrator's, gives the rights to another account, no administrator, which does the work. Its step 21.1, the two accounts, takes the accounts of that person from the parameters file, signs in to Azure for this window (or goes on with the sign-in that is there), and reads both again: each is there and enabled, and, when they are two accounts, neither is the administrator's own and the one in Active Directory is no administrator of the directory. It shows who gives and who receives. It stops when step 20.2 was answered by the person who does the work. When step 20.2 said "both", the step reads instead that this window runs, and is signed in, as that one account, and shows that the account that gives is the account that receives. Step 21.2, your own rights, reads what the administrator may give, before anything is given, as five lines: you may give roles in Azure; you may make the resource group, when it is not there; you may register the resource providers that are not registered; you are an administrator of the domain; this session runs as an administrator of this server. Azure itself is asked what the account that signed in may do. A line that is not OK says who can. Both steps change nothing. Step 21.4, the subscription, is the first step of chapter 2 that changes Azure. It reads what is there, and its question names exactly what it will do: register the resource providers that are not registered, and make the resource group when it is not there. With nothing to do it asks nothing and changes nothing. A group that was there when step 20.2 was answered and is gone, or that lies in another region, is not made: the step says that step 20.2 chooses the group again. Step 21.5, rights in Azure, reads the eight roles as step 20.4 does, and lists the ones that the account of the person who does the work does not hold, each with what it lets the account do. To give them you type the sign-in name of that account: y is not enough, and any other word gives nothing. The roles are given on the resource group of the new cluster and nowhere else, and a role that the account holds is not given again. Then all eight are read back: the step is done only when every one of them reads as held. Both steps note each thing at once, when it is made or given, in the file `HyperV-Node.rights-given.json` next to the script: what it is, where it holds, to which account it went, when, by whom, and the id that Azure gave it. That record is what the rights are taken back from after the work; it holds no password. A step that failed in the middle can be tried again in place: it does only what is still to do. The rights on the old cluster are not given in this version. Step 21.6, rights in Active Directory, does the same for the directory. A right there is one entry in the access list of one object: this account may do this, on this object. In this version there is one such right: to make units in the place that step 20.2 named, so that the account can make the unit of the new cluster there. The step reads the access list first, lists the right on the screen with its object and what it lets the account do, and asks for the sign-in name of the account. It gives the right as one entry in the access list of that place, for that place only: the entry is not handed down to the units below. It notes the right in the record and reads it back from the access list; the step fails when the entry reads wider than it was given. A right that the access list allows already is not given again. The account gets no right on a unit, an account or a record that is there today, and joins no group. When one account gives the rights and does the work, the step is left out: an administrator of the domain needs no right given. An entry says in its first lines which of its steps are real; when that does not fit on the title line of its results table, it stands on a line of its own under the title. Enter never starts an entry of chapter 2: its number is always typed.

**The marks: how far the work is.** A phase, or an entry of chapter 2, that has run carries a sign in the left margin of its line, and the line has the colour of its sign. `√` (green): it is done. `!` (yellow): it ended any other way: not complete, stopped by you, a step failed, Windows must restart, or the line says that the phase has work again. `~`: an entry of chapter 2 ran and has steps that are a dry run in this version, some or all of them; it is never counted as done. The steps of it that are real did their work: the results table of the entry says which. A line without a sign has not run. The two lines under the list say what the signs mean and how far each chapter is. After some work the page reads, for example:

```
 √   1) Phase 1 - Set up this node         done (phase ended 2026-01-31 10:15 UTC+01:00)
 √   2) Phase 2 - Link with the cluster    done (phase ended 2026-01-31 10:40 UTC+01:00)
     3) Phase 3 - Scan both sides          not run yet
 !   5) Phase 5 - Move VMs                 stopped by you (phase ended 2026-02-02 09:05 UTC+01:00)
 ~  20) Requirements and rights: is everything there before the work starts?

  Status: chapter 1: 2 of 6 phases done; chapter 2: 0 of 11 entries done, 1 with dry-run steps
```

The marks are read from the notes of the wizard (`HyperV-Node.phases.json`, next to the script): they say how the last run of each phase and of each entry ended. They are a note for you, not a proof: a phase reads the real state of the server every time it runs. A run in a session that cannot ask leaves no note for the phases 1, 2 and 5, and none for any entry of chapter 2, also not for an entry that only reads: its line stays as it was. The phases 3, 4 and 6 are noted in every session.

Type the number, or the letter of an entry that has one, and press Enter. Enter alone takes the number in [brackets]: that is the first of the phases 1 to 4 that is not done yet. Enter never offers phase 5 (it moves VMs) or phase 6: you type their number.

| Number | What it does |
|--------|--------------|
| 0 Storage | Makes a RAID drive for the VMs through the server's own iDRAC: before phase 1, and only where the server has no place for the VMs yet. A drive that is made here is left empty; phase 1 then makes the volume for the VMs on it. It has its own page. |
| 1 to 4 | Runs that phase (see the next chapters). |
| 5 Phase 5 - Move VMs | Moves VMs between the cluster and this node. It has its own page and flows. See the chapter on phase 5. |
| 6 Phase 6 - Migration report | Writes one page that says what phase 5 moved: the migration report. It reads the record of the moves and this server; no other server is asked, and nothing is moved or changed. See the chapter on phase 6. |
| 7 Check the test VM | Prints the readiness list READY TO MOVE? of the test VM and of this host. It only reads. See the chapter on the test VM. |
| 8 Prepare the test VM | Takes the ISO out of the test VM and sets its boot order. See the chapter on the test VM. |
| 9 Settings | Shows every setting, where its value comes from, and offers to have the questions asked again. A list longer than the column, such as `EventLogsSkip`, shows at most its first three names and its count, for example `Security, ... (4 in all)`; a line under the table says where the whole list is (the detail log of the run). |
| 10 Exit | Ends the wizard. |
| 20 Requirements and rights | Chapter 2. Is the Azure subscription ready, and may the person who does the work do all of it, in Azure and in Active Directory? In this version: its first four steps are real (the tools of this server, installed after your yes; who and where, with the sign-in to Azure, the choices from lists, and the two people of the work: you say whether you are the administrator who gives the rights or the person who does the work, and an administrator names the two accounts of that person, which are never the administrator's own; the Azure subscription, read as six lines that are OK, MISSING or NOT CHECKED; the rights of the Azure account, one line per role of a deployment); the other steps are a dry run. |
| 21 Give the person who does the work the rights for it | Chapter 2. For the administrator, never for the person who does the work: takes the two accounts of that person from step 20.2, tests that the administrator can give every right, explains every right, gives exactly those, validates each by reading it back, and records them. In this version: its first two steps are real (the two accounts, read again; what the administrator may give, read as five lines); the steps that give are a dry run. |
| 22 The parameters of the new cluster | Chapter 2. Asks once what the new cluster is made of (names, addresses, the unit in Active Directory, where it lives in Azure) and keeps it in one file. In this version: a dry run. |
| 23 Plan and fit | Chapter 2. Do the workloads fit at every stage, and can the first server start a cluster alone? It only reads. In this version: a dry run. |
| 24 Pause one node of the old cluster | Chapter 2. Pauses one node and lets the cluster move its workloads to the other nodes while they run. In this version: a dry run. |
| 25 Take the paused node out of the old cluster | Chapter 2. The emptied node leaves the old cluster for good. In this version: a dry run. |
| 26 Prepare a server for the new cluster | Chapter 2. Reads the server from the loaner, clears its data drives after the typed word, and lets Microsoft's own checker judge it. In this version: a dry run. |
| 27 Install a server through its iDRAC | Chapter 2. Erases the server, installs the Azure Local system through its iDRAC, and registers it with Azure Arc. In this version: a dry run. |
| 28 Form the new cluster from one server | Chapter 2. Lets Azure validate the plan and form the cluster from the first server. In this version: a dry run. |
| 29 Add a server to the new cluster | Chapter 2. A server that entry 27 installed joins the new cluster. In this version: a dry run. |
| 30 Take down the old cluster | Chapter 2. Ends the old cluster when nothing runs on it any more, and removes everything it left in Active Directory and in Azure. In this version: a dry run. |
| 12 Fix issues | Helpers for what the report found on the VMs of the cluster: processor compatibility, an attached ISO, checkpoints. Each is explained, says its risk, and is asked. It is chosen by typing 12. See the chapter on entry 12. |
| R Day 0: validate | Validates this server and the account you are signed in with, before anything is set up. It only reads. It is chosen by its letter. |
| L Logs | Collects the logs of the wizard and its files in one zip next to the script, for support. It only reads, and writes the zip. It is chosen by its letter. |
| U Update | Puts a newer version of the wizard into this folder from its release zip. What the wizard saved stays, so the phases you have done stay done. It changes this folder only. It is chosen by its letter. See "A newer version: update the folder you use" in the chapter on the folder. |
| I Import | Brings what an earlier install of the wizard saved in its folder into this folder: the answers, the notes of the phases, the scan, the reports, the records and the logs. The folder they come from is not changed. It is chosen by its letter. See "Or: start in a new folder and import" in the chapter on the folder. |

**R, the validation of the first day.** Type the letter R before phase 1. It answers two questions first. **Does your account have the rights in the domain that phase 2 needs?** **Do this server and the cluster fit together?** For the second question it reads the configuration version of every VM on every node and compares it with the versions the Windows of this server runs. A VM is never taken to an older version: when VMs have a version this server does not run, the answer is NO, with their count, the version, and what to do (a newer Windows Server on this server, or a rebuild of each VM). Windows Server 2022 runs versions up to 10.0; Windows Server 2025 runs up to 12.0, also 10.5, 11.0, 11.1 and 11.2. Then the table shows every right for every phase: on this server, in Active Directory, on every node and on the cluster. Run it again whenever an account or a server changes. Each right has one of three results: PASS (it was tested and is there), FAIL (it was tested and is not there), NOT KNOWN (it could not be tested: never read as a yes). When this server and every node run two editions of Windows (Windows Server on one side, Azure Local on the other), the two rights of phase 2 are NOT NEEDED instead: VMs move between the two by copy, and phase 2 is not needed for that. When a node could not be read and every node that was read runs the other edition, the two rights are NOT KNOWN, not a FAIL: it is not known for that node only ("Validate again when every node answers."). Under the table, each row that is not a PASS says what to do. When the cluster's access list gives full control to the Administrators group of its nodes and your account is not shown to be in that group on every node, the row of the cluster follows the row "Administrator of every node": it has that row's result, and it says to join that group on each node, not to change the access list. The exit code is 0 only when every right that is needed is a PASS. Three rights can be tested only later, and the table says so: reading Hyper-V on the nodes (after phase 1), full control of the cluster (when the cluster commands are on this server: phase 5 installs them), and the file path between the two sides (proved by "Prove the path" in phase 5). That last row is a PASS only for the account that made the proof, and says "by this account". For another account it is NOT KNOWN and names the account that made the proof ("by <account>, not by this account"); for a proof that an earlier version wrote without the name of an account it is NOT KNOWN too ("the record does not say by which account"). The move of a test VM proves the path for the account that moved it, and for no other.

After the rights, R shows the table **WHAT THE WIZARD NEEDS ON THIS SERVER**: one row for Windows PowerShell 5.1, for every PowerShell module the wizard uses, for the three Windows features it installs itself (Hyper-V, Hyper-V-PowerShell, RSAT-Clustering-PowerShell) and for the programs `bcdboot.exe`, `klist.exe` and `explorer.exe` (it opens the pages of phases 4 and 6; a server without a desktop has none, and the page is then only named). Each row says what needs it, its state and its version. The states: present; missing; installed but a restart is pending; installed but its commands do not load (Windows shows the feature as installed, and its commands are not found: the line names the error); not known (it could not be read: never taken as present). Under the table, one line for each row that is not present: FAIL for what stops a phase; INFO for what a step of the wizard installs itself after asking (step 1.4, step C.1), while it is missing or waits for a restart; WARN for the rest (it could not be read, its commands do not load, or no phase needs it with your settings, such as the module Dism when the wizard installs no system on the test VM). The last line counts them. The exit code is 1 when a row stops a phase, could not be read, or does not load; else 0. The same rows are read at the start of every phase: a phase that needs something that is not usable, and that no step installs, does not start (see the chapter on what goes wrong). When nothing stops it, one OK line says what was read, counted from the rows read: "OK checked for phase <n>: present on <this server>: 11 modules, 3 features, 3 programs (each is named in the detail log)". What is not present and stops nothing is named at its end, grouped by the step that installs it, in the order of the table: "...; not present: module Hyper-V, feature Hyper-V, feature Hyper-V-PowerShell (step 1.4 installs them, after asking); module FailoverClusters, feature RSAT-Clustering-PowerShell (step C.1 of phase 5 installs them, after asking) - each is named in the detail log". Anything else that is not present and stops nothing is named with its state, for example "program explorer.exe (missing)". The row of Windows PowerShell is not counted: without it the wizard does not start.

**L, the zip for support.** Type the letter L when support asks for the logs. It asks one question: **Put the files with the VM list of this site into the zip as well?** Enter is no. With no, the zip holds every log of the wizard in its folder (`HyperV-Node_<time>.log`, `HyperV-Node_<time>.detail.log`, `HyperV-Node_<time>.events.csv`) and those of its files that hold no VM list: the notes of the phases, the saved answers, the record of the moves and its `.bak`, the record and the commands of the delegation, the names of the ports and the RAID notes. With yes, the scan, the VM list `HyperV-Node.vms.csv`, the report and the migration report go in as well: they name every VM of both sides, with its size. The zip is `HyperV-Node-support_<time>.zip`, next to the script. Its first file, `CONTENTS.txt`, lists every other file of the zip, in the zip's order, with its size, the time it was last written (UTC) and what it is (the log of a run, the detail log of a run, the Windows events of a run, the answers, the record of the moves ...), and says what a reader of the zip sees, so that you can read what you send before you send it. Each file is taken as it was when the zip was written: the log of this run, which is still being written, as far as it went then. The OK line says the zip's path, its size and the number of files in it and their list, and the line after it says what a reader of the zip sees. It holds no password. The wizard sends nothing: you send the zip. The exit code is 0, or 1 when there was nothing to put in or the zip could not be written.

**After a failed step** (exit code 3) one INFO line names L: back at the first page, right after the FAIL line, "A step failed. To send its logs to support, choose L on the first page: it collects them in one zip (it only reads, and writes one zip file)." A run that ends with a failed step without coming back to the first page (a phase named on the command line, or an error that reached the top of the wizard) says it right before its exit line, as "... start the wizard again and choose L on the first page: ...". When the first page said it already in that run, the end does not say it again.

After each thing that ran, the wizard waits for Enter and shows the first page again. The exit code of the wizard is the exit code of the last thing that ran. The only exception: when Windows must restart, the wizard ends at once (exit code 10).

### The note after each phase

The first page shows how the last run of each phase ended:

| Text | Meaning |
|------|---------|
| not run yet | There is no note for this phase on this server. |
| done (phase ended date time) | The phase ended with exit code 0. Every note ends so: "(phase ended <time>)" is when the last run of the phase ended. |
| not complete | Exit code 1: the phase could not go on, or is not complete. |
| done; <n> VM(s) left without the cluster's care | Phase 5 ended with exit code 1 only because it left VMs on a node without the cluster's care by your plain no at step O.3 (or because this server makes no cluster role): every other marked VM was moved. Phase 5 names them under STATE at its next start. |
| stopped by you | Exit code 2. |
| <result>; repaired: <n> broken copy (or copies) | The page of phase 5 repaired <n> moves by copy that were broken off (see "A copy that was broken off" in the chapter on phase 5), and the phase then ended as the words before the semicolon say: "done; repaired: 1 broken copy" after a flow that ended well (step R.1, for example), "stopped by you; repaired: 1 broken copy" after "Back to the first page". |
| a step failed | Exit code 3. |
| waits for the restart of Windows | Exit code 10. |
| has work again: the test VM <name> is not on this server (done, phase ended date time) | Phase 1 ended with exit code 0, but its test VM is not on this server now, and the record of the moves does not say that phase 5 moved it: a run of phase 1 would build it again, and Enter takes phase 1. The first page reads the VMs of this server for this line each time it is shown, only while phase 1 reads "done"; when they cannot be read, the note stands. |
| done (phase ended date time); the test VM is on <node> since <time>: phase 5 moved it | Phase 1 ended with exit code 0, and its test VM is not on this server because the wizard moved it: the newest entry of the record of the moves for the VM of the setting `VMName` went to the cluster and arrived there. Phase 1 has no work for that, and Enter does not take it. When a move by copy of the test VM began and did not end, the line reads "done (phase ended date time); a move by copy of the test VM began <time> and did not end: phase 5 names it". Only the record next to the script is read for this, no server. |
| broken off: the move by copy of <VM> (began <time>) did not end | Phase 5, whatever its note (<time> is when that copy began, as STATE in phase 5 shows it): the record of the moves holds a move by copy that began and did not end (the window closed, or Ctrl+C). The first page reads the record for this line each time it is shown, and above the list, after the line "Settings from", one WARN line for each such copy says what the servers show now: where the VM is and in what state, whether a VM of its id is at the destination, and which files of the copy lie in its folder, with their size. Phase 5 offers the repairs (see "A copy that was broken off" in the chapter on phase 5). |

The words before a time say which time it is: "phase ended" is when a run of the phase ended; "began" and "since" name the time of a move, which phase 5 shows under STATE too. The time of a note is the local time of this server with its offset from UTC, for example "2026-12-10 12:05 UTC+01:00"; a note written by an older version has no offset. The wizard writes every time it shows (the record of the moves, the proof of the path, the notes) in this form.

This is only a note, kept in `HyperV-Node.phases.json` next to the script. It is never a proof: every phase reads the real state of the server each time it runs. A note written on another server is not used. A dry run of phase 1 or 2 in a session that cannot ask is not noted, and neither is a run of phase 5 in such a session. Otherwise phase 5 gets its note from its exit code, in the same words: "Back to the first page" is noted as "stopped by you".

### The line "Settings from"

The first page and the dry run of phase 1 say where the settings come from:

| Text | Meaning |
|------|---------|
| questions | No answers are saved yet. Phase 1 asks its questions. |
| saved answers (file) | The answers of an earlier run, saved in `HyperV-Node.answers.json`. Only what they do not hold is asked. |
| file (name) | You started the wizard with `-ConfigFile`. No setting is asked (see the chapter on the settings file). |

### How a phase runs

1. The phase shows its title and one explanation. It reads the server and prints what it found, for example the table PORTS.
2. Phases 1 and 2 ask what they still need to know: the questions of phase 1, the cluster in phase 2. A setting that is already known is not asked.
3. Phases 1 and 2 show **Dry run first: nothing is changed**. Its lines start with:
   - OK: it is so already
   - TODO: this will be changed
   - WARN: look at this; it does not stop the phase
   - FAIL: this stops the phase
   - INFO: a fact
   - ASK: a setting is still missing
4. When something is to be changed, the wizard asks: **Go through the steps now?** Each change is explained and asked on its own before it is made. Answer n and nothing is changed (exit code 2). Phases 3, 4 and 5 and the two entries for the test VM have no dry run and no such question: phases 3 and 4 and the two entries go straight to their steps, and phase 5 shows its page, then asks before each step of the flow that you choose.
5. Each step is shown like this:

```
  STEP 3/9  1.3  Firewall  [CHANGES THIS SERVER]
  [███████░░░░░░░░░░░░░░░░░░░░░░░]  2/9 steps
      What: adds or turns on the inbound rule(s) of this wizard, for the Domain and Private profiles:
              HVNode-LiveMigration-TCP-6600  (TCP 6600)
              HVNode-SMB-TCP-445  (TCP 445)
      Why:  a move into this host connects to it on TCP 6600 (live migration) and TCP 445 (SMB, for the disks).
      Command: New-NetFirewallRule -Direction Inbound -Protocol TCP -Action Allow (Enable-NetFirewallRule for a rule that exists)

  Run this step?
  > [y/N]: 
```

   - The head says what the step changes: [CHANGES THIS SERVER], [CHANGES ACTIVE DIRECTORY] or [CHANGES THE TEST VM]. Other marks warn you: [ERASES A DISK], [WINDOWS MUST RESTART], [THE NETWORK DROPS FOR SOME SECONDS].
   - Answer y or yes for yes, n or no for no. Enter takes the default, which is no. Anything else is answered with "Answer y or n." and the question is asked again; it is asked three times in all, and then counts as no.
   - A step that erases a disk asks: **Type yes (in English; YES, Yes or yes) to do it**. Only the word yes counts. Not y, not ja, not an empty line.
   - After the change the step reads the result back: a line "checked: ..." says what the server shows. If the result is not there, the step is FAIL.
   - A step that only reads (for example 1.10 Verify) is not asked.
6. The results table ends the phase, with the totals and the name of the log file. The time of a step in it is the time the step worked: a question asked inside the step (the planned VM before a move by copy, a try again) is waited for without counting. The detail log has both: the end of such a step there gives its seconds and "(of it <s> s waiting for answers)". The totals count done (OK and DONE), failed (FAIL) and not done; when something is not done, brackets say what it holds: "totals: 1 done, 0 failed, 4 not done (1 stopped by its check, 3 left out)". "stopped by its check" is a check that found what stops the work (its line reads STOP), "stopped by an answer" a step that a no (or a session that cannot ask) ended or left out (STOP, or SKIP after a no), "left out" a step that did not run for another reason (SKIP), "not reached" a step after the end (LEFT). A step that is left out did not fail.

If you answer no to a step, the phase ends there (STOP, exit code 2) or goes on without it (SKIP). The line says "not done, by your answer. Nothing was changed by this step." In a session where nobody can answer, a declined step says "not done, nobody can answer. Nothing was changed by this step." and the phase ends with exit code 1. A step can also be left out by itself, with its reason: "<id> <name>: not done, <reason>. Nothing was changed by this step." When an earlier check of the run found what stops the work (its line reads STOP), the head of such a step shows no What, Why or Command: it does not run. Its row in the results table is SKIP and the phase goes on. A step that is an extra (the transfer test of phase 3) can fail without ending the phase: its row is FAIL, its line ends "The phase goes on without it." Any other FAIL ends the phase with exit code 3.

Ctrl+C ends the wizard at any time. Every run is logged next to the script (see the chapter on the files). If you stop it while step 1.6 proves the network of the host through the new switch, the switch is removed again first and the ports get their VLAN and address back: wait for the line that says so. First the wizard prints "The switch step was stopped: it is undone now. Wait for the next line (up to a minute); do not press Ctrl+C again." Then it prints "The switch step was stopped before the host's network was proven." and says what was undone. If the stop came while the switch was being made and no switch is found within 30 seconds, that line ends with: "If a switch named '<name>' still appears later (Get-VMSwitch), remove it from the iDRAC console: Remove-VMSwitch -Name '<name>' -Force."
