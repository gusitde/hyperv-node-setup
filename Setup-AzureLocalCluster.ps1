#Requires -Version 5.1

<#
.SYNOPSIS
    Chapter 2 of the kit: free one node of the old cluster, build the new Azure Local cluster on it, and
    bring the other nodes over. In this version a step can still have tasks that are a DRY RUN: such a task
    is shown and asked exactly as it will be, and changes nothing. The eight tasks of step 7 are real: 7.1, the tools
    of this server, installs the missing PowerShell modules of Microsoft and Windows features after your
    yes; 7.2, who and where, signs in to Azure for this window, lets you choose the subscription, the
    resource group and the place in Active Directory from lists, and writes the parameters file; 7.3, the
    Azure subscription, reads whether that subscription is ready for a new Azure Local system; 7.4, the
    rights of the Azure account, reads whether the person who does the work holds the roles of a deployment;
    7.5, the rights of the Active Directory account, reads whether that person may make units in the place
    that was named; 7.6, its rights on the servers, asks which cluster is the old one and reads that the
    account is an administrator of this server and of every node of it, and may manage the cluster; 7.7,
    the other requirements, reads that the tools of the work are here, that this server reaches the nodes,
    the iDRACs and the addresses of Azure, that its clock agrees with the time servers, and that the install
    image is there; 7.8, the result, writes what the step read as the page HyperV-Node.rights.html.
    The eight tasks of step 8 are real too. Four only read: 8.1 reads the two accounts of the person who does
    the work again, 8.2 reads what the administrator at the console may give, 8.3 lists what the step is
    about to give and writes it as the page HyperV-Node.rights-to-give.html, and 8.8 shows the record of
    what was given and reads every right in Azure and in Active Directory again. Two change Azure, each
    after its own question: 8.4 registers the resource providers that are missing and makes the resource
    group when it is not there; 8.5 gives the account of the person who does the work the roles of a
    deployment that it does not hold, on that resource group, after the sign-in name of the account was
    typed, and reads every role back. One changes Active Directory: 8.6 gives the account of that person
    the right to make units in the place that was named, as one entry for that place only, after its sign-in
    name was typed, and reads it back from the access list. One changes the servers: 8.7 makes that account
    a member of the group Administrators of this server and of each node of the old cluster where it is not
    one yet, and gives it full control of that cluster when no entry gives it that, after its sign-in name
    was typed, and reads every right back. What they make and give is noted at once in the file
    HyperV-Node.rights-given.json next to the script.
    The four tasks of step 9 are real: 9.1, what is known already, reads from this server and from the parameters
    file what is not to be typed (the domain, the network, the DNS servers, the time zone, the answers of task
    7.2); 9.2, the questions, asks the parameters of the new cluster, each value once, with a value in [ ]
    where one was read, and writes them into the parameters file; 9.3, check the values, reads each parameter
    against Active Directory, DNS, the network and Azure: the names and the addresses are free; 9.4, the
    parameters page, writes the values and what 9.3 read of them as the page HyperV-Node.newcluster.html.
    All four change no server, no directory and no cloud.
    The five tasks of step 10 are real, and they change no server: 10.1, read both sides, asks which cluster
    is the old one and which of its nodes is freed first, and reads every node with its VMs, this server with
    its data volume, and the server that starts the new cluster (server 1 of the parameters) with its data
    drives; 10.2, gate A, places every running VM of that node on another node, as step 11 does; 10.3, gate
    B, holds every VM of the old cluster against this server and the first server of the new cluster together
    (memory, virtual processors and disk space) and places each VM whole on one of the two; 10.4 holds the
    data drives of the first server against Microsoft's rule for a system of one machine; 10.5, the plan
    page, writes where 10.3 placed each VM and in which wave it moves as the page HyperV-Node.plan.html:
    wave 1 is the VMs that go to the new cluster, wave 2 those that go to the loaner, each wave the largest
    first, and from wave 3 on each domain controller alone, last. The page carries every line of 10.2 to
    10.4; a VM has a wave only when 10.3 placed every VM and the directory named the domain controllers. A
    sum that does not fit stops nothing in this step: the step that depends on it judges it again before it
    changes anything.
    The six tasks of step 11 are real. 11.1, the check, reads the cluster and every node and judges five
    lines: every node is up, the storage is healthy, the other nodes hold the cluster, every running VM of
    the node fits on another node, and every VM can move while it runs; a line that is missing ends the step
    there. 11.2 writes the record of what is on the node. 11.3 pauses the node with drain, after the name of
    the node was typed: the cluster moves its VMs while they run. 11.4 takes the node out of the VM placement
    of Azure Local. 11.5 reads every VM of the record where it runs now. 11.6 is the way back: when the step
    is chosen again for a node that it paused, it resumes the node after its name was typed, brings its VMs
    home, puts it into the VM placement again, and waits for the storage; a node that somebody else had
    paused is resumed without moving anything. The node stays a member of its cluster, paused: Microsoft
    takes no node out of an Azure Local system.
    The three tasks of step 12 are real, and they change no server. 12.1 reads that the node that step 11
    paused is still paused, owns no VM and no role that a drain moves, is out of the VM placement, that the
    other nodes hold the cluster, and that every volume is online; a line that is missing ends the step
    there. 12.2 reads the service tag of the node, finds the server of the plan that carries it, and writes
    into the parameters file under which name that server is reached today. 12.3 says what stays in the old
    cluster until step 17.
    The seven tasks of step 13 are real, and none of them erases anything: the data drives are cleared after
    the install (task 14.7). A node of a running cluster is prepared only when this wizard paused it (step 11). Four only read:
    13.1, the server, reads the server that becomes a node through a remote session and proves by its service
    tag that it is the server that was meant; 13.2, the
    hardware, reads UEFI, Secure Boot, the TPM and virtualization there; 13.3, the readiness check, runs
    Microsoft's own checker for the hardware against it; 13.4, the way to Azure, is the firewall test: it tries
    from that server every address of Microsoft's list for the region and of the maker's list on its port,
    runs Microsoft's checker for the connections, and reads the names of Azure Arc, the time source, the proxy
    and the ports to the other server of the start. The wizard sets no firewall: it says what is closed.
    The fifth, 13.5, cables and switch, asks first: after a yes it switches LLDP on for the network ports of
    that server for a minute, reads what each port hears (the switch, or the server, at the other end of the
    cable, and what a switch says of frame size and priority flow control), and switches it off again where it
    was off. It signs in to no switch. The sixth, 13.6, the reports, writes what the tasks of the run read as
    pages next to the script: the readiness report, the firewall report, and the report on the switch and
    cables when that part was read. It reads no server and changes none. The seventh, 13.7, is optional, and only
    for storage through Dell switches with SmartFabric OS10: after a yes it signs in to the switches of the two
    storage ports with the OpenSSH client of Windows and reads what they have for these ports. It sends lines of
    these ports and their storage VLAN only after the name of the switch was typed, and never a setting of the
    switch as a whole. It has not run against a real switch yet.
    All nine tasks of step 14 are real. The first two only read: 14.1, the iDRAC, shows the certificate of the iDRAC of
    the server that is installed, proves by the service tag that it is that server's, and signs in with the
    account that is typed (the password is not shown, not logged and not saved; the step signs out at its
    end); 14.2, the settings of the server, reads UEFI, Secure Boot, the TPM and virtualization through the
    iDRAC, and the boot card (BOSS, of any kind): its two drives must be a mirror (RAID 1) that is whole. It
    also reads the firmware of every part, keeps the list in the file HyperV-Node.firmware.json, and compares
    the servers that start the cluster together: a part with another firmware on each is said with both.
    The next three change the server that is installed, each after its own question: 14.3 asks its old system
    to shut down, through the iDRAC, after the service tag of the server was typed (a server that still has
    VMs, or a node that this wizard has not paused, is never shut down, and a system is never forced; a
    server is switched off hard only when this wizard's own install on it began within the last day, had
    cleaned its old system, and has not ended); 14.4
    builds the install image of the server (Microsoft's image with an answer file that names the boot mirror
    and a script in its installer that proves and cleans that disk before Windows Setup: the install can
    land only on the boot mirror), asks the password of the local administrator of the new system twice, and
    offers the image to the iDRAC as its virtual drive, over one port of this server that is opened for the
    iDRAC and the new address alone; 14.5 starts the server once from that drive after its service tag was
    typed, watches the install from outside with a picture of the server's screen every minute, and ends
    when the new system calls under its planned name. When the step ends, however it ends, the image is
    deleted, the port is closed, and the virtual drive is empty again.
    The last four work in the new system, over its remote management, as its local administrator, and each
    proves the server first by its service tag: 14.6 sets the first settings (Windows Update locked, remote
    management encrypted only, the time sources that you name); 14.7 clears the data drives of the server
    after its service tag was typed (never the disk of the system, and nothing unless the system was just
    installed; for a node that this wizard paused, only while every volume of its old cluster is online on
    the other nodes); 14.8 reads the new system and judges it in seven lines, names every device that has
    no driver and shows the driver of every network adapter and of the Intel chipset, writes them as the
    drivers report next to the script (it installs no driver: it points to the maker's page for Azure
    Local); 14.9 lets it register itself
    with Azure Arc by Microsoft's own command, with the sign-in of this window, waits until the server says
    that it succeeded, and reads in Azure that the machine is connected. Chosen again after an install,
    the step leaves the tasks that install the server out while its new system answers.
    All six tasks of step 15 are real: 15.1 lets Microsoft's own tool make the unit of the new cluster and its
    deployment account in Active Directory, with the password you type twice, and reads them back; 15.2 makes
    the vault, writes its two secrets and gives the four roles of a deployment in Azure, and for two servers
    the storage account of the witness with its key as the third secret, after it proved the password of the
    local administrator on every server, and reads all of it back; 15.3 asks which ports of the servers the
    cluster uses, reads that all a deployment needs is there, and lets Azure validate the plan, showing each
    part as Azure reports it; 15.4 sends the validated settings unchanged in deploy mode,
    on the typed name of the cluster, and watches the deployment: Azure works alone, the window may be
    closed, and the task finds the deployment again; 15.5 reads the formed cluster in seven lines, in Azure
    and on the server, and the witness of two servers in an eighth; 15.6 reads its volume for the workloads
    and its switch for the VMs, and keeps both in the parameters file. A cluster is formed from one server or
    from two.
    All four tasks of step 16 are real. It moves VMs from Azure Local to Azure Local: once step 15 has formed
    the new cluster, the workloads of the old cluster move to it. It works between any two Azure Local
    systems, in the way of chapter 1: scan both sides, write the report, then move. 16.1 installs the cluster
    commands on this server when they are missing, after your yes. 16.2, the scan, asks which cluster the VMs
    leave and which cluster takes them, reads both from this server without a remote session, lets the place
    be chosen by number (a node and a workload volume), and judges every VM against that place. 16.3 writes
    what the scan read as the page HyperV-Node.cluster-move.html. 16.4 lets you mark the VMs and moves them
    one at a time, by copy: each VM is checked, taken out of the care of the cluster it leaves, shut down,
    copied straight to the other cluster with every copy compared by its SHA-256, registered there with the
    same identity, put under the care of that cluster, and read back there alone. Its entry goes into the
    record HyperV-Node.cluster-moves.json before anything is changed for it; a copy that fails is removed,
    and the VM is started again where it was.
    Four tasks of step 17 are real, and they only read. 17.1, the check, proves in twelve lines that nobody
    needs the old cluster any more; a line that does not hold stops the step. 17.2 reads what is still stored
    on the servers of the old cluster, and asks whether there is a backup of it. 17.3 lists what the cluster
    leaves in Azure, in Active Directory and in the DNS, each with who takes it away. 17.9 looks for all of it
    again and writes the page HyperV-Node.takedown.html. The tasks that take something away, 17.4 to 17.8, are
    a dry run.
    Three tasks of step 18 are real, and they only read. 18.1, the cluster, asks which cluster gets a new server,
    finds one of its nodes, and reads the cluster through a remote session to that node: its nodes, the
    version of its system, where it lives in Azure, its networks, its storage and its witness. It judges six
    lines, one of them Microsoft's rule that a cluster of two nodes or more whose storage is cabled server to
    server takes no node, and shows what a new server must match. 18.2, the new server, asks which server of
    the parameters joins, reads its new system, and compares it with the cluster and with one of its nodes in
    ten lines: the version, that it is in no cluster and no domain, the data drives, the ports, the ports for
    storage, the address, the name and time servers, the way between the two, Azure Arc, and Active Directory.
    18.7, the storage, waits until the storage is at rest after a join and names every volume that does not
    have its copies on different servers. The rights in Azure for the new server (18.3) and its storage network
    (18.4) are left out of this version until a run on real servers has shown them; the witness, the join itself
    and the last look (18.5, 18.6, 18.8) are a dry run: this version joins no server.
    A new cluster that was built without this wizard, in the portal of Azure for example, is read by the
    catch-up: the letter C on the first page of Setup-HyperVNode.ps1. It takes the real names and addresses into
    the parameters file after your yes, marks the steps whose work it finds done, and shows what is left.

