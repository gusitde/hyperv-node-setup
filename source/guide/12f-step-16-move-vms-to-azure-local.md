
## Step 16: move VMs to Azure Local

Step 16 moves the VMs of an old Azure Local cluster (22H2 or later) straight to a new one. It is a step of chapter 2, and it works alone: no other step has to run before it, and none after it. It reads both clusters itself. The VMs move one after the other, by copy: each is off while it is copied, and only then.

For the day itself there is one page with a list to tick off: `MOVE-VMS.md` in the repository of the wizard, https://github.com/gusitde/hyperv-node-setup. This chapter says what each task does.

**What it needs.** This server is a node of neither cluster: the scan stops on one. It reaches every node of both clusters. Your account is an administrator of this server and of every one of those nodes, and it is not in the group Protected Users: Windows ends the sign-in of such an account at other servers after four hours, in the middle of a copy too. You sit at the console or use Remote Desktop, and no policy ends your session when it is idle or disconnected. The server does not have to be a Hyper-V host.

### A run of step 16 on one page

```
  16.1  installs the commands of Windows that this server lacks      asked
  16.2  you choose the old cluster, the new one, there a node and a volume; both are read
  16.3  writes the page HyperV-Node.cluster-move.html: which VM can move, and what is held against it
  16.4  option A, by copy: you mark the VMs. Each is off while it is copied
          |
          |-- no VM moved on this way before --------------------> every task of each VM is asked
          |
          |-- a first VM moved well --> one yes for the list? --> yes:   no further question
                                                              --> Enter: every task of each VM is asked

  Then each marked VM goes through its own tasks:

  V.1 check --> V.2 out of the care of the old cluster --> V.3 shut down, copy, compare, register, start
            --> V.4 under the care of the new cluster --> V.5 verify
            --> V.6 start it (a VM that was off) --> V.7 the old disk files

  16.5  option B, while they run: answer n at 16.4, then y here. You mark the VMs

  V.1 check --> V.2 out of the care of the old cluster --> V.2b copied while it runs     (for all marked VMs)
  V.3 cut over: shut down, the last changes, register, start --> V.4 --> V.5 --> V.7     (each VM, when you say y)

  When V.3 fails before the VM is registered at its new place:

  the VM is started again where it was --> the copy is removed --> R.1 back under the care of the old cluster
```

Up to the marking neither cluster is changed. With no VM marked, nothing is moved, and the first page shows the step as not complete.

### The tasks of one VM

| Task | What it does | Is it asked? |
|------|--------------|--------------|
| V.1 Check | reads the VM again, its cluster role, the place on the new cluster and the folder there. Everything that stops the move is listed at once; with one reason nothing is changed for this VM | no, it only reads |
| V.2 Out of the care | removes the cluster role of the VM in the old cluster. The VM itself stays and keeps running. Left out for a VM without a role | yes |
| V.3 Move by copy | shuts the VM down by its own shut-down, copies its files through this server, reads the copy back and compares it by SHA-256, looks at the old place again, registers the VM on the new cluster with the same identity, takes it off the old server, and starts it when it ran before | yes |
| V.4 Under the care | makes a cluster role for it on the new cluster. The new role has the defaults: priority and preferred owners are set again by hand where you had changed them | yes |
| V.5 Verify | reads where the VM is on every node of both clusters, its state, its answer, its network and its role | no, it only reads |
| V.6 Start it | starts a VM that was off before its move. Not shown for a VM that ran | yes; Enter leaves it off |
| V.7 The old disk files | deletes the old disk files on the old cluster | only the typed word yes deletes them; Enter keeps them |
| R.1 Back under the care | only after a move that did not happen: gives the VM its cluster role on the old cluster back | yes |

From V.2 to V.4 no cluster cares for the VM: it is not started again when its node fails.

**How long a VM is off.** From its shut-down until it is started at the new place. At 1 Gbps between the servers that is about 35 minutes for each 100 GB, for the copy and for reading it back. The list of the step reckons with the speed that the last moves on the same way had.

