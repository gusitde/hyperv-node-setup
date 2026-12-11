### The flows and their steps

Every flow is one run of steps, each explained with What, Why and the Command, and each asked on its own where it changes something. A step that only reads is not asked. The head of a step says what it changes: [CHANGES THIS SERVER], [CHANGES THE CLUSTER] or [MOVES A VM]; a step that puts a VM on a node adds [PLACES A VM ON THE NODE <N>]. A step that is left out prints "<id> <name>: not done, <reason>. Nothing was changed by this step." and shows SKIP in the table; a no shows STOP (SKIP at T.3 and O.3, where the flow goes on). A check step of flows I and O that found what stops the move shows STOP too, and the run goes on with the next VM (see I.1). A step fails when its action throws or when its check does not find the result ("the step ran, but its result is not there: <what the check found>"): the FAIL line says "Step <id> <name> failed: <why>". A step that reads the world right before it is shown can fail there too: "Step <id> <name> failed: it could not be prepared: <why>" (T.6 fails so when the way back cannot be made, and R.1 when the cluster's role cannot be read). The run of that VM ends. In flow T the whole flow ends with exit code 3; in flows I and O the exit code comes from the end table (see below). In the steps below, <C> is the cluster, <N> a node and <VM> the name of a VM; a VM is always found by its id, never by its name, because names repeat. The step ids (T.1, I.2 and so on) are the ones the wizard prints.

The move itself is the same in every flow. Its command lines are printed by the step: Hyper-V's own check first (`Compare-VM`, the dry run of a move: it changes nothing), then, only when a card needs another switch or must be disconnected, the repair of the report (`Connect-VMNetworkAdapter` or `Disconnect-VMNetworkAdapter`, then `Compare-VM -CompatibilityReport` once more), then `Move-VM -CompatibilityReport`. After your yes, Hyper-V is asked again right before the move. When it refuses now ("Hyper-V refuses the move now: <reasons>. Nothing was moved."), or says something else about the cards than the step showed ("what Hyper-V says about the cards of the VM is not what this step showed. Nothing was moved: choose the move again."), the step fails and nothing is moved. A move can end without an error and still not have moved: the wizard judges it by where the VM is afterwards. When it reports that the repair changed the running VM, it puts the card back at once and the step fails ("repairing Hyper-V's report changed the running VM (card <names>); it was put back at once. Nothing was moved."); the record keeps it, and the page shows "Repair not safe here" from then on. When putting the card back fails too, the step fails with "repairing Hyper-V's report changed the running VM, and putting its cards back failed (<why>). Nothing was moved." and the line goes on: "<VM> may have lost its network: card '<c>' (<MAC>) was on '<S>', it is on '<S2>' now; to put it back: Get-VM -Id '<id>' -ComputerName '<node>' | Get-VMNetworkAdapter | Where-Object MacAddress -eq '<MAC>' | Connect-VMNetworkAdapter -SwitchName '<S>'" for each card that is not on the switch it was on (Disconnect-VMNetworkAdapter for a card that was not connected). The wizard does not run that command. When the cards of the running VM cannot be read after the repair, the repair may have changed them: the wizard puts them back where they were and the step fails with "the cards of the running VM could not be read after the repair of Hyper-V's report (<why>), and the repair had changed them (card <names>); they were put back at once. Nothing was moved." (the record keeps it as above), or with "...; read again, every card of it is on the switch it was on. Nothing was moved.", or, when putting them back fails too, with "..., and putting them back failed (<why>). Nothing was moved." and the same lines for each card with its command. When Hyper-V still objects after the repair, the step fails with "after the repair of its cards Hyper-V still says: <reasons>. Nothing was moved." Right before the move the folder at the destination is looked at again, with every folder of its path and below it (see "What stops a move"): a folder or a junction made after the check fails the step with "the folder at the destination was looked at again right before the move: <reasons>. Nothing was moved." The check texts of the move steps and of the verify steps end with "; not looked at: <node> (<why>)" for each node of the link that phase 5 does not use. Before the move it prints two INFO lines:

```
INFO  The move of <VM> to <where> starts now (<size> on disk). Hyper-V shows the progress in its own bar. Leave this window open until the move has ended.
INFO  If this window closes during a move, Hyper-V may finish or stop it. The next start of phase 5 shows where the VM is and offers what is left.
```

**The plan lines.** The check step of a flow (T.1, I.1, O.1) prints the plan in INFO lines, in this order:

- "<VM> moves from <from> to <to>, into the folder <folder>", and, when the folder lies on another volume than the chosen one, " on <volume>, where it came from, not to <chosen volume>";
- "its disks hold <size> now, in <n> disk(s)", and "; its <n> checkpoint(s) travel with it and make the move longer";
- "it is running, and it keeps running during the move", or "it is <state>, and it is moved as it is";
- "its automatic start action when its server starts: <action>";
- one line for each card: "card '<c>' (<MAC>): on the switch '<S>' now; <what it gets there>; <its VLAN>". What it gets: "it goes on the switch of that name on <where>", "<where> has no switch of that name: it is connected to '<S2>' there", "<where> has no switch of that name, and none is chosen for it", or "stays unconnected: Azure verification for VMs works only on Azure Local". A card without a switch: "card '<c>' (<MAC>): not connected to a switch, and it stays so". The VLAN is "VLAN <n>", "untagged", "trunk (VLANs not read)" or "its VLAN could not be read". A dynamic MAC address adds " (its MAC address is dynamic: Hyper-V gives it another one when the VM is next turned on there)";
- for a VM with a cluster role (I.1): "its cluster role '<g>' (on <node>, priority <p>, preferred owners: <list>, anti-affinity classes: <list>, failover threshold and period: <n> in <h> hours, failback: <x>) is given up before the move";
- "the parent <path> is copied and stays on <source>" for each parent disk outside the VM's own folder, and Hyper-V's answers that are checked again at step I.3;
- for a move onto the cluster: "room on <volume path>: <free> free on the volume", and for a thin volume ", <room> of room in the storage pool that all volumes share (for this volume: <n>)".

Two WARN lines may follow: "<VM> loses Azure verification for VMs on <where>" (a card on a switch of Azure Local itself stays unconnected) and, for a move onto the cluster, "the storage pool passes its alert line with this move: the pool holds <size> GB, <used> GB of it are used now (<p>%), the alert line is at <t>% (<line> GB); the move adds <x> GB of disks, and the pool keeps <n> copies of each. The move itself has room: <y> GB are free for it." (or "has no room").

#### Flow C: the cluster commands

It runs at the start, only when `Get-Command Get-ClusterGroup` finds nothing on this server. One step, title "Cluster commands for this server":

**C.1 Cluster commands** (the head says [CHANGES THIS SERVER]). Asked: "Install the cluster commands on this server?"

- What: "installs the Windows feature RSAT-Clustering-PowerShell on this server: the PowerShell commands for a failover cluster. Nothing else comes with it: no cluster service, no restart, and this server does not become a node."
- Why: "phase 5 reads the cluster role of a VM with these commands and, after your yes, takes a VM out of the cluster's care or puts it back. They must run here: inside a remote session on a node they are refused."
- Command: `Install-WindowsFeature -Name RSAT-Clustering-PowerShell`
- Checked: the command `Get-ClusterGroup` is found now, and the feature did not ask for a restart. The check says "the cluster commands are on this server", or fails with "Get-ClusterGroup is still not found on this server" or "Windows asks for a restart after the feature: restart this server, then choose phase 5 again".

A no ends phase 5 with exit code 2, a failed step with 3. In a session that cannot ask, phase 5 says so ("This session cannot ask: nothing is moved. Start Setup-HyperVNode.ps1 at the console of the server and choose phase 5.") and ends with 0 (see the chapter on runs without a person). Microsoft says of `Add-ClusterVirtualMachineRole` that it "cannot be run remotely without CredSSP", so no cluster command of phase 5 runs in a remote session.

#### Flow T: prove the path

Choose **Prove the path: move the test VM to a cluster node and back**. Title "Prove the path with the test VM". It proves, with the test VM and before a VM that matters is touched, the sign-in between the two sides, the network of the move, the storage there, and whether the cluster lets a VM go without stopping it.

**Before the steps.**

- A blocked account is a FAIL and ends the flow with 1.
- A fresh proof needs the test VM (`VMName` of the settings) on this server, exactly one VM of that name. Else FAIL "There is no VM named <name> on this server: phase 1 builds it. Nothing was moved." or "There are <n> VMs named <name> on this server: the proof needs exactly one. Nothing was moved." (exit 1). When the VMs of this server cannot be read: FAIL "The VMs of this server could not be read (<first line>). Nothing was moved." (exit 1). The readiness list of the test VM (see the chapter on the test VM) is read, and these rows must show no FAIL: Configuration version, Processor compatibility, All files on ..., No ISO attached, No checkpoints, No pass-through devices, Switch name, Live migration on, Transport SMB, Migration network, Firewall and Destination answers. A FAIL there shows the rows and ends the flow with 1. A FAIL in any other row (Sign-in and the node rows, for example) is not judged here, because the rule of the usable node covers it. It is shown as an INFO line: "Readiness row '<name>' says FAIL (<detail>); phase 5 judges the nodes by its own rule."
- The place on the cluster. Each is chosen by number. When there is only one choice, an INFO line takes it: "<What>: <choice> (the only one, so it is taken without a question)". The node (a destination only): the others are named with "<node> is not offered as the destination: <why>.", and none left is a FAIL: "No node of the cluster can take a VM from here. Nothing was moved." The volume: the workload volumes that the node lists Online, with their free space and, for a thin volume, the room in the storage pool under it. A volume that is not offered is named with "The volume <name> is not offered: <why>." (Azure Local's own volume, a volume that is not Online, a path that is not a plain drive path); none left is a FAIL: "The cluster has no workload volume: create one first (Azure Local keeps Infrastructure_1 for itself). Nothing was moved." When the shared volumes cannot be read: FAIL "The shared volumes of the cluster could not be read (<first line>). Nothing was moved." A switch for each switch of the test VM's cards that the node lacks: "<node> has no switch named '<name>': a card on it needs another switch there." and the question "Which switch of <node> for the cards on '<name>'?" (a node that shows no virtual switch gives the FAIL "<node> shows no virtual switch: a card that needs one cannot be connected there. Nothing was moved."). When no choice is made: INFO "No choice was made. Nothing was moved." and exit 2. The folder is `<volume path>\HVNode-PathTest\<folder name of the VM>`.
- The live question, when the test VM runs. A no prints INFO "Nothing was moved." and ends the flow with 2. A test VM that is off is not asked: T.1 fails.
- **An unfinished proof.** The record keeps a trip entry. When the test VM is on a node because an earlier proof did not end, only that node must be usable. Else FAIL "The test VM went to <node> in a proof that did not end, and phase 5 cannot use that node now (<why>). Nothing was moved." (exit 1). INFO "The test VM is on <node> since <time>, from a proof that did not end: the steps still to do run now." When the cluster's care of the test VM cannot be read: FAIL "Whether the cluster cares for the test VM could not be read: <why>. Nothing was moved." No readiness list runs, the live question is asked when the test VM runs (the way back moves it), and the flow has only the steps still to do (title "Prove the path: bring the test VM back"): T.4 when the test VM has a cluster role and no answer of Hyper-V is noted yet, T.5 when it has a cluster role, then T.6 and T.7. What the trip holds about the cluster's care is kept. When the trip exists but the test VM is on this server, the trip is closed (a trip that says "moving" gets the result "not moved: the run ended before the move") and the proof starts fresh. When the test VM is found nowhere, the FAIL names where it was looked for and which nodes were not asked: "The test VM of a proof that did not end is <where>; it was looked for on this server and on the usable nodes; not asked: <names>. Nothing was moved." (exit 1).

**T.1 Check** (reads). Its What names Hyper-V's own check of the move (Compare-VM) where this server and the node run one edition; between two editions (Windows Server and Azure Local) it says instead that the check is of what a move by copy needs (disks that stand alone, their file names, a switch for each card) and that Hyper-V is not asked. The same holds for I.1 and O.1. The wizard reads the test VM by its id, the destination (versions, free space of the volume and of the pool, memory, the VMs there, the health of the cluster's storage), the plan, and everything that can stop the move (see "What stops a move"). It prints the plan lines. When something stops the move, each reason is a FAIL line, and then the step itself fails: "Step T.1 Check failed: <n> reason(s) stop the proof (the FAIL lines above). Nothing was moved." The flow ends with exit code 3. A test VM that is not Running is one of the reasons: "<VM> is <state>: the proof is of a move while the VM runs. Start it (Start-VM -Name '<VM>'; it needs no operating system for this) and choose 'Prove the path' again." When nothing stops it, the check says "nothing stops the move".

**T.2 To the node** (the head says [MOVES A VM] [PLACES A VM ON THE NODE <N>]). Asked: "Move <VM> to <N> now?"

- What: "moves <VM> with its disk from this server to the node <N>, into <folder>. The VM keeps running during the move."
- Why: "this proves the way to the cluster before a VM that matters travels it: the sign-in between the two sides, the network of the move, and the storage there."
- Command: the lines of the plan (see above).
- First the trip is written into the record and read back. When that fails, the step fails with "the record could not be saved in <file>: nothing is changed". Then the move runs.
- Checked: the VM is on the node, in the state it had, not on this server, and on no other usable node. The check says "<VM> is on <N>, running as before, and on no other server that was asked". A no stops the flow. When T.2 fails after its trip was written, a WARN line at the end says where the test VM is, read now, whether or not Move-VM moved it before it failed: on the node (for example off there now), "The test VM is still on <N>: choose 'Prove the path' again to bring it back."; on this server, where it never left, "The test VM stayed on this server: choose 'Prove the path' again for a new proof."; on this server while a node could not be asked, "The test VM is on this server, and <names> could not be asked: choose 'Prove the path' again once every node answers."

**T.3 Under the cluster's care** (the head says [CHANGES THE CLUSTER]). A no skips the step.

- What: "puts the test VM under the care of the cluster <C> for a moment: the cluster makes a role for it. Step T.5 takes the role away again."
- Why: "a VM of the cluster must leave the cluster's care before it can move here, and it must keep running while it does. This tries exactly that on the test VM, before a VM that matters is touched. It also shows that this server can give a VM its role back."
- Command: `Add-ClusterVirtualMachineRole -Cluster <c> -VMId <id>`
- Asked: "Put <VM> under the cluster's care for this test?"
- Checked: a cluster role for the id is there, it is Online, and the VM is Running; else "<VM> is <state> now (its role is <state>)". When the VM is not on its node any more, the check says where it is: "<VM> is not on <N> any more: it is <where> now, and its role is <state>" (with "; not asked: <names>" for a node that could not be asked).
- The proof notes the cluster's care as "failed" in three cases: the role could not be made from here ("the cluster role could not be made from this server: <first line>"); the role was made and the VM is not Running with the role Online ("making its role left it <state> (its role is <state>)"); or the VM was not on <N> any more once the role was made ("once its role was made, it was not on <N> any more (its role is <state>)").

**T.4 Hyper-V's answer under the cluster's care** (reads; left out when the test VM has no cluster role).

- What: "asks Hyper-V whether the test VM could move to this server while the cluster cares for it (Compare-VM, the dry run of a move: it changes nothing). The answer is noted with the proof."
- Why: "a VM of the cluster is checked at step I.1 while it still has its role; this answer tells which of Hyper-V's objections there only mean 'it is clustered'. Those are checked again once the role is gone (step I.3)."
- Command: `Compare-VM -VM (Get-VM -Id <id> -ComputerName <N>) -DestinationHost <this server> -IncludeStorage -DestinationStoragePath <the folder of T.6>`
- Its action never fails the flow: a Compare-VM that does not run is only noted. When the test VM cannot be read on the node or is not there, or no folder can be named for the way back, the line says so and no answer is noted. Otherwise the line says "Hyper-V says for a VM under the cluster's care: <id: message; ...>", or "nothing", or "Compare-VM did not run for it: <first line>".

**T.5 Out of the cluster's care** (the head says [CHANGES THE CLUSTER]; left out when the test VM has no cluster role: "the test VM has no cluster role").

- What: "takes the test VM out of the cluster's care again: its cluster role is removed. The VM itself is not changed; this step shows whether it keeps running on <N>."
- Why: "this is the step every VM of the cluster takes before it moves here."
- Command: `Remove-ClusterGroup -Cluster <c> -VMId <id> -RemoveResources -Force`
- Asked: "Take <VM> out of the cluster's care again?"
- Right before the removal the role is read again: its owner must still be <N>. Else the step fails: "the cluster moved <VM> to <N'> (or is moving it): nothing was changed". The same happens when the role is not there any more, is in another state than before, or the node is not Up. Then the test VM is read on <N>. This step shows whether a running VM keeps running, so a test VM that does not run fails the step before anything is changed: "the test VM is <state> on <N>: this step shows whether a running VM keeps running. Start it on <N> (Start-VM), then choose 'Prove the path' again; nothing was changed" (or "the test VM is not on <N> any more: nothing was changed"). Its role stays, the proof notes nothing about the cluster's care, and the next 'Prove the path' comes back to this step. The end of the proof counts these two failures as a no at T.5: it prints the WARN line of a no (below), and when the test VM does not run, that line ends with "Start it there first (Start-VM)." When the removal itself fails, the proof notes the care as "failed" with "the removal of its role failed: <first line>".
- Checked: no role for the id any more, the VM on <N>, and the VM Running. A test VM that stopped fails the check: "<VM> is <state> now: this cluster stops a VM that leaves its care". The proof then notes the care as "failed" with the reason ("the removal of its role left it <state>"). The check also fails with "the cluster still has the role '<name>' for <VM>", and with "the cluster moved it to <N'> before its role was removed; it runs there without the cluster's care".
- A no stops the flow. A WARN line says where the test VM is, read now and never taken from the node the proof started on. When it is still on <N>: "The test VM stays on <N> under the cluster's care. The next 'Prove the path' starts at step T.5." When the cluster moved it: "The test VM is on <N'> now, not on <N>, under the cluster's care. The next 'Prove the path' starts at step T.5." When it is not on one node alone: "The test VM was not found on one node alone: it is <where>; not asked: <names> or none. 'Prove the path' brings it back once it is on one usable node." When it is on this server: "The test VM is on this server again, but the proof did not end: choose 'Prove the path' again for a new proof."

**T.6 Back to this server** (the head says [MOVES A VM]).

- What: "moves <VM> back to this server, into <folder> (where it was before step T.2), each card back on the switch it was on."
- Why: "this is the way the VMs of the cluster will come."
- Command: the lines of the plan. Before the step is shown, it first waits until Hyper-V on <N> shows the test VM as no longer clustered, at most 120 seconds, because that can lag behind the removal of the role at T.5. When Hyper-V still shows it as clustered, an INFO line says so: "Hyper-V on <N> still shows the test VM as clustered: the way back waits until it does not (at most 120 seconds)." A reason from the wait fails the step: "the way back cannot be made now: <reason>" (the reasons are those of step I.3). Then the plan back is made and checked. When it is refused, the step fails ("the way back cannot be made now: <reasons>") and nothing is moved.
- Asked: "Move <VM> back to this server now?"
- Checked: the VM is here, in the state it had right before T.6, and on no usable node. A no stops the flow. After T.2, when T.6 does not end well (a no, a step left out, a failure, or not reached because an earlier step failed), a WARN line says where the test VM is, read now: "The test VM is still on <N>: choose 'Prove the path' again to bring it back.", or "The test VM is on <N'> now, not on <N>: choose 'Prove the path' again to bring it back.", or one of the two lines of T.5 for a VM that is on this server or not on one node alone. After a T.5 that refused the test VM because it does not run or is not on <N> any more (see T.5), the line is that of a no at T.5. A test VM that is on this server and on a node after T.6 is a twin: "The test VM is registered <places>: a twin. Two copies of one VM must never run." The way back is then not written into the record, so the proof stays open, and the page says the same line at every start until one copy is gone.

**T.7 Verify** (reads). The VM is on this server once and on no usable node (nodes that were not asked are named), in the state it had right before T.6, with the MAC addresses its cards had at T.2. The folder it left on the node is read through the node's administrative share (`\\<node>\C$\...`): an INFO line says "left in <folder> on <N>: <up to five names> (the wizard deletes nothing)", "the folder <folder> on <N> holds no file now (the wizard deletes nothing)", "the folder <folder> on <N> is gone", or "the folder <folder> on <N> could not be looked at". After a move by copy the words in brackets are "the wizard removed only the files of the VM itself". Then the proof is written to the record: cluster, node, time, how the cluster's care went (proven, skipped or failed, with its reason) and Hyper-V's answer under the cluster's care. A care outcome that the trip already holds is never overwritten. A write that fails after a change is only a WARN line. The proof is the one exception: when it cannot be saved, this step fails with "the proof could not be saved in <file>", because a proof that is not in the record is no proof. The step also fails when the test VM did not come back as it was: "the test VM is <where>", "the test VM is <state> now; it was <state> right before step T.6", or "the MAC addresses of the test VM are <now> now; they were <then> at step T.2". The check says: "the path is proven both ways with <N> (<C>)", plus one of:

- ", and the cluster let the test VM go without stopping it" (proven);
- ", the cluster's care was not tried" (skipped);
- ", but the cluster's care failed: <why>" (failed), followed by a WARN line: "Flow I does not take a VM's cluster role away on this cluster: <why>.";

and "; the way back ran with the test VM off" when the test VM was off at T.6.

#### Flow I: from the cluster to this server

Choose **Move VMs from the cluster to this server**. It needs the proof for the cluster of the link, and an account that can be delegated.

**The list.** The wizard reads the VMs of every usable node now, and judges each against this server. A node whose VMs cannot be read gives a WARN: "The VMs of <node> could not be read (<first line>): they are not listed." The test VM is not listed: "The test VM <name> is not listed: it moves with 'Prove the path'." Two tables: VMS THAT CAN MOVE (they can be marked; the columns are VM, On, State, Disks, Memory GB, Switch, Cluster role and Note; "None." when it is empty) and CANNOT MOVE AS THEY ARE (VM, On and Why: the node and the reasons that the facts of the list already show, joined with "; "). A VM for which an earlier run left an entry open is never in the first table. It is in the second, and its first reason is "an earlier run left it half done ('<result>'): its WARN line on the page says what to do". Under a VM of the second table a line "<VM>: what you can do: <steps>." says what to do about its reasons (see "What stops a move"). Two INFO lines: "The list is read now from the cluster: it is the list of the report as it is at this moment." And, with the cloud-layer sign: "Each VM you mark is confirmed on its own: this server cannot see which VMs were made in Azure."

**The marking.** A window with check boxes where the server has a desktop; else a list in the console, in pages of 30. Each line has a key (1 to 9, then a to u) that marks or unmarks it. `>` shows the next page and `<` the page before; the marks are kept across pages. Enter takes the marked lines of all pages ("Mark at least one line." when none is marked), Esc cancels. Nothing to mark is a FAIL: "There is no VM to mark. Nothing was moved." Nothing to mark with is a FAIL too: "The VMs are marked in a list, never typed, and this session can show neither a window nor a list that reads keys. Start the wizard at the console of the server. Nothing was moved." Both end the flow with 1. Cancelling prints INFO "No VM was marked. Nothing was moved." and ends it with 2.

**Then** the live question, once, when a marked VM runs. The marked VMs move one at a time, in the order of the list. For each VM, in this order:

1. When the list has ended (see "What ends a list"): "not started: <A> failed first", and nothing is asked.
2. When its row showed it running and the live answer is no: "not moved: live moves declined".
3. With the cloud-layer sign: the confirmation "<VM> was NOT made in Azure: move it?". Anything but the typed yes: "not moved: not confirmed".
4. Its own run of steps, title "Move <VM> to this server": I.1 to I.5.
5. The end of the move (see "Complete-MoveIn" below).

**I.1 Check** (reads). The VM is read again by its id on its node (when it is not there any more, on the other usable nodes). Its cluster role is read. Steps I.2 and I.3 are planned before this check runs, from the list: they are for a VM that the list showed as clustered. When the check finds a role on a VM that the list showed as not clustered, that is a reason that stops the move ("it was not clustered when the list was read and has a cluster role now: choose it again"). When it finds no role on one that the list showed as clustered, I.2 and I.3 are left out ("it has no cluster role now"): nothing was taken from it, and this check asked Hyper-V without a role already. The processors of its node and of this server are read, once for the run. The destination is read now. The plan is made: to this server, into the folder it had here before when the record says so and it lies under Hyper-V's folder of the settings (V:\Hyper-V by default), else into a folder named after the VM under that folder; each card on the switch of the same name here, else the switch the record says it was on here, else the switch of the settings when this server has it, or its only switch. Everything that can stop the move is collected (see "What stops a move"). The plan lines are printed (see "The plan lines"), then these, when they apply, in this order:

- a WARN for each VLAN of its cards that has not carried a VM to this server yet and that the network of this server itself does not use: "<VLAN>, on a card of <VM>, has not carried a VM to this server yet: the switch ports of this server must carry it, or the VM loses its network here." For a trunk: "A card of <VM> is a trunk, and its VLANs are not read: the switch ports of this server must carry them, or the VM loses its network here." When the VLAN could not be read: "The VLAN of a card of <VM> could not be read: whether the switch ports of this server carry it is not known.";
- an INFO (unless its processor compatibility is on with the mode MinimumFeatureSet): "Once <VM> is shut down and started again on this server, it may take processor features the cluster's nodes lack. A move back while it runs is then refused, and it can go back only shut down.";
- a WARN "<N> has not carried the test VM: the path through it is not proven";
- whether a ping answers now (kept for step I.5): INFO "<VM> answers a ping at <ip> now: step Verify asks it again after the move." or "<VM> does not answer a ping now, or reports no address: its network is not checked after the move."

When something stops the move, the reasons are FAIL lines and steps I.2, I.3, I.4 and I.5 are left out, each with "<id> <name>: not done, the check found what stops the move. Nothing was changed by this step." (I.5: "the move did not happen"). The check step itself does not fail. Its line is "OK checked: nothing stops the move", or, in red, "STOP checked: <n> reason(s) stop the move"; its row in the table then reads STOP, and the run goes on with the next VM of the list.

**I.2 Out of the cluster's care** (the head says [CHANGES THE CLUSTER]; only for a VM that has a cluster role).

- What, in four parts. First: "takes <VM> out of the care of the cluster <C>: its cluster role '<group>' is removed, and with it what the role carries: its priority (<p>), its preferred owners (<list or none>), its anti-affinity classes (<list or none>), its failover threshold and period (<n> in <h> hours) and its failback setting (<x>)." Second: "The VM itself is not changed and keeps running on <N>." when the VM runs and the proof showed that the cluster lets a VM go without stopping it; "The VM itself is not changed: it stays <state> on <N>." for a VM that does not run; else "The VM itself is not changed." Third: "From then on the cluster does not restart it or move it when a node fails, and an update run of the cluster does not take it along: when its node restarts for updates, the VM stops with it." Fourth, only when the proof's care was not tried: "It was not tried with the test VM whether this cluster lets a VM go without stopping it, nor whether this server can give a VM its role back: if the move fails after this step, the role may have to be made again on a node."
- Why: "Hyper-V does not move a VM to a server outside the cluster while the cluster cares for it. The move back puts it under the cluster's care again; the wizard then gives the role its old name, but not the rest of what it carried."
- Command: `Remove-ClusterGroup -Cluster <c> -VMId <id> -RemoveResources -Force`
- Asked: "Take <VM> out of the cluster's care?"
- In this order: (1) the facts of the role are written into the record and read back first; when that fails: "the facts of its cluster role could not be saved in <file>: nothing is changed". (2) Right before the removal the role is read again: its owner must be the node of the plan, its state as at I.1, and the node must be Up, not paused, not draining. Else nothing is changed: "the cluster moved <VM> to <N'> (or is moving it): nothing was changed; choose it again". (3) The role is removed. (4) The record says "role removed".
- Checked: no cluster role for the id any more, and the VM, looked for by its id on every usable node, is on the node of the plan in the state it had. A VM that is not running any more: "<VM> is <state> now: the cluster stopped it when its role was removed". A VM on another node: "the cluster moved it to <N'> before its role was removed; it runs there without the cluster's care".
- A no ends this VM's run only. The list goes on.

**I.3 Check again** (reads; only for a VM that had a cluster role).

- What: "waits until Hyper-V on <N> shows <VM> as no longer clustered (at most 120 seconds), then asks Hyper-V again whether the move can be made (Compare-VM)."
- Why: "some of Hyper-V's objections at step I.1 only meant that the cluster still cared for the VM; they are checked here, once the role is gone, before anything moves."
- Command: `Get-VM -Id <id> -ComputerName <N>` and the Compare-VM line of the plan.
- It fails after 120 seconds: "Hyper-V on <the node's full name> still shows <VM> as clustered after 120 seconds". The wait also fails when the VM cannot be read ("<VM> could not be read on <full name>: <first line>"), is not on the node any more ("<VM> is not on <full name> any more"), or when Hyper-V does not say whether it is clustered ("Hyper-V on <full name> does not say whether <VM> is clustered"). It fails when Hyper-V still refuses: "Hyper-V refuses the move now that the role is gone: <reasons>". A pass says "Hyper-V has no objection now". When it fails, the VM's run ends and the question "Put <VM> back under the cluster's care?" is asked (R.1).

**I.4 Move** (the head says [MOVES A VM]).

- What: "moves <VM> with its disks (<n> GB) from <N> to this server, into <folder>." Then "It keeps running." or "It is off and is moved as it is." Then one line for each card ("card '<c>': on the switch '<S>' here", "card '<c>': stays unconnected: Azure verification for VMs works only on Azure Local", or "card '<c>': not connected, and it stays so"). Then: "Hyper-V removes the VM's own files on the cluster volume when the move is done; a parent disk that is not the VM's own is copied and stays there."
- Why: "this is the move itself."
- Command: the lines of the plan.
- Asked: "Move <VM> now?"
- Checked: the VM is here, in the state it had, and on no usable node (the nodes that were not asked are named). A no ends this VM's run.

**I.5 Verify** (reads). The VM is here once and on no usable node. A twin (the same id in two places) fails the step: "<VM> is registered <places>: a twin. Two copies of one VM must never run: look at both before anything else". A usable node that could not be asked fails it: "<names> could not be asked where <VM> is now". A VM that is not here fails it: "<VM> is not on this server: it is <where>". The MAC addresses are those of I.1: "the MAC addresses of <VM> are <now> now; they were <then> before the move". Then come, in this order, the WARN lines that apply, the line about the folder it left, and the ping. The step prints the first two even when the ping fails it.

The WARN lines:

- the start action is Nothing: "<VM> does not start by itself when this server restarts. The cluster started it before. This command sets it (the wizard does not run it): Get-VM -Id '<id>' | Set-VM -AutomaticStartAction StartIfRunning";
- a card has a dynamic MAC: "card '<c>' keeps the MAC <m> while <VM> runs, but gets a new one from this server's range the next time it is turned on (DHCP reservations and licences tied to the MAC break). To keep it, with the VM off: Get-VM -Id '<id>' | Get-VMNetworkAdapter | Where-Object { $_.MacAddress -eq '<m>' } | Set-VMNetworkAdapter -StaticMacAddress '<m>'".

The folder it left on the node: INFO "left in <folder> on <N>: <up to five names> (the wizard deletes nothing)", "the folder <folder> on <N> holds no file now (the wizard deletes nothing)", "the folder <folder> on <N> is gone", or "the folder <folder> on <N> could not be looked at". After a move by copy the words in brackets are "the wizard removed only the files of the VM itself", and, when the run kept the old disk files, "the old disk files stay there, as this run asked: the record of the moves names them" (for a folder that holds no file: "the old disk files that this run kept are not in this folder: the record of the moves names them").

The ping. Where a ping answered at I.1, it must answer now; else the step FAILS:

```
<VM> answered a ping at <ip> before the move and does not now. Most likely the switch ports of this server do not carry its VLAN (<vlan>): the physical switch must allow it tagged. To move it back: choose 'Move VMs from this server to the cluster' and mark it.
```

When it did not answer before: WARN "<VM> did not answer a ping before the move: its network was not checked". The check says "<VM> is on this server and on no other server that was asked, with its MAC addresses; it answers a ping at <ip>" (or "its network was not checked").

**Complete-MoveIn: the end of one VM.** The wizard reads where the VM is now, by its id, here and on every usable node, and writes the final result of its entry:

- here: "moved". A VM that was already here when its flow began (the move was not started in this run) shows its reason with "(it is on this server)" in the end table;
- on a usable node, its role removed in this run, and no role now: a WARN line says it plainly ("<VM> is on <N'> WITHOUT the cluster's care: the cluster does not restart it when its node fails, and an update run does not take it along"), and one more asked step runs, **R.1 Put <VM> back under the cluster's care** (below). After R.1 the result is "role made again", and the end table adds "; its role was made again". After a no or a failure the VM stays without the cluster's care, with a note ("R.1 was not done: <why>"), and the end table adds "; left on <N'> without the cluster's care". When it cannot be read whether the cluster cares for it, the end table adds "; whether the cluster cares for it on <N'> could not be read: <why>". The VM is never left without the cluster's care in silence;
- its role was never removed: "not moved: <why>";
- not found on one place alone (a twin, found nowhere, or a node that could not be asked): a WARN line says "<VM> is <where>[; not asked: <names>]. Look for it before anything else is done with it.", and the entry gets the sentence as its note. A twin (the same id on two servers or nodes) is always a failure of that VM, and the list ends. A VM found nowhere, or with a node that was not asked, is a failure only when this run changed something for it (its role removal or its move was started, or all its steps had ended well); else it keeps its result, for example "not moved: <why>", with the sentence added. When something was changed for it and it was found on one node, but another node could not be asked, its role is read. In flow O, after your no at O.3 (or when this server makes no role, see "Older than the cluster"), the WARN line of flow O gives that reason and the entry is closed as after any no; the unclear place stays in its note. Otherwise a VM without the cluster's care gets the WARN "<VM> is on <N> WITHOUT the cluster's care: the cluster does not restart it when its node fails, and an update run does not take it along. It is not put under the cluster's care now: <names> could not be asked, and a second copy there cannot be ruled out. Start phase 5 again when <names> answers: it offers 'Finish what was left' for it." (R.1 is not asked here), and the end table adds ", without the cluster's care". When its role cannot be read, the WARN says "<VM> was last seen on <N>, and whether the cluster cares for it could not be read (<why>): it may be WITHOUT the cluster's care, and then the cluster does not restart it when its node fails. Start phase 5 again: it reads its role again and offers 'Finish what was left' when it has none.", and the end table adds ", perhaps without the cluster's care".

**R.1 Put <VM> back under the cluster's care** (the head says [CHANGES THE CLUSTER]; after a failed move its title is "Put <VM> back under the cluster's care").

- What: "puts <VM> under the care of the cluster <C> again: the cluster makes a role for it, named '<old role name>' as before." (When the record has no name: "the cluster makes a role for it (the cluster names it).") And: "The wizard does not set again: priority <p>, preferred owners <list>, anti-affinity classes <list>, failover threshold and period <n> in <h> hours, failback <x>. The cluster's administrator sets them in Failover Cluster Manager."
- Why: "its move did not happen, and a VM on a node that the cluster does not care for stops with its node." For a VM that went to the cluster (flow F) it is only: "a VM on a node that the cluster does not care for stops with its node."
- Command: `Add-ClusterVirtualMachineRole -Cluster <c> -VMId <id> -Name <old role name>` (`-Name` only when the record has the name). The step is left out when the VM is not on exactly one usable node, while this server makes no cluster role (its Windows is older than the cluster's and the cluster's care was not proven from here for this cluster: "this server's Windows is older than <node>'s, and the cluster's care was not proven from here: on <node>, run Add-ClusterVirtualMachineRole -VMId '<id>'"), or when it has a cluster role again.
- Asked: "Put <VM> back under the cluster's care?"
- Checked: a cluster role for the id is there; when the VM ran right before, the role is Online and the VM Running. Else: "<VM> is <state> now: Start-ClusterGroup -Cluster '<c>' -Name '<role>' starts it (the wizard does not run it)".

**The end table.** Under the heading THE VMS OF THIS RUN, one table over all marked VMs: the VM, the result, the time ("-" when nothing was moved) and where it is now ("Now on": a node, "this server", or "?" when it cannot be placed). The results are: moved; not moved: <why> (and <n> more); not moved: step <id> failed before anything was changed: <why> (a step that only reads failed before anything was changed for the VM: it counts as a VM that was stopped, and it does not end the list); stopped by you; not moved: live moves declined; not moved: not confirmed; failed at <step>: <why>, followed by "; its role was made again" or "; left on <N> without the cluster's care"; moved; left on <N> without the cluster's care (flow O; "left on <N>, perhaps without the cluster's care" when its role cannot be read); not started: <A> failed first (or "not started: <A> was left without the cluster's care"). A VM that cannot be placed adds where it is and, for a node that was not asked, "; not asked: <names>". The exit code of the flow: 3 when a step failed for any VM after something was changed for it; else 1 when a VM was not moved because something stopped it (a step that failed before anything was changed counts so), or is left on a node without the cluster's care; else 2 when you said no to a VM (a step, the live question or the confirmation); else 0.

#### Flow O: from this server to the cluster

Choose **Move VMs from this server to the cluster**. It needs the proof. A blocked account is only an INFO line here: "Your account <account> <why>. A move that this server starts for a VM of its own does not need the node to act for your account: this flow runs."

**The list.** The VMs on this server (not the test VM: "The test VM <name> is not listed: it moves with 'Prove the path'."), judged against the cluster side: twins, names and the facts of the VM. When the VMs of this server cannot be read: FAIL "The VMs of this server could not be read (<first line>). Nothing was moved." (exit 1). The tables are as in flow I. For each VM the Note column shows where the record says it came from: "came from <node>, <folder>". Lines that may come before the marking:

- with the cloud-layer sign: "A VM that arrives on this cluster is a plain Hyper-V VM for Azure: Azure does not show it.";
- when step O.3 will not be offered (the WARN "Older than the cluster" applies and the proof's care is not proven): "Step O.3 is not offered: each VM arrives without the cluster's care, and the list ends after the first one. Prove the path with its care steps first, or run the command that the step shows on a node."

**The marking** is as in flow I. **The place** is chosen once for all marked VMs: the node (a destination only), the volume (workload volumes, Online, with the free space of the volume and of the pool), and a switch for each switch name that a marked VM's card wants and the node lacks. The wanted name is the switch the record says the card was on there, else the switch it is on now. A switch of Azure Local itself is never asked for: such a card stays unconnected. The questions are those of flow T (the node, the volume, the switch).

**The folder of each VM** is the folder it came from (the record) when that folder fits and lies on a workload volume the node lists now (any one, not only the chosen one). It is taken as it is: a folder that holds files, or that could not be looked at, stops the move, and there is no silent fallback. Else the folder is `<chosen volume path>\<folder name of the VM>`. The first plan line names the volume when it is not the chosen one: "<VM> moves from this server to <N>, into the folder <folder> on <volume>, where it came from, not to <chosen volume>".

**Then** the live question, once. For each VM the title is "Move <VM> to the cluster", with steps O.1 to O.4:

**O.1 Check** (reads) is as I.1, the other way. The notes of I.1 about a VLAN and about processor features are not printed; the note about a node that has not carried the test VM and the line about the ping are. The destination is read again for each VM, so that each one sees what the moves before it used: the node, the volume of the folder really used, the pool, the memory and the health of the cluster's storage.

**O.2 Move** (the head says [MOVES A VM] [PLACES A VM ON THE NODE <N>]).

- What: "moves <VM> with its disks (<n> GB) from this server to the node <N>, into <folder>." Then the running or off line, one line for each card, and: "Hyper-V removes the VM's own files on this server when the move is done."
- Why: "this is the move itself."
- Command: the lines of the plan.
- Asked: "Move <VM> to <N> now?"
- First the entry (way "to the cluster", result "moving", the folder it has here) is written into the record and read back; else the step fails: "the record could not be saved in <file>: nothing is changed". Then the move runs.
- Checked: the VM is on the node, in the state it had, not here, and on no other usable node.

**O.3 Under the cluster's care** (the head says [CHANGES THE CLUSTER]). A no skips the step. It is left out when O.2 was not done, and when "Older than the cluster" applies and the proof's care is not proven: "this server's Windows is older than <node>'s, and the cluster's care was not proven from here: on <node>, run Add-ClusterVirtualMachineRole -VMId '<id>'".

- What: "puts <VM> under the care of the cluster <C>: the cluster makes a role for it, named '<old role name>' as before, restarts it when a node fails and may move it between its nodes." (When the record has no name: "the cluster makes a role for it (the cluster names it), restarts it ...".)
- Why: "a VM on a node that the cluster does not care for stops with its node."
- Command: `Add-ClusterVirtualMachineRole -Cluster <c> -VMId <id> [-Name <old role name>]`
- Asked: "Put <VM> under the cluster's care?"
- Checked as R.1. After it, INFO lines say what the wizard does not set again (when the record holds the role's facts: "The wizard does not set again: priority <p>, ...", as in R.1), and, when it differs: "Its start action is <now>; it was <then> when it left the cluster."

**O.4 Verify** (reads) is as I.5, the other way. The ping sentence reads "Most likely the switch ports of <N> do not carry its VLAN (<vlan>) ... To move it back: choose 'Move VMs from the cluster to this server' and mark it." The folder it left is the one on this server. The start-action WARN is not given, and the dynamic MAC WARN says "from the range of <N>" in place of "from this server's range". For a card that the record says was on a switch of Azure Local itself and is not connected now:

```
WARN  card '<c>' is not connected: Azure verification for VMs needs it on the switch '<S>' of <N>. The command (the wizard does not run it): Get-VM -Id '<id>' -ComputerName '<N>' | Get-VMNetworkAdapter | Where-Object { $_.MacAddress -eq '<m>' } | Connect-VMNetworkAdapter -SwitchName '<S>'
```

A VM left on the node without the cluster's care is said so in a WARN line: "<VM> is on <N> WITHOUT the cluster's care (<why>): the cluster does not restart it when its node fails, and an update run does not take it along", and, when its entry stays open, " Start phase 5 again: it offers 'Finish what was left' for it." <why> is "step O.3 was declined", "step O.3 failed: <why>", "step O.3 was not offered: <why>", "step O.3 did not run" or "step O.3 made its role, but the cluster has no role for it now". When it cannot be read whether the cluster cares for it, the WARN is the one that says so ("<VM> was last seen on <N>, and whether the cluster cares for it could not be read (<why>): it may be WITHOUT the cluster's care ...; Start phase 5 again ..."). It is said in the end table too ("moved; left on <N> without the cluster's care", or "left on <N>, perhaps without the cluster's care"), and the list ends. Then the final result is written, and it decides whether the next start offers "Finish what was left":

- "role made": the VM is under the cluster's care. Nothing is left.
- "moved, without the cluster's care: step O.3 was declined": you said no at O.3. The entry is closed, and the next start offers nothing for this VM. Make its role by hand when you want it (the command is in the chapter on undo).
- "moved, without the cluster's care: step O.3 was not offered: <why>" when O.3 was left out because this server's Windows is older than the cluster's and the care was not proven, and "moved, without the cluster's care: step O.3 did not run; <why>" when O.3 was not reached in that case. The role is not made from here at all, so the entry is closed too, and the WARN line gives the command to run on a node.
- "moved" with the note "without the cluster's care: <why>": O.3 failed, did not run, made a role that is not there now, was left out for another reason (the node was not Up, or was draining), or the role could not be read. The entry stays open, so that the next start offers "Finish what was left" for this VM.
- "not moved: <why>": the VM is still here.

The end table, the end of a list and the exit code are as in flow I. The changing steps are O.2 and O.3, and the reading step after a change is O.4.

#### Flow F: finish what was left

Choose **Finish what was left: put <VM> back under the cluster's care**. It is one run, title "Finish what was left: <VM>", with the step R.1 of flow I for the VM of the open entry, on the node where it is now. Its result goes into the record ("role made again" for a VM that came to this server, "role made" for one that went to the cluster). After a no, a step left out or a failure the entry keeps its result and gets the note "R.1 was not done: <why>". The exit code of the flow is the exit code of the phase: 0 done, 1 the step was left out, 2 a no, 3 a failure.

#### A move by copy: keep the old disk files at the source

Where Windows moves no VM directly between the two servers, flows I and O move a VM by copy: it is shut down, its files are copied and each copy is compared (SHA-256), it is registered at the other side and started, and it is taken off its source. Then its old disk files at the source are removed. A run can keep them instead.

**The question.** After the question "Shut running VMs down for their move?" (or in its place, when no marked VM runs), a run that moves by copy asks once:

```
  Keep the old disk files at the source after each move?
  > [y/N]
```

- **Enter or no:** as before. The old disk files are removed after each move, and the copy at the other side is then the only copy of the VM, apart from your backups.
- **yes:** the old disk files of every VM of this run stay where they are. They are a second copy, and they take their room at the source.

The question is asked once for the run, not for each VM, and the answer is not saved: the next run asks again. It is not asked for "Prove the path" (the test VM), and not where the two servers move VMs live. The compare of the copies is the same with either answer: the setting `CopyVerify` alone says how copies are compared, and the wizard does not change it.

**After a move that kept them.** The move step says before you answer: "its old disk files stay there, as this run asked: a second copy, named in the record of the moves". After the move, one WARN line names each file:

```
WARN  Kept on <source>: <path of the disk file>. It is a second copy of a disk of <VM>.
INFO  The record of the moves names them: 'Remove the old files that earlier moves kept' on the page of phase 5 removes them once the VM is seen working.
```

The entry of the move in the record names each kept file with its full path (key `kept`), and the migration report of phase 6 shows "old files kept at the source" for that move. The files are noted as soon as the VM is off its source, also when it then does not start at the other side.

**A move back.** A VM is never moved into a folder that holds its kept files: the check (step I.1 or O.1) stops, before the VM is shut down, with "the folder <folder> holds the old disk files that the move of <VM> on <time> kept there (<names>): they are its second copy, and a move never writes into them. Remove them first with 'Remove the old files that earlier moves kept' on the page of phase 5, then choose the move again". Nothing is moved, and the VM keeps running.

#### Flow K: remove the old files that earlier moves kept

Choose **Remove the old files that earlier moves kept**. The choice is on the page only while the record names kept files. The flow lists each such move with its files and their size:

```
==== OLD FILES THAT EARLIER MOVES KEPT ====
INFO  <VM>, moved on <time> from <source> to <destination>: <n> old file(s) kept on <source>, <size> there now.
INFO    <path of the disk file> (<size>)
```

The files of a VM are offered only when the wizard can vouch for the removal. They are not offered, and a WARN line says why ("The old files of <VM> are not offered: <why>. Nothing of them is removed."), when:

- the VM is not at the other side alone now: it was moved again, it is found nowhere, or it is on both sides ("these files may be its only other copy");
- where the VM is could not be read, because a server could not be asked;
- the files are on a node that phase 5 cannot use now, or they could not be looked at;
- the files are on the cluster, and phase 5 does not use every node of the cluster now ("the VMs on <nodes> could not be asked whether one of them uses these files"): the wizard never talks to a node it does not use, so it cannot know that no VM there uses a file. Make the node usable again (the page of phase 5 names the reason), or remove the files by hand;
- a VM of the source side uses one of the files now ("it is not an old file any more"), or the disks of those VMs could not be read.

For each VM that is offered, a step **K.n Remove the old files: <VM>** (K.1 for the first VM, K.2 for the second, and so on: one row per VM in the results table) shows the files, the risk ("It cannot be taken back: the files are deleted, not put into a recycle bin." and "Afterwards the copy on <the other side> is the only copy of <VM>, apart from your backups.") and the commands, and asks "Delete the old disk files of <VM> on <source>?" with the typed word `yes`. Any other answer leaves the files. After a yes the wizard looks again (the VM is still at the other side alone, no VM uses a file), deletes only the files that the record names, and reads back that they are gone. Then the entry says so with the time (key `keptGone`), and the choice leaves the page when no kept file is left. Nothing else in the folders is touched.

A removal that fails (a file that is in use, a share that does not answer) fails the step: the entry stays as it was, the line names the file that is still there, and the step can be tried again in place with `r`. A second try looks at every file again: a file that the first try removed is passed over, and the rest is removed. An entry whose files are all gone already (you removed them by hand) gets its note without a question.

The exit code of flow K: 3 when a removal failed; else 1 when the files of a VM were not offered; else 2 when you said no to a VM; else 0.
