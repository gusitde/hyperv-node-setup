### What the cluster loses, and what it gets back

When a VM of the cluster moves to this server, its cluster role is removed first. The VM keeps its disks and its memory, and, as far as the proof showed, keeps running. What goes with the role:

- the cluster no longer restarts the VM when its node fails, and does not move it between its nodes;
- an update run of the cluster does not take it along: when its node restarts for updates, the VM stops with it;
- the facts that the role carried: its priority, its preferred owners, its anti-affinity classes, its failover threshold and period, and its failback setting.

The wizard keeps these facts in the record (`HyperV-Node.moves.json`, the entry of the VM, key `group`) and shows them in step I.2 before you say yes.

What the cluster **gets back**, with the cluster's care: when the VM comes back to the cluster (flow O, step O.3, or step R.1), the cluster makes a new role for it. The wizard gives the role its old name, when the record has it. The cluster's care then restarts the VM when a node fails and may move it between its nodes again.

What the cluster does **not** get back: the wizard does not set again the priority, the preferred owners, the anti-affinity classes, the failover threshold and period, and the failback setting. A new role gets what Failover Clustering gives every new VM role: priority Medium (2000), no preferred owner, no anti-affinity class, at most n-1 failures in 6 hours (shown as 4294967295, or as the number of nodes less one), and no failback. Only what the old role had otherwise is named: "The wizard does not set again: priority High (3000), preferred owners AZL-N2. The cluster's administrator sets them in Failover Cluster Manager." An old role that had only these values gets no such line. Step R.1 says it before you answer (its What). After step O.3, an INFO line says it. The cluster's administrator sets them in Failover Cluster Manager, from the values in the record. The start action of the VM (`AutomaticStartAction`) is not changed either: after step O.3, when it differs from what it was when the VM left the cluster, an INFO line says so: "Its start action is <now>; it was <then> when it left the cluster."

A VM that stands on a node without the cluster's care stops with its node. That is why the wizard never leaves one in silence. In flow I it says so in a WARN line and asks R.1 at once. In flow O the question was step O.3 itself: a no or a failure there is a WARN line too. Both say it again in the end table. At the next start of phase 5 a VM is offered "Finish what was left" when its entry is open: after a failure at O.3, not after a plain no (see "What is left where").

### What stops a move

All reasons are collected, and each is one sentence in a FAIL line. Nothing is moved and no cluster role is removed while one stands. What to do about each is in its own sentence; most mean "put it right, then choose the VM again".

In the list before the marking, a VM that a reason keeps from moving stands under CANNOT MOVE AS THEY ARE with its reasons in one line. A second line under it says what you can do: "<VM>: what you can do: <steps>." Each step is named once, in the order of the reasons. A reason that names its step itself (an ISO: "eject it first"; processors of two makers: "shut it down to move it"; a disk that stands on another disk: "To move it: ...") gets no second step, and a reason that has no step of its own gets none. The steps:

| Reason | What you can do |
|--------|-----------------|
| Its state | Start it, resume it or shut it down, then run the move again. |
| Hyper-V reports something for it | Wait until the backup, the merge or the move has ended (Hyper-V Manager shows it), then move it again. |
| A VM of Azure Local itself | Nothing: Azure Local moves its own VMs, and this one stays where it is. |
| Its configuration version | Move it only to a server that runs its configuration version, or build the VM anew there. |
| A pass-through disk | Copy the data of the pass-through disk into a virtual disk, take the pass-through disk out of the VM, then run the move again. |
| An assigned device or a GPU partition | Remove the device or the GPU partition from the VM (Hyper-V Manager), then run the move again. |
| A shared virtual disk | This wizard does not move a VM of a guest cluster: move it with your own tools. |
| A virtual TPM | This wizard does not move such a VM. To move it yourself: export the two certificates of its guardian with their private keys (certificate store 'Shielded VM Local Certificates' of the source server), import them into the same store at the destination, and move the VM with your own tools. |
| Hyper-V Replica | Remove its replication first, and set it up again at the destination after the move. |
| The size of its disks could not be read | Make sure that its disk files can be reached from this server, then run the move again. |
| Two disks of one file name | Shut the VM down, rename one of the two disk files, attach it again under its new name, then run the move again. |
| The network controller | This wizard does not move it: move it with the tools that manage the network controller. |
| Too little free space | Make room on that volume, or choose a volume or a node that has it. |
| Too little free memory | Free memory on that node, choose another node, or shut the VM down and move it while it is off. |

