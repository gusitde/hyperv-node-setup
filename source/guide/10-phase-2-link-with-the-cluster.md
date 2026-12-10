## Phase 2: link with the cluster

Choose **2) Phase 2 - Link with the cluster**. Phase 2 lets this node and the Azure Local cluster move VMs to each other (shared-nothing live migration), in both directions. When this server and every node run two editions of Windows (Windows Server on one side, Azure Local on the other), Windows moves no VM directly between them: VMs move by copy, which needs no delegation, so phase 2 is not needed for that. It then says so in one INFO line after the cluster is read, and it can still be run. It changes **Active Directory**: the computer accounts of this host and of every node get constrained delegation. On this host it only refreshes the Kerberos tickets (step 2.5, marked [CHANGES THIS SERVER]). No cluster node is changed.

**What the link means in effect.** After it, whoever controls this host can act on every node as any domain user that is not marked sensitive, an administrator too, and the other way round: whoever controls a node can act on this host. That is why each account is a step of its own and asked on its own. The introduction of phase 2 says it: "After it, this host and the nodes trust each other fully: whoever controls one of them can act on the others as any user." Link only a cluster that you trust as you trust this host.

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

The wizard asks the cluster for its nodes (by name, through Windows Remote Management) and prints them: "Cluster AZL-OLD (azl-old.corp.example): 3 node(s): AZL-N1 (Up), AZL-N2 (Up), AZL-N3 (Up)". A name that does not answer is asked again, three times. If the name was given in a settings file or on the command line, a wrong name ends the phase. The name that worked is saved in the answers, and phase 3 scans that cluster. The name you gave is only where the asking starts: the cluster is then asked itself, and it must be the cluster that you named (see "The cluster is asked itself"). Phase 2 takes the list of nodes from the cluster's own answer, but a node gets a delegation only after it has said itself that it belongs to the cluster (see "Each node must say it belongs to the cluster"). Read every account name before you say yes. An empty answer means no link: phase 2 says "No cluster is named: there is nothing to link. Phase 2 is not done." and ends with exit code 2. Where nobody could be asked (a settings file or the command line names none, or the session cannot ask), phase 2 says "No cluster is named: there is nothing to link. Give ClusterName in the settings file or on the command line, or start the wizard at the console to be asked." as a FAIL and ends with exit code 1.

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
| 2.2a Validate the account | Reads from Active Directory what the account you are signed in with may write on each computer account that is to change, before anything is written. If it may not, it asks for another account: see "Another account for the changes" below. The step is there only when something is to be written. |
| 2.3 Account of this host | Writes the delegation on the computer account of this server, for the nodes that confirmed. While it still waits for a node that could not be asked, and nothing is written to it in this run, its step is shown the same way as the step of a left-out node and is SKIP. |
| 2.4 One step for each node | Writes the delegation on the computer account of one node: 2.4 for one node, 2.4a, 2.4b, 2.4c ... for several. A node that could not be asked is left out: its step is shown with the reason, is not asked and is SKIP in the results table. |
| 2.5 Tickets | Throws away the Kerberos tickets of this server's system account (`klist.exe -li 0x3e7 purge`). They come back by themselves. Hyper-V then asks for new ones, so the new setting is used at once. |
| 2.6 Verify | Reads every account back and checks every node again. |

An account that is already right is not changed: its step shows as DONE. Step 2.5 is done after a change, and also when phase 2 has never ended as done on this server, for example when a domain administrator made the changes (see below). It is not offered while a node is left out and nothing is to change: the run that writes the rest refreshes the tickets. When nothing is left to change and phase 2 has been done before, the wizard goes straight to step 2.6.

### What is written in Active Directory: one account for each step

Each account step is explained and asked on its own:

- It adds names to the list "may delegate to" (the attribute msDS-AllowedToDelegateTo) of one computer account. The names are the file service (cifs) and the Microsoft Virtual System Migration Service, each by short name and by full name: four names for each computer. The step shows every name it writes, grouped by service ("The names, each written as service/computer:"). Read them before you answer.
- On this host's account (2.3) the names are those of the cluster nodes that confirmed and whose names are not on the account yet. The step names exactly those nodes: not a node that is left out, and not a node that has its names there already. On the account of each node (2.4) the names are those of this host. So the delegation works both ways.
- It sets "use any authentication protocol" on the account, which live migration needs on Windows Server 2016 and later.
- Nothing is removed from the account, and nothing else on the account changes.
- It is written on one domain controller, as the account you are signed in with, through ADSI. No extra module is needed. The step names the domain controller.
- The Why lines say what this allows in effect: whoever controls that computer (its system account) can act on the other side as any domain user that is not marked sensitive, an administrator too, also one who is not signed in. On the file service that is full control of the other computer. Accounts marked sensitive, or in the group Protected Users, are not reached.
- The question is "Make this change on HV-NODE-01 in Active Directory?" (y/N). If you answer n, the step is SKIP and phase 2 ends as "not complete".
- After the write, the account is read back from the same domain controller: "read back from dc01.corp.example: 12 of 12 name(s) present, "any authentication protocol" set".

