variable "intune_enrollment_enabled" {
  description = <<DESC
Enrol the Windows VMs into Microsoft Intune as they join Entra ID (the AADLoginForWindows extension's
mdmId setting). On by default; set false for a tenant without Intune. Enrolment needs Intune plus
Microsoft Entra ID P1 licensing and MDM automatic enrolment scoped to the device, and Windows Server
does not support MDM enrolment at all, so turn it off for Server VMs (per VM with
intune_enrollment_overrides when one call mixes desktops and servers). Enrolment happens at join
time: decide before the first apply. Linux VMs ignore this.
DESC

  type    = bool
  default = true
}

variable "intune_enrollment_overrides" {
  description = "Per-VM overrides of intune_enrollment_enabled, keyed by Windows VM name (a key of windows_virtual_machine_ids): for example { \"vm-srv-ldo-uks-prd-001\" = false } to keep a Server VM out of Intune while the desktops enrol."
  type        = map(bool)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.intune_enrollment_overrides) : contains(keys(var.windows_virtual_machine_ids), k)])
    error_message = "Every intune_enrollment_overrides key must be a Windows VM name in windows_virtual_machine_ids."
  }
}

variable "linux_type_handler_version" {
  description = "Major.minor version of the AADSSHLoginForLinux extension. Minor versions auto-upgrade, so this rarely needs changing."
  type        = string
  default     = "1.0"
}

variable "linux_virtual_machine_ids" {
  description = <<DESC
Linux VMs to enable Entra ID SSH login on (the AADSSHLoginForLinux extension), as VM name => VM
resource id. Pass the linux-vm module's ids output straight in. Each VM needs a system-assigned
managed identity (the linux-vm module's default) and outbound HTTPS to login.microsoftonline.com,
pas.windows.net and packages.microsoft.com (the extension installs the aadsshlogin package).
DESC

  type    = map(string)
  default = {}

  validation {
    condition     = alltrue([for id in values(var.linux_virtual_machine_ids) : try(provider::azurerm::parse_resource_id(id).resource_type, "") == "virtualMachines"])
    error_message = "Every linux_virtual_machine_ids value must be a VM resource id (/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Compute/virtualMachines/<name>)."
  }

  validation {
    condition     = length(setintersection(keys(var.linux_virtual_machine_ids), keys(var.windows_virtual_machine_ids))) == 0
    error_message = "A VM name appears in both windows_virtual_machine_ids and linux_virtual_machine_ids; each VM is one or the other."
  }
}

variable "tags" {
  description = "Tags applied to every extension this module creates."
  type        = map(string)
  default     = {}
}

variable "windows_type_handler_version" {
  description = "Major.minor version of the AADLoginForWindows extension. Minor versions auto-upgrade, so this rarely needs changing."
  type        = string
  default     = "2.0"
}

variable "windows_virtual_machine_ids" {
  description = <<DESC
Windows VMs to join to Entra ID and enable Entra ID RDP login on (the AADLoginForWindows extension),
as VM name => VM resource id. Pass the windows-vm module's ids output straight in. Supported: Windows
11 24H2 or later, and Windows Server 2022 or 2025 with Desktop Experience. Each VM needs a
system-assigned managed identity (the windows-vm module's default), outbound HTTPS to
enterpriseregistration.windows.net, login.microsoftonline.com and pas.windows.net, and a computer
name no other Entra device already uses (a duplicate hostname fails the join).
DESC

  type    = map(string)
  default = {}

  validation {
    condition     = alltrue([for id in values(var.windows_virtual_machine_ids) : try(provider::azurerm::parse_resource_id(id).resource_type, "") == "virtualMachines"])
    error_message = "Every windows_virtual_machine_ids value must be a VM resource id (/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Compute/virtualMachines/<name>)."
  }
}
