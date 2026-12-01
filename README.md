# ☁️ LAB-06 — Azure Virtual Machine Deployment & Management

> **AZ-104 hands-on lab | Azure Compute • Networking • Managed Disks • Recovery • High Availability • Encryption • Infrastructure as Code**
>
> **Status:** ✅ Hands-on exercises completed · 🧹 Azure resource-group deletion submitted (final completion not independently verified) · 📚 Portfolio documentation

## 🎯 Project overview

This lab explored the lifecycle of an Azure Linux virtual machine: provisioning and securing it, attaching persistent storage, resizing compute capacity, testing disk-level recovery, enabling encryption at host, comparing availability options, reviewing Virtual Machine Scale Set (VMSS) configuration, and previewing infrastructure changes with Bicep and Azure Resource Manager What-If.

The focus was not simply to deploy resources, but to **verify configuration changes, identify operational risks, and practice recovery procedures**.

**IaC note:** The companion `Lab06_sanitized_reference.bicep` is an Azure-generated, sanitized **reference export—not a deployable or validated template**. The What-If test used a separate minimal template.

**Scope disclosure:** One Ubuntu VM was deployed and managed. An Availability Set was created but **no VMs were added to it**. Availability Zone and VMSS deployment/scaling options were explored in the portal; **no zonal VM or VMSS was deployed and no live autoscaling test was performed**.

## 🏗️ Architecture

```mermaid
flowchart TB
    Admin["💻 Administrator\nSSH from approved public IP"] -->|"TCP 22, source /32"| NSG["🛡️ NSG: nsg-az104-linux"]
    Internet["🌐 Azure public IP"] --> NIC["🔌 VM network interface"]
    NSG -. "Inbound access policy" .-> NIC
    NIC --> VM["🐧 Ubuntu 24.04 VM\nvm-az104-linux01\nStandard_D4s_v3"]
    subgraph VNET["🌐 vnet-az104-lab — 10.10.0.0/16"]
      SERVERS["snet-servers\n10.10.1.0/24"]
      MGMT["snet-management\n10.10.2.0/24\ncreated; no lab VM deployed"]
    end
    VM --- SERVERS
    VM --> OS["💽 OS disk\n30 GiB, Standard SSD LRS"]
    VM --> DATA["💾 Original data disk — LUN 0\n4 GiB, ext4 mounted /data"]
    VM --> TEMP["⏳ Temporary disk — /mnt\nnonpersistent"]
    DATA --> SNAP["📸 Incremental snapshot\nsnap-az104-linux-data01"]
    SNAP --> RESTORED["♻️ Restored 4 GiB disk — LUN 1\nattached temporarily; validated at /recovery"]
```

> **Diagram note:** This illustrates the *tested architecture and recovery workflow*, not a simultaneously running two-disk production application. The restored disk was detached after validation. The Availability Set and VMSS are intentionally omitted from the deployed architecture diagram because they did not host lab workloads.

### Resource summary

| Component | Configuration / purpose |
| --- | --- |
| Region / resource group | East US 2 · `rg-az104-compute-lab` |
| Linux VM | `vm-az104-linux01` · Ubuntu 24.04 LTS |
| VM size | Started with `Standard_D2s_v3` (2 vCPU / 8 GiB); resized to `Standard_D4s_v3` (4 vCPU / 16 GiB) |
| Virtual network | `vnet-az104-lab` · `10.10.0.0/16` |
| Subnets | `snet-servers` `10.10.1.0/24`; `snet-management` `10.10.2.0/24` |
| Network security | `nsg-az104-linux`; inbound SSH TCP/22 restricted to administrator's `/32` public address |
| OS disk | 30 GiB · Standard SSD LRS · platform-managed encryption keys |
| Data disk | `disk-az104-linux-data01` · 4 GiB · Standard SSD LRS · LUN 0 |
| Snapshot | `snap-az104-linux-data01` · incremental, zone-redundant snapshot |
| Recovery disk | `disk-az104-linux-restored01` · 4 GiB; temporary recovery attachment on LUN 1 |
| Availability Set | `avset-az104-lab`; 2 fault domains / 5 update domains; 0 VM members |
| Host encryption | Enabled after subscription feature registration and VM deallocation |

## ✅ Implementation and verification

### 1. 🐧 Deploy Linux compute and secure SSH

- Provisioned Ubuntu in East US 2 inside the `snet-servers` subnet.
- Used SSH public-key authentication.
- Replaced the broad auto-generated inbound SSH rule with a source-restricted NSG rule allowing TCP/22 only from the administrator's public IPv4 `/32` address.
- Verified SSH connectivity from Windows PowerShell.

**Troubleshooting:** SSH initially refused the private key because its file permissions were too open. Moving the `.pem` key to the local Windows `~/.ssh` directory resolved the access issue. **No private key belongs in this repository.**