When Active Directory copies the change to its other domain controllers, a move can fail with a sign-in error until it has arrived (it takes minutes). Step 2.6 says whether another domain controller has the change. If it has not got it yet, wait, and refresh the tickets of this host again if a move still fails.

**A record of what was written.** After each account the wizard adds an entry to `HyperV-Node.delegation-record.json` next to the script: the account, the names it added, whether it switched "any authentication protocol" on, the time, the account you were signed in with and the domain controller. The undo of phase 2 uses this file (see the chapter on undo). Do not delete it. If the wizard cannot save the record, it shows a WARN with the path. Then write down from the log which accounts were changed.

**An account that was "Kerberos only".** When an account is already trusted for other services with "Kerberos only", switching on "any authentication protocol" holds for those services too. The dry run says so ("changes from 'Kerberos only' to 'any authentication protocol' (also for the n service(s) it is trusted for today)") and the step repeats it. The record keeps that the wizard switched it on, so that the undo can switch it off exactly.

**The cluster is asked itself, and it must be the cluster that you named.** The first answer comes from the name you gave. It names a cluster and its nodes, and one computer that answers under a name must not decide alone which cluster that is: a computer could name another cluster and some of its real nodes, and those nodes would then truthfully say that they belong to it. So the wizard anchors the cluster in Active Directory and asks it itself, before it looks up or asks any node:

- The cluster that the first answer names must have its own computer account in the domain of this host, with a full name. Without one, phase 2 ends: the wizard links only a cluster that Active Directory knows under its name.
- The wizard asks the cluster itself, under the full name of that account, over a Windows Remote Management session that demands Kerberos (as it asks a node). Only a node of that cluster holds the key of the account of the cluster, so the answer surely comes from that cluster. It gives its name and the names of its nodes. The name must be the same as in the first answer, every node name must be a computer name, and the list must not hold the name of the cluster itself. A session that cannot be made, or a read that fails, ends phase 2: it is never a reason to go on.
- The name that you gave must be the cluster or one of the nodes that the cluster lists itself.
- Every node that the first answer named must be in the list that the cluster gave itself. From here on the nodes of the link are the nodes of that list, with the states the cluster gave.

Nothing is looked up for a node, asked or written until all of this holds. When it holds, the console prints nothing new. When it does not, phase 2 prints one FAIL line before the CLUSTER table. It writes nothing, and no node is looked up or asked. As for a name that does not answer, the question for the cluster is put again (three tries); when the name came from a settings file or the command line, or nobody can be asked, phase 2 ends with exit code 1. The line names what was asked and which cluster answered, for example:

```
FAIL  The link with AZL-OLD: the cluster DAG01: no computer account named DAG01 was found in Active Directory. The wizard links only a cluster that Active Directory knows under its name: nothing is written.
FAIL  The link with AZL-OLD: 'AZL-OLD' was asked, and the cluster DAG01 answered: asked itself under the full name of its account (dag01.corp.example), DAG01 names its nodes EXCH01, EXCH02, and 'AZL-OLD' is neither that cluster nor one of its nodes. The wizard links only the cluster that was named: nothing is written. Have the computer that answers under 'AZL-OLD' looked at before anything else.
```

When the cluster cannot be asked with Kerberos, the line says "The wizard links only a cluster that it has asked itself, with Kerberos: nothing is written." and, when Kerberos itself failed, what to check: that its full name leads to the cluster, that the clocks agree, and that no other account holds the name HTTP/<its full name> (`setspn -Q HTTP/<its full name>`). Have the cluster looked at before you try again.

**Each node must say it belongs to the cluster.** The cluster names its nodes, but one answer of one computer must not decide which accounts get the delegation. So the wizard asks each node itself, over its own Windows Remote Management session (TCP 5985), which cluster it is a node of, and which computer it is. Its computer name must be the node name that the cluster gave: a network name of the cluster or of one of its roles is answered by a node of another name, and that counts as an answer that does not name this cluster. That connection demands Kerberos, which proves that the answer comes from the computer that owns the node's account in Active Directory, and a node that cannot be asked that way is left out, as below. It does this for every node, whatever state the cluster shows for it. There are three results:

