# The scan (phase 3), part 11: what one node says about the cluster's storage, and how far away a computer is: Get-ClusterStorageHealth
# and Get-PathLatency.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:RealLatency = Get-Command -Name Get-PathLatency -CommandType Function
}
AfterAll {
    Remove-Variable -Name HVPings -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Scan: the health of the storage and the latency' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
    }

    Context 'Get-ClusterStorageHealth' {
        It 'unhealthy disks by name, running jobs counted (JobState under 7), unknown when the query fails' {
            $global:HVWorld.VDisks = @([pscustomobject]@{ FriendlyName = 'Vol1'; HealthStatus = 0 },
                [pscustomobject]@{ FriendlyName = 'Vol2'; HealthStatus = 1 })
            $global:HVWorld.StorageJobs = @([pscustomobject]@{ JobState = 4 }, [pscustomobject]@{ JobState = 7 })
            $h = Get-ClusterStorageHealth -Fqdn 'azl-n1.corp.example'
            $h.known | Should -BeTrue; $h.virtualDisks | Should -Be 2; @($h.unhealthy) | Should -Be @('Vol2'); $h.jobs | Should -Be 1
            $global:HVWorld.StorageCimThrow = $true
            (Get-ClusterStorageHealth -Fqdn 'azl-n1.corp.example').known | Should -BeFalse
        }
        It 'a healthy cluster: no unhealthy disk, no job' {
            $h = Get-ClusterStorageHealth -Fqdn 'azl-n1.corp.example'
            $h.known | Should -BeTrue; $h.virtualDisks | Should -Be 1; @($h.unhealthy).Count | Should -Be 0; $h.jobs | Should -Be 0
        }
        It 'the record keeps its keys in order, also when it is unknown' {
            $global:HVWorld.StorageCimThrow = $true
            $h = Get-ClusterStorageHealth -Fqdn 'azl-n1.corp.example'
            @($h.Keys) -join ',' | Should -Be 'known,virtualDisks,unhealthy,jobs,error'
        }
        It 'the node is asked in the storage namespace' {
            $null = Get-ClusterStorageHealth -Fqdn 'azl-n2.corp.example'
            Should -Invoke Get-CimInstance -ParameterFilter {
                $ClassName -eq 'MSFT_VirtualDisk' -and $ComputerName -eq 'azl-n2.corp.example' -and $Namespace -eq 'root\Microsoft\Windows\Storage'
            }
        }
    }

    Context 'Get-PathLatency' {
        BeforeEach {
            $global:HVPings = New-Object System.Collections.Queue
            Mock New-Object {
                $ping = [pscustomobject]@{}
                $ping | Add-Member -MemberType ScriptMethod -Name Send -Value {
                    param($name, $ms)
                    $next = $global:HVPings.Dequeue()
                    return [pscustomobject]@{ Status = $next[0]; RoundtripTime = $next[1] }
                }
                return $ping
            } -ParameterFilter { $TypeName -eq 'System.Net.NetworkInformation.Ping' }
            $script:Ping = { param($Pairs) foreach ($p in $Pairs) { $global:HVPings.Enqueue($p) }; & $script:RealLatency -ComputerName 'azl-n1.corp.example' }
        }
        It 'the mean of four pings in milliseconds, to one decimal' {
            & $script:Ping @(@('Success', 1), @('Success', 2), @('Success', 4), @('Success', 8)) | Should -Be 3.8
        }
        It 'only the pings that were answered count' {
            & $script:Ping @(@('TimedOut', 0), @('Success', 10), @('Success', 20), @('Success', 30)) | Should -Be 20
        }
        It 'no ping answered: $null' {
            & $script:Ping @(@('TimedOut', 0), @('TimedOut', 0), @('TimedOut', 0), @('TimedOut', 0)) | Should -BeNullOrEmpty
        }
        It 'a ping that throws (nobody to answer): $null' {
            & $script:RealLatency -ComputerName 'azl-n1.corp.example' | Should -BeNullOrEmpty
        }
    }
}