```powershell
# Example: local Windows SSH client (replace with your VM's current public IP)
ssh -i "$env:USERPROFILE\.ssh\az104-linux-key.pem" azureadmin@<VM_PUBLIC_IP>
```

**Lesson:** NSG rules control *network access*; SSH keys control *authentication*. Both need to be configured correctly. Broad SSH exposure to `Any` is unnecessary for this administration lab.

### 2. 💾 Attach and persist a Linux managed data disk

- Created and attached a **4 GiB Standard SSD LRS** managed disk at **LUN 0**.
- Initialized a GPT partition, formatted an ext4 filesystem, and mounted it at `/data`.
- Added an `/etc/fstab` entry by **filesystem UUID**, not `/dev/sdX` name, and tested it with `findmnt` and a reboot.
- Wrote `/data/lab-test.txt` containing `AZ-104 managed disk test`.

Representative configuration:

```bash
# Commands used during initial formatting of the NEW, EMPTY disk only.
# Do not rerun on an existing data disk: formatting destroys its contents.
sudo parted /dev/sdc --script mklabel gpt
sudo parted /dev/sdc --script mkpart primary ext4 1MiB 100%
sudo partprobe /dev/sdc
sudo mkfs.ext4 /dev/sdc1

# Mount-point and persistence example
sudo mkdir -p /data
sudo blkid /dev/sdc1
# /etc/fstab: UUID=<DATA_DISK_UUID> /data ext4 defaults,nofail 0 2
sudo findmnt --verify --verbose
```

**Troubleshooting and lesson learned:** Linux `/dev/sdX` names changed across reboot/deallocation/resize. The data filesystem mounted successfully because `/etc/fstab` targeted its stable UUID. The Azure temporary disk at `/mnt` is **not durable storage**; its filesystem UUID changed after VM restart.

**Recorded final validation (post–host-encryption restart):**

```text
sdc       4G
└─sdc1    4G ext4   cb9bb876-f1b8-4001-a77a-3438d3d098c9 /data

$ findmnt /data
/data /dev/sdc1 ext4 rw,relatime

$ cat /data/lab-test.txt
AZ-104 managed disk test
```

### 3. 📈 Resize VM compute