- The node names the same cluster. Everything goes on, and the console prints nothing new.
- The node answers and does not name this cluster, or it has no failover cluster at all, and the cluster shows it as Up. Then the cluster named a computer that does not belong to it. The link is refused: phase 2 ends with exit code 1 before its dry run, nothing is written, and the line names the computer and what it answered. Have the cluster looked at. Phase 3 does not read that cluster either.
- The node says the same and the cluster does not show it as Up (Down, Paused or Joining). A server that is being built again answers so while the cluster still lists it. Then the answer is taken as "could not be asked", as below: the node is left out, with its answer as the reason, and nothing is written for it. A "no" of a node that is Up still ends the link.
- The node cannot be asked: it does not answer on TCP 5985, its account has no full name in Active Directory, the connection cannot be made with Kerberos, or the question fails (access refused, a time-out). This is the normal case of a node that is down. The wizard asks no other way than Kerberos. Nothing is written for the node: no change of its account, and none of its names goes onto this host's account. The other nodes go on. The dry run shows a WARN that names the node and says why it could not be asked, and its step is shown as left out. When Kerberos fails, the line looks like this, and its reason ends with what to check (the full name of the node leads to the node itself, the clocks agree, and no other account holds the name HTTP/<its full name>):

```
WARN  2.4b Account AZL-N2: AZL-N2 could not be asked whether it is a node of AZL-OLD (it could not be asked with Kerberos, and the wizard asks no other way: WinRM cannot process the request. The following error with errorcode 0x80090322 occurred while using Kerberos authentication: An unknown security error occurred.). Nothing is written for it until it can be asked with Kerberos: no change of its account, and none of its names on HV-NODE-01.
```

  While this host's account still lacks the names of such a node and nothing is written to it, step 2.3 waits too: it says "nothing in this run" and names the nodes that could not be asked, and it is SKIP in the results table. When a node is left out and nothing else is to change, the dry run offers no step 2.5. For a node that the cluster does not show as Up, the reason says so: "the cluster shows it as Down, and it answers that it has no failover cluster", and nothing is written "until the cluster shows it as Up and it confirms". The step of the node and the last WARN then end with "wait until the cluster shows AZL-N3 as Up, or no longer lists it; then choose phase 2 again". For a node that could not be asked with Kerberos they end with what to check, then "choose phase 2 again". At the end phase 2 says, for a node that does not answer, "Phase 2 is not complete for AZL-N3: a node that could not be asked whether it belongs to AZL-OLD gets nothing written. Choose phase 2 again when it answers." as a WARN. It ends with exit code 1 after the other accounts were written and read back, and you choose phase 2 again when the node answers. A node that cannot be asked but has everything it needs already is not left out. Step 2.6 and the CLUSTER table go on working with such nodes, and the proof line of 2.6 counts the linked nodes and names the nodes that were left out.

**A link that would reach a domain controller is refused.** A read-only domain controller counts as a domain controller. When the computer account of this host, of the cluster itself or of a node is a domain controller, phase 2 prints a FAIL line and an INFO line after the CLUSTER table and ends with exit code 1. It shows no dry run and writes nothing:

```
FAIL  The link with AZL-OLD is not made: AZL-N2 is a domain controller. The wizard never sets delegation to or from a domain controller: after the link, whoever controls one side can act as any user on the other, and on a domain controller that reaches the whole domain. Nothing was written.
INFO  If that computer is not a node of this cluster, the cluster named a computer that does not belong to it: have the cluster looked at before anything else.
```

When the account of the cluster itself is a domain controller or protected, phase 2 stops right after the cluster was asked itself: before the CLUSTER table, and before the account of this host or of any node is looked up or a node is asked. The FAIL line then names the cluster only. When only this host or the cluster itself is the domain controller, the INFO line says instead: "Have a domain administrator look at why the account of this host is marked as a domain controller." or "Have a domain administrator look at why the account of the cluster AZL-OLD is marked as a domain controller."

