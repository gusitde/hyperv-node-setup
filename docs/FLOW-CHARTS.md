# The wizard in flow charts

Four charts, from the whole way down to what happens to one VM. They show version 2.9.0.

1. [The whole way: eighteen steps](#1-the-whole-way-eighteen-steps)
2. [A run of step 16](#2-a-run-of-step-16)
3. [One VM in step 16](#3-one-vm-in-step-16)
4. [When something stops in step 16](#4-when-something-stops-in-step-16)

Two more are in the README: [which way is yours](../README.md#which-way-is-yours), and
[how steps 1 to 5 work](../README.md#how-it-fits-together) with the server, the directory and the cluster.

**The colours.** Green changes something, and every change is asked first. Blue only reads. Amber moves VMs. Grey is a place, a result or a
page. Red means: a person has to act now. A dashed frame marks a step of which this version does only a part.

## 1. The whole way: eighteen steps

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart TD
    subgraph ONE["Chapter 1: the loaner"]
        direction LR
        S1["1 Set up<br>this node"]:::change --> S2["2 Link with<br>the cluster"]:::change --> S3["3 Scan<br>both sides"]:::read --> S4["4 Create<br>the report"]:::read --> S5["5 Move VMs<br>to the loaner"]:::move --> S6["6 Migration<br>report"]:::read
    end
    subgraph TWOA["Chapter 2: get ready"]
        direction LR
        S7["7 Check the<br>requirements"]:::change --> S8["8 Give<br>the rights"]:::change --> S9["9 Set the<br>parameters"]:::change --> S10["10 Check<br>the plan"]:::read
    end
    subgraph TWOB["Chapter 2: build the new cluster"]
        direction LR
        S11["11 Pause<br>one node"]:::change --> S12["12 Hand over<br>the paused node"]:::read --> S13["13 Check<br>a server"]:::change --> S14["14 Install a server<br>ERASES IT"]:::danger --> S15["15 Form<br>the cluster"]:::change
    end
    subgraph TWOC["Chapter 2: move over, and clear up"]
        direction LR
        S16["16 Move VMs from the<br>old cluster to the new"]:::move --> S5B["5 again: the VMs<br>of the loaner"]:::move --> S6B["6 again:<br>the report"]:::read --> S17["17 Take down<br>the old cluster"]:::part --> S18["18 Add<br>a server"]:::part
    end
    ONE --> TWOA --> TWOB --> TWOC
    CU["C Catch up: for a cluster<br>that was built<br>without the wizard"]:::read --> TWOC
    classDef change fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef read fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef move fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef danger fill:#fee2e2,stroke:#dc2626,color:#7f1d1d
    classDef part fill:#f8fafc,stroke:#64748b,color:#334155,stroke-dasharray:5 4
    style ONE fill:#ffffff,stroke:#94a3b8,color:#0f172a
    style TWOA fill:#ffffff,stroke:#94a3b8,color:#0f172a
    style TWOB fill:#ffffff,stroke:#94a3b8,color:#0f172a
    style TWOC fill:#ffffff,stroke:#94a3b8,color:#0f172a
```

- **C** changes no server. After your yes it writes what it read into the parameters file of the wizard, and marks the steps that a finished cluster
  has settled.
- **Step 13** reads, but for two things: it switches LLDP on for a minute, and its last task, which is optional, sets two ports of a Dell switch.
- **Step 14** erases the server that becomes a node, after its service tag was typed. No other step erases a server.
- **Step 17** reads in this version: whether anybody still needs the old cluster, what is stored there, and what it leaves behind. It takes
  nothing down. **Step 18** compares a server with the cluster that it is to join. It does not join it yet.

## 2. A run of step 16

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart TD
    subgraph SCAN["First it reads. No cluster is changed"]
        direction LR
        T1["<b>16.1</b> Install the<br>commands of Windows<br>that are missing here"]:::change --> T2["<b>16.2</b> Scan both: you choose<br>the old cluster, the new one,<br>there a node and a volume"]:::read --> T3["<b>16.3</b> The report: which<br>VM can move, and what is<br>held against it"]:::read
    end
    SCAN --> M{"<b>16.4</b> Option A, by copy:<br>which VMs do you mark?"}
    M -->|"n"| B["<b>16.5</b> Option B:<br>copied while they run,<br>then cut over one by one"]:::move
    B --> Z
    M -->|"none"| N["Nothing is moved"]:::mine
    M -->|"one or more"| G{"Did a VM move well<br>on this way before?"}
    G -->|"no"| E["<b>With every question</b><br>each task of each VM is asked"]:::move
    G -->|"yes"| Y{"One typed yes<br>for the whole list?"}
    Y -->|"Enter"| E
    Y -->|"yes"| O["<b>With one yes</b><br>no further question"]:::move
    E --> V["<b>The tasks of one VM</b><br>chart 3"]:::move
    O --> V
    V -->|"the next VM"| V
    V -->|"the list is done,<br>or S was pressed"| Z["<b>THE VMS OF THIS RUN</b><br>one line for each VM"]:::mine
    V -->|"it did not end<br>as it should"| Q["The run ends here. The VMs<br>after it stay where they are"]:::danger --> Z
    classDef change fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef read fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef move fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef danger fill:#fee2e2,stroke:#dc2626,color:#7f1d1d
    classDef mine fill:#f1f5f9,stroke:#475569,color:#0f172a
    style SCAN fill:#ffffff,stroke:#94a3b8,color:#0f172a
```

- **"Well"** means: a VM of 1 GB or more that ran, moved from the same old cluster to the same new one, and came back with its network and its
  cluster role. An account in the group Protected Users is never offered the one yes, and neither is a run in which the domain controllers
  could not be read.
- **"As it should"** means: no task of the VM failed. A VM whose check finds something stays where it is, and the next one follows. In a run with one yes the VM must also have its network and its cluster role again.
- **S** is heard in a run with one yes. It ends the run after the VM that is moving.
- **The one yes never covers** the end of old disk files, the start of a VM that was off, turning a VM off that takes no shut-down, and the
  move of a domain controller.

## 3. One VM in step 16

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart TD
    subgraph BEFORE["Before: the VM runs on"]
        direction LR
        V1["<b>V.1 Check</b><br>the VM, its role, its place"]:::read --> C{"Is anything<br>against it?"}
        C -->|"no"| V2["<b>V.2</b> Out of the care<br>of the old cluster"]:::change
        C -->|"yes"| L["It stays where it is,<br>with the reason"]:::mine
    end
    subgraph OFF["V.3 Move by copy: the VM is off"]
        direction LR
        A1["Shut it down,<br>by its own<br>shut-down"]:::move --> A2["Copy its files<br>through<br>this server"]:::move --> A3["Read the copy back<br>and compare it.<br>Was the VM used<br>meanwhile?"]:::read --> A4["Register it on the<br>new cluster, with<br>the same identity"]:::move --> A5["Take it off the old<br>server, and start it<br>when it ran before"]:::move
    end
    subgraph AFTER["After: the VM is at its new place"]
        direction LR
        V4["<b>V.4</b> Under the care<br>of the new cluster"]:::change --> V5["<b>V.5 Verify</b><br>state, answer,<br>network, role"]:::read --> V6["<b>V.6 Start it</b><br>asked only for one<br>that was off"]:::change --> V7{"<b>V.7</b> Delete<br>the old files?"}
        V7 -->|"Enter"| K["They stay:<br>your way back"]:::mine
        V7 -->|"the word yes"| D["They are gone<br>for good"]:::danger
    end
    BEFORE --> OFF
    OFF -->|"something fails before<br>it is registered"| B1["<b>Nothing is moved</b><br>The VM is started again<br>where it was"]:::danger --> B2["The copy is removed"]:::change --> R1["<b>R.1</b> Back under the care<br>of the old cluster"]:::change
    OFF --> AFTER
    classDef change fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef read fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef move fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef danger fill:#fee2e2,stroke:#dc2626,color:#7f1d1d
    classDef mine fill:#f1f5f9,stroke:#475569,color:#0f172a
    style BEFORE fill:#ffffff,stroke:#94a3b8,color:#0f172a
    style OFF fill:#fffbeb,stroke:#d97706,color:#78350f
    style AFTER fill:#ffffff,stroke:#94a3b8,color:#0f172a
```

- The VM is off from its shut-down until it is started on the new cluster. At 1 Gbps that is about 35 minutes for each 100 GB.
- A start that fails is ordered again every minute: five times while somebody is at the window, and for up to three days in a run with one
  yes. Before each order the wizard looks whether the VM runs on another server already.
- In a run with one yes V.6 and V.7 are left out: a VM that was off stays off (unless an earlier run of the step took it down), and every old
  disk file stays.

## 4. When something stops in step 16

```mermaid
%%{init: {'theme':'base','themeVariables':{'fontFamily':'Segoe UI, Helvetica, Arial, sans-serif','fontSize':'14px','lineColor':'#64748b','primaryTextColor':'#0f172a','edgeLabelBackground':'#f8fafc'}}}%%
flowchart TD
    A(["Something stopped"]):::mine --> B{"Is the window of<br>the wizard still open?"}
    B -->|"no: it was closed, or<br>this server restarted"| C["The VM that was being<br>copied is off. Its files on<br>the old cluster are whole"]:::danger
    C --> C1["Start the wizard, type 16,<br>let it scan. It names the VM<br>and the commands<br>that put it right"]:::read
    C1 --> C2["Settled as it is?<br>Press Enter until<br>that VM runs again"]:::mine
    B -->|"yes"| D{"What is the last<br>thing in it?"}
    D -->|"could not be started again yet,<br>or: is still off after ... tries"| E["That VM is off, and nothing<br>else moves until it runs"]:::danger
    E --> E1["The line says why.<br>Bring back what is missing:<br>the next order starts it"]:::mine
    E --> E2["Or close the window, look on<br>both sides where it is, and<br>start it on one side only"]:::mine
    D -->|"does not answer:<br>the copy is kept"| H["That VM is off, and the old<br>server is asked for 12 hours<br>(5 minutes without the one yes)"]:::danger
    H --> H1["Bring that server back:<br>as a rule the move<br>then goes on"]:::mine
    D -->|"the table<br>THE VMS OF THIS RUN"| F{"Does a line say<br>failed, did not start there,<br>could NOT be started again,<br>is still off, or<br>could not be read?"}
    F -->|"yes"| F1["That VM can be off:<br>look at it first. Its line says<br>where it is, and why"]:::danger
    F -->|"no"| F2["No VM is off because<br>of this run. Read what<br>is still open"]:::mine
    classDef read fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef danger fill:#fee2e2,stroke:#dc2626,color:#7f1d1d
    classDef mine fill:#f1f5f9,stroke:#475569,color:#0f172a
```

**Never start a VM on both sides**, and never delete its old disk files while its new place is not proven. More words for each case are in
[MOVE-VMS.md](../MOVE-VMS.md#when-it-stops) and in [UPDATE.md](../UPDATE.md).