- Stopped/**deallocated** the VM, changed its size from `Standard_D2s_v3` to `Standard_D4s_v3`, and restarted it.
- Used `nproc` and `free -h` to verify the new **4-vCPU / 16-GiB** capacity.
- Rechecked `/data` and its test file to confirm the managed disk survived the resize.

**Lesson:** VM sizing affects compute cost; stopped is not always the same as **Stopped (deallocated)**. Deallocation stops VM compute billing, but attached disks and some network resources can still incur charges.

### 4. 📸 Create an incremental snapshot and recover a file

1. Flushed pending filesystem writes with `sync` and verified the source file.
2. Created `snap-az104-linux-data01` as an **incremental snapshot** of the original data disk.
3. Created `disk-az104-linux-restored01` from that snapshot and attached it at **LUN 1**.
4. Verified Azure disk mappings and confirmed the recovered partition was not mounted.
5. Mounted the restored ext4 filesystem at `/recovery` **read-only with journal replay disabled**.
6. Read the recovered file, unmounted `/recovery`, and confirmed the original `/data` remained mounted and intact.

**Recorded Azure LUN mapping:**

```text
lun0       -> ../../../sdc
lun0-part1 -> ../../../sdc1
lun1       -> ../../../sdd
lun1-part1 -> ../../../sdd1
```

**Recorded recovery proof:**

```bash
sudo mount -t ext4 -o ro,noload /dev/disk/azure/scsi1/lun1-part1 /recovery
findmnt /recovery
cat /recovery/lab-test.txt
```

```text
/recovery /dev/sdd1 ext4 ro,relatime,norecovery
AZ-104 managed disk test
```

**Troubleshooting and lesson learned:** The source disk and restored disk had **identical ext4 filesystem UUIDs and partition UUIDs** because the snapshot copied their metadata. Rather than mounting by UUID, the recovery procedure used the Azure LUN 1 device link and `ro,noload`. This prevented ambiguity and avoided altering the recovered filesystem. The restore was deliberately tested read-only; the original disk remained undisturbed.

> **Recovery scope:** This was a disk-level recovery demonstration, **not** a full Azure Backup VM restore or an application-consistent database backup. A `sync` is useful for pending writes but does not by itself guarantee application consistency.

### 5. 🏢 Explore Availability Sets and Zones

- Created `avset-az104-lab` with **2 fault domains**, **5 update domains**, and **managed-disk alignment**.
- Confirmed that the Availability Set contained **zero VMs**.
- Used the VM creation wizard to examine Availability Set association and Availability Zone selection in East US 2.
- Verified that the existing Linux VM was **nonzonal** and not a member of an Availability Set.

**Lesson:** Fault domains and update domains help reduce correlated host/maintenance disruptions; Availability Zones provide separate zone-level infrastructure. **Neither alone makes an application highly available**: a resilient workload requires redundant instances and suitable traffic routing or failover.

**Scope:** No additional VM was created; no failover or multi-VM availability test occurred.

### 6. 🔐 Enable Encryption at Host

- Confirmed both persistent disks already used **server-side encryption with platform-managed keys (SSE with PMK)**.
- Verified `Microsoft.Compute/EncryptionAtHost` was initially `NotRegistered`.
- Registered the feature at subscription scope and propagated the `Microsoft.Compute` provider registration.
- Deallocated the VM, enabled **Encryption at Host**, and verified the portal displayed **Enabled**.
- Restarted Ubuntu and confirmed `/data/lab-test.txt` was still readable.

```bash
# Feature status / registration commands used during the lab
az feature show --namespace Microsoft.Compute --name EncryptionAtHost \
  --query 'properties.state' --output tsv
az feature register --namespace Microsoft.Compute --name EncryptionAtHost
az provider register --namespace Microsoft.Compute
```

**Troubleshooting:** `az vm list-skus` appeared to hang in Cloud Shell, so the SKU query did not provide independent evidence of size compatibility. The portal permitted the host-encryption configuration, persisted it, and the VM booted successfully with data intact. **Do not claim that the SKU query succeeded.**

**Lesson:** SSE with PMK encrypts managed disk data at rest; Encryption at Host extends protection to host caches and temporary-disk data at rest. Azure Disk Encryption (ADE) is a different guest-level approach and was **not** enabled in this lab.

### 7. ⚖️ Examine Virtual Machine Scale Sets (VMSS) autoscaling

- Inspected **Flexible** versus **Uniform** orchestration options.
- Encountered a VM-size/zonal-availability warning while selecting `Standard_D2s_v3` across Zones 1–4; removing unsupported **Zone 1** cleared the warning in the portal.
- Reviewed the default autoscale configuration: **minimum 2, default 2, maximum 20 instances**, CPU scale-out threshold **80%**, CPU scale-in threshold **20%**, no schedule, predictive autoscale disabled.

**Lesson:** Regional SKU availability does not imply availability in every zone. Autoscaling changes *capacity*; high availability is a separate design requirement.

**Scope:** This was a **portal configuration review**. The scale set was **not deployed**, so no metrics-driven scale-out/scale-in was observed.

### 8. 🧩 Export ARM/Bicep and preview changes with What-If

- Exported the lab resource group's ARM JSON and Bicep representations.
- Inspected **parameters**, **resource declarations**, API versions, and **dependencies**.
- Created a separate minimal `whatif-lab.bicep` that described a hypothetical secure StorageV2 account.
- Ran Azure Resource Manager **What-If** using **Incremental** mode. **No storage account was deployed.**

**Recorded, privacy-safe What-If summary:**

```text
Scope: lab resource group (subscription identifier omitted)
+ Microsoft.Storage/storageAccounts/<generated-name>
* 12 existing resources ignored
Resource changes: 1 to create, 12 to ignore.
```

**Lesson:** What-If previews intended changes but may include prediction noise; it is not a guarantee of deployment success. In this run, `Ignore` did not mean those 12 resources were updated.

## ⚠️ Infrastructure-as-Code limitations: exported Bicep is NOT deployment-ready

The included `Lab06_sanitized_reference.bicep` is a **sanitized Azure resource-group export for learning/reference**, **not a tested or reproducible environment deployment**.

Known issues that must be addressed before treating it as deployment-ready:

1. **Missing resource definitions/dependencies:** The exported VM references the original `disk-az104-linux-data01` and an OS disk by resource ID, but those resources are not fully declared as independent create-ready resources in the export. The snapshot likewise depends on the original disk. Restoring the snapshot requires a valid source disk or an existing recovery point.
2. **State-specific operations:** The template contains snapshot-copy and disk-attachment configuration from an already-running environment. Those operations cannot simply be replayed against an empty resource group without planning resource creation order and recovery inputs.
3. **Hardcoded environment choices:** Region, resource names, network CIDRs, SSH configuration, and VM assumptions require intentional parameterization and validation for portability.
4. **Security scrubbing:** Personal public IP, VM public IP, personal email, and SSH public-key material were removed or converted to parameters in the sanitized copy. **Never commit private keys or credentials.** A public SSH key is not a secret but was parameterized to improve reusability.
5. **Validation required:** The export has **not** been built, linted, What-If validated, or deployment-tested as a complete replacement environment. The successful What-If test used a **different minimal template**, not this exported Bicep file.

**Portfolio integrity:** This repository demonstrates both the value *and the limitations* of Azure-generated IaC exports. A future improvement would be a clean, modular Bicep project that creates networking, NSG, public IP, NIC, fresh managed disks, and a VM in dependency order—with separate recovery resources and a tested deployment workflow.

## 🧠 Key lessons learned

| Domain | Practical takeaway |
| --- | --- |
| 🔐 Identity/security | Narrow SSH ingress to known source IPs and protect private-key permissions. |
| 💾 Storage | Use UUIDs for persistent Linux mounts; `/dev/sdX` naming is not stable. |
| ⏳ Ephemeral storage | Temporary VM disks are not durable; keep important data on managed disks. |
| ♻️ Recovery | A snapshot is a point-in-time disk recovery artifact; actual recovery requires creating and accessing a disk. |
| 🧭 Disk identity | Snapshots can clone filesystem and partition UUIDs; use reliable disk identity before mounting. |
| 🏢 Availability | Availability Sets, Zones, VMSS, and autoscale solve different aspects of resiliency/capacity. |
| 🔒 Encryption | SSE with PMK and Encryption at Host protect different storage layers. |
| 🧩 IaC | Exported source is not automatically production-ready or fully reproducible. |
| 💸 Cost | Deallocate compute after tests and delete unused storage/snapshots/network resources. |

## 📸 Screenshots and recorded evidence

Screenshots are stored in [`screenshots/`](screenshots/) and embedded alongside the relevant technical work above. These filenames match the locally saved files reported during the lab; **GitHub filenames are case-sensitive**, so check spelling and extensions when committing.

### 🏗️ Resource inventory

![Azure lab resource group inventory](screenshots/screenshots01-resource-group.png)

### 🖥️ Ubuntu VM and host encryption

The VM ran Ubuntu Server 24.04 LTS. Its size was increased from `Standard_D2s_v3` to `Standard_D4s_v3`. Host encryption was subsequently enabled and verified in Azure.

![Azure VM overview showing host encryption](screenshots/screenshots02-vm-overview-encryption.png)

![Azure VM overview and specifications](screenshots/screenshots06-VM-Overview.png)

### 🌐 Virtual network and subnet segmentation

![Azure virtual network](screenshots/screenshots03-network.png)

![Azure subnet definitions](screenshots/screenshots05-Subnets.png)

### 🛡️ NSG — source-restricted SSH

The original permissive SSH rule was removed and replaced with a TCP/22 rule restricted to an administrator-controlled `/32` IPv4 source. That source address is intentionally omitted here.

![Azure NSG SSH rule](screenshots/screenshots04-nsg-ssh.png)

### 🏢 Availability Set configuration

The Availability Set was created and inspected but **contained no VMs**. This is configuration evidence, not proof of live failover.

![Azure Availability Set overview](screenshots/screenshots07-availability-set.png)

### 💾 Managed disk and ♻️ snapshot recovery — terminal records

No original terminal screenshots were saved for the disk validation or recovery. Rather than fabricate them, the **recorded commands and actual output excerpts** are preserved in the implementation sections above.

### 🧩 ARM What-If — recorded result

The original Cloud Shell output contained the subscription ID, so the screenshot is intentionally excluded. The original result was **1 to create, 12 to ignore**; no storage account was deployed.

> **Privacy:** Review each portal screenshot for account email, subscription identifiers, public IP addresses, or other environment-specific data before publishing. Cover them with opaque redaction shapes if present.

## 🧹 Cost control and cleanup

The lab used a paid-size VM, persistent managed disks, a recovery disk, a snapshot, and a public IP. The VM was stopped/deallocated when not needed. The Azure portal deletion dialog listed **12 lab resources** inside `rg-az104-compute-lab`, and resource-group deletion was submitted. The conversation does not contain independent confirmation that Azure finished processing the deletion.

> **Cleanup verification:** Check **Resource groups** in the Azure portal to confirm `rg-az104-compute-lab` no longer exists. Screenshots and code already saved locally are unaffected by deleting Azure resources.

## 🚀 Next improvements

- [ ] Turn the sanitized Bicep export into independently deployable, parameterized modules and test with `bicep build`, `what-if`, and a disposable deployment.
- [ ] Add a second VM and load-balancing/failover lab to demonstrate actual high availability.
- [ ] Deploy a small VMSS under controlled cost limits and observe a real autoscale event.
- [ ] Add automated tests or Azure CLI verification scripts to repeat post-deployment checks.
- [ ] Publish a simplified architecture graphic for a LinkedIn project summary.

---

**Portfolio note:** This repository records a learning lab and its verified outcomes. It does not represent a production deployment, live multi-zone failover architecture, or a deployment-ready exported Bicep template.
