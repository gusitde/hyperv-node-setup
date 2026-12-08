## Phase 3: scan both sides

Choose **3) Phase 3 - Scan both sides**. Phase 3 reads this node and every node of the cluster that is up. It changes nothing on either side. What it finds is saved next to the script, and phase 4 makes the report from it. Hyper-V must run on this server (phase 1).

If the settings name no cluster, phase 3 scans this node only. The opening line of the phase says so: "Reads this host only: no cluster is named yet (phase 2 names it)." Step 3.2 and step 3.4 are then not in the list of steps.

### The steps

Phase 3 shows no dry run and no "Go through the steps now?" question. Its steps that only read are not asked one by one: each shows what it does and why. The one step that writes, the transfer test, is asked on its own.

| Step | What it reads or does |
|------|-----------------------|
| 3.1 This host | The processors, the memory, the data volume and the VMs of this node. |
| 3.2 The cluster | Every node that is up: its hardware, its VMs with their processors, memory, disks, switch, VLAN and state, and the health of the cluster's storage (virtual disks that are not healthy, and repairs or rebalancing that still run). It also reads the cluster volumes and how long a network round trip to the node takes. A node that is not up (Down, Paused or Joining) is not scanned: a WARN says so. |
| 3.3 The path | The link speed of both sides and this host's live-migration settings. The speed is that of the fastest connected physical port of this node and of each scanned node. The slowest of them counts. The step ends with a line such as "checked: the slowest link between the two sides: 25.0 Gbps". |
| 3.4 Transfer test | Optional. It writes test files and is asked on its own (below). |
| 3.5 Save | Prints the VMs of this node and of the cluster, and saves the scan and the VM list. |

**A node that is up but closed.** Before a node is read, the wizard tries TCP 5985 (Windows Remote Management) on it. When a node is up for the cluster but does not answer there, the wizard says so once and leaves the node out, without trying the reads that would each wait for their time-out:

```
FAIL  AZL-N2 could not be scanned (it does not answer on Windows Remote Management (TCP 5985)): its VMs are missing from the scan.
```

The other nodes are scanned and the scan is saved from what was read. The exit code is 1. Open TCP 5985 from this host to that node (or bring the node back), then choose phase 3 again.

**The cluster is confirmed first.** Phase 3 reads the cluster through the same link as phase 2 (see the chapter on phase 2). The cluster is asked itself, over a connection that demands Kerberos, and it must be the cluster that was named. Every node that is up must say itself that it belongs to it. When that fails, the line "FAIL  The cluster: ..." gives the reason, step 3.2 fails, no VM of any node is read, the scan is not saved, and the exit code is 3. A node that the cluster does not show as Up and that says it has no failover cluster is only left out: its VMs are not scanned, and the others are.

**How long it takes.** While a node is read, a line comes every 25 VMs: "AZL-N1: 25 of 120 VMs read ...". A scan of some hundred VMs takes minutes, because each VM is read by several calls one after the other. The wizard is not stuck while the lines come.

### The transfer test

Step 3.4 is marked [WRITES TEST FILES]. It is asked like any step that changes something:

```
  STEP 4/5  3.4  Transfer test  [WRITES TEST FILES]
  [██████████████████░░░░░░░░░░░░]  3/5 steps
      What: writes a 1 GB test file to V: on this host and one to the temp folder of AZL-N1 (ADMIN$\Temp),
            reads it back from the node and deletes both. Nothing else on the node is touched.
      Why:  the move time in the report then rests on a measured rate, not on an assumption.
      Command: HVNode-speedtest-<8 characters>.tmp written and read with [System.IO.FileStream], then Remove-Item

  Measure the transfer rate?
  > [y/N]: 
```

The test uses the first scanned node that answers on TCP 445. Answer y and this is exactly what the test does:

| Where | What is written | What happens to it |
|-------|-----------------|--------------------|
| On this server, in the root folder of the data volume (for example `V:\`) | One file `HVNode-speedtest-<8 characters>.tmp`, 1 GB of random data | It is written once, to measure how fast the volume takes data. It is deleted at the end. |
| On the node, through its administrative share: `\\<node>\ADMIN$\Temp` (the folder Temp inside the Windows folder of the node) | One file of the same kind and size | It is written from this server (the rate to the node), read back to this server (the rate from the node) and deleted at the end. |

- Before it writes, the wizard deletes test files with this name pattern (`HVNode-speedtest-*.tmp`) that an earlier run left in those two folders. After the test it deletes its own files. If a file cannot be deleted, a WARN names it: delete it by hand.
- Each pass of the test stops after 30 seconds at the latest.
- A network figure above what the link can carry is cut to that.

What the step says, by case:

| Case | Console | Row in the results table |
|------|---------|--------------------------|
| You answer n | "3.4 Transfer test: not done, by your answer. Nothing was changed by this step." The phase goes on to 3.5. | SKIP |
| No scanned node answers on TCP 445 from this host | "3.4 Transfer test: not done, no scanned node answers on TCP 445 from this host. Nothing was changed by this step." No question is asked. | SKIP |
| The session cannot ask | "3.4 Transfer test: not done, this session cannot ask, and the test writes files only after a yes. Nothing was changed by this step." No question is asked. | SKIP |
| The test does not write to this place | "3.4 Transfer test: not done, the data volume V: has less than 2048 MB free. Nothing was changed by this step." No question is asked. The other reasons of this kind: the data volume is the Windows drive, the data volume was not found, the system drive of the node has less than 10 GB free. | SKIP |
| The test worked | "checked: measured with AZL-N1: 880 MB/s from the node, 905 MB/s to it; this host's data volume takes 311 MB/s" | OK |
| The test does not work | "FAIL  Step 3.4 Transfer test failed: <why>. The phase goes on without it." The scan is still saved. | FAIL |

The test does not work, and says why, when the node cannot be written to or read from (its administrative share ADMIN$ must be open to your account, on TCP 445). After the results table the wizard then says: "WARN  The transfer rate was not measured: the move time in the report rests on the link speed, not on a measured rate." The phase goes on to step 3.5 and its exit code is not changed by the failed test.

### What is saved

Step 3.5 writes two files next to the script:

- `HyperV-Node.scan.json`: everything the scan found, who scanned and when. Phase 4 reads it.
- `HyperV-Node.vms.csv`: the VM list, for Excel. It uses the list separator of the language of this server, so that Excel opens it in columns.

### The end of phase 3

When both sides were read, phase 3 says "OK  Phase 3 is complete. Nothing was changed on this host or on the cluster." (exit code 0). When a part of the cluster could not be read, it says only this, and not the line above:

```
WARN  Phase 3 is not complete: a part of the cluster could not be read (see the FAIL lines above). What was read is saved. Nothing was changed on this host or on the cluster.
```

If a file of the transfer test could not be deleted, both closing lines say so in place of "Nothing was changed on this host or on the cluster.": "A file of the transfer test is still there: <path>. Delete it by hand. Nothing else was changed."

The exit code is:

| Code | Meaning |
|------|---------|
| 0 | Both sides were read. A node that is not up is only a WARN: its VMs are missing from the scan. A transfer test that was declined, left out or failed does not change this code. |
| 1 | Hyper-V does not run here. Or a node that is up could not be scanned while others could: the scan is saved from what was read, and the wizard says that it is not complete (see the FAIL lines). |
| 3 | A step failed, for example this host could not be read, or the cluster could not be read at all, or no node could be scanned. The scan is not saved then. |

A phase 3 that ended with code 1 or 3 can be chosen again when the cause is fixed.
