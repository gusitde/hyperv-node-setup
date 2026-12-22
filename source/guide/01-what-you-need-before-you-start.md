# Hyper-V node setup: task by task

Setup-HyperVNode.ps1 (version 2.6.0) is a wizard. It turns a Dell server into a Hyper-V node with one test VM. It can also link this node with an Azure Local cluster, scan both sides and write a sizing report: do the VMs of the cluster fit on this node? With step 5 it also moves VMs between the cluster and this node, each one only after your yes. You start it with one command and it shows a first page with a numbered list. Nothing is changed without showing you first and asking you. Every screen of every task, as the real code prints it on a stand-in server, is on one page: [DRY-RUN.html](DRY-RUN.html).

Version 2 has run on real servers in one lab only: one Dell server (with Windows Server 2022, then with 2025) and one two-node Azure Local cluster. The README says under "What is new" which parts ran there; everything else is tested against stand-ins. Run version 2 in a lab of your own first: the chapter "The lab run: what only real machines can show" lists what to check there.

## How the wizard works

The wizard has five steps. You choose them by number on the first page.

| Step | What it does | What it changes |
|-------|--------------|-----------------|
| 1 Set up this node | Ports, place for the VMs, firewall, Hyper-V role, host settings, virtual switch, ISO, test VM | This server only |
| 2 Link with the cluster | Constrained delegation between this node and the cluster nodes | Active Directory (the computer accounts). On this host only the Kerberos tickets are refreshed. Never a cluster node. |
| 3 Scan both sides | Reads this node and the cluster. Saves what it finds. | Nothing on a server. It writes two files next to the script. The one task that writes test files, the transfer test, is optional and asked on its own. |
| 4 Create the report | Makes the sizing report from the saved scan | Nothing on a server. It writes one page next to the script. |
| 5 Move VMs | Moves VMs between the cluster and this node, in both directions, while they run. First it proves the path with the test VM. | The VMs that you mark, on both sides, and the cluster's care of each (its cluster role), each after your yes. Nothing else on the cluster. The first page never offers it by itself. |

Every step works in the same way:

1. It reads the server first. A step can be chosen again at any time: it does only what is still to do.
2. A step that changes something (1 and 2) shows a dry run. Nothing is changed yet. Steps 3, 4 and 5 and the two helpers for the test VM have no dry run: steps 3 and 4 go straight to their tasks, and step 5 shows its page and asks before each task.
3. It goes through its tasks one by one. Each task says what it does, why, and the command behind it. A task that changes something asks yes or no. The task that erases a disk asks for the typed word yes.
4. After a change, the task reads the result back. A task is done when the server shows it.
5. A results table ends the step.

The results table uses these words:

| Result | Meaning |
|--------|---------|
| OK | The task ran and its result was read back from the server. |
| DONE | The server was already as the task would leave it. The task did nothing. |
| FAIL | The task failed, or its result was not there afterwards. The step ends, except after an extra task (the transfer test of step 3): the step goes on without it. |
| SKIP | You answered no (or nobody could answer), or the task was left out with a reason (the line says it). The step goes on without this task. |
| STOP | The work ends at this task. Either you answered no (or nobody could answer): the line of the task says "not done, by your answer" or "not done, nobody can answer". Or the check of the task found what stops the work: its line reads "STOP checked: ..." and says what it found. What ends there is the step. In the lists of step 5 (flows I and O) it is only the move of that one VM, whichever of the two stopped it: the run goes on with the next VM. |
| LEFT | The step ended before it reached this task. |
| GAPS | Chapter 2: the task read everything, and a line of what it read is missing or was not checked. The lines under the task say which, and what gives it. The step goes on after such a task. |

## What you need before you start

