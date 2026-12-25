## Step 5: move VMs

Choose **5) Step 5 - Move VMs**. Step 5 moves VMs between the Azure Local cluster and this server, in both directions, while they run, with their disks. Each VM is checked, explained and asked on its own. It is the only step that moves a VM, and the only one that can touch the cluster's care of a VM. Read this chapter to its end before you choose it. The Enter key on the first page never offers step 5: you type its number.

Step 5 has no dry run. Its page shows what it found, and every flow asks before each task.

### What step 5 does

- **It moves a VM with Hyper-V's own command** (`Move-VM`), with its disks ("shared nothing"). A VM that runs is moved while it runs. A VM that is off is moved as it is.
- **It proves the path first, when you choose so.** "Prove the path" makes a small test VM in the cluster and moves it to this server, with the same tasks as any VM of the cluster. Before that it says which rights this needs, in the domain, on the cluster and on this server, and reads your account against each of them. The proof is a rehearsal, not a condition: the flows that move VMs run without it, after one question.
- **The VMs are marked in a list, never typed.** Each VM is checked, then explained (what, why, the command) and asked on its own.
- **It may take a VM out of the cluster's care.** That is `Remove-ClusterGroup`, shown with its exact command, with a yes or no for each VM. After the move back, putting the VM under the cluster's care again (`Add-ClusterVirtualMachineRole`) is asked the same way.

### What step 5 never does

- It changes nothing else on the cluster than what a move itself does (a VM and its files arrive on a node, or leave it) and the cluster role of that VM, after your yes for that VM. It never changes a setting of a node, a volume, a switch or the cluster.
- It never moves or stops a VM of Azure Local itself (the Arc resource bridge, AKS, the load balancer). Such a VM is shown and never marked.
- It never deletes a file of a VM without your yes for it. Only a move by copy leaves old disk files that step 5 can delete: it asks for a typed yes, and deletes them only after the copy was compared and is registered at the other side. Enter keeps them, and choice 4 of the page of step 5 removes them later, again after a typed yes. A folder that a move leaves behind is named, and you remove it.
- It never changes anything in a session that cannot ask.
- It never uses a remote session. The cluster commands run on this server with `-Cluster <the cluster's name>`, and the moves are started here.
- It never talks to a node that is not usable (see "The page of step 5").
- It promises no recovery. No text of the wizard says that a VM can be turned back into what it was.

### What Microsoft supports, and the question it leads to

Microsoft does not support what this step does with a running VM. These are Microsoft's own sentences, read on 8 December 2026.

System Center Virtual Machine Manager, "Manage Azure Local" (learn.microsoft.com/en-us/system-center/vmm/manage-azure-stack-hci):

- "Live migration between any version of Windows Server and Azure Local instances isn't supported."
- "Live migration between Windows Server and Azure Local isn't supported. Network migration from Azure Local to Windows Server isn't supported."
- The supported way: "Moving VMs between Windows Server and Azure Local instances works via Network Migration and migrating an offline (shut down) VM."

"Migrate to Azure Local on new hardware" (a page that Microsoft retired in July 2025): "Hyper-V Live Migration and Hyper-V Replica from Windows Server to Azure Local is not supported." Its route is offline: shut the VM down, copy it, `Import-VM`, `Add-ClusterVirtualMachineRole`. For the direction from Azure Local to Windows Server Microsoft names no supported route.

In short, as the wizard says it on the page of step 5, always:

```
WARN  Microsoft does not support live migration between Windows Server and Azure Local, in either direction. Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all. This wizard moves a running VM with Hyper-V's own commands only after your yes.
```

The move of a VM that is shut down is the supported way that Microsoft names, and it names it only onto Azure Local. Away from Azure Local it names none. If you want to stay as near to what Microsoft names as you can, shut the VM down first: step 5 moves a VM that is off as it is, and it does not ask the next question for it.

**The question.** Each run of a flow asks one yes before the first task that moves a running VM. It is asked after you marked the VMs, and only when a marked VM runs:

```
Move running VMs although Microsoft does not support it?
```

