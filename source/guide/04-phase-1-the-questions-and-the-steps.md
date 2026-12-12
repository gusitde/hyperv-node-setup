## Phase 1: set up this node

Choose **1) Phase 1 - Set up this node** on the first page. Phase 1 changes this server only. It reads the disks and the ports (the table PORTS), asks the questions below, shows the dry run, and then goes through nine steps.

Phase 1 does not run on a server that is itself a node of a failover cluster: the wizard never changes a cluster node. A server counts as a node when its cluster service (ClusSvc) exists and is not disabled, also when the service is stopped (maintenance, a crash). The wizard says so and ends:

```
FAIL  This server is a node of the failover cluster AZL-OLD. The wizard never changes a cluster node: start it on the server that becomes the Hyper-V node.
```

Start the wizard on the server that becomes the Hyper-V node.

When the cluster service is there but no cluster answers on the server, the line is another one:

```
FAIL  This server has the cluster service of a failover cluster node, and no cluster answers on it (the service is stopped, or the server left its cluster without being cleared). The wizard never changes a cluster node. If this server is in no cluster any more, clear its old cluster setup first (Clear-ClusterNode -Force), then start the wizard again.
```

Run `Clear-ClusterNode -Force` only when you are sure that this server belongs to no cluster any more (for example a node of the old cluster that was evicted while it was off): the command removes the cluster configuration from this server. When the services of the server cannot be read at all, the wizard says "It could not be read whether this server is a node of a failover cluster (...)" and does nothing either.

1. Read the **PORTS** table: every physical network port with its number, the new name it gets (Port1, Port2 ... in hardware order), its present name, status, speed, VLAN ID and address. The iDRAC USB card and other USB cards are not listed and keep their names.
2. Answer the questions (next section). Where the answers are already known, they are not asked.
3. Read the dry run. Answer y to **Go through the steps now?**
4. Answer each step.

**The DISKS table.** Phase 1 starts with the sections SERVER and PORTS. The table DISKS appears only when the data volume does not exist yet and no place for the VMs is named (no `DataTarget`: the older way, with `DiskNumber`, or the one empty PERC disk taken by itself). It is printed under the STORAGE list, with this line first:

```
INFO  The settings name no place (DataTarget): the empty disk marked USE is taken by itself. CHOOSE: only when DiskNumber names it. SKIP: never used.
```

It lists every disk with its number, what is done with it (the column Do), its size, bus, partition style, name and the reason. In a run with the questions the place is marked in the STORAGE list, so DISKS does not appear there. The column Do says:

| Do | Meaning |
|----|---------|
| USE | An empty PERC virtual disk (bus RAID). It is taken by itself when it is the only one. |
| CHOOSE | An empty disk on another bus. It is taken only when `DiskNumber` names it. |
| SKIP | The disk is never used. The column Reason says why. |

### The questions

Every question shows a short reason under it ("why"). The default is in [brackets]. Enter keeps it. Where there is no default, Enter cancels and nothing is changed. A value that is refused is asked again, three times, and then the phase ends with "No valid answer. Nothing was changed." If the questions run out of answers because the session cannot ask (PowerShell started with -NonInteractive, for example), the phase ends with exit code 1 and says: "The questions were not answered to the end: this session cannot ask. Nothing was changed. Start the wizard at the console of the server, or give the settings in a file (-ConfigFile)."

