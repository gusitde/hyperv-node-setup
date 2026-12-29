# Move the VMs to the new cluster: step 16 alone, on one page

For the administrator who moves the VMs of an old Azure Local cluster (22H2 or later) to a new one, with version 2.9.0 of
the wizard. No other step has to run before step 16, and none after it. It reads both clusters itself, shows the VMs
that it finds, and moves the ones that you mark, one after the other. In option A a VM is off while it is copied. In option B it is
copied while it runs, and is off for about a minute: see "Option B" below.

The reasons, and everything that can come up, are in [UPDATE.md](UPDATE.md), "From the old cluster to a new one that is there already". What
each task does is in [the guide's chapter on step 16](source/guide/12f-step-16-move-vms-to-azure-local.md), and as charts in [docs/FLOW-CHARTS.md](docs/FLOW-CHARTS.md).

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart LR
    B["<b>One small VM,</b><br>with every question"]:::move --> C{"Does it work<br>there?"}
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
- [ ] This server is a node of neither cluster. The scan of step 16 stops on one.
- [ ] You sit at the console or use Remote Desktop. No policy signs you out when you are idle or disconnected, the usual
      case at night, and no automatic restart for updates comes to this server or to a node in these days.
- [ ] The names of all VMs of the old cluster are written down, one name in each line, in a text file
      `HyperV-Node.vms-before.txt` in the folder of the wizard. At the end you see from it that none is missing.
- [ ] There is a backup of every VM that you can restore. The backup jobs of these VMs are paused while they move.
- [ ] VMs with updates waiting were restarted. ISOs are taken out, checkpoints are deleted, Hyper-V Replica is off. A VM that
      still has one of these stays where it is, and so does a VM with a virtual TPM.
- [ ] You know which VMs have a network card with a dynamic hardware address (MAC). It gets another address at the new place, and
      with DHCP often another IP address. The check of the VM (V.1) says so; the line at the end does not.
- [ ] Everybody who could start a VM on the old cluster knows: not while it is copied, and never after it was moved.
- [ ] The wizard is there in version 2.9.0, and it is open in one window only. New on this server: see "On a server" in the
      [README](README.md#on-a-server). There already in an older version: letter U, see [UPDATE.md](UPDATE.md).

## Option B: the VM runs while it is copied

1. Answer `n` at the question for option A and `y` at the one for option B, and mark the VMs.
2. One `y` covers the first part for all of them: each leaves the care of its old cluster and is copied while it runs. That can
   take the night. Until its cut-over no cluster starts it again when its server fails. For that time its backup stays paused,
   no job deletes checkpoints, and no server of the old cluster is restarted.
3. When all copies are made, press Enter. For each VM the wizard then asks "Cut ... over ...? It goes off for about ...". Answer within
   hours, not days: what the VM writes meanwhile lies on its old volume. With `y` it goes off, and runs on the new cluster after that.
   A VM that wrote little is off for about two minutes, a busy one for longer. When something fails, it is started again where it was.
4. "Delete the old disk files ...?": **Enter** keeps them. They are the way back.

The old volume needs 20 GB free, and on top the memory of the VM and a twentieth of its size. Right before a VM goes off, the
wizard looks once more at the memory of the new server and at the room of both volumes. Measured on real servers at 1 Gbps: 27 GB
copied and compared in 10 minutes, off for 40 seconds. Not measured yet: a VM of several TB, and a busy database.

## How much fits into a night

This is for option A, where a VM is off for its whole copy.

At 1 Gbps between the servers, 100 GB are about 35 minutes. Each VM is off for its own size only.

| Time you have | Mark at most |
|---|---|
| 1 hour | 150 GB |
| 8 hours | 1.2 TB |
| 12 hours | 1.8 TB |
| 60 hours, a weekend | 9 TB |

20 TB are about five days and nights without a break. After the first moves the list reckons with the speed that your own
network showed.

With 10 Gbps on all three servers it is faster, but not ten times: every file is compared by a checksum, and one processor core makes
160 to 300 MB of it a second. That is reckoned and not measured yet: 12 to 22 minutes for each 100 GB. The first VM shows it.

## The first VM: small, and with every question

1. Start `Setup-HyperVNode.ps1` in Windows PowerShell as administrator, and type **16**.
2. Choose the old cluster, then the new one, there a node and a volume. Neither cluster is changed up to here. Read the list: each
   VM says whether it can move, and what is held against it.
3. Mark **one small VM of 1 GB or more** that runs and that nobody misses for ten minutes.
4. Answer:

| The wizard asks | You answer |
|---|---|
| "Install the cluster commands ...?", only when Windows lacks them here | `y` |
| "Option A, each VM is off while it is copied: ...?" | `y`, then mark the VM. For option B `n`: its question comes next |
| "Move these ... with no further question?", only once a first VM has moved well | **Enter** as long as you want every question |
| "Shut running VMs down for their move?" | `y` |
| "... was NOT made in Azure: move it?" | `yes`, when you know that it was not |
| "Which switch of ... for the cards on ...?", only when the names differ | the switch for the network of the VMs |
| each task of the VM | `y` |
| "Delete the old disk files of ...?" | **Enter.** They are your way back |

5. **Look at the VM yourself:** does it run, has it its address, does its program answer? If not: "The way back" below.
6. Do the same with one VM of each VLAN.

## The others: one yes for the list

1. Type **16** again, choose the same two clusters, and mark as many as may be off in the time you have.
2. A table shows from about when each VM is off, and for how long. "Move these ... VM(s) ... one after the other, with no
   further question?": type `yes`, the whole word. That yes also says that none of the marked VMs was made in Azure. A VM that was
   made there cannot become an Azure VM again on the new cluster: do not mark it.
3. Leave the window open, and do not click into it. When its title begins with "Select", press Esc.
4. Look at it every morning and every evening. **To stop after the VM that is moving, press S.** Never close the window for
   that.
5. **Three lines mean: act at once.** The run has not ended, a VM is off, and nothing else moves until somebody helps.
   - "... is off and could not be started again yet", and "... is still off after ... tries": it is tried for up to three days.
     The line says why. Bring back what is missing, a server that does not answer for example. Or close the window, look on
     **both** sides where that VM is, and start it by hand on one side only.
   - "... does not answer: ... The copy is kept, and the server is asked again for at most 12 hours": bring that server back. As a
     rule the move then goes on, and the hours of copying are not lost.

Domain controllers move in a run of their own, with every question: last, one at a time, while another one runs. **Of two VMs that
bear the same name only one can move:** give the other one another name first. A VM that was off moves with the list and stays
off, unless an earlier run of this step took it down.

## When it stops

- **At the end, under THE VMS OF THIS RUN, every VM has a line. Look first for "failed", "did not start there", "could NOT be
  started again", "is still off" and "could not be read": such a VM can be off.** Every VM after the one that failed is where it was, untouched.
- **The window was closed, or this server restarted, while a VM was copied:** that VM is off on the old cluster and its files
  are whole. Its role in the old cluster is gone too. Start the wizard, type 16 and let it scan: it names the VM, and the
  commands that put it right. At "Is the move of ... settled as it is?" press **Enter** until that VM runs again.
- **When a line says that a VM did not start because one runs elsewhere:** leave it off, and look at the one that runs.
- **Never start a VM on both sides**, and close the window of the wizard before you bring a VM back in another way.

## The way back

A VM moved, and it does not work at its new place: its old disk files are still on the old cluster. Run step 16 with the two
clusters the other way round, onto a volume where its old folder does not lie. The VM is off once more for the same time. Never
build a VM from the old files while the new one runs, and never start both.

## Afterwards

- **Is none forgotten?** Compare with your list of names. A VM whose cluster role was stopped, or that is on a node that is down
  or paused, is not in the list of the wizard: the scan says so in the lines X-3 and X-9. Both have to read OK.
- The old disk files of every VM stay on the old cluster. Keep them until the VMs have worked for some days. **Delete them
  later only through a node that the old cluster shows as up, never by the name of a server alone:** once a server has gone
  over to the new cluster, the same path there can be the disk that a VM runs on.
- Set up the backup of the VMs at their new place.
- A moved VM is a plain Hyper-V VM: look for it in Failover Cluster Manager or Windows Admin Center, not in the Azure portal.
- Take no server out of the old cluster while a run of step 16 is open.