**The VM itself**

- Its state is other than Running or Off (the state is named). Wait or start or stop it.
- Hyper-V reports something for it: its status is not "Operating normally" (a backup, a merge or a move may be running). Wait, then start again.
- It is treated as a VM of Azure Local itself: "it is treated as a VM of Azure Local itself (by its name): such a VM is never moved or stopped by hand", or "its files lie on <path>, Azure Local's own volume: it is treated as a VM of Azure Local itself, and such a VM is never moved by hand". It is never moved.
- Its configuration version does not run on the destination: "a VM cannot be taken to an older configuration version, not even shut down". The sentence names the versions the destination runs.
- A pass-through disk, an assigned device or a GPU partition, a shared virtual disk, or a virtual TPM ("its key protector must be at the destination first, and this wizard does not carry it"). These must be dealt with by hand first.
- An ISO is attached: "Hyper-V stops the move with error 0xC03A0014: eject it first".
- Hyper-V Replica is set up for it.
- The size of its disks could not be read, or "two of its disks have the same file name (<name>): one folder cannot hold both", or "the files of its disks could not be read on <where>: <line>".
- A card is managed by the cluster's network controller (SDN): "its network rules are kept by the network controller and do not travel". Or the settings of the network controller for its cards could not be read, or the cards could not be read.

**Processors** (a running VM only)

- "<source> and <destination> have processors of different makers (<a>, <b>): a running VM cannot move between them; shut it down to move it". The models are compared, not the steppings: "Intel64 Family 6 Model 85 Stepping 7" and the same text with another stepping count as one model. A move between two steppings that differ in their features is then stopped by Hyper-V's own check (`Compare-VM`), not by this rule.
- "its processor compatibility is off, and the processors of <source> and <destination> differ (<a>; <b>): Hyper-V refuses the live move. Shut it down, turn on processor compatibility (Set-VMProcessor -CompatibilityForMigrationEnabled $true), and start it again; or move it while it is off".
- "its processor compatibility could not be read, and the processors of <source> and <destination> differ";
- "the processors could not be read on <where>: <line>".

A VM that is off moves without the processor check. Processor compatibility can be turned on or off only while the VM is off.

**The destination**

- Too little free space: "its disks need <need> GB; <free> GB are free on the volume", or "...; the storage pool that all volumes of the cluster share has room for <free> GB". The need is the used size of the disks times 1.05, plus 10 GB. The volume may show more free space than its pool can give, because a thin volume may be bigger than the pool under it. The room of the pool is what is free in it, less what it keeps for a repair (its largest capacity disk, times the number of servers of the cluster, at most 4), divided by what a GB of the volume takes from the pool.
- Too little free memory, for a running VM: "too little free memory on <destination> for a running VM: it needs <need> GB, <free> GB are free". The need is the memory it needs plus 2 GB.
- The volume of the move is not Online now: "the volume <path> is <state> now, not Online".
- "a virtual disk of the cluster is not healthy (<names>): no VM is put on the cluster until its storage is healthy".
- A fact of the destination that a blocker needs and that could not be read: "<what> could not be read on <where>: <first line>", for example "the health of the cluster's storage could not be read on <node>: <first line of the cluster's error>". An unread fact never passes as fine.

**Twins, names, MAC addresses and the folder**

- A VM with the same id is at the destination already ("a twin: two copies of one VM must never run"); or the id is found on more than one server (both are named); or a server could not be asked: "<names> could not be asked whether a VM with this id is there: a twin cannot be ruled out".
- A VM of the same name is at the destination already.
- "its card '<c>' has the fixed MAC address <m>, and <VM2> on <destination> has it too".
- "the folder for it on <destination> is there already and holds files: <up to five names>", or "the folder for it on <destination> could not be looked at: it is not known whether it holds files". Remove or empty the folder yourself.
- A folder that is there already, empty, is also looked at for who owns it and where it leads, and so is every folder of the path below the root: below Hyper-V's folder of the settings on this server, below the volume of the plan on a node (through the node's administrative share). The root itself is not looked at: a shared volume is a mount point. Every folder below the folder of the VM is looked at too, at any depth (more than 200 folders below it stop the move): Hyper-V puts the configuration of the VM into <folder>\Virtual Machines, so a folder there that a user owns, or a junction there, would take its files. A folder below that leads elsewhere is named and not entered; one that cannot be listed stops the move ("could not be looked at"). Folders that Hyper-V leaves behind are owned by the system or the administrators and pass. Three sentences: "the folder <path> on <destination> is there already and leads elsewhere (a junction or a link): Hyper-V would put the files of the VM where it points. Remove it, then choose it again"; "the folder <path> on <destination> is there already and its owner is <owner>, not an administrator: the files of the VM are not put into it. Remove the folder, or have an administrator take it over, then choose it again"; and "the owner of the folder <path> could not be read on <destination>: <first line>". The owner of a folder can change its permissions, and with them every file in it. Trusted are the administrators group, the system, the installer of Windows, the owner entry of Windows, the domain's administrator groups, the built-in Administrator and the account that runs the wizard. An owner that cannot be read stops the move, and so does a folder that "could not be looked at on <destination>: <why>".