.DESCRIPTION
    Run it on the loaner, the server on which Setup-HyperVNode.ps1 runs, in Windows PowerShell 5.1 as
    Administrator, from the unzipped folder (the folders HyperVNode and AzureLocalCluster must be next to this
    file). Every step of chapter 2 works from the loaner: on the old cluster through its link, on a server
    that becomes a node through a remote session or through its iDRAC:

        .\Setup-AzureLocalCluster.ps1

    THE PAGE lists the steps of chapter 2. You choose by number; Enter never starts a step:
       7  Step 7 - Check the requirements
       8  Step 8 - Give the rights
       9  Step 9 - Set the parameters
      10  Step 10 - Check the plan
      11  Step 11 - Pause one node
      12  Step 12 - Hand over the paused node
      13  Step 13 - Check a server
      14  Step 14 - Install a server
      15  Step 15 - Form the cluster
      16  Step 16 - Move VMs to Azure Local
      17  Step 17 - Take down the old cluster
      18  Step 18 - Add a server
       X  Exit
    Each line of the page also says how the last run of its step ended. A step that is chosen says first what it
    is for, where it runs and what kind of change it makes.

    THE NAMES. A chapter has steps, and a step has tasks. The steps are numbered straight through: chapter 1
    is the steps 1 to 6, chapter 2 the steps 7 to 18. A task carries the number of its step: task 14.3 is the
    third task of step 14.

    WHAT A DRY RUN IS. It is said of a task, not of a step: a step names in its first lines the task
    that is real. A step shows what it is for, then the list of its tasks, then each task as the real
    run will show it: what it does, why, what it can cost, and the command behind it. A task that will change
    something asks its question, with the typed word where the real run asks for one. Then the task says that
    nothing was changed and what it will have to read back before it may say done. Its row in the results
    table reads DRY. A dry task touches no server, no directory and no cloud. The names and figures in its
    texts are examples.

    The run is logged next to the script, like a run of Setup-HyperVNode.ps1.

