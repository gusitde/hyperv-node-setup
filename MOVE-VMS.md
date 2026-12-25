# Move the VMs to the new cluster: step 16 alone, on one page

For the administrator who moves the VMs of an old Azure Local cluster (22H2 or later) to a new one, with version 2.8.1 of
the wizard. No other step has to run before step 16, and none after it. It reads both clusters itself, shows every VM,
and moves the ones that you mark, one after the other. A VM is off while it is copied, and only then.

The reasons, and everything that can come up, are in [UPDATE.md](UPDATE.md), "From the old cluster to a new one that is there already". What
each task does is in the chapter "Step 16" of the guide, and as charts in [docs/FLOW-CHARTS.md](docs/FLOW-CHARTS.md).

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart LR
    A["Tick off the list<br>below"]:::mine --> B["<b>One small VM,</b><br>with every question"]:::move
    B --> C{"Does it work<br>there?"}
    C -->|"yes"| D["<b>One VM of each<br>other VLAN,</b> the same way"]:::move
    D --> E["<b>A list that fits into<br>the night,</b> with one yes"]:::move
    E --> F{"Are VMs<br>left?"}
    F -->|"yes: the<br>next night"| E
    F -->|"no"| G["Keep the old files,<br>set up the backup"]:::mine
    C -->|"no"| H["Stop. Its old files<br>are your way back"]:::danger
    classDef move fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef danger fill:#fee2e2,stroke:#dc2626,color:#7f1d1d
    classDef mine fill:#f1f5f9,stroke:#475569,color:#0f172a
```

## Before the first move

- [ ] You are signed in with an account that is an administrator of this server and of every node of both clusters. It is
      not in the group Protected Users.
- [ ] You sit at the console or use Remote Desktop. No policy signs you out when you are idle or disconnected, the usual
      case at night, and no automatic restart for updates comes to this server or to a node in these days.
- [ ] There is a backup of every VM that you can restore. The backup jobs of these VMs are paused while they move.
- [ ] VMs with updates waiting were restarted. ISOs are taken out, checkpoints are deleted, Hyper-V Replica is off. A VM that
      still has one of these stays where it is, and so does a VM with a virtual TPM.
- [ ] Everybody who could start a VM on the old cluster knows: not while it is copied, and never after it was moved.
- [ ] The wizard is there in version 2.8.1, and it is open in one window only. New on this server: see "On a server" in the
      [README](README.md#on-a-server). There already in an older version: letter U, see [UPDATE.md](UPDATE.md).

## How much fits into a night

At 1 Gbps between the servers, 100 GB are about 35 minutes. Each VM is off for its own size only.

| Time you have | Mark at most |
|---|---|
| 1 hour | 150 GB |
| 8 hours | 1.2 TB |
| 12 hours | 1.8 TB |
| 60 hours, a weekend | 9 TB |

20 TB are about five days and nights without a break. After the first moves the list reckons with the speed that your own
network showed.

## The first VM: small, and with every question

1. Start `Setup-HyperVNode.ps1` in Windows PowerShell as administrator, and type **16**.
2. Choose the old cluster, then the new one, there a node and a volume. Neither cluster is changed up to here. Read the list: each
   VM says whether it can move, and what is held against it.
3. Mark **one small VM of 1 GB or more** that runs and that nobody misses for ten minutes.
4. Answer:

| The wizard asks | You answer |
|---|---|
| "Install the cluster commands ...?", only when Windows lacks them here | `y` |
| "Mark the VMs that move to the other cluster, and move them?" | `y`, then mark the VM |
| "Move these ... with no further question?", only once a first VM has moved well | **Enter** as long as you want every question |
| "Which switch of ... for the cards on ...?", only when the names differ | the switch for the network of the VMs |
| "Shut running VMs down for their move?" | `y` |
| "... was NOT made in Azure: move it?" | `yes`, when you know that it was not |
| each task of the VM | `y` |
| "Delete the old disk files of ...?" | **Enter.** They are your way back |

5. **Look at the VM yourself:** does it run, has it its address, does its program answer?
6. Do the same with one VM of each VLAN.

## The others: one yes for the list

1. Type **16** again, choose the same two clusters, and mark as many as may be off in the time you have.
2. A table shows from about when each VM is off, and for how long. "Move these ... VM(s) ... one after the other, with no
   further question?": type `yes`, the whole word.
3. Leave the window open, and do not click into it. When its title begins with "Select", press Esc.
4. Look at it every morning and every evening. **To stop after the VM that is moving, press S.** Never close the window for
   that.
5. **"... is off and could not be started again yet" or "... is still off after ... tries": act at once.** The run has not
   ended: that VM is off, and nothing else moves until it runs, for up to three days. The line says why. Bring back what is
   missing (a server that does not answer, for example), or close the window and start that VM by hand, on one side only.

Move these in a run of their own, with every question: domain controllers (last, one at a time, while another one runs), and
each of two VMs that bear the same name. A VM that was off moves with the list and stays off, unless an earlier run of this
step took it down.

## When it stops

- **At the end, under THE VMS OF THIS RUN, every VM has a line. Look first for "failed", "did not start there", "could NOT be
  started again", "is still off" and "could not be read": such a VM can be off.** Every VM after the one that failed is where it was, untouched.
- **The window was closed, or this server restarted, while a VM was copied:** that VM is off on the old cluster and its files
  are whole. Its role in the old cluster is gone too. Start the wizard, type 16 and let it scan: it names the VM, and the
  commands that put it right. At "Is the move of ... settled as it is?" press **Enter** until that VM runs again.
- **Never start a VM on both sides**, and close the window of the wizard before you bring a VM back in another way.

## Afterwards

- The old disk files of every VM stay on the old cluster. Keep them until the VMs have worked for some days. **Delete them
  later only through a node that the old cluster shows as up, never by the name of a server alone:** once a server has gone
  over to the new cluster, the same path there can be the disk that a VM runs on.
- Set up the backup of the VMs at their new place.
- A moved VM is a plain Hyper-V VM: look for it in Failover Cluster Manager or Windows Admin Center, not in the Azure portal.
- Take no server out of the old cluster while a run of step 16 is open.
