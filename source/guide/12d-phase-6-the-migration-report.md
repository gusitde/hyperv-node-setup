## Step 6: the migration report

Choose **6) Step 6 - Migration report**. Step 6 is the last step: it writes one page that says what step 5 moved. It reads the record of the moves (`HyperV-Node.moves.json`) and the VMs of this server, and writes `HyperV-Node.migration.html` next to the script. It changes nothing and asks no other server, so it can be chosen again at any time. Enter never offers it: you type 6.

On a server with a desktop, the wizard hands the page to the desktop (explorer.exe), which opens it in the browser, as it does with the page of step 4. The page is one file with no script in it and needs no internet. Every name on it is written as text.

**Look before you send it on.** The page holds the names of VMs, servers and switches, MAC addresses, folders, and the account that made it. Read it before you send it to anybody outside.

### The tasks

The tasks only read, so they are not asked one by one.

| Task | What it does |
|------|--------------|
| 6.1 The record | Reads the record of the moves: one entry for each move. It prints one line for each entry. |
| 6.2 This server now | Reads each VM of the record on this server: whether it is here, its state, its heartbeat and the size of its disk files. |
| 6.3 Report page | Writes `HyperV-Node.migration.html`. |

```
  INFO  The record holds 3 entry(ies), from 2026-12-08 10:30 to 2026-12-08 11:45.
  INFO  2026-12-08 10:30  APP-VM-01: to this server, AZL-N1 to HV-NODE-01: moved
  OK    checked: 2 move(s) of 2 workload VM(s) are on record, and 0 entry(ies) that do not say moved
  OK    checked: 2 of 3 VM(s) of the record are on this server now
  OK    The migration report is in C:\Program Files\HyperV-Node-Setup\HyperV-Node.migration.html (open it in a browser; it needs no internet)
  OK    Step 6 is complete. Nothing was moved. Nothing was changed.
```

### What the page holds

- **The tiles at the top:** the moves of workloads in each direction, the time the VMs were away in all and the longest, how many VMs of the record are on this server now, the entries that do not say moved, and the proof of the path.
- **Workloads moved:** one row for each move. The VM with its id, from where to where and into which folder, when, how (by copy or live), how long it was away, where it is now, its cards with switch, MAC address and VLAN, and what to look at.
- **Not moved, or left half done:** the entries of the record that do not say moved, each with what the record says.
- **The moves of the test VM:** the proof of the path. The test VM that the proof made in the cluster and moved to this server is listed here, not among the workloads.

Only the last move of a VM says where it is now; an earlier row says "moved again later: see its last row". What to look at comes from the record and from this server: a network that was not checked or did not answer after the move, a VM that does not start by itself when this server restarts, a cluster role the VM had and no longer has on this server.

### What the page does not know

- It asks no other server. For a VM that went to the cluster it says what the record says ("that server was not asked").
- A VM that you marked and then did not confirm is not in the record, so it is not on the page.
- The record does not say how the copies of a move were compared. The page says what the setting `CopyVerify` says now.
- For a move by copy that left old disk files at the source, kept by the run or still there after a yes, the column TO LOOK AT says "old files kept at the source (<source>): <paths>", from the record. The page does not look at the source: whether the files are still there is read by "Remove the old files that earlier moves kept" in step 5. Once that choice removed them, the row says "old files kept at the source (<source>) were removed on <time>".

### When there is nothing to report

| What you see | What it means |
|--------------|---------------|
| `INFO  No move is on record yet (...): step 5 moves VMs first. No page was written.` | Step 5 has moved nothing yet, or the record is not next to the script. Exit code 1. |
| `FAIL  Step 6: the record of the moves ... cannot be read (...). No page was written.` | The record is broken. Put `HyperV-Node.moves.json.bak` in its place, as for step 5. Exit code 1. |
| `FAIL  Step 6: the record of the moves ... was written on <computer>: it is not this server's record. No page was written.` | The folder came from another server. Exit code 1. |
| `WARN  Step 6 wrote the page, but this server could not be read: the page says so for each VM.` | Hyper-V did not answer on this server. The page is there; each row says that this server could not be read. Exit code 1. |