- Access to the iDRAC virtual console of the Dell server, or the server itself. The switch task moves the network of the server, so it is refused over RDP or PowerShell remoting.
- Windows Server 2022 or 2025. A client Windows is refused. A Windows Server older than 2022 gets a WARN: the wizard is made for 2022 and 2025, not for an older one. On a server with the desktop the wizard opens windows to mark a place or a file. Without a desktop it shows a list in the console instead.
- Windows PowerShell 5.1 (powershell.exe), started as Administrator. PowerShell 7 (pwsh) is refused. The first lines of every run check this and check that the PowerShell modules it uses are there (Storage, NetAdapter, NetTCPIP, DnsClient, NetSecurity, NetConnection, CimCmdlets, ServerManager). A missing one stops the run with a FAIL that names it. The Hyper-V module comes with the Hyper-V role.
- Virtualization switched on in the BIOS (F2 System Setup, System BIOS, Processor Settings, Virtualization Technology: Enabled). Until Hyper-V runs, the wizard stops with a FAIL if the processor shows it is off.
- A place for the VMs of at least 100 GB, normally the 7 TB of the PERC. It can be an existing NTFS or ReFS volume, free space on a GPT disk (also on the disk of C:), or an empty (RAW) disk. A Storage Spaces disk is listed too. The wizard lists every place it may use and you mark one. Nothing on an existing volume is erased.
- The installation ISO for the operating system of the test VM. Its name ends in .iso and it is at least 1 MB.
- The exact name of the virtual switch on the cluster nodes. A moved VM is connected again by that name.
- Which network port or ports carry the switch. The wizard renames every port Port1, Port2 and so on, and you mark the ports by number.
- A person at the console. The wizard asks before every change.

For step 2 (the link with the cluster) you also need:

- The network name of the cluster, as Failover Cluster Manager shows it, or the name of one of its nodes. Not its name in Azure. Not an address.
- This server in the same domain as the cluster. The wizard shows "Member of the domain ..." on its first page.
- A domain account to sign in with: not a local account. It must be an administrator of this server and of the cluster nodes. Windows Remote Management (TCP 5985) must reach the cluster from this server.
- To write the delegation, that account must be allowed to change computer accounts in Active Directory. Members of Domain Admins may. If your account may not, the wizard saves the commands for a domain administrator (see the chapter on step 2).
- If the account that runs the wizard may not change computer accounts, a domain administrator can type their own account at the console in step 2 (task 2.2a): only the changes are made as that account. The helper R of the first page, "Check the rights", shows on the first day what your account may do for every step.

For step 5 (the move) you also need: step 2 done for the cluster; at least one cluster node that step 5 can use (it is up, it said itself that it belongs to the cluster, the delegation is set for it, and it signs in to live migration with Kerberos); a workload volume on the cluster (Azure Local keeps `Infrastructure_1` for itself); an account that Active Directory can delegate, for moves that start from this server for a VM on a node (not a member of Protected Users, not marked "sensitive and cannot be delegated"); and, on this server, the Windows feature `RSAT-Clustering-PowerShell`, which step 5 offers to install as its first task. Read the chapter on step 5 first: Microsoft does not support live migration between Windows Server and Azure Local.

**The rights of the account for a move.** No domain administrator is needed. "Prove the path" in step 5 names these rights and reads your account against each of them before it makes anything. Each of the two flows that move VMs reads them again before it asks anything else, for the account that is signed in then, whoever made the proof. A right that the scan does not find is named in a WARN line with its place and with how it is given, and one question follows: "Go on with <the proof of the path or a move of VMs> although the scan did not find these rights?" The scan is one reading, and it ends neither the proof nor a move by itself: a no ends the flow with nothing changed, a yes goes on. The access list of a cluster gives full control to the Administrators group of its nodes unless someone changed it: the membership of that group on every node then gives the right of the access list too, and no entry of its own is needed. A move from this server to the cluster needs six of the seven: not the second, because no node acts for your account there.

- "In the domain: an account of the domain of this server and of the cluster is signed in (a plain domain user: no domain administrator)."
- "In the domain: the account is not marked 'sensitive and cannot be delegated' and is not a member of the group Protected Users."
- "On the cluster: every node answers the account on Windows Remote Management with Kerberos."
- "On the cluster: the account is a member of the local group Administrators of every node."
- "On the cluster: the account may manage Hyper-V on every node (the Administrators group of the node gives that)."
- "On the cluster: the account has full control in the access list of the cluster (Grant-ClusterAccess -User <account> -Full)."
- "On this server: the account is a member of the local group Administrators, and this window was started as administrator."

For the transfer test of step 3 (it is optional) the account must also be able to open the administrative share ADMIN$ of a cluster node, on TCP 445.