The reason under it repeats the first two sentences of the WARN line, and adds: "A no leaves every running VM of this run where it is; a VM that is off is moved as it is." The question is asked at most once in a run. A yes is kept in the run with its time, and written into the record for every running VM that moves in that run. After a no, a VM whose row showed it running is not moved: its result is "not moved: live moves declined", and nothing more is asked for it. A VM that was off when you marked it and runs when it is checked is stopped by a blocker: this run has no yes to move running VMs.

### VMs that were made in Azure

A VM that was made in Azure is an Azure Local VM. Microsoft lists as unsupported for such a VM: "Live migrate a VM from one cluster to another" and "Storage live migration on a VM". It also says: "Performing these operations can lead to Azure Local VMs becoming unmanageable from the Azure portal." And: "Currently, conversion of an Azure Arc-enabled server or an unmanaged VM to an Azure Local VM isn't supported." So a VM made in Azure that is moved here cannot be made an Azure Local VM again.

This server cannot see which VMs were made in Azure. So the wizard looks at the cluster and asks you:

- **The sign.** Azure Local's cloud layer (MOC) runs on a cluster when the service `wssdagent` is on a usable node. A node whose services could not be read counts as having it. With this sign, any VM may have been made in Azure.
- **The page says so**, with this WARN line:

```
WARN  Azure Local's cloud layer (MOC) runs on this cluster (the service wssdagent is on <nodes>). Microsoft does not support moving an Azure Local VM (one made in Azure) out of its cluster or moving its storage: such a VM can become unmanageable from Azure, and there is no supported way to turn a moved VM back into an Azure Local VM. This server cannot see which VMs were made in Azure. VMs of AKS on this cluster may not be known by their name: check each VM before you mark it.
```

  When the service list could not be read, the first sentence is: "It could not be read whether Azure Local's cloud layer (MOC) runs on this cluster (<node>: <first line>): it is taken as running."
- **One confirmation for each VM** that moves to this server. The question is "<VM> was NOT made in Azure: move it?". Its reason quotes the three Microsoft sentences above and ends: "This server cannot see which VMs were made in Azure. Type yes only when you know that <VM> was not." The question is put with "Type yes (in English; YES, Yes or yes) to do it (anything else: not done)", and only the typed word yes counts. Anything else leaves that VM where it is, with the result "not moved: not confirmed", and the list goes on.
- **A VM that goes to the cluster** is a plain Hyper-V VM for Azure. The wizard says: "A VM that arrives on this cluster is a plain Hyper-V VM for Azure: Azure does not show it."

**VMs of Azure Local itself** are never moved. The wizard knows them by their name (for example names that hold arcbridge, resource-bridge, control-plane, nodepool, load-balancer or akshci, a name that starts with 20 or more hex digits and a hyphen, or a name with `-md-` and two more parts), or by their files: a folder or a disk under `<drive>:\ClusterStorage\Infrastructure_<number>\`. Such a VM is "treated as a VM of Azure Local itself". A customer VM with a name like `srv-md-01-x` is refused too: the wizard errs on the safe side. The real names of these VMs have not been seen on a real cluster yet (see the chapter on the lab run).

### What you need

- Step 2 done for the cluster: the delegation is set both ways, and this server is not a node of the cluster.
- Hyper-V running on this server, and no open folder: step 5 does not start from a folder on a file share or on a drive that is not fixed, nor from one that accounts other than the administrators group, the system and the account that runs the wizard can change (the same rule as steps 1 and 2; see the chapter on copying the folder).
- At least one usable node (see the next section).
- A workload volume on the cluster. Azure Local keeps `Infrastructure_1` for itself: it is listed and never offered.
- For flows T and I: an account that Active Directory can delegate (see "The signed-in account" below).
- The Windows feature `RSAT-Clustering-PowerShell` on this server. If it is missing, step 5 offers to install it as its first task.

### Which cluster: the old one or the new one

The settings name one cluster: the old one, which the steps 2 to 4 read. Once a new cluster is noted (step 15 formed it, or the catch-up, helper C, found it), step 5 asks at every run:

```
  Which cluster do the VMs move to or from?

     1) AZL-NEW, the new cluster
     2) AZL-OLD, the cluster of the settings

    choice #: 
