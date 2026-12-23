# What runs on real servers have shown, for the tasks of steps 16 and 17 that cannot be taken back. A task is left out while a point that
# names it has no date: the wizard then says which point is open, and changes nothing. A person writes the date (Shown, as 2026-12-31)
# and the run that showed it (Run), in a change of this file alone.
# Build is '' in every release. A build for the lab (python tools/build_release.py --lab) says LAB BUILD there: it offers these tasks
# without the dates, says so at the head of every step, and is never given to a customer.
@{
    Build = ''
    Points = @(
        @{ Id = 'L-1'; Tasks = @('16.3', '16.4', '16.5', '16.6', '17.6'); Shown = ''; Run = ''
            Text = 'that a server which step 14 installed joins a cluster that runs, from one node to two and from two to three' }
        @{ Id = 'L-2'; Tasks = @('16.3', '16.4', '16.5', '16.6', '17.6'); Shown = ''; Run = ''
            Text = 'how the four extensions of Azure come onto a server that joins' }
        @{ Id = 'L-3'; Tasks = @('16.4'); Shown = ''; Run = ''
            Text = 'that a cluster of one node gets a storage network while its VMs go on running' }
        @{ Id = 'L-4'; Tasks = @('16.5'); Shown = ''; Run = ''
            Text = 'that the witness is set through the wizard on a cluster of one node, and that its key stands in no log of the node' }
        @{ Id = 'L-5'; Tasks = @('16.6'); Shown = ''; Run = ''
            Text = 'what a node says of a join that runs, that ended well and that failed' }
        @{ Id = 'L-6'; Tasks = @('16.6'); Shown = ''; Run = ''
            Text = 'what a join leaves behind that ends at once, for example after a wrong password' }
        @{ Id = 'L-7'; Tasks = @('16.6'); Shown = ''; Run = ''
            Text = 'how a join that failed goes on' }
        @{ Id = 'L-8'; Tasks = @('17.4', '17.5', '17.6'); Shown = ''; Run = ''
            Text = 'how an old cluster of version 22H2 and one that was deployed from Azure are told apart, on a real cluster of each kind' }
        @{ Id = 'L-9'; Tasks = @('17.4', '17.5', '17.6'); Shown = ''; Run = ''
            Text = 'which roles, open files and sessions a real old cluster shows when nobody uses it any more' }
        @{ Id = 'L-10'; Tasks = @('17.4'); Shown = ''; Run = ''
            Text = 'what the volumes and drives of an old cluster say after it has lost one server' }
        @{ Id = 'L-11'; Tasks = @('17.4', '17.5'); Shown = ''; Run = ''
            Text = 'that an old cluster lets go of a member which was installed anew, and what the end of its registration removes' }
        @{ Id = 'L-12'; Tasks = @('17.6'); Shown = ''; Run = ''
            Text = 'that step 14 takes the first released server from a cluster that runs, and the last one from a cluster whose volumes are offline' }
        @{ Id = 'L-13'; Tasks = @('16.3', '16.4', '16.5', '16.6', '17.4', '17.5', '17.6'); Shown = ''; Run = ''
            Text = 'the whole order on three servers, with a VM that runs all the time' }
    )
}
