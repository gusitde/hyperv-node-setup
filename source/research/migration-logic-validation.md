# How VMs are assessed, sized, grouped into waves and moved: what the established systems do, and what it means for this wizard

Written 9 December 2026 by the lab session, for whoever reviews or changes phases 3, 4 and 5. It answers one question: is the logic of the wizard's assessment, sizing, waves, move engine and expected stop times in line with what Microsoft, the large migration systems and the research say? Each finding names its source. What could not be checked is said.

## 1. The short answer

| Part of the wizard | Verdict | What changes |
|---|---|---|
| The move itself (phase 5 uses live migration) | **Not valid** between Windows Server and Azure Local. Microsoft does not support it, and Hyper-V refuses it in both directions. | A move by copy with the VM shut down, which is Microsoft's documented manual method. |
| "Which VMs can move" (phase 4) | Valid, but it judges one method only. | One answer per VM and method: live, quick, shut down. |
| Sizing (80 % of memory and disk, 4 virtual processors per logical one, 8 GB for the host) | Defensible and on the careful side. It sizes by what a VM is given, not by what it uses, and says so nowhere. | Say which of the two it is. Add the check that the cluster keeps one node's worth of room when VMs go back. |
| Order of the list (smallest first) | Right for "how many fit". Not a wave plan. | Waves built by the rules of section 5. |
| Move time | Right in principle (size divided by a measured rate). It is a transfer time, not a stop time. | A stop time per VM and method, section 4. |
| Checks before a move | Good, but spread out and not all of Microsoft's list. | One validation step per VM, section 6. |
| Going back onto Azure Local | Only "as a Hyper-V role" is supported by Microsoft today. | The wizard asks, and says plainly what "managed in Azure" costs, section 7. |

## 2. What Microsoft supports between Windows Server and Azure Local

1. **Live migration and Hyper-V Replica are not supported.** Microsoft's article on moving to Azure Stack HCI on new hardware says: "Hyper-V Live Migration and Hyper-V Replica from Windows Server to Azure Stack HCI is not supported. However, Hyper-V replica is valid and supported between HCI systems." [S1] (The article was returned by search on 9 December 2026; its page answered "not found" to a direct read that day, so the quote is from the search engine's copy.)
2. **What the lab saw agrees.** Between Windows Server 2022 and Azure Local 24H2, Hyper-V's own dry run of a move (Compare-VM) fails with error 0x80070032, "The request is not supported", and the receiving side logs event 21092, "VM migration between differing Windows editions is not supported". Both directions, for a VM that runs and for one that is off.
3. **The documented manual method is a copy.** The same article moves the VM files with Robocopy and imports them. Its preparation: take ISO images out of the VMs, note the virtual switch name and use the same name on the destination, bring the VM version up on the source first, and the destination should have at least the capacity of the source [S1]. The sister article gives the import as `Import-VM -Register` and names VM version 5.0 as the lowest that can be migrated [S2].
4. **Import in place keeps the VM's identity.** "Register in-place" uses the files where they are and "retains the virtual machine's ID"; a VM made on a newer Hyper-V cannot be imported to an older one [S3]. The configuration version "represents the compatibility of the virtual machine's configuration, saved state, and snapshot files with the version of Hyper-V" [S4].
5. **The first-party service does not fit a standalone server with local disks.** Azure Catalyst (formerly Azure Migrate) moves Hyper-V VMs to Azure Local in preview. It takes standalone hosts, but: "you can only migrate VMs that have disks attached to the cluster shared volumes (CSV)" and "DAS and SMB shares on source system aren't supported for migrations to Azure Local" [S5]. A temporary Hyper-V server with its own RAID volume is therefore outside it.
6. **System Center VMM** moves offline VMs between such systems and "does export and import under the hood" [S6]. So every Microsoft route that exists for this pair is a copy, not a live move.

## 3. The ways a VM can move, and which apply

VMware HCX is the clearest public taxonomy of move methods [S7], and Hyper-V has the same four kinds under other names.

| Kind | Hyper-V name | What stops | Works between Windows Server and Azure Local |
|---|---|---|---|
| Live | Live migration | Nothing the user notices | No (section 2) |
| Live with a pre-seeded copy | Replication then planned failover (Hyper-V Replica; HCX "bulk", "replication assisted") | A restart, or seconds | No: Replica is not supported for this pair [S1]; Azure Catalyst needs CSV [S5] |
| Quick | Quick migration: the state is saved, moved, restored [S8] | The time to save, move and restore the memory | **Not proven.** A saved state belongs to a configuration version [S4]; whether one saved on Windows Server resumes on Azure Local, and the other way, is not documented. The wizard must find out with the test VM, not from a table. |
| Shut down | Export and import, file copy and import in place | Shut-down, the whole copy, start | **Yes.** Microsoft's documented method [S1] [S2] [S3] |

