## Phase 2: link with the cluster

Choose **2) Phase 2 - Link with the cluster**. Phase 2 lets this node and the Azure Local cluster move VMs to each other (shared-nothing live migration), in both directions. It changes **Active Directory**: the computer accounts of this host and of every node get constrained delegation. On this host it only refreshes the Kerberos tickets (step 2.5, marked [CHANGES THIS SERVER]). No cluster node is changed.

This kind of delegation works only inside one Active Directory domain. Phase 2 reads the domain of the cluster's computers. It stops, before it looks up or writes any account, when that is another domain than that of this server. It stops the same way when the domain cannot be read:

```
FAIL  The link with AZL-OLD: the Active Directory domain of the cluster AZL-OLD could not be read (its computers did not say which domain they are in). The link is made only when it is the domain of this host (corp.example): nothing was looked up or written. Choose phase 2 again; when it stays so, check that your account may read WMI on the cluster nodes
``` With a settings file (`-ConfigFile`) the cluster is not asked: give `ClusterName` in the file.

Phase 2 needs Hyper-V to run on this server (phase 1 first), a server that is in a domain, and a domain account to sign in with (see "What you need before you start").

### The question: which cluster

If the settings do not name the cluster, phase 2 asks:

```
  Azure Local cluster to link this host with: its name, or the name of one of its nodes (Enter = none)
  The name as Failover Cluster Manager shows it. The cluster is asked for its nodes; this answer changes nothing.
  >: 
```

The wizard asks the cluster for its nodes (by name, through Windows Remote Management) and prints them: "Cluster AZL-OLD (azl-old.corp.example): 3 node(s): AZL-N1 (Up), AZL-N2 (Up), AZL-N3 (Up)". A name that does not answer is asked again, three times. If the name was given in a settings file or on the command line, a wrong name ends the phase. The name that worked is saved in the answers, and phase 3 scans that cluster. An empty answer means no link: phase 2 says "No cluster is named: there is nothing to link. Phase 2 is not done." and ends with exit code 2. Where nobody could be asked (a settings file or the command line names none, or the session cannot ask), phase 2 says "No cluster is named: there is nothing to link. Give ClusterName in the settings file or on the command line, or start the wizard at the console to be asked." as a FAIL and ends with exit code 1.

If the name is not found, give the network name of the cluster (the one Failover Cluster Manager shows, not its name in Azure) or one of its nodes. The wizard lists the Azure Local machines that Active Directory knows.

### What phase 2 shows first

A CLUSTER table with one line for each node: its state, whether TCP 6600 and 445 answer from this server, its live-migration sign-in, and whether the delegation is set in each direction ("set" or "to set"). Then the dry run:

```
  OK    2.1 Find: AZL-OLD (azl-old.corp.example) answers; 3 node(s) mapped: AZL-N1, AZL-N2, AZL-N3
  OK    2.2 Nodes: every node is up and ready on its side
  TODO  2.3 Account HV-NODE-01: gets constrained delegation to AZL-N1, AZL-N2, AZL-N3 (cifs and Microsoft Virtual System Migration Service), with 'any authentication protocol'
  TODO  2.4a Account AZL-N1: gets constrained delegation to HV-NODE-01 (cifs and Microsoft Virtual System Migration Service), with 'any authentication protocol'
  TODO  2.4b Account AZL-N2: ...
  TODO  2.5 Tickets: this host's Kerberos tickets are refreshed, so the setting in Active Directory is used at once
  INFO  2.6 Verify: every account is read back from Active Directory, and every node is checked
```

The line "2.2 Nodes" is printed once for each finding of a node, with the level of the finding: WARN, or FAIL for the one finding that stops a move with that node:

```
  FAIL  2.2 Nodes: live migration is off on AZL-N2: it does not send its VMs until the cluster's administrator turns it on
```

The link can be made all the same, and the phase goes on. Step 2.6 and the readiness list show the same finding as FAIL ("live migration is off there"): the dry run, step 2.6 and the readiness list use one list of findings.

### The steps

| Step | What it does |
|------|--------------|
| 2.1 Find the cluster | Finds the cluster and its nodes (done before the dry run). |
| 2.2 Check the nodes | Reads the state of each node, TCP 6600 and 445, and its live-migration settings (done before the dry run). |
| 2.3 Account of this host | Writes the delegation on the computer account of this server. |
| 2.4 One step for each node | Writes the delegation on the computer account of one node: 2.4 for one node, 2.4a, 2.4b, 2.4c ... for several. |
| 2.5 Tickets | Throws away the Kerberos tickets of this server's system account (`klist.exe -li 0x3e7 purge`). They come back by themselves. Hyper-V then asks for new ones, so the new setting is used at once. |
| 2.6 Verify | Reads every account back and checks every node again. |

An account that is already right is not changed: its step shows as DONE. Step 2.5 is done after a change, and also when phase 2 has never ended as done on this server, for example when a domain administrator made the changes (see below). When nothing is left to change and phase 2 has been done before, the wizard goes straight to step 2.6.

### What is written in Active Directory: one account for each step

Each account step is explained and asked on its own:

- It adds names to the list "may delegate to" (the attribute msDS-AllowedToDelegateTo) of one computer account. The names are the file service (cifs) and the Microsoft Virtual System Migration Service, each by short name and by full name: four names for each computer. The step lists the names (at most twelve; all are in the log).
- On this host's account (2.3) the names are those of every cluster node. On the account of each node (2.4) the names are those of this host. So the delegation works both ways.
- It sets "use any authentication protocol" on the account, which live migration needs on Windows Server 2016 and later.
- Nothing is removed from the account, and nothing else on the account changes.
- It is written on one domain controller, as the account you are signed in with, through ADSI. No extra module is needed. The step names the domain controller.
- The Why lines say what this allows: the system account of that computer may act for any domain user that is not marked sensitive, towards these two services on the other computer, and towards nothing else.
- The question is "Make this change on HV-NODE-01 in Active Directory?" (y/N). If you answer n, the step is SKIP and phase 2 ends as "not complete".
- After the write, the account is read back from the same domain controller: "read back from dc01.corp.example: 12 of 12 name(s) present, "any authentication protocol" set".