**A protected account is refused the same way.** When the computer account of this host, of the cluster itself or of a node has adminCount 1 (Active Directory marks the members of groups like Domain Admins so), phase 2 prints a FAIL line after the CLUSTER table: "The link with AZL-OLD is not made: AZL-N2 is a protected account of the domain." It says that Active Directory marks such an account with adminCount 1, that the wizard sets no delegation to or from it, and that nothing was written. It shows no dry run and ends with exit code 1. When only this host or the cluster itself is protected, the INFO line says: "Have a domain administrator look at why the account of this host is protected." or "Have a domain administrator look at why the account of the cluster AZL-OLD is protected." When a node is among them, it says that the cluster named a computer that does not belong to it, if that computer is no node, and that a domain administrator looks at why the account is protected, if it is one.

What to do about a domain controller: a Hyper-V host on a domain controller is not recommended, so move that role elsewhere. When the named computer is no node of the cluster, have the cluster looked at before you try again. Phase 3 is not affected: it only reads.

**The wizard checks what it writes.** Before each write the wizard checks that the names are the file service or the migration service of a computer. If that check refuses, the step says that it is the wizard's own check and not Active Directory, writes nothing and saves no commands file for it. Do not make that change by hand: choose phase 2 again, and when it stays so, keep the log and have the cluster looked at.

**Notes on accounts that are trusted more widely than a move needs.** The dry run shows a WARN when the computer account of this host or of a node is already trusted for delegation to any service (unconstrained). The wizard leaves that as it is. A move does not need it: review it.

**An account in Protected Users.** Look at the account you sign in with. If it is marked "sensitive and cannot be delegated", or is a member of the group Protected Users, Active Directory never lets a server act for it. Such an account can make this link. But a move that it starts from a third computer fails to sign in. Phase 2 shows a WARN about it, and so does check 10 of the readiness list. Start moves while you are signed in on the source server, or with another account.

### Another account for the changes

The person who runs the wizard is often not the person who may change Active Directory. Step 2.2a finds that out before anything is written. It reads what your account may write on the computer account of this server and of each node.

The step also validates the rights of your account on the nodes that the moves of phase 5 need (a Kerberos session to every node, administrator of every node, reading Hyper-V there). A right that is missing does not stop the link: the step says it with a WARN line, so that you know it now and not at the first move.

There are three ways to make the changes:

1. **Your own account, when it was validated.** The step asks nothing, and the changes are made as your account.
2. **Another account, signed in at the console.** The step says on which computer accounts your account may not write, and asks how the changes shall be made. With the first answer it asks for another account: `Account for the changes (DOMAIN\name; Enter = none)`, then its password. A domain administrator types both at the console.
3. **The commands file.** With the second answer the wizard saves the changes as commands in `HyperV-Node.delegation-commands.txt` and writes nothing itself. A domain administrator runs them elsewhere, in PowerShell with the ActiveDirectory module. Then press Enter at the wizard: it reads every account back from Active Directory. When every change is there, the account steps show as SKIP with the reason, and the phase goes on with the tickets and the proof. When something is not there yet, the wizard says what, and asks again. The answer `s` stops there: the phase ends as not complete, and you choose phase 2 again after the commands ran.

About the second way:

- **The password and the sign-in.** The password is not shown and not saved. The wizard signs in to the domain controller with it before anything is written. A sign-in that does not work is said and asked once more: two tries at most, because a wrong password counts towards the lockout of that account. Only the changes of steps 2.3 and 2.4 are made as that account. The wizard itself stays signed in as you, and the record of each change names the account that wrote it.
- **No way is chosen, or no other account is named.** The step is FAIL, nothing is written, and the commands for a domain administrator are saved (see below).

One right the step cannot read: "Enable computer and user accounts to be trusted for delegation". A policy on the domain controllers gives it, by default to the domain's Administrators, Domain Admins and Enterprise Admins. For an account that is in none of these groups the step prints a WARN and goes on: the write itself shows whether the right is there.

### When Active Directory refuses

If your account may not change the computer account, Active Directory refuses. The step is FAIL, the phase ends with exit code 3, and the message says:

- the reason Active Directory gave, and that Domain Admins may set delegation
- that a "referral" means that the domain controller that answered holds no writable copy of the account, if the reason says so
- where the commands for a domain administrator are saved

At the console the step can be tried again at once: answer `r` to the question under the FAIL line. The wizard then asks for another account first, and writes that change again as that account. Enter stops there, and the phase ends as described here.

The wizard saves them in `HyperV-Node.delegation-commands.txt` next to the script. The file holds only the changes that are still open. Every account that was written before the refusal is not in it. Its top says when it was saved, on which host, for which cluster, and which nodes confirmed themselves in that run. It looks like this:

```
# Constrained delegation for Hyper-V live migration between HV-NODE-01 and the cluster AZL-OLD, both ways.
# Saved 2026-12-08 09:41 on HV-NODE-01 by phase 2, for the cluster AZL-OLD.
# The nodes that confirmed themselves in that run as nodes of AZL-OLD: AZL-N1, AZL-N2, AZL-N3.
# These commands hold for that run only: a later run of phase 2 sets this file aside as a file that ends in .old. Never run that one.
# Run in PowerShell with the ActiveDirectory module (a domain controller has it), as a member of Domain Admins.
# Read every line first: each one names the computer account it changes and the names it adds.

Set-ADComputer -Identity 'HV-NODE-01$' -Add @{ 'msDS-AllowedToDelegateTo' = 'cifs/AZL-N1', 'cifs/azl-n1.corp.example', ... }
Set-ADAccountControl -Identity 'HV-NODE-01$' -TrustedToAuthForDelegation $true
...
# Then, on HV-NODE-01: start Setup-HyperVNode.ps1 and choose phase 2 again.
# It reads every account back, refreshes the Kerberos tickets of that host and checks each node.
```

1. Give the file to a domain administrator. They read each line first (the file says so at its top), and then run the commands in a PowerShell window that has the ActiveDirectory module. Every line names the computer account it changes and the names it adds.
2. On this server start the wizard and choose phase 2 again.
3. Phase 2 reads every account. It sees that the delegation is set, refreshes the Kerberos tickets of this host (step 2.5) and checks every node.

The file holds for the run that saved it only. The next run of phase 2 sets it aside when that run has checked the cluster and reaches its dry run, and also when the check of the cluster refuses the link: the file is renamed to `HyperV-Node.delegation-commands.txt.old` (an older `.old` file is replaced), and an INFO line says so. Never run a file that ends in `.old`: the cluster may have changed since. When Active Directory refuses again, the run saves a new file.

Because the domain administrator made the changes, the wizard has no record of them. For the undo, keep the commands file: its lines say exactly what was added, and a `Set-ADAccountControl ... $true` line means that "any authentication protocol" was off before. Copy it to a safe place before you choose phase 2 again: that run renames it to `.old`, and a later run replaces that `.old` file.

### What phase 2 never does

It changes no cluster node. What a node itself still needs is shown as a WARN, with the fix, or as a FAIL for the one finding that stops a move with that node (live migration is off):

- a node that does not answer on TCP 6600 or 445 from this host. This matters only for a move from this host back to the cluster.
- a node on which live migration is off (FAIL: it sends no VMs until the cluster's administrator turns it on)
- a node that signs in to live migration with CredSSP: a move from it works only when started while signed in on that node. For a move started from elsewhere the cluster's administrator sets Kerberos there.
- a node that does not run VMs of the configuration version you chose, or has no virtual switch with the name of your switch

On Azure Local the live-migration networks belong to the cluster (Network ATC): its administrator changes them.

Phase 2 also stops with a message when this server is itself a node of the cluster (in the first answer or in the list that the cluster gave itself), when you are signed in with a local account, or when the computer account of a node is not in the domain of this server.

### The end of phase 2

Step 2.6 prints a table, one line for each account:

```
Account    May delegate to  Any protocol
-------    ---------------  ------------
HV-NODE-01 12 of 12 name(s) yes
AZL-N1     4 of 4 name(s)   yes
```

It then prints a PASS, WARN or FAIL line for each node. When all is set, it says "constrained delegation is set both ways for all 3 node(s)". With a node left out it says "constrained delegation is set both ways for 2 of 3 node(s); left out: AZL-N3 (a node that could not be asked gets nothing written)". Then the closing lines depend on step 2.6:

- Every node is PASS: "OK  Phase 2 is complete: this host and the cluster can move VMs to each other. No cluster node was changed."
- An account is still to change (a step was declined): "WARN  Phase 2 is not complete: some accounts are still to change. Choose phase 2 again when you are ready." A node was left out: the WARN line "Phase 2 is not complete for ..." (see above). Neither prints a "Phase 2 is complete" line, and the exit code is 1.
- A node has a WARN or a FAIL in 2.6: "OK  Phase 2 is complete: constrained delegation is set both ways. No cluster node was changed." and "WARN  Not every node is ready on its own side: AZL-N2 (the lines of step 2.6 say what). The cluster's administrator changes that; this wizard never changes a cluster node." The exit code is 0 in these two cases.

The exit codes are 0 (complete), 1 (not complete, for example an account was skipped or a node was left out: see the FAIL or WARN line), 2 (stopped by you) and 3 (a step failed).