**The cards**

- A card needs a switch at the destination and none is chosen. The sentence names the card and the switch it is on now. Choose a switch for it in the place question.
- "a card of it needs another switch, or must be disconnected, on <destination>, and repairing Hyper-V's report changed a running VM on this cluster before (<time>): the wizard does not repair cards here any more".

**The cluster role** (a VM on a node, read at I.1)

- Its role holds more than the VM itself (resources other than 'Virtual Machine' and 'Virtual Machine Configuration' are named), or the resources of its role could not be told.
- "whether the cluster cares for it could not be read: <line>".
- "its cluster role '<g>' is <state>, which does not fit a VM that is <state> (Online for a running VM, Offline for one that is off): the cluster may be moving or starting it".
- "the cluster's care failed in the path proof (<careWhy>): a VM whose role is removed might stop, or could not be given its role back from here". Prove the path again.
- "this server's Windows (build <b>) is older than <node>'s (build <n>), and the cluster's care was not proven from here with the test VM. To move it anyway: on a node, run Remove-ClusterGroup -VMId '<id>' -RemoveResources -Force, then choose it again".
- "it was not clustered when the list was read and has a cluster role now: choose it again".

**The run and the place**

- "it was off when you marked it and runs now: this run has no yes to move running VMs".
- The VM is not where it was: "it is not on <node> any more, and it is not on exactly one usable node: it is <where>" (with "; not asked: <names>" for a node that could not be asked). Or the node of the move is not Up, is paused or is draining now ("<node> is <state> now", "<node> is being drained now"). The node is read again at every changing step.
- A read of the check that fails is a reason of its own: "the check could not be completed: <first line>". The check never passes on what it could not read.

**Hyper-V's own check** (`Compare-VM`)