| # | Question | Default | When it is asked, and what to answer |
|---|----------|---------|--------------------------------------|
| 1 | Drive letter of the data volume | V | Until a usable data volume exists. The place you mark in question 2 gets this letter, and Hyper-V keeps its VMs there. C: is never used. If the letter you give already belongs to a usable NTFS or ReFS volume, that volume is used as it is and questions 2 and 3 are not asked. |
| 2 | Mark where the VMs go | none | Until the data volume exists. A list of the places (the STORAGE list, see the next chapter). Press a line's key, then Enter. Esc cancels. You never type the place. |
| 3 | Label of the data volume | HyperV-Data | Only when a new volume is made (free space or a RAW disk). It is the name the volume shows in Windows. |
| 4 | Subnet for the live-migration traffic, e.g. 10.10.50.0/24 | empty: any network | Always. With a subnet, a move uses only the network cards in it. With Enter, Hyper-V takes any network that reaches the other host. The reason under the question adds: a move sends the memory and the disks of a VM as they are (not encrypted, unless SMB encryption is on), so name a network kept for it where you can. |
| 5 | Live migrations at the same time | 2 | Always. How many VMs this host sends or receives at once. 2 is what Windows uses by itself. |
| 6 | Name of the virtual switch | none | Always. EXACTLY the switch name on the cluster nodes (Get-VMSwitch on a node shows it). A moved VM is connected again by that name. |
| 7 | Mark the port(s) for the switch | none | Only while the switch does not exist yet (that includes the time before Hyper-V is installed). Mark 1 or 2 ports, by their numbers in the PORTS table. Two ports make one teamed switch (SET). The network on them drops for a few seconds. |
| 8 | Name of the test VM | VM01 | Always. One small VM is built here to try a move with. It is not one of the workloads. If a VM of this name exists already, it is kept as it is and questions 9 to 15 are not asked. |
| 9 | Virtual processors of the test VM | 4 | Not more than this host has logical processors; if you give more, you are asked again. |
| 10 | Memory of the test VM in GB | 8 | Fixed memory, taken from this host while the VM runs. It must be less than the memory of this host. |
| 11 | System disk of the test VM in GB | 127 | A dynamic disk: on the data volume it takes only the room that is written. |
| 12 | Guest OS of the test VM: Windows or Linux | Windows | It chooses the Secure Boot template. Nothing is installed by this answer. |
| 13 | VLAN ID for the network card of the test VM (0 = no VLAN, untagged) | the VLAN of the marked ports, else 0 | The VLAN the VM talks in. A value in brackets is the VLAN that the marked ports carried. |
| 14 | Configuration version of the test VM | 10.0 | The oldest system the VM must still be able to move to. A VM moves to the same or a newer version, never to an older one. See the note below. |
| 15 | Where is the installation ISO? | none | On a server with the desktop a file window opens. If not, or if the file is refused, type the full path, for example D:\ISO\WS2022.iso or \\server\share\WS2022.iso. |
| 16 | Restart Windows by itself after the Hyper-V role is installed? (y/n) | n | Only while Hyper-V does not run yet. The role needs one restart. With n you restart the server yourself, and then choose phase 1 again. |

The cluster is not asked here. Phase 2 asks for it.

**Question 14, the configuration version.** The wizard accepts 8.0, 9.0, 10.0, 11.0 and 12.0. The question names 9.0 = Windows Server 2019, 10.0 = Windows Server 2022 and 12.0 = Windows Server 2025. Every version above 10.0 needs a host with Windows Server 2025. VMs of Azure Local often carry such versions (the report names 10.5, 11.0, 11.2 and 12.0). This host can make VMs only up to the version its own Windows Server runs, and a version it cannot make is refused. Phase 2 shows a WARN for every cluster node that does not run the version you chose, so you can see it there before a move.

After the questions, the answers are saved in `HyperV-Node.answers.json` next to the script ("Answers saved in ..."). The next run uses them and asks only what is missing. To be asked everything again, choose **8) Settings** on the first page and answer y to "Have the questions asked again?" The old answers then stand in [brackets]. Nothing on the server changes by this.

### The steps of phase 1