So the assessment must not say "can move: yes or no". It must say, per VM and per pair of servers, which of live, quick and shut down Hyper-V allows, proven by asking Hyper-V (the dry run for live, a trial with the test VM for quick), and it must fall to the next kind when one is refused.

## 4. What stop time to expect

**Live.** Clark and others define the two times that matter: downtime, "the period during which the service is unavailable", and total migration time. Pre-copy sends memory in rounds, and a VM that dirties pages faster than they can be sent makes the rounds useless: "one should immediately stop and copy". They measured 60 ms to 210 ms of downtime for their workloads, and 32, 16 and 8 seconds for a 512 MB VM whose memory had to go in one piece at 128, 256 and 512 Mbit/s [S9]. Akoush and others found that the link speed and the rate at which pages are dirtied decide both times, and that both act non-linearly [S10] (read in summary only: the paper's file could not be opened here). Use for the wizard: a live move's stop is seconds at most, its total time is the memory divided by the link rate times a factor above one, and a write-heavy VM on a slow link may never converge.

**Quick.** The stop is the time to write the memory to disk, move that file, and read it back: about twice the memory divided by the disk rate, plus the memory divided by the link rate. Older Microsoft material says a VM "with 8GB or 16GB can need up to minutes to be brought into a saved state" [S8].

**Shut down (copy).** No model is needed; it is arithmetic on values the wizard already measures:

    stop = shut-down + (bytes on disk / measured rate) x passes + register + start

Passes is 1 when the copy is checked by size only, 2 when the copy is read back over the network to compare its hash. The measured rate is the one phase 3 already takes with a real file (73 MB/s on the lab's 1 Gbit/s link). For a 40 GB VM that is about 10 minutes for one pass; for the lab's largest VM (1.5 TB) about 6 hours for one pass. This is the number a wave plan needs, and it is the VM's real downtime, which the report does not show today.

## 5. How waves are built

The three public method descriptions agree on the rules [S11] [S12] [S13]:

1. **What moves together.** A group is "a block of servers or applications that should be moved together"; "Applications with a shared database must migrate together" [S12]. Microsoft calls it workloads that "must migrate together to maintain business operations" [S11].
2. **Shared services are not a reason to group.** A dependency on Active Directory "should not be considered when defining move groups because it is a common dependency for all applications" [S12]. For this wizard that means: domain controllers and DNS are never in the same wave as each other, and never all at once.
3. **Order.** "Fail fast. You should start with a few, low-complexity applications"; lower environments first, non-critical before critical, the ones that earn money last [S12]. Microsoft: "lower-risk and representative workloads" early; fixed business deadlines first [S11].
4. **Size.** Waves 1 to 5 hold "less than 10" servers, then grow, and "should not exceed 50 servers in total"; a wave must not need more than the network gives [S12]. "Early waves should remain manageable. Later waves can grow as the process becomes more predictable" [S11].
5. **Each cutover.** "Workload owners should confirm downtime requirements"; each wave needs a "planned migration window", "clear decision authority", rollback criteria, and "readiness validation before execution" [S11].
6. **It is repeated.** "Wave planning is an ongoing process, not a one-off task" [S12].

What this gives the wizard's "Migration suggestion" tab:

- Wave 0 is the proof: the test VM, out and back.
- Wave 1 is a pilot: at most a handful of the smallest VMs that the reader has not marked as critical.
- A wave is filled until one of three limits is reached: the destination's comfortable level (the fit the report already computes), the reader's window (the sum of the stop times of section 4 for the VMs in it), or the size limit of rule 4.
- VMs the reader puts in one group are never split. The page cannot know dependencies; it offers hints only (same VLAN, a common name stem) and the reader decides.
- Domain controllers go one per wave, never the last one of a domain while another is away.
- The reader approves, and the page writes a plan file that phase 5 runs. Phase 5 checks each VM again before it goes (section 6): a plan is a proposal, never an order.

## 6. What to check before a VM goes

From Microsoft's own lists [S1] [S2] [S3] [S5] [S14], as one validation step per VM:

| Check | Why | Source |
|---|---|---|
| No ISO in a DVD drive | Microsoft's preparation list; it also stops a move with 0xC03A0014 | [S1] |
| The destination has a virtual switch of the same name, or one is chosen | A VM is connected again by the name of its switch | [S1] |
| The configuration version is at least 5.0 and one the destination runs; it is never raised by the wizard | A raised version cannot go back, and raising it removes checkpoints | [S2] [S4] |
| No checkpoints, no differencing disks | The copy takes disks that stand alone; an import with a broken chain fails | [S3] |
| No shared disks, no pass-through disks | They have no file to copy | [S14] |
| BitLocker and other encryption inside the VM are known | Microsoft requires them off for its own migration; a virtual TPM's keys do not move with a file copy | [S14] |
| The VM answers (heartbeat) and can be shut down from outside | The stop must be a clean one | [S5] |
| No replication is set up on it, or the reader knows it is lost | "Import of a virtual machine removes any Hyper-V Replica configuration settings" | [S15] |
| Room at the destination for the VM as it can grow, and no VM of the same id or fixed address there | Already checked by phase 5 | wizard |
| A backup exists, in the reader's own words | No system can check this; Microsoft's list asks for it | [S1] |

## 7. Going back onto Azure Local: as a Hyper-V role, or managed in Azure

1. A VM that is copied and imported runs on the cluster as an ordinary Hyper-V VM. Microsoft calls it an unmanaged VM: such VMs "aren't connected to Azure and can't be managed through Azure" [S16].
2. Turning it into a managed one is, in Microsoft's words, not supported: "conversion of an Azure Arc-enabled server or an unmanaged VM to an Azure Local VM isn't supported" [S16].
3. The supported route to a managed VM is Azure Catalyst's replication (section 2, point 5), which a standalone server with local disks cannot use. It can keep an existing Arc resource of the VM [S17].
4. What exists besides: a public-preview interface of Azure Local ("createFromLocal", version 2026-04-01-preview) that registers a running Generation 2 VM in place and replaces its network card, used by a community tool that calls itself unofficial and without product support [S18]; and a manual recipe that builds a new managed VM around the old disk with the Azure CLI [S19].

So the wizard asks at the move back, per wave: **as a Hyper-V role** (Microsoft's documented method, always possible) or **managed in Azure**. For the second it must say that the VM first arrives as a Hyper-V role in either case, and that registering it in Azure afterwards rests on a preview interface that Microsoft does not support today. Whether the wizard does that second step itself is a decision for the owner, not a default in code.

## 8. Sizing rules, one by one

| Rule in the wizard | What the sources say | Verdict |
|---|---|---|
| Sizes by what each VM is given (processors, memory, disk) | Azure Migrate offers both: "as on-premises" and performance-based, where a percentile of measured use (95th in its example) is multiplied by a comfort factor; without history it falls back to what is given [S20] | Valid as "as on-premises". The report should name it, and say that measured use would let more fit. |
| Comfortable up to 80 % of memory and disk | Azure Migrate's comfort factor is a buffer for "seasonal usage, short performance history, and likely increases in future usage" [S20]; Azure Local guidance asks to keep room for repair and growth [S21] | Valid. 80 % is a buffer of the same kind. |
| 4 virtual processors per logical processor | Hyper-V today: "No ratio imposed by Hyper-V" [S22]; Microsoft's older rule: up to 8 supported, "aiming for 4 for best performance" [S23] | Valid as a careful planning value, not a limit. Say so. |
| 8 GB kept for the host | Hyper-V reserves memory for the host by itself; the common rule is 2 GB for a host that does nothing else [S24] | Valid, careful. |
| Smallest VM first | Packing VMs onto hosts is vector bin packing; first fit decreasing and its variants are the standard heuristics [S25] | Right for "how many fit on one host". With one destination there is nothing to pack. It is not an order of moving. |
| The cluster after the VMs come back | "Reserve at least one machine's worth of CPU and memory capacity across the instance for an N+1 design" [S21] | **Missing.** The wizard checks room on one node, not that the cluster still survives a node's loss. |

## 9. What follows for the wizard, in order

1. The probe: in "Prove the path", ask Hyper-V which kinds of move this pair of servers allows, and record the answer per direction.
2. The move by copy (section 2, point 3), with the identity kept (point 4), and the stop time of section 4 shown before the yes.
3. One validation step per VM (section 6).
4. The assessment says per VM: live, quick or shut down, and the stop time for each.
5. The report's "Migration suggestion" tab (section 5), and a plan file that phase 5 runs wave by wave.
6. The question at the move back (section 7) and the N+1 check (section 8).

## 10. Not checked

- Whether a saved state crosses between Windows Server and Azure Local (section 3). To be tried with the test VM.
- The full text of [S1], [S2] and [S10]: read through the search engine's copy or in summary only.
- The preview interface of section 7 was not tried in the lab.

## Sources

- [S1] Microsoft Learn, Migrate to Azure Stack HCI on new hardware: https://learn.microsoft.com/azure-stack/hci/deploy/migrate-cluster-new-hardware
- [S2] Microsoft Learn, Migrate to Azure Local on same hardware: https://learn.microsoft.com/en-us/azure-stack/hci/deploy/migrate-cluster-same-hardware
- [S3] Microsoft Learn, Export and import virtual machines: https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/deploy/export-and-import-virtual-machines
- [S4] Microsoft Learn, Upgrade virtual machine version in Hyper-V: https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/deploy/upgrade-virtual-machine-version-in-hyper-v-on-windows-or-windows-server
- [S5] Microsoft Learn, Review requirements for Hyper-V VM migration to Azure Local (preview): https://learn.microsoft.com/en-us/azure/azure-local/migrate/migrate-hyperv-requirements
- [S6] Microsoft Learn, Options for migrating virtual machines to Azure Local: https://learn.microsoft.com/en-us/azure/azure-local/migrate/migration-options-overview
- [S7] VMware HCX user guide, migration types: https://docs.vmware.com/en/VMware-HCX/4.10/hcx-user-guide/GUID-8A31731C-AA28-4714-9C23-D9E924DBB666.html
- [S8] Microsoft, Hyper-V Quick Migration and VMware Live Migration (2008): https://learn.microsoft.com/en-us/archive/blogs/virtualworld/hyper-v-quick-migration-vmware-live-migration-part-3
- [S9] Clark and others, Live Migration of Virtual Machines, NSDI 2005: https://www.usenix.org/legacy/event/nsdi05/tech/full_papers/clark/clark_html/index.html
- [S10] Akoush and others, Predicting the Performance of Virtual Machine Migration, MASCOTS 2010: https://www.cl.cam.ac.uk/~acr31/pubs/akoush-migration.pdf
- [S11] Microsoft Cloud Adoption Framework, migration roadmap and waves: https://learn.microsoft.com/azure/cloud-adoption-framework/migrate/migration-wave-planning
- [S12] AWS Prescriptive Guidance, defining the wave planning process: https://docs.aws.amazon.com/prescriptive-guidance/latest/large-migration-portfolio-playbook/wave-planning.html
- [S13] Google Cloud Migration Center, plan your migration waves: https://docs.cloud.google.com/migration-center/docs/plan-migration-waves
- [S14] Microsoft Learn, Prerequisites for Hyper-V VM migration to Azure Local (preview): https://learn.microsoft.com/en-us/azure/azure-local/migrate/migrate-hyperv-prerequisites
- [S15] Microsoft, Hyper-V migration options: https://technet.microsoft.com/en-gb/library/dn486792.aspx
- [S16] Microsoft Learn, Compare management capabilities of VMs on Azure Local: https://learn.microsoft.com/en-us/azure/azure-local/concepts/compare-vm-management-capabilities
- [S17] Microsoft Learn, Reuse Azure Arc-enabled server resources when you migrate VMs to Azure Local: https://learn.microsoft.com/en-us/azure/azure-local/migrate/migrate-arc-reuse
- [S18] Community tool, not from Microsoft's product group: https://github.com/osamut/NanchatteHydration
- [S19] Community article: https://hybridcore.ca/posts/adopting-azlocal-vms/
- [S20] Microsoft Learn, Azure VM assessments (how they are calculated): https://learn.microsoft.com/en-us/azure/migrate/concepts-assessment-calculation?view=migrate-classic
- [S21] Microsoft Azure Architecture Center, Azure Local baseline reference architecture: https://learn.microsoft.com/en-us/azure/architecture/hybrid/azure-local-baseline
- [S22] Microsoft Learn, Hyper-V maximum scale limits: https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/maximum-scale-limits
- [S23] Microsoft, Hyper-V VM density, VP:LP ratio, cores and threads: https://learn.microsoft.com/en-us/archive/blogs/puneetvig/hyper-v-vm-density-vplp-ratio-cores-threads
- [S24] Microsoft, Parent memory reserve with dynamic memory: https://learn.microsoft.com/en-us/archive/blogs/virtual_pc_guy/parent-memory-reserve-with-dynamic-memory
- [S25] Panigrahy and others, Heuristics for Vector Bin Packing, Microsoft Research 2011: https://www.microsoft.com/en-us/research/?p=161190