**A network card with a dynamic hardware address (MAC)** gets another address at the new place, and with DHCP the VM often gets another IP address. V.1 says so. V.5 prints the command that gives the card its old address: it needs the VM off. The line at the end says nothing of it.

**A VM gets an hour to shut down**, and six hours in a run with one yes: a server can install its updates on the way down. A start that fails is ordered again every minute: five times while you are at the window, and for up to three days in a run with one yes. Before each order the wizard looks whether the VM runs on another server already, for two of one VM must never run.

### Option B: a VM is copied while it runs

In option A a VM is off for as long as its copy takes: 127 GB took 47 minutes in our lab. In option B it runs while it is copied, and is off only for its last changes.

1. Answer `n` at task 16.4 (option A) and `y` at task 16.5 (option B), and mark the VMs.
2. One question covers the first part for all marked VMs. Each leaves the care of its old cluster (V.2) and is then copied while it runs (V.2b): a checkpoint makes its disks stand still, they are copied and compared, and then its changes, round by round, until little is left. This can run over night.
3. When all copies are made, the window says `Press Enter`. Until then the VMs run on, and the wizard looks at the room of their old volumes. After that you are asked for each VM when it is cut over (V.3), and the question names for about how long it is off. It can wait some hours, not days: what the VM writes meanwhile lies on its old volume. With `y` its newest changes are copied, it is shut down, its last changes are copied and put into the disks on both sides, it is registered on the new cluster, taken off the old server, and started. Your yes covers its new cluster role too (V.4).
4. Then come V.5 (verify) and V.7 (the question about the old disk files), as in option A.

| What to know | |
|--------------|---|
| Room on the old volume | 20 GB free, and on top the memory of the VM, a twentieth of its size, and what the other copied VMs have written there since. The wizard looks at that room before each file, once a minute while one is copied, and until you press Enter. When it gets short, the copy that began last is given up before the volume is full, and that VM runs on |
| How long it is off | about a minute for its shut-down and its start, and the time to put all that it wrote since its first checkpoint into its disks, on both sides. The question reckons with 50 MB a second: about 2 minutes for 1 GB, more than an hour for 110 GB. Choose a quiet hour for a busy VM |
| A last look | right before a VM goes off, the wizard looks once more whether the new server has the memory for it, and both volumes the room for its changes: other VMs of the run may be there by now. Without that nothing happens to the VM, and its copy stays: make room, then answer `r` |
| A VM that wrote a lot since the question | it is asked about once more, with the new time. With `n` the VM runs on and its copy stays: try again when it writes less |
| Checkpoints | until it is cut over, the VM stands on checkpoints named `HyperV-Node copy 1`, `2` and so on. Nobody deletes or applies them, no clean-up job does, and no backup makes one of its own: pause both until the last VM is cut over. No node of the old cluster is restarted meanwhile. With a checkpoint of somebody else the cut-over stops before the VM goes off |
| A short fault of the network | the file is copied again by itself, ten times at most |
| A cut-over that fails | before the VM went off: it runs on, its copy stays, and you can try again. After that: the VM is started again where it was, the copy is taken away, and the checkpoints are deleted. You are asked whether it goes back under the care of its old cluster |
| Somebody starts the VM at its old place during its cut-over | the cut-over ends, the copy is taken away, and the VM runs on where it was started |
| A `n` at the cut-over, or Enter after a fault | you are asked once more whether the copy is thrown away. Enter keeps it, and the question comes again |
| The window was closed | the VM runs on, on these checkpoints. Choose the step again: task 16.5 offers to delete them. Then delete the half copy that the scan names, and begin again |
| A VM that is off | it is copied as it is, as in option A |

Why not the replication of Hyper-V: on a node of a cluster it takes only a VM that has a cluster role, and it needs a broker role with a name and an address of its own in both clusters.

### One yes for the whole list

This is for option A.


