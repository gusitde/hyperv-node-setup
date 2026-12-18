# What Microsoft's pages ask of a top-of-rack switch that carries the storage of Azure Local, copied here with the
# day each was read, so that the wizard can write them into the switch report on a server that reaches no page.
# The pages change: before a deployment compare this with the pages themselves.
#   Requirements: learn.microsoft.com, Azure Local, "Physical network requirements" (the standards, the LLDP parts,
#                 the list of switches that their makers tested)
#   Settings:     github.com/Azure/AzureLocal-Supportability, TSG/Networking/Top-Of-Rack-Switch:
#                 Reference-TOR-QOS-Policy-Configuration.md and Reference-TOR-Disaggregated-Switched-Storage.md
# Storage and Cluster: the priority (CoS) of the traffic and its share of a port in percent. The cluster heartbeat
# gets ShareFast at FastFrom Gbps or more, else ShareSlow. Vlans: the storage VLANs that Azure Local uses unless the
# plan names others. Dell: the Dell switches of Microsoft's list, each with the system it runs, its first version,
# and the pattern by which a model of the row is known in what a switch says of itself.
@{
    Read      = '18 December 2026'
    Updated   = '23 November 2026'
    FrameSize = 9216
    Storage   = @{ Priority = 3; Share = 50; Vlans = @(711, 712) }
    Cluster   = @{ Priority = 7; ShareFast = 1; ShareSlow = 2; FastFrom = 25 }
    Dell      = @(
        @{ Models = 'S41xx series'; System = 'SmartFabric OS10'; From = '10.5.4'; Pattern = 'S41\d\d' },
        @{ Models = 'S52xx series'; System = 'SmartFabric OS10'; From = '10.5.4'; Pattern = 'S52\d\d' },
        @{ Models = 'S54xx series'; System = 'SmartFabric OS10'; From = '10.5.4'; Pattern = 'S54\d\d' },
        @{ Models = 'S4348T, S4348F, S5212F, S5224F'; System = 'SONiC'; From = '4.6.0'; Pattern = 'S4348[TF]|S5212F|S5224F' },
        @{ Models = 'S5232F, S5248F, S5296F, S5448F, Z9432F, Z9664F'; System = 'SONiC'; From = '4.5.0'; Pattern = 'S5232F|S5248F|S5296F|S5448F|Z9432F|Z9664F' }
    )
}
