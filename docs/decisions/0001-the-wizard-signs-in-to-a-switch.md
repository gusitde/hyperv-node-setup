# Decision 1: the wizard may sign in to a switch, in one optional task

- Status: accepted on 22 December 2026, on the word of the owner of the project. Not proven on a real switch yet.
- Where: chapter 2, step 13, task 13.7 (`AzureLocalCluster/Switch/`).
- Scenarios: S-SWRD-1 (the read changes nothing), S-SWCFG-1 (only lines of the storage ports and their VLAN, after
  the typed name), S-SWCFG-2 (a setting of the switch as a whole is never sent). Proposed with the code: S-SWCFG-3 (a
  port that also carries something else gets no line).

## The question

Task 13.6 writes what a storage port needs, and task 13.5 hears by LLDP a part of what a port has. Neither can say
that a port is set as it should be: a switch does not say everything by LLDP, and a server that is not a member of a
cluster yet cannot tell a missing VLAN from a wrong cable. Until now the wizard signed in to no switch, and a person
compared the page with the switch by hand. Should the wizard read the switch itself, and may it set what is missing?

## The decision

1. **It reads, in a task that is optional.** Task 13.7 asks first. A no leaves it out, and no other task waits for it.
2. **It may set the lines of the two storage ports and their VLAN, and nothing else**, after the name of the switch
   was typed. It saves what the switch showed, sends, reads again, and takes back what did not hold.
3. **It never sets the switch as a whole** (a policy, a class, a map, "system qos"), takes no VLAN off a port and no
   port out of a port channel, and saves nothing for the next start of the switch. Those are named in a file for the
   people of the network.
4. **It speaks through the OpenSSH client of Windows** (`ssh.exe`), started in one file. ssh shows the fingerprint of
   the switch, asks whether it is the right one, and asks the password itself.

## Why this way, and what was left out

| Way | Why not |
|---|---|
| The REST interface of the switch (RESTCONF) | It must be switched on first, on the switch as a whole, and a password would pass through the wizard. |
| A PowerShell module or another program for SSH | One more thing to download and to trust on a server that is being built. The OpenSSH client is a part of Windows. |
| Only the page, as before | A person compares about a dozen lines per port by hand, on two switches. This stays the way for every switch that is not a Dell switch with SmartFabric OS10. |
| Let the wizard set the policies too | They hold for every port of the switch. Other systems use it, and the wizard cannot see what they need. |

## What follows from it

- The wizard never holds a password of a switch. It cannot sign in a second time by itself: ssh asks at each sign-in.
- The identity of each switch is kept next to the script. A switch that answers with another one is refused by ssh.
- What was sent holds until the switch restarts. The people of the network save it when they agree.
- The forms of the lines come from Dell's OS10 User Guide. Until the task has run on a real switch, its page says so.
