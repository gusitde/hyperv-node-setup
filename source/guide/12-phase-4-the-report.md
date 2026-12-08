## Phase 4: the report

Choose **4) Phase 4 - Create the report**. Phase 4 makes the sizing report from the scan that phase 3 saved. It reads one file (`HyperV-Node.scan.json`) and writes one page (`HyperV-Node.report.html`). It touches no server, so it can be chosen again at any time, for example after you change what you want to tick in the report. If there is no saved scan, it stops with "there is no saved scan yet: choose phase 3 first" (exit code 1).

It needs `REPORT-TEMPLATE.html` next to the script. On a server with a desktop, the wizard hands the page to the desktop (explorer.exe), which opens it in the browser: the browser then runs with the rights of the desktop user, not with those of the administrator window. The page needs no internet. A sample of a report, made with a made-up cluster, is in the folder: [REPORT-SAMPLE.html](REPORT-SAMPLE.html).

When the scan is a day old or more, the wizard says so, because a phase 3 that failed leaves the scan of an earlier day in place:

```
WARN  This scan is 2 day(s) old: the report shows both sides as they were then. Choose phase 3 first for the figures of today.
```

The top of the page says "Scanned <time> by Setup-HyperVNode <version>". That is the version that made the scan, which can be an older one than the version that made the page.

**Look before you send it on.** The page and the VM list (`HyperV-Node.vms.csv`) hold the names of VMs, nodes and switches, and the account that scanned. Read them before you send them to anybody. In the VM list, a text that starts like a formula (with `=`, `+`, `-` or `@`) has an apostrophe in front, so that Excel shows it as text and does not run it.

### The steps

The steps only read, so they are not asked one by one.

| Step | What it does |
|------|--------------|
| 4.1 Sizing | Marks every VM of the cluster against this node and adds up memory, disk and processors. It says how many VMs fit comfortably and what runs out first. |
| 4.2 Move time | Adds up the data a move carries and divides it by the rate of the path. |
| 4.3 Checks | Lists what stops a VM, what needs a step first, and what is fine. |
| 4.4 Report page | Writes `HyperV-Node.report.html`. |

The console shows the result of 4.1 and 4.2 in a few lines. For example:

```
  INFO  This host: 64 logical processors, 512 GB memory, V: 6.37 TB (6.37 TB free)
  OK    Memory: the VMs in the fit need 192 GB; with this host's own VMs that is 39.7 % of its 504 GB (comfortable up to 80 %)
  OK    Disk: the VMs in the fit hold 2.73 TB on disk; the data volume would be 42.9 % full (comfortable up to 80 %)
  OK    Processors: 32 virtual processors on 64 logical processors = 0.50 to 1 (comfortable up to 4 to 1)
  OK    Fit: all 4 VM(s) fit comfortably on this host
  INFO  Move: 2.91 TB to transfer for the VMs in the fit; about 0.9 hours of transfer (894 MB/s, assumed from the 25.0 Gbps link)
```

### What "fits comfortably" means

The wizard does not say that VMs fit when they only just fit. It uses three limits. They are the numbers in the code, and you can change each of them in the report page.

| Resource | Comfortable means | How it is counted |
|----------|-------------------|-------------------|
| Memory | Up to 80 % of what this node can give | Memory the node can give = its physical memory minus 8 GB, which is kept for Windows, Hyper-V and agents. The VMs already on this node count, with the VMs that would move in. |
| Disk | Up to 80 % of the data volume | The space already used on the data volume plus the space the incoming VMs hold on disk today. |
| Processors | Up to 4 virtual processors for each logical processor | The virtual processors of the VMs already on this node plus those of the incoming VMs. This counts what is assigned, not what is used. |

How a VM is counted:

- **Memory of a VM** is its start-up memory (with dynamic memory: what it holds now, when that is more), plus Hyper-V's own share for it: 32 MB for the first GB and 8 MB for each further GB.
- **The levels:** PASS up to the comfortable share. WARN above it. For memory and disk, FAIL above 100 %. The disk is also WARN when the virtual disks can grow past the volume: a full volume pauses every VM on it.
- **How many fit:** the wizard orders the VMs, smallest first (each is sized by the largest share it takes of the comfortable memory, processors or disk). It adds them one by one while all three limits hold. A VM that does not fit is left out and the next one is tried. The console says which resource runs out first.
- **Left out of the fit:** VMs that cannot move as they are, that is a configuration version this host cannot run, a pass-through disk, an assigned device or GPU partition, a shared virtual disk (guest cluster), and a VM larger than this host. Also the platform VMs of Azure Local (the Arc resource bridge, AKS nodes), which are found by their names. If one of them is a workload of yours, tick it in the Workloads tab.
- **If this node could not be read** (memory, processors or data volume), the fit is not judged, and the report says so. An unread node never reads as "everything fits".
- **Sizes** are in GB as Windows and Hyper-V show them (1 GB = 1,024 MB). The STORAGE list of phase 1 shows disk sizes in decimal units, as the disk makers do, so its figures are a little higher.

### How the move time is worked out

- **Data** that a move carries, for each VM: its virtual disks as they are on disk now (with every parent of a checkpoint), plus the memory of a running VM, plus the saved state of a saved VM.
- **The rate:**
  - After a transfer test: the slower of the rate from the node and the rate at which this node's data volume takes data, less 20 % that a real move loses.
  - Without a transfer test: 30 % of the link speed, taken as an assumption (1 Gbps counts as 119.209 MB per second). The report and the console say "assumed".
- **The time** is the data divided by the rate, one stream after another. The page also shows how many move windows that is, for a window of 8 hours that you can change.

### The report page

The page has six tabs:

| Tab | What it shows |
|-----|---------------|
| Overview | The verdict: do the chosen VMs fit comfortably. Memory, disk and processors as bars, with the comfortable level marked. |
| CPU, memory, disk | The two sides side by side, this node, every cluster node, and the largest VMs. |
| Workloads | Every VM of the cluster. Tick VMs on and off: every figure of the report follows. The buttons "All that can move", "The most that fit" and "None" tick many at once. The boxes "Memory and disk up to", "Virtual per logical processor" and "Memory kept for the host" change the three limits. |
| Move time | The data to transfer, the rate (measured or assumed; you can type another one), the time, and how many move windows that is. |
| Network path | The path of a move, with the measured rates, and node by node: ports, delegation, sign-in, link speed. |
| Checks | The findings. FAIL stops something, for example a configuration version this host cannot run. WARN needs a step or a decision first, for example a virtual TPM, checkpoints, an ISO attached, or a switch name this host lacks. INFO is worth knowing. PASS was checked and is fine. |

Read the Checks tab before you plan a move. Each finding says what to do. The page also prints. Nothing in the page moves a VM.
