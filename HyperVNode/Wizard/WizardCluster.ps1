# Way 1, the link with the Azure Local cluster.

# The link with the Azure Local cluster: the name is typed, the cluster must answer and name its
# nodes. An empty answer means no cluster. The first question shows the present name in [brackets]
# (Enter keeps it); a name that does not answer is taken out and asked again. Nobody is asked when
# the settings come from a file (way 2) or when the session cannot ask.
# Returns 0, 1 or 2 like Invoke-Wizard.
function Request-WizardCluster {
    param($Cfg)
    $mayAsk = ((Test-AnswersRun $Cfg) -and (Test-CanAsk))
    $askCluster = ($mayAsk -and $Cfg.Given -notcontains 'ClusterName')
    for ($try = 1; $try -le 3; $try++) {
        if ($askCluster) {
            if ($try -gt 1) { $Cfg.ClusterName = '' }
            $c = Get-WizardCode (Request-Setting $Cfg 'ClusterName' -Force); if ($c) { return $c }
        }
        if (-not $Cfg.ClusterName) { break }
        $found = Find-Cluster -Name $Cfg.ClusterName
        if (-not $found.Error) {
            $nodes = (@($found.Nodes) | ForEach-Object { "$($_.Name) ($($_.State))" }) -join ', '
            Write-Line 'OK' ("Cluster {0} ({1}): {2} node(s): {3}" -f $found.Name, $found.Fqdn, @($found.Nodes).Count, $nodes)
            break
        }
        Write-Line 'WARN' $found.Error
        if ($try -eq 3 -or -not $mayAsk -or (Test-GivenFixed $Cfg 'ClusterName')) { return 1 }
        $askCluster = $true
    }
    return 0
}
