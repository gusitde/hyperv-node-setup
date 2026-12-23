# Decision 1: the wizard may sign in to a switch, in one optional task

- Status: accepted on 22 December 2026, on the word of the owner of the project. Not proven on a real switch yet.
- Where: chapter 2, step 13, task 13.7 (`AzureLocalCluster/Switch/`).
- Scenarios: S-SWRD-1 (the read changes nothing), S-SWCFG-1 (only lines of the storage ports and their VLAN, after
  the typed name), S-SWCFG-2 (a setting of the switch as a whole is never sent). Proposed with the code: S-SWCFG-3 (a
  port that also carries something else gets no line); and, after two independent reviews on the same day, S-SWRD-2 to
  15 (which switch is read, what counts as read, and how it is judged), S-SWCFG-4 to 16 (a send that does not go as
  planned, and the tries after it) and S-SWTALK-1 to 7 (the conversation itself).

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
   port out of a port channel, sets no port that has a line which it does not know or whose untagged frames go to
   another VLAN than the default one of the switch, and saves nothing for the next start of the switch. Those are named
   in a file for the people of the network. Nothing that somebody else set is replaced, but for a frame size that is too
   small: its line back is known.
4. **It speaks through the OpenSSH client of Windows** (`ssh.exe` in the system folder, by its full path, never one that
   the search path finds first), started in one file. ssh shows the fingerprint of the switch, asks whether it is the
   right one, and asks the password itself.
5. **It reads and sets only the switch that the storage port hears.** The address is typed by a person, and two
   switches can have one name. So the switch must name the identity (the chassis id) that it sends by LLDP on that
   port, and it must be the one that task 13.5 heard there.
6. **It talks line by line.** A line is typed only after the switch showed its prompt, and only when the prompt says
   that the switch stands where the line belongs. What got no whole answer is not read, never missing.

## Why this way, and what was left out

| Way | Why not |
|---|---|
| The REST interface of the switch (RESTCONF) | It must be switched on first, on the switch as a whole, and a password would pass through the wizard. |
| A PowerShell module or another program for SSH | One more thing to download and to trust on a server that is being built. The OpenSSH client is a part of Windows. |
| Only the page, as before | A person compares about a dozen lines per port by hand, on two switches. This stays the way for every switch that is not a Dell switch with SmartFabric OS10. |
| Let the wizard set the policies too | They hold for every port of the switch. Other systems use it, and the wizard cannot see what they need. |
| Send all lines at once and read afterwards (the first build of this task) | A line that is refused does not stop the next one. A line that takes a setting off a port, typed outside that port, takes it off the switch. When the connection breaks, nobody knows how far it came. |

## What follows from it

- The wizard never holds a password of a switch. It cannot sign in a second time by itself: ssh asks at each sign-in,
  once for the read and once for the lines.
- When the connection breaks while lines are sent, or a person stops the task with Ctrl+C, the wizard says that lines may
  be left on the switch and fails. A second try reads the switch again and offers what is missing; the file next to the
  script holds the lines that take everything back by hand. Lines that may be left on a switch are named at the end of
  each try, until a read of their port settles it.
- What a policy, a map or a VLAN means is judged along the way that a frame of the storage takes: from its priority to
  its class, its queue and its share. What the task cannot follow reads NOT READ, and nothing is sent to that switch.
- The identity of each switch is kept next to the script. A switch that answers with another one is refused by ssh.
- What was sent holds until the switch restarts. The people of the network save it when they agree.
- The forms of the lines come from Dell's OS10 User Guide, and the forms of the prompt and of a refusal from Dell's
  own tools for OS10. The whole way was run with the ssh.exe of Windows against a made-up switch. Until the task has
  run on a real one, its page says so.