- Whatever it says other than "could not find the Ethernet switch" (message 33012: a missing switch is repaired in the report, or the card is disconnected, as the plan shows. In a move by copy the card is repaired on the report's own card of the copied VM, so a card that is to be left not connected is disconnected there even when the copied VM shows no switch for it. Two cards of one name and one MAC address, such as two cards "Network Adapter" of a VM that never started (its cards have the MAC address 000000000000 until it starts), are repaired one for one, in their order: they go to one switch, since a VM whose two such cards go to different switches does not move by copy). The sentence is "Hyper-V says: <Hyper-V's own message> (message <id>)". A card for which no switch is chosen: "the card '<c>' needs a switch on <destination> and none is chosen (there is no switch '<s>' there)".
- For a VM that still has its cluster role (step I.1 only): an answer whose message id is one that the proof saw for the clustered test VM is not a blocker. It is a plan line: "Hyper-V says <message> (message <id>) while the cluster cares for it, as it did for the test VM: checked again at step I.3 once the role is gone". Without such an answer in the proof, the refusal stays a blocker, with the hint to choose "Prove the path" with its care steps: it shows which of Hyper-V's objections only mean "clustered".
- `Compare-VM` could not run: "Hyper-V's own check of the move (Compare-VM) could not run: <first line of the error>." With 0x8009030E the sentence goes on: "The node could not act for your account: an account in Protected Users or marked 'sensitive and cannot be delegated' is never delegated, and the delegation of phase 2 needs some minutes to reach every domain controller." With credentials, logon or 0x80090322: "The sign-in between the two servers failed: phase 2 sets it, and a change in Active Directory needs some minutes to reach every domain controller." When the proof shows that it threw for the clustered test VM too, and the error is no sign-in error, it is a plan line and not a blocker: "Compare-VM could not run for it while the cluster cares for it (<first line>), as for the test VM: checked again at step I.3 once the role is gone". When no folder can be named for the VM: "no folder at the destination could be named for it".

Checkpoints do not stop a move between servers of one edition: they travel with the VM, and the plan says so. A move by copy (between two editions) takes only disks that stand alone: a disk that stands on another disk, a checkpoint or a differencing disk, stops it with "its disk <path> stands on another disk (a checkpoint or a differencing disk): a move by copy takes only disks that stand alone. To move it: delete its checkpoints in Hyper-V Manager (that merges them into its disk) and wait until the merge has ended, or merge a differencing disk into a disk that stands alone (Edit Disk, Merge); then run the move again". Its plan does not say that the checkpoints travel. Where the wizard knows before the marking that the move will be by copy (flow O: every usable node runs the other edition; flow I: the node of the VM does), the VM already stands under CANNOT MOVE AS THEY ARE with this reason. Two disks of one file name stop a move by copy too ("two of its disks have the same file name: they would land in one folder. Shut the VM down, rename one of the two disk files, attach it again under its new name, then run the move again").

**Old files that an earlier move kept**

- The folder at the destination holds old disk files that an earlier move by copy kept there (a run that answered yes to "Keep the old disk files at the source after each move?"). The sentence comes first among the reasons: "the folder <folder> holds the old disk files that the move of <VM> on <time> kept there (<names>): they are its second copy, and a move never writes into them. Remove them first with 'Remove the old files that earlier moves kept' on the page of phase 5, then choose the move again". A kept file that cannot be looked at counts as there.

**Warnings that do not stop a move.** The plan lines also say: that a card on a switch of Azure Local itself stays unconnected ("<VM> loses Azure verification for VMs on <where>"); that a parent disk outside the VM's folder is copied and stays at the source ("the parent <path> is copied and stays on <source>"); that a MAC address is dynamic; that the VM starts by itself when its server starts; and, for a move onto the cluster, a WARN when the move takes the storage pool past its lowest alert threshold ("the storage pool passes its alert line with this move: ..."; it names the size of the pool, what is used now, where the line is, what the move adds now and up to what its disks can grow, and whether the move itself has room; for a pool past the line already: "the storage pool is past its alert line already ...").

### What ends a list

The VMs of a list move one at a time, in the order of the list. The list ends at the first VM whose run fails in a step that changes something (I.2, I.4, R.1; O.2, O.3), or in a reading step after a change was made for it (I.3, I.5; O.4), or that is left on a node without the cluster's care. The VMs after it are not started: their result is "not started: <A> failed first" (or "... was left without the cluster's care"), and the end table says so.

A VM that turns out to be a twin (one id on two servers) ends it too, whatever was changed for it.

What does not end a list: a plain no of yours to a step of the VM, to the live question or to the confirmation, a blocker, a step that fails before anything was changed for its VM (the result is "not moved: step <id> failed before anything was changed: <why>"), and a step that its own conditions left out. A no at I.2 or I.4 ends that VM's run only, and the list goes on. Three things end it all the same: a no at I.4 after I.2 when R.1 is then refused or fails (the VM is left on its node without the cluster's care); a no at O.3 (the VM stays on its node without the cluster's care, the WARN line says so, and the end table says "moved; left on <N> without the cluster's care"); and step O.3 left out because this server's Windows is older than the cluster's and the care was not proven (each VM arrives without the cluster's care: the WARN "Step O.3 is not offered" says so before the marking).

### What is left where

Every write into the record happens in the order that keeps the truth: before the role is removed (I.2) or before a VM is moved (O.2, T.2), the wizard writes the entry and reads the file back. When that fails, nothing is changed. After a change, a failed write is a WARN line, never a failed step. So the record says what may have been done.

| Where it stopped | What is left | What the next run does |
|------------------|--------------|------------------------|
| You said no at the check or before I.2 | Nothing was changed. | Choose the VM again. |
| You said no at I.2 | The VM keeps its role. | Nothing is left. The list goes on. |
| A failure or a no after I.2 and before the move (I.3, I.4) | The VM runs on its node without a cluster role. | R.1 is asked at once. After a no, the next start of phase 5 offers "Finish what was left". |
| The move failed or stopped (I.4) | The VM is where it was, or Hyper-V is still working. A part of its files may be in the destination folder (not seen on a real cluster yet). | The next start finds the VM by its id and says where it is. The folder is named; you remove it. |
| A failure at I.5 (a ping lost, a twin, a node not asked) | The VM is on this server. For a twin it is also somewhere else. | Read the line. Fix the network or the twin by hand. |
| A failure at O.3 (or O.3 not run, or not offered for a reason other than an older Windows, or its role cannot be read) | The VM is on the node, perhaps without the cluster's care. | The WARN line and the end table say so. The entry stays open: the next start offers "Finish what was left" for it. |
| A no at O.3, or O.3 not offered or not reached because this server's Windows is older than the cluster's | The VM runs on the node without the cluster's care. | The WARN line and the end table say so. The entry is closed, and nothing is offered for it: make its role by hand (see the chapter on undo), or from a node as the WARN line says. |
| The window closed in a move | Hyper-V may finish or stop the move. | The next start finds the VM by its id and says where it is. |
| The window closed, or Ctrl+C, in a move by copy | The VM is on its source, off when its copy had begun (or, late in the copy, registered at the destination too, or held there as a planned VM). A part of its files lies in the folder of the copy. | The mark of the copy stays open: the first page and phase 5 name it from a new read, and phase 5 offers to start the VM again and to remove what is left of the copy (see "A copy that was broken off" below). |

**Left half done.** At every start of phase 5, in every session, the wizard reads the record and looks for the VMs of the open entries by their id, on this server and on the usable nodes. An entry is open when it is the latest entry of its VM and it says: to this server with "removing role" or "role removed", or to the cluster with "moving" or "moved". The test VM's trip is not counted here: "Prove the path" handles it. For each open entry one line is printed:

- On a usable node without a cluster role: WARN "<VM> is on <node> WITHOUT the cluster's care since <time> (<state>): the cluster does not restart it when its node fails." It is offered as "Finish what was left", and it locks the page to that choice and "Back to the first page". Not while this server's Windows is older than the cluster's and the cluster's care was not proven from here (a proof made for another cluster does not count): the line then goes on with "This server's Windows is older than <node>'s, and the cluster's care was not proven from here: on <node>, run Add-ClusterVirtualMachineRole -VMId '<id>', then choose phase 5 again.", nothing is offered for it, and it locks nothing.
- On a node, and Hyper-V reports something for it: WARN "<VM> is on <node>, and Hyper-V reports '<Status>' for it: wait, then start phase 5 again." Not offered. It locks the page until Hyper-V reports nothing.
- On a node, and it cannot be read whether the cluster cares for it: WARN "<VM> is on <node>, and whether the cluster cares for it could not be read: <why>. Choose phase 5 again once its role can be read." Not offered, and it locks nothing. When the VM cannot be read on the node: WARN "<VM> could not be read on <node>: <first line>. Choose phase 5 again once it can be read." Not offered, and it locks nothing.
- Here and nowhere else, after a move to this server: INFO "<VM> arrived on this server after the run that moved it ended." In a session that can ask, the entry becomes "moved".
- Still with its role, to this server: INFO "<VM> still has its cluster role: the run ended before the role was removed." In a session that can ask, the entry becomes "not moved: the run ended before its role was removed". When the entry says "role removed" and the role is there again: INFO "<VM> has its cluster role again." and the entry becomes "role made again". To the cluster with a role: INFO "<VM> is on <node> under the cluster's care." and the entry becomes "role made".
- Still here, to the cluster: INFO "<VM> is still on this server: the run that was to move it ended before the move." In a session that can ask, the entry becomes "not moved: the run ended before the move". When the record holds the mark of a move by copy of that entry (begun at the time of the entry or later; the latest counts), the line says what the mark shows instead. A copy that was broken off: "<VM> is still on this server. The record shows its copy to <node> of <time>, which was broken off before it ended (the window closed, or Ctrl+C); what is left of it is named on its own line." (or "..., which was broken off before it ended, and repaired at <time>." once it is repaired); the entry becomes "not moved: its copy was broken off". A copy that ended with an error: "<VM> is still on this server. The record shows its copy to <node> of <time>, which ended with an error <how far it got>. <what was put back> The error: <first line>", for example "... which ended with an error while Hyper-V took in the copy (its registration and import). Nothing was moved: the copies were removed, and <VM> was started again where it was. The error: ...". The entry then becomes "not moved: its copy ended with an error". How far it got is one of: "while it was shut down for its copy", "while its files were copied", "while Hyper-V took in the copy (its registration and import)", "after the copy was imported".
- Registered in two places: WARN "<VM> is registered <places>: a twin. Two copies of one VM must never run." Not offered, and it locks nothing.
- A usable node could not be asked: WARN "<VM> was left half done, and <names> could not be asked where it is now. Choose phase 5 again once <names> can be asked." Not offered, and it locks nothing.
- Not found: WARN "<VM> was found neither here nor on a usable node; not asked: <node> (<why>), ... (or none). Find <VM>; when it is on a node of <cluster>, choose phase 5 again." Not offered, and it locks nothing.

Only a VM on a node without the cluster's care (but not in the case of the older Windows, above) and a VM that Hyper-V reports something for lock the page. A lock that nothing could lift would close phase 5 for good, so the other cases only print their WARN line, at every start. While an entry stays open, flows I and O do not offer its VM for marking: the list shows it under CANNOT MOVE AS THEY ARE with the reason "an earlier run left it half done ('<result>'): its WARN line on the page says what to do".

A session that cannot ask writes nothing to the record.

### A copy that was broken off

Before a VM is shut down for its copy (see "A move by copy: keep the old disk files at the source"), the move writes a mark into the record of the moves (key `copies`) and reads it back: when the copy began, the VM and its id, the two servers, the folder at the destination, the files that the copy writes there, and the state and automatic start action of the VM before the move. When the record cannot be saved, nothing is moved: the step fails with "the record could not be saved in <file>: nothing is changed". The mark is closed when the move ends, however it ends ("moved", or "ended with an error <how far it got>. <what was put back> The error: <first line>"; the record keeps 300 characters of it). Before the copy, one INFO line says what a closed window would leave:

```
INFO  If this window closes during the copy, <VM> stays on <source>, whole and off. The next start of the wizard names the broken copy and offers to start <VM> on <source> again and to remove the files copied until then (they lie in <folder> on <destination>).
```

<source> and <destination> are "this server" or the name of the node. For a VM that is off before the move, the line reads "... stays on <source>, whole and off, as it is now. The next start of the wizard names the broken copy and offers to remove the files copied until then (...)": no start is offered for it.

When the copy is broken off with Ctrl+C, the run ends with two lines, and nothing else:

```
WARN  The copy was broken off. <VM> is on <source>, whole and off: it was shut down for its copy (it was Running before).
WARN  The files of the broken copy lie in <folder> on <destination>. The next start of the wizard names this copy and offers to start <VM> again on <source>, and to remove these files.
```

The first line follows how far the copy got: the VM was still being shut down, or turned off when it takes no shut-down from outside ("it was being turned off for its copy (it was Running before), and nothing was copied yet"), its files were being copied, Hyper-V was taking in the copy at the destination ("it may be registered on <destination> as well, or held there as a planned VM"), or had taken it in ("it may still be registered on <source> too"). A VM that was off before the copy reads "it was Off before the copy". When nothing was copied yet, the second line reads "Nothing was copied to <destination> yet." and offers no removal. The offer to start the VM again is named only for a VM that was running before. In flow I, when the record shows that step I.2 removed the VM's cluster role, the second line says so ("Its cluster role '<role>' was removed at step I.2 (the record says so).") and the offers begin with "to put its cluster role back (step R.1), and then to start <VM> again on <node>". When the window itself is closed, Windows may end the wizard before these lines are written; the mark stays open all the same.

**At the next start.** The first page reads the record each time it is shown. From the first start after the break, its line for phase 5 reads "broken off: the move by copy of <VM> (<time>) did not end", and above the list one WARN line for each broken copy says what the servers show now:

```
WARN  The move by copy of <VM> to <destination>, begun <time>, was broken off. Read now: it is registered on <source>, Off (it was Running before the move); no VM of its id is on <destination>; files of the copy in <folder>: <folder>\Virtual Hard Disks\<file> (<size>), ...
INFO  Phase 5 offers the repairs of a broken copy.
```

When a planned VM of its id is at the destination (see "A planned VM at the destination" below), the line says "no VM of its id is on <destination>, but a planned VM of its id is (the copy, read by Hyper-V and never imported)". When the VMs of a side, its planned VMs, or the files in the folder, cannot be read, the line says what could not be read and ends "Nothing is offered for it until it can be read."

**The two repairs.** Phase 5 shows the same lines under STATE, and then asks for each broken copy, each question on its own:

- "Start <VM> again on <source>?" [y/N], only when the VM is registered on its source and not at the destination (it is whole: the copy never took it off its source), is off, and was running before the move. The Why names the command. A yes starts it and reads it back: "checked: <VM> runs again on <source>".
- "Remove the files of the broken copy of <VM> on <destination>?", answered with the typed word yes. It removes only the files that the mark names and that are there now, then the folders `Virtual Machines`, `Virtual Hard Disks` and the folder of the copy, each only when it is empty then, and looks again: "checked: no file of the broken copy of <VM> is left in <folder>". It is not offered while a VM of the destination has its configuration or a disk in that folder (for the cluster: a VM of any node), or while those VMs cannot be read; a WARN line says why. When a planned VM of its id is at the destination, the question reads "Discard the planned VM and remove the files of the broken copy of <VM> on <destination>?" (also when no file is left), and the Why names the command that discards it. After the typed yes, the planned VM is discarded first and read back ("checked: no planned VM of <VM> is left on <destination>"; when it was discarded through the WMI service and not through Hyper-V's module, the line adds "If the move then fails with a delete, start the wizard again."), and only then are the files removed. When it cannot be discarded, a WARN line says why and gives the command, and the files stay. Before it reads those VMs, one INFO line says what is read and why: "Reading every VM of every node of the cluster (<nodes>) now, with its disks: the files of the broken copy of <VM> are offered for removal only when no VM has its configuration or a disk in <folder>."

Nothing is offered for a VM that is registered on both sides ("Two copies of one VM must never run") or on neither side (the files of the copy may be its only copy). A VM of that id at the destination alone ended its move after all: the mark is closed with that note, and its files are its own. The mark is closed when nothing is left to repair; after a no, it stays open and the next start names it again. A session that cannot ask only shows the lines. A move by copy from a node to this server (flow I) works the same way, with the node as the source. Flow I takes the cluster role off at I.2, before the copy at I.4, so after a broken copy of flow I the VM is on its node, off, and without its role. The line says so, from a read of the cluster, never a guess: "..., Off (it was Running before the move), WITHOUT its cluster role (the move took it off before the copy): 'Finish what was left' on the page of phase 5 puts the role back (step R.1); ...". The role comes first: phase 5 offers "Finish what was left: put <VM> back under the cluster's care" (step R.1, see "Left half done"), and in place of the start one INFO line says "<VM> is started again on <node> only once its cluster role is back: choose 'Finish what was left: put <VM> back under the cluster's care' (step R.1); its start is offered right after it." Once step R.1 has put the role back, the start is asked in the same pass, read again from the servers: there is no need to choose phase 5 again. When nothing of the copy is left at the destination and the VM runs, the mark is closed. When this page does not offer step R.1 for it, the INFO line says so and points to the lines above. Once the role is back, the line says ", with its cluster role '<role>'", and the start is asked; a yes starts the VM through the cluster (`Start-ClusterGroup`), and the Why names that command. A role that cannot be read is said so ("its cluster role could not be read (<why>)"), and no start is offered until it can be read.

### A planned VM at the destination

A move by copy hands the copied configuration to Hyper-V at the destination (`Compare-VM -Register`). From that moment Hyper-V holds a **planned VM** of the VM's id there, until the copy is imported (`Import-VM`). A planned VM is not a VM: it never ran, the list of VMs (`Get-VM`) and `Get-VM -Name` do not show it, but `Get-VM -Id '<id>'` finds it (Off, its path the folder of the copy, not clustered). The wizard never takes it for the VM: wherever it says where a VM is, it names a planned VM as such ("; a planned VM of its id (a copy read by Hyper-V and never imported: not a VM) is on <node>").

- **A copy that fails before its import.** The wizard discards the planned VM at the destination (see "How a planned VM is discarded" below), reads back that it is gone, then removes the copies and starts the VM again where it was. The error ends with "The planned VM that Hyper-V had made of the copy on <destination> was discarded (checked: it is gone)." When it cannot be discarded, the error says what was put back, that the planned VM is still there and why, and the command that discards it by hand.
- **Before the shut-down.** Each move by copy looks on the destination for a planned VM of the VM's id before the VM is shut down. When there is one, it asks "Discard the planned VM of <VM> on <destination>?" [y/N], with three labelled lines under it, as a step has: "What:" (what Hyper-V holds there), "Why:" (why phase 5 moves the VM only once it is gone, and that discarding it touches no VM) and "Command:" (the command that discards it by hand). Enter or no: nothing is moved ("<VM> is not moved: the planned VM of its id on <destination> stays ..."). A yes discards it and reads it back ("checked: the planned VM of <VM> on <destination> is discarded"; when it was discarded through the WMI service and not through Hyper-V's module, the line adds "If the move then fails with a delete, start the wizard again."), and the move goes on. When the planned VMs of the destination cannot be read, nothing is moved.

**How a planned VM is discarded.** Only when Hyper-V's WMI service holds a `Msvm_PlannedComputerSystem` whose Name is the VM's id, and the list of VMs there holds no VM of that id. The wizard discards it through Hyper-V's own PowerShell module first (`Remove-VM -Force` on the object that `Get-VM -Id` returns), so that the module of the wizard's window knows that it is gone. When that is not possible (the module does not find it, a VM of that id is registered there, or `Remove-VM` refuses), it discards it through the WMI service (`DestroySystem` of `Msvm_VirtualSystemManagementService`, given only that planned VM, never a VM). The detail log says the way it took and why (FACT "planned VM <id> on <server>: discarded through ...").

**"Deleting '<VM>' failed" from `Compare-VM -Register`.** The Hyper-V module keeps the VMs it has read for the life of a PowerShell window. A planned VM that was discarded behind its back (by the WMI service, or from another window) stays in what it holds, and its next `Compare-VM -Register` of that id tries to delete it again and fails, even on a destination that holds no planned VM. A new window does not hold it. So when the error of `Compare-VM -Register` names a delete, the copy is undone as for any failed copy and the error begins with "Hyper-V on <destination> could not register the copy: start the wizard again (a new PowerShell window) and run the move once more." Do that: the copy runs again from the start.

The command that discards a planned VM by hand, on the server that holds it (add `-ComputerName '<node>'` to both `Get-CimInstance` from another server):

```
$s = Get-CimInstance -Namespace root\virtualization\v2 -ClassName Msvm_VirtualSystemManagementService; $p = Get-CimInstance -Namespace root\virtualization\v2 -ClassName Msvm_PlannedComputerSystem -Filter "Name='<id>'"; Invoke-CimMethod -InputObject $s -MethodName DestroySystem -Arguments @{ AffectedSystem = $p }
```

### What to check by hand after a move

The wizard reads back what it can. It cannot see inside the VM or on the physical network. After a move, look at these, in this order:

1. **The server.** Is the VM on the server it should be on, once, in the state it had? `Get-VM -Id '<id>'` on this server, and on each node, shows where the id is. The VM must be in one place only. A copy left behind with the same address takes the VM's traffic.
2. **The MAC address.** Each card must have the MAC address that was printed at the check. A dynamic MAC address stays while the VM runs, and the next time it is turned on, the new server gives it another one. DHCP reservations and licences tied to a MAC address break then. The WARN line gives the command that keeps it, with the VM off.
3. **The network.** Does the VM answer, and do its services work? The wizard pings the addresses it knows. A VM that answered before and does not now most likely has a VLAN that the physical switch ports of the new place do not carry tagged. A VM that did not answer before was not checked. Look at the guest's own network and at the physical switch.
4. **The start action.** Does the VM start by itself when its server starts? On this server it does so only when the start action says so (after step I.5 you were asked for a VM that the cluster cared for; the INFO line gave the command).
5. **The cluster's care.** For a VM that went to the cluster: `Get-ClusterGroup -Cluster '<c>'` shows its role, Online, on the node that runs it. The facts the role carried are set again by the administrator.
6. **The folder it left.** The INFO line names what is left in the folder of the old place. Check it, and remove it when you are sure. The wizard deletes nothing. A parent disk that was shared with other VMs stays where it was.
7. **Azure.** Microsoft says that moving a VM made in Azure "can lead to Azure Local VMs becoming unmanageable from the Azure portal". Look at the portal for such a VM. A VM that arrives on the cluster is a plain Hyper-V VM for Azure: Azure does not show it.