```

The answer counts for this run alone: the settings keep their cluster. So the VMs that wait on this server go straight to the new cluster (number 1, then the flow "from this server to the cluster"). A cluster that you name on the command line (`-ClusterName`) or in a settings file is not asked again. In a session that cannot ask, step 5 works with the cluster of the settings and says how the new one is named.

### The page of step 5

What step 5 shows, in order. Reads and warnings come first, then the one change that may be asked (the cluster commands), then the page.

1. The title, two lines that say what the step does, and the WARN line "Microsoft and live moves" (always).
2. **Gates.** Each is a FAIL line and ends the step with exit code 1:
   - this server is a node of a cluster, or the folder is open, or Hyper-V is missing ("Hyper-V is not running on this host: step 1 first."). For an open folder the FAIL is "Step 5 is not started: accounts other than the administrators group, the system and the account that runs the wizard can change the folder of the wizard (<folder>), and what is saved there steers the next run. ...", or, for a file share or a drive that is not fixed, "Step 5 is not started: the folder of the wizard (<folder>) is on a file share, and the wizard changes a server only when it is started from a folder on the server's own disk. ...";
   - no cluster is named: step 5 first asks for it, as step 2 does, when somebody can answer, and keeps the name it gets; when nobody can answer: "No cluster is named: step 5 needs the cluster that the VMs move to and from. Give ClusterName in the settings file or on the command line, or answer the question at the console.";
   - the link with the cluster has an error: "The link with <cluster>: <the error>";
   - no usable node: "No node of <cluster> can be used by step 5 (the INFO lines above say why). Nothing was moved."
3. **A usable node.** The cluster shows it Up. It confirmed itself as a node of the cluster (step 2). It is not left out. Nothing of the delegation is missing for it, on either account, and the live-migration setting of this host is on. Its facts could be read, and its settings show no FAIL. Its sign-in method for live migration is Kerberos and nothing else: otherwise the line says "it signs in to live migration with <x>, not with Kerberos: a move that is started here cannot sign in there". A node that runs the other edition of Windows than this server (Windows Server on one side, Azure Local on the other, told by the edition number: 406 is Azure Local) needs neither the delegation nor these settings: VMs move between the two by copy, with the rights of your own account on each side, and Hyper-V is not asked which way. One INFO line says so: "This server and the cluster run two editions of Windows (Windows Server and Azure Local): VMs move between them by copy, with the rights of your own account on each side. Step 2 is not needed for that." The nodes that are not usable are listed with the reason in INFO lines: "<node> is not used by step 5: <why>." Step 5 never talks to them.
   A node is a **destination** (flows T and O) only when its TCP ports 6600 and 445 also answered from this server. Else the place question says "<node> is not offered as the destination: it does not answer on TCP <ports> from this server: it cannot take a VM from here" (<ports> is 6600, 445, or 6600 and 445). Such a node can be a source for flow I.
4. **The record.** INFO "The record of the moves: <path>". Four cases:
   - No file yet: INFO "It is made with the first move. Keep it with the script: a new version needs it in its folder."
   - A file that another computer wrote: WARN "<path> was written on <computer>: it is not used. Before the first move or change of a cluster role, step 5 copies it to <path without .json>.<computer>.json and then writes this server's own record in its place; when that copy cannot be made, nothing is changed." The record is taken as empty. The copy is made byte for byte, read back and compared, at the first save (an INFO line says where it is), and a copy is never written over: a name that is taken gets a number. When no name for a copy is free, the WARN says instead "No copy of it can be made (<why>), so no move and no change of a cluster role can start while it is there: move it away first."
   - A readable file: it is used.
   - A file that cannot be read: FAIL "The record of the moves <path> cannot be read (<first line>). It is never taken for an empty record and never written over: put <path>.bak in its place, or move the broken file away, then start step 5 again." Exit code 1.
5. **The cluster commands.** When the commands of the module FailoverClusters are not on this server, an INFO line says so ("The cluster commands (the Windows feature RSAT-Clustering-PowerShell) are not on this server.") and flow C runs (see "Flow C").
6. **The warnings of this run**, each only when it applies, in this order. All are described below: "Older than the cluster", "Azure Local's cloud layer", the signed-in account, "Repair not safe here".
7. **The state**, under the heading STATE, in INFO lines:
   - whether the path is proven: "The path is proven with <node> (<cluster>) on <time>; <care>." The care is "the cluster let the test VM go", or, in a proof of an earlier version, "the cluster's care was not tried with the test VM" or "the cluster's care failed: <why>". When it is not proven: "The path is not proven yet for <cluster>: 'Prove the path' makes a test VM in the cluster and moves it to this server." When the record proves it for another cluster, the line says so before the colon: "(the record proves it for <cluster>, another cluster)". When the proof is one of an earlier version, made with the test VM of this server, and that test VM was made again since (its id differs), a WARN says: "The proof of the path (with <node> on <time>) is of an earlier test VM ...: Run 'Prove the path' again before you rely on the proof." It does not stop anything;
   - a proof of an earlier version that did not end: "The test VM is on <node> since <time>, a proof that did not end: 'Prove the path' brings it back." Two cases of it are a WARN line: a node that could not be asked ("The test VM of a proof that did not end is <where>; not asked: <names>. 'Prove the path' goes on once <names> can be asked.") and a twin ("The test VM is registered <places>: a twin. Two copies of one VM must never run."). When the VMs of this server cannot be read: WARN "The VMs of this server could not be read: <first line>";
   - the VMs on this server that the record says came from the cluster: "On this server from the cluster (the record says so): <names>" (the test VM that a proof of the path made is not among them);
   - the VMs that the record shows on a node without the cluster's care, their entries closed (a plain no at task O.3, or this server makes no role): "On a node WITHOUT the cluster's care (the record says so): <VM> on <node> since its move of <time> (<why>); ...". It is what the record says, not read now. <time> is when the move of that VM began (its entry in the record); the first page shows the time the step ended ("step ended <time>"), a minute or so later;
   - what was left half done, one line for each such VM (see "What is left where");
   - each move by copy that was broken off, one WARN line read now, then its two repairs (see "A copy that was broken off").
8. **The choice** "What would you like to do?".

**Older than the cluster.** When this server's Windows build is lower than a usable node's, or cannot be read (the line then says "build not read"):

```
WARN  This server runs Windows build <b>, older than <node> (build <n>). Microsoft warns that older cluster commands may not manage a newer cluster. A VM's cluster role is therefore only removed or made from here after 'Prove the path' has shown it with the test VM.
```

**Repair not safe here.** When the record holds that a repair of Hyper-V's report changed a running VM on this cluster:

```
WARN  On <time>, repairing Hyper-V's report for a move with <node> changed the running VM. The wizard does not repair cards on this cluster any more: a VM whose card needs another switch, or must be disconnected, is not moved.
```

**The signed-in account.** A move that this server starts for a VM on a node needs the node to act for your account. Active Directory never lets a server act for an account that is in the group Protected Users, or that is marked "Account is sensitive and cannot be delegated". The wizard reads both. Three cases:

```
INFO  Your account <account> <why>: Active Directory never lets a server act for it. 'Prove the path' and 'Move VMs from the cluster to this server' need that and do not run with it; 'Move VMs from this server to the cluster' does.
```

When you choose "Prove the path" or "Move VMs from the cluster to this server" with such an account:

```
FAIL  Your account <account> <why>. A move that this server starts for a VM on a node needs the node to act for your account, and Active Directory never lets it. Sign in with another administrator account, or take this one out of Protected Users or clear 'Account is sensitive and cannot be delegated' (an administrator of the domain does that). Nothing was moved.
```

The exit code is 1. Moving from this server to the cluster still runs: there the move starts for a VM of this server. When the account could not be read at all:

```
WARN  It could not be read whether your account can be delegated (<first line>). If a move fails with 0x8009030E, that is the likely cause.
```

**A move by copy with an account in Protected Users.** Step 5 (from this server to the cluster) and step 16 can copy a VM with such an account. But Windows ends its sign-in at other servers after four hours and gives it no new one. A copy that still runs then breaks off, and the session can neither start the VM again nor clean up. So the wizard says it once, before the first VM:

```
WARN  Your account <account> is a member of the group Protected Users: Windows ends its sign-in at other servers after four hours, and gives it no new one.
```

It asks "Move VMs by copy with this account all the same?". Enter or n moves nothing: sign in with another administrator account that is not in that group, and choose the step again. A y is for small VMs alone, whose copy ends well within the four hours since you signed in.

Then flows T and I run.

**The choice.** When a VM that an earlier run left half done stands on a node without the cluster's care, or Hyper-V reports something for it (see "What is left where"), the choices are only one "Finish what was left: put <VM> back under the cluster's care" for each VM without the cluster's care, and "Back to the first page". Nothing else can be chosen before. A VM that Hyper-V reports something for is not offered: wait until Hyper-V reports nothing, then start step 5 again. A VM that is found nowhere, whose place or role cannot be read, or that is a twin has its WARN line at every start and locks nothing, because nothing in this step could lift such a lock. The same holds for a VM without the cluster's care while this server's Windows is older than the cluster's and the care was not proven from here ("Older than the cluster"): this server makes no cluster role then, so its WARN line ends with "This server's Windows is older than <node>'s, and the cluster's care was not proven from here: on <node>, run Add-ClusterVirtualMachineRole -VMId '<id>', then choose step 5 again." and nothing is locked. Flows I and O do not offer such a VM for marking while its entry stays open. Otherwise:

| Choice | What it does |
|--------|--------------|
| Prove the path: make a test VM in the cluster and move it to this server | Flow T. The rehearsal: once for each cluster, before the first VM that matters. |
| Move VMs from the cluster to this server | Flow I. Asks once when the path is not proven. |
| Move VMs from this server to the cluster | Flow O. Asks once when the path is not proven. |
| Remove the old files that earlier moves kept | Flow K. Shown only while the record of the moves names old disk files that a move by copy kept at its source. |
| Back to the first page | Leaves step 5 with exit code 2. The first page then notes "stopped by you", and "stopped by you; repaired: <n> broken copy" when this page repaired moves by copy that were broken off. |

The chosen flow runs once, and its exit code is the exit code of the step. When no usable answer comes (three tries), the step ends with exit code 2 as well. The first page comes back by itself.

**The order in which you use them:**

1. The cluster commands come by themselves, at the start, when this server has not got them (one question).
2. If a VM was left on a node without the cluster's care, finish it first. Nothing else is offered.
3. Prove the path: the wizard makes a test VM in the cluster and moves it to this server. The proof belongs to the cluster named in the link: when you link another cluster, prove it again. The proof is a rehearsal, not a condition: flows I and O run without it. Without a proof for this cluster, or, in the flow from the cluster to this server, after a proof that found the cluster's care failing, the flow says so in a WARN line ("The path is not proven for <cluster>: no test VM was moved from it to this server. The move of a test VM is a rehearsal, not a condition: VMs can be moved without it.") and asks once: "Move VMs although the path is not proven?". After a yes the flow goes on as always: each VM is checked, shown and asked on its own, the first VM you move is the test of the path, and the task that removes a cluster role says what was not shown. Between Windows Server and Azure Local the run is by copy, as the editions say. Between two servers of one edition, what Hyper-V says about a VM that still has its cluster role does not stop that VM at task I.1 then: the plan shows it as a line ("Hyper-V says <message> while the cluster cares for it; it is not known whether that only means 'clustered': checked again at task I.3 once the role is gone"), and task I.3 asks Hyper-V again. A proof made for another cluster gives nothing to this one. A no ends the flow with exit code 2 and changes nothing. In a session that cannot ask, the flow stops with a FAIL line and exit code 1.
4. Then move VMs from the cluster to this server (flow I) or back (flow O). Each of the two first reads the rights of the account that is signed in, whoever made the proof: a right that the scan does not find is named with its place and with how it is given, and one question follows before anything else is asked. A check ends no move on its own reading: a no ends the flow with nothing changed, a yes goes on.

**The order of questions in a run.** Flow T: the place of the test VM (the node and the volume, each asked only when there is more than one choice), the question of task T.1, then the questions of the tasks of flow I for the test VM (the question about the old disk files is never asked for it). Flow I: the marking, the live question (once), then for each VM the confirmation "not made in Azure" (with the cloud-layer sign), the questions of its tasks, and the question "Put <VM> back under the cluster's care?" when its move did not happen after its role was removed. Flow O: the marking, the place, the live question (once), then the questions of each VM's tasks. Flow F: its one question.