| Step | What it does | Question before it |
|------|--------------|--------------------|
| 1.1 Ports | Gives every physical port its short name (Port1, Port2 ...). Addresses and VLANs do not change. | Run this step? |
| 1.2 Storage | Makes the place you marked the data volume. See the next chapter. | Run this step? For a RAW disk: the typed yes. |
| 1.3 Firewall | Adds two inbound rules of its own for the Domain and Private profiles: TCP 6600 (live migration) and TCP 445 (SMB). The rules allow these two ports from any address in those two profiles: the wizard does not know your networks. Limit them yourself where you can (the firewall of the network, or the scope of the two rules). | Run this step? |
| 1.4 Hyper-V role | Installs the role with its management tools. Windows must restart: the phase ends here with exit code 10. With question 16 on, the step ends: "Windows then RESTARTS by itself 15 seconds after the results table, as the setting RestartIfNeeded says." When the role was installed earlier and only the restart is left, it ends: "After the results table you are asked whether Windows restarts now: only the typed word yes restarts it." When the role runs, the check imports the module Hyper-V and looks for `Get-VMHost` in this PowerShell window: when they do not load, the step is FAIL and says "start PowerShell again (a new window as administrator), then choose phase 1 again". | Run this step? |
| 1.5 Host settings | Sets Hyper-V's default folders on the data volume (V:\Hyper-V, and V:\Hyper-V\Virtual Hard Disks for disks), turns live migration on, sets Kerberos sign-in and SMB transport, the number of live migrations at the same time, and the migration network. Before it changes anything it prints a line "Before this step: ..." with the values it will replace (the default folders, live migration, sign-in, transport, the number at the same time, the networks). Keep that line from the log: it is the source of an exact undo (see the chapter on undo). | Run this step? |
| 1.6 Switch | Makes the external virtual switch. See the next chapter. | Run this step? |
| 1.7 ISO | Copies the installation ISO to V:\ISO. A file of the same name that is already there is kept only when it is the same file: the wizard compares the SHA-256 of both ("... its content is compared with the ISO (this can take a minute) ..."). A different file of the same name there stops the step. So does the same file when accounts other than the administrators group, the system and the account that runs the wizard own it or can change it: the message says which. An ISO that you gave at its place on the data volume (it is not copied) gets the same checks of owner and permissions before it is used. The owner of the folder `V:\ISO` is checked on every path. The copy is made under a name nobody can foresee (`<name>.iso.<letters>.partial`) and then renamed. When the copy fails (the disk is full, the source is lost), comes out short, or cannot be given its name, the wizard removes the partial file again and says so at the end of its error: "The copy was removed again.". The same happens when the run is stopped during the copy. In the dry run the line of 1.7 reads DONE when the ISO lies in `V:\ISO` already: given there, or a file of its name with the same size (the dry run compares only the sizes; the step compares the content). | Run this step? |
| 1.8 Test VM | Builds the test VM (see below). It is not started. | Run this step? |
| 1.9 Operating system | Only when `VMInstallOS` is y (the default) and the disk of the test VM is empty. Puts the edition `VMImageName` from the ISO onto the disk of the VM without the pages of Windows Setup, writes its boot files, starts the VM and gives it its address. It asks for the password of the VM's administrator (typed twice, not shown, not saved). Some minutes. See the chapter on the operating system of the test VM. | Install the operating system into the VM now? A no leaves the VM as it is: you install it yourself. |
| 1.10 Verify | Reads the readiness list READY TO MOVE? of the test VM and of this host. | None: it only reads. |

**Folders that are there already.** `V:\ISO` (step 1.7), Hyper-V's folder on the data volume (step 1.5) and the folders of the test VM (step 1.8: the folder of the VM, the folder of its disk and its folder `Virtual Machines`, where the configuration goes) are not used when they are there already and their owner is not the administrators group, the system or the account that runs the wizard. The step fails before anything is put there. It names the folder and its owner. Remove the folder, or have an administrator take it over, then choose phase 1 again. Only the owner counts here: entries that let users create folders on a data volume are normal.

Steps 1.5 to 1.10 need Hyper-V to run. While it does not, the dry run says "1.5 to 1.8 Host settings, switch, ISO and VM: after Hyper-V runs" and checks their settings, and the results table shows them as LEFT.

**The test VM (step 1.8).** It is a Generation 2 VM at the configuration version you chose, with the processors, memory and disk you gave, its disk on the data volume, Secure Boot (the template of the guest OS), the ISO in its DVD drive and its network card on the switch (with the VLAN of question 13). Processor compatibility is on, so the VM does not depend on the processor model of this host. There is no virtual TPM: its keys would have to move too. The VM is built in the folder V:\Hyper-V (its disk is V:\Hyper-V\VM01\Virtual Hard Disks\VM01.vhdx when the VM is called VM01).

**The result of step 1.10.** The readiness list can show a FAIL at this point, and that is expected: "No ISO attached" fails while the ISO is in the DVD drive. Choose "Prepare the test VM for a move" later (see the chapter on the test VM). Check 10 (sign-in) may show a WARN until phase 2 has linked the cluster.

When every step is done, phase 1 says "Phase 1 is complete" and shows what comes next: start the VM and install its operating system, prepare the test VM, then phases 2, 3 and 4. A fourth line says where the move is: "Phase 5 moves VMs between the cluster and this server; its number is typed on the first page."