.PARAMETER Step
    Shows one step (7 to 18) and ends, without the page. A task of a step is real (it does its work, after
    its own question where it changes something) or a dry run (it is shown and asked as it will be, and
    changes nothing). The head of every step says which of its tasks are real, and the synopsis above
    names them. In a session that cannot ask, the questions are named and not asked, and a task that would
    install, sign in or change something is left out; so is a task that reads with the sign-in of such a
    task (7.3, 7.4, and the tasks of step 8).

.PARAMETER Entry
    The name and the numbers that -Step had before the steps were numbered straight through: -Entry 20 to 28 is
    -Step 7 to 15 (-Entry 27 is -Step 14), -Entry 29 is -Step 18 (Add a server), and -Entry 30 is -Step 17. It
    still works. -Step wins when both are given.

.EXAMPLE
    .\Setup-AzureLocalCluster.ps1
    The page of chapter 2.

.EXAMPLE
    .\Setup-AzureLocalCluster.ps1 -Step 13
    Step 13 alone, Check a server, without the page.
#>
[CmdletBinding()]
param(
    [ValidateRange(7, 18)]
    [int]$Step,
    [ValidateRange(20, 30)]
    [int]$Entry
)

# This file only starts the run. The work is in the module next to it, the folder AzureLocalCluster, which
# loads the shared pieces of the kit from the folder HyperVNode.
$modulePath = Join-Path (Join-Path $PSScriptRoot 'AzureLocalCluster') 'AzureLocalCluster.psd1'
if (-not (Test-Path -LiteralPath $modulePath -PathType Leaf)) {
    $said = "The folder 'AzureLocalCluster' is not next to this script. Copy the whole unzipped folder to the server, not this file alone."
    Write-Host $said -ForegroundColor Red
    exit 3
}
try { Import-Module -Name $modulePath -Force -DisableNameChecking -ErrorAction Stop }
catch { Write-Host "FAILED: the module AzureLocalCluster could not be loaded: $($_.Exception.Message)" -ForegroundColor Red; exit 3 }
exit (Start-AzureLocalCluster -Bound $PSBoundParameters -ScriptRoot $PSScriptRoot)
