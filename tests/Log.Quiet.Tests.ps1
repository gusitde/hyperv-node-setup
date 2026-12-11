# The look-ups where "not there" is expected are asked quietly, so that the run's log (the transcript) holds no
# TerminatingError line for them: the VM by its id on the side where it is not (Move/Facts.ps1), the cluster under its own
# name at the start of phase 5 (Phases/Move.ps1), and the permissions of a folder that step 1.8 makes later
# (Start/Folder.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    if (-not (Get-Command -Name Get-Cluster -ErrorAction SilentlyContinue)) {
        function global:Get-Cluster { [CmdletBinding()] param([string]$Name) }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Look-ups that expect "not there"' {
    BeforeEach {
        Reset-HV
        $global:HVQuietHere = [guid]'0f0e0d0c-0b0a-4909-8807-060504030201'
    }

    # S-QUIET-1 A look-up that expects "not there" writes no error into the run's log.
    #   Given   a VM that is on one side only, a cluster that does not answer under its own name, and a folder of the test
    #           VM that step 1.8 has not made yet,
    #   When    phase 5 looks for the VM by its id on both sides, asks the cluster under its name, and step 1.8 reads the
    #           owner and the permissions of the folder,
    #   Then    no such look-up is made with -ErrorAction Stop (that is what writes "PS>TerminatingError" into the
    #           transcript), Get-Acl is not run on a path that is not there, and every answer stays what it was,
    #   So that the log of a run shows real faults only, and nobody chases an expected "not there",
    #   As measured by the -ErrorAction of each Get-VM -Id and Get-Cluster call, the count of Get-Acl calls, and the
    #           answers: the VM found on its side and $null on the other, False for the cluster, no owner and no finding.
    It 'S-QUIET-1: the VM by its id, the cluster by its name and a folder not yet made are looked up quietly' {
        Mock Get-VM {
            if ($PesterBoundParameters.ContainsKey('Id') -and "$Id" -ne "$global:HVQuietHere") {
                Write-Error -Message "Hyper-V was unable to find a virtual machine with id '$Id'." -Category ObjectNotFound
                return
            }
            [pscustomobject]@{ VMId = $global:HVQuietHere; Name = 'VM01' }
        }
        (Get-MoveVM -Id "$global:HVQuietHere" -Fqdn 'node1.contoso.test').Name | Should -Be 'VM01'
        Get-MoveVM -Id '1a2b3c4d-5e6f-4a1b-9c2d-3e4f5a6b7c8d' -Fqdn 'node1.contoso.test' | Should -BeNullOrEmpty
        $loud = { $PesterBoundParameters['ErrorAction'] -eq 'Stop' -and $PesterBoundParameters.ContainsKey('Id') }
        Should -Invoke Get-VM -Times 0 -Exactly -ParameterFilter $loud
        Should -Invoke Get-VM -Times 2 -Exactly -ParameterFilter { -not $PesterBoundParameters.ContainsKey('Id') } -Because 'the list decides, a hit too'

        Mock Get-Cluster { Write-Error -Message 'The cluster service is not running on clu01.' -Category ObjectNotFound }
        Test-MoveClusterAnswers -Address 'clu01.contoso.test' | Should -BeFalse
        Should -Invoke Get-Cluster -Times 0 -Exactly -ParameterFilter { $PesterBoundParameters['ErrorAction'] -eq 'Stop' }
        Mock Get-Cluster { [pscustomobject]@{ Name = 'clu01' } }
        Test-MoveClusterAnswers -Address 'clu01.contoso.test' | Should -BeTrue

        Mock Get-Acl { throw "Cannot find path '$LiteralPath' because it does not exist." }
        $later = Join-Path $TestDrive 'Hyper-V\VM01'
        Get-ItemOwner -Path $later | Should -BeNullOrEmpty
        @(Get-ItemTrustFindings -Path $later).Count | Should -Be 0
        Should -Invoke Get-Acl -Times 0 -Exactly
        $null = Get-ItemOwner -Path "$TestDrive"
        Should -Invoke Get-Acl -Times 1 -Exactly -Because 'a folder that is there is still read'
    }
}