After a first VM has moved with every question, the step offers one yes for all marked VMs. That first VM must have had 1 GB or more, must have run, must have moved from the same cluster to the same cluster, and must have come back with its network and its cluster role.

A table shows from about when each VM is off, and for how long. Then the wizard asks:

```
Move these 12 VM(s) to AZN-01 of AZL-NEW one after the other, with no further question?
```

- Only the whole word `yes` gives it. After Enter, or any other word, every task is asked for each VM, as before.
- The run stops at the first VM that fails, or that comes back without its network or its cluster role. The VMs after it stay where they are.
- **S in the window ends the run after the VM that is moving.** Never close the window for that: the VM that is being copied then stays off.
- That yes never deletes an old disk file, never starts a VM that was off (unless an earlier run of the step took it down), never turns a VM off that takes no shut-down, and never moves a VM that the directory names a domain controller.
- A VM that is not as the table showed it any more, or whose own check finds something, stays where it is, and the next one follows.
- Where the cloud layer of Azure Local runs, that yes also says that none of the marked VMs was made in Azure. A VM that was made there cannot become an Azure VM again on the new cluster.
- When an old server is silent at the end of a copy, the copy is kept and the server is asked again for up to twelve hours (in a run with every question for about five minutes). The VM is off all that time: bring that server back. As a rule the move then goes on.
- It is not offered to an account in the group Protected Users, nor when the domain controllers of the domain could not be read.

### What the lines at the end say

Under THE VMS OF THIS RUN every VM has one line: where it is now, and how its move ended.

| Words in the line | What it means | What you do |
|-------------------|---------------|-------------|
| moved ... it was away for 38:12 | it is at its new place, and it runs when no other words of this table follow in the line | look at it, and let its owner look |
| its network is not proven | it answered no ping and took no connection before its move, so nothing could be compared | look at its network yourself |
| WITHOUT its network | it had an address or an answer before, and has none now | look at the switch and the VLAN of the new server; its old files are your way back |
| WITHOUT the care of ... | it has no cluster role there: it is not started again when its node fails | make its role in Failover Cluster Manager |
| did not start there | it is at its new place, and off | read the reason in the line. When one runs elsewhere, leave this one off and look at that one. Else start it there, and make its cluster role |
| is registered on ... and it is still on ... | both servers know it | the line says which one is the VM. Never start the other one |
| could NOT be started again | nothing was moved, and it is off at its old place | start it there; when the line says that one runs elsewhere, look at that one first |
| it is still off | an earlier run took it down and was cut off, and nobody started it since | start it, when nobody turned it off on purpose |
| could not be read | nobody could say where it is | look for it before anything else is done with it |
| not started: ... | the run ended before its turn | nothing: it was not touched |

The step ends with exit code 0 when every marked VM moved and nothing is open, 1 when something is open (also after S, when VMs of the list are left), 2 when you stopped it at a question, and 3 when a VM failed.

### When a run is cut off

The window was closed, or this server restarted, while a VM was copied: that VM is off on the old cluster, its files there are whole, and its cluster role is gone. Start the wizard, type 16 and let it scan. Task 16.2 names the VM and the commands that put it right. At the question "Is the move of ... settled as it is?" press Enter until that VM runs again.

### The way back for a VM that moved

Its old disk files are still on the old cluster when you kept them. To bring the VM back, run step 16 in the other direction, onto a volume where its old folder does not lie: a folder that holds files stops the move at V.1. The VM is off once more for the same time. What it wrote at its new place comes with it. Never build a VM from the old files while the new one runs, and never start both.

**Of two VMs that bear the same name only one can move:** the other one is refused, because a VM of that name is on the new cluster already. Give it another name first.

**Is none forgotten?** A VM whose cluster role was stopped, or that is on a node that is down or paused, is not in the list. The scan says so in the lines X-3 and X-9: both have to read OK before the old cluster goes.

What stops a VM from moving, and how you set it right, is in the chapter on step 5, "What stops a move": for a move by copy the reasons are the same.
