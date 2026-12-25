# A command of Microsoft that a person types on a node. It works at the console of that node alone, under the account that formed the
# cluster, so the wizard shows it and never sends it. It is shown as one block that first asks the computer for the name of its
# cluster: an old cluster next to the new one can know the same commands and take the same sign-in, and lines that are typed one by
# one would go on after an error.

# The lines of the block, for the cluster of that name.
function Get-JoinBlock {
    param([string]$Cluster, [string[]]$Lines)
    "if ((Get-Cluster).Name -eq $(ConvertTo-QuotedLiteral $Cluster)) {"
    foreach ($line in $Lines) { "    $line" }
    "} else { 'WRONG CLUSTER, nothing was done' }"
}

# Says who types where, and shows the block. A line of it is never broken: it is typed as it stands.
function Write-JoinBlock {
    param($Cluster, [string[]]$Lines)
    $account = "$((Read-ChapterTwoParameters).cluster.deploymentAccount)"
    $who = 'the deployment account of the cluster'
    if ($account) { $who = "the deployment account ($account)" }
    $text = "Sign in at the iDRAC console of $(Get-JoinNodeName -Cluster $Cluster) with $who, open PowerShell there as administrator, and type:"
    Write-ChapterTwoWrapped -Status 'INFO' -Text $text
    Write-Host ''
    foreach ($line in @(Get-JoinBlock -Cluster "$($Cluster.Name)" -Lines $Lines)) {
        Write-Host ('        ' + (ConvertTo-ShownText $line)) -ForegroundColor DarkCyan
        Write-DetailLog -Kind 'LINE' -Text $line
    }
    Write-Host ''
}

# The node that task 18.1 read, by the first part of its name.
function Get-JoinNodeName {
    param($Cluster)
    return ("$($Cluster.Node)" -split '\.')[0]
}