When Active Directory copies the change to its other domain controllers, a move can fail with a sign-in error until it has arrived (it takes minutes). Step 2.6 says whether another domain controller has the change. If it has not got it yet, wait, and refresh the tickets of this host again if a move still fails.

**A record of what was written.** After each account the wizard adds an entry to `HyperV-Node.delegation-record.json` next to the script: the account, the names it added, whether it switched "any authentication protocol" on, the time, the account you were signed in with and the domain controller. The undo of phase 2 uses this file (see the chapter on undo). Do not delete it. If the wizard cannot save the record, it shows a WARN with the path. Then write down from the log which accounts were changed.

**An account that was "Kerberos only".** When an account is already trusted for other services with "Kerberos only", switching on "any authentication protocol" holds for those services too. The dry run says so ("changes from 'Kerberos only' to 'any authentication protocol' (also for the n service(s) it is trusted for today)") and the step repeats it. The record keeps that the wizard switched it on, so that the undo can switch it off exactly.

**Notes on accounts that are trusted more widely than a move needs.** The dry run shows a WARN when the computer account of this host or of a node is a domain controller (its account is trusted for any delegation by design; a Hyper-V host on a domain controller is not recommended), or is already trusted for delegation to any service (unconstrained). The wizard leaves that as it is. A move does not need it: review it.

**An account in Protected Users.** Look at the account you sign in with. If it is marked "sensitive and cannot be delegated", or is a member of the group Protected Users, Active Directory never lets a server act for it. Such an account can make this link. But a move that it starts from a third computer fails to sign in. Phase 2 shows a WARN about it, and so does check 10 of the readiness list. Start moves while you are signed in on the source server, or with another account.

### When Active Directory refuses

If your account may not change the computer account, Active Directory refuses. The step is FAIL, the phase ends with exit code 3, and the message says:

- the reason Active Directory gave, and that Domain Admins may set delegation
- that a "referral" means that the domain controller that answered holds no writable copy of the account, if the reason says so
- where the commands for a domain administrator are saved

The wizard saves them in `HyperV-Node.delegation-commands.txt` next to the script. The file holds only the changes that are still open. Every account that was written before the refusal is not in it. It looks like this:

```
# Constrained delegation for Hyper-V live migration between HV-NODE-01 and the cluster AZL-OLD, both ways.
# Run in PowerShell with the ActiveDirectory module (a domain controller has it), as a member of Domain Admins.

Set-ADComputer -Identity 'HV-NODE-01$' -Add @{ 'msDS-AllowedToDelegateTo' = 'cifs/AZL-N1', 'cifs/azl-n1.corp.example', ... }
Set-ADAccountControl -Identity 'HV-NODE-01$' -TrustedToAuthForDelegation $true
...
# Then, on HV-NODE-01: start Setup-HyperVNode.ps1 and choose phase 2 again.
```

1. Give the file to a domain administrator. They run the commands in a PowerShell window that has the ActiveDirectory module.
2. On this server start the wizard and choose phase 2 again.
3. Phase 2 reads every account. It sees that the delegation is set, refreshes the Kerberos tickets of this host (step 2.5) and checks every node.

Because the domain administrator made the changes, the wizard has no record of them. For the undo, keep the commands file: its lines say exactly what was added, and a `Set-ADAccountControl ... $true` line means that "any authentication protocol" was off before.

### What phase 2 never does

It changes no cluster node. What a node itself still needs is shown as a WARN, with the fix, or as a FAIL for the one finding that stops a move with that node (live migration is off):

- a node that does not answer on TCP 6600 or 445 from this host. This matters only for a move from this host back to the cluster.
- a node on which live migration is off (FAIL: it sends no VMs until the cluster's administrator turns it on)
- a node that signs in to live migration with CredSSP: a move from it works only when started while signed in on that node. For a move started from elsewhere the cluster's administrator sets Kerberos there.
- a node that does not run VMs of the configuration version you chose, or has no virtual switch with the name of your switch

On Azure Local the live-migration networks belong to the cluster (Network ATC): its administrator changes them.

Phase 2 also stops with a message when this server is itself a node of the cluster, when you are signed in with a local account, or when the computer account of a node is not in the domain of this server.

### The end of phase 2

Step 2.6 prints a table, one line for each account:

```
Account    May delegate to  Any protocol
-------    ---------------  ------------
HV-NODE-01 12 of 12 name(s) yes
AZL-N1     4 of 4 name(s)   yes
```

It then prints a PASS, WARN or FAIL line for each node. When all is set, it says "constrained delegation is set both ways for all 3 node(s)". Then the closing lines depend on step 2.6:

- Every node is PASS: "OK  Phase 2 is complete: this host and the cluster can move VMs to each other. No cluster node was changed."
- A node has a WARN or a FAIL in 2.6: "OK  Phase 2 is complete: constrained delegation is set both ways. No cluster node was changed." and "WARN  Not every node is ready on its own side: AZL-N2 (the lines of step 2.6 say what). The cluster's administrator changes that; this wizard never changes a cluster node." The exit code is 0 in both cases.

The exit codes are 0 (complete), 1 (not complete, for example an account was skipped), 2 (stopped by you) and 3 (a step failed).
