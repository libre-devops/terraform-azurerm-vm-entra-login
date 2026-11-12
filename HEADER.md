<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>


# Terraform Azure VM Entra Login

Microsoft Entra ID sign-in for Azure VMs: joins Windows VMs to Entra ID (optionally enrolling them
into Intune) and turns on Entra ID SSH for Linux VMs, fed straight from the VM modules' outputs.

[![CI](https://github.com/libre-devops/terraform-azurerm-vm-entra-login/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-vm-entra-login/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-vm-entra-login?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-vm-entra-login/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-vm-entra-login)](./LICENSE)

---

## Overview

Pass the [windows-vm](https://github.com/libre-devops/terraform-azurerm-windows-vm) and
[linux-vm](https://github.com/libre-devops/terraform-azurerm-linux-vm) modules' `ids` outputs in, and
every VM gets Entra ID sign-in:

- **Windows** gets the `AADLoginForWindows` extension: the VM joins Entra ID (a real device object
  in the tenant, named after its computer name) and accepts RDP sign-in with Entra ID accounts.
- **Intune enrolment is on by default** for Windows (the extension's `mdmId` setting). Turn it off
  with `intune_enrollment_enabled = false` for a tenant without Intune, or per VM with
  `intune_enrollment_overrides` (Windows Server does not support MDM enrolment, so keep servers out
  when a call mixes them with desktops). Enrolment happens at join time: decide before the first
  apply.
- **Linux** gets the `AADSSHLoginForLinux` extension: Entra ID SSH sign-in (`az ssh vm`), no device
  join.
- **Sign-in is authorised by Azure RBAC**, which this module deliberately leaves to the
  [role-assignment](https://github.com/libre-devops/terraform-azurerm-role-assignment) module: grant
  `Virtual Machine Administrator Login` or `Virtual Machine User Login` (the `login_role_names`
  output) at the VM or resource group. Owner or Contributor alone does not grant sign-in.
- **Destroying removes the join**: uninstalling the extension disconnects the device, so its Entra
  ID device object goes with it (verified live), and a re-created VM can join under the same name.

**No `depends_on` needed.** Referencing a VM module's `ids` output orders the extensions after the
VMs, and Azure queues extension operations per VM rather than failing them, so the Entra extension
installs safely alongside the windows-vm and linux-vm modules' own Azure Monitor agent (verified
live: both started in the same second on each Windows VM and completed together).

## Requirements (the platform's, worth knowing)

- **Supported operating systems**: Windows 11 24H2 or later, Windows Server 2022 or 2025 with
  Desktop Experience (every image in the windows-vm catalog qualifies), and the mainstream Linux
  distributions the linux-vm catalog carries.
- **A system-assigned managed identity** on each VM, which the extensions authenticate with (both VM
  modules enable one by default).
- **Outbound HTTPS.** Windows needs `enterpriseregistration.windows.net`, `login.microsoftonline.com`
  and `pas.windows.net`; Linux needs `login.microsoftonline.com`, `pas.windows.net` and
  `packages.microsoft.com` (the extension installs the `aadsshlogin` package). The network module's
  subnets have no implicit outbound access, so attach the
  [nat-gateway](https://github.com/libre-devops/terraform-azurerm-nat-gateway) module (as the
  examples do) or route egress through a firewall.
- **Unique computer names.** The Entra ID device name is the VM's computer name, and a duplicate
  fails the join. The windows-vm module derives a 15-character name by truncating the VM name, which
  can drop the suffix that makes it unique, so set `computer_name` where VM names share a long
  prefix (the examples do).
- **Intune enrolment** needs Intune plus Microsoft Entra ID P1 licensing and MDM automatic enrolment
  scoped to the device.

## Signing in

- **Windows (RDP)**: from a Windows device that is Entra joined, hybrid joined, or registered in the
  same tenant (registered devices sign in as `AzureAD\user@domain`), or from any client with "Use a
  web account to sign in to the remote computer" (`enablerdsaadauth:i:1`), connecting by a hostname
  that resolves to the VM, not by IP. Through Azure Bastion, Entra ID RDP uses the native client
  (`az network bastion rdp ... --enable-mfa`), which needs a Standard or Premium bastion with native
  client support.
- **Linux (SSH)**: `az ssh vm --resource-group <rg> --name <vm>` with line of sight to the VM, or
  through a Standard or Premium bastion with `az network bastion ssh ... --auth-type AAD`.
- Guest (B2B) accounts cannot sign in, and Conditional Access policies target the "Microsoft Azure
  Windows Virtual Machine Sign-in" and "Azure Linux VM Sign-In" apps.

## Usage

```hcl
module "vm_entra_login" {
  source  = "libre-devops/vm-entra-login/azurerm"
  version = "~> 4.0"

  tags = module.tags.tags

  windows_virtual_machine_ids = module.windows_vm.ids
  linux_virtual_machine_ids   = module.linux_vm.ids

  # On by default; keep the servers out (Windows Server does not support MDM enrolment), or set
  # intune_enrollment_enabled = false for a tenant without Intune.
  intune_enrollment_overrides = {
    "vm-srv-ldo-uks-prd-001" = false
  }
}

# Who may sign in: administrator sign-in for the platform team across the resource group.
module "role_assignment" {
  source  = "libre-devops/role-assignment/azurerm"
  version = "~> 4.0"

  role_assignments = {
    vm_admin_login = {
      scope          = module.rg.ids["rg-ldo-uks-prd-001"]
      principal_ids  = [module.groups.ids["grp-platform-admins"]]
      principal_type = "Group"
      role_names     = [module.vm_entra_login.login_role_names.administrator]
    }
  }
}
```

## Examples

- [`examples/minimal`](./examples/minimal) - a Windows 11 desktop joined to Entra ID: rg, vnet, a
  NAT gateway for the join's egress, the windows-vm module, and this module fed its `ids` output.
- [`examples/complete`](./examples/complete) - the full build: NAT gateway egress, Log Analytics, a
  Windows 11 desktop and a Windows Server 2025 VM plus an Ubuntu VM all with VM Insights, Entra ID
  login on all three, and administrator sign-in granted to the deployer through the role-assignment
  module.

Both examples turn Intune enrolment off, because the tenant they self-test in has no Intune.
## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, and `just docs` (the
plan/apply/destroy recipes mirror the action, including the storage firewall dance; `just e2e`
applies an example then always destroys it, defaulting to `minimal`, so nothing is left running).
Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in a table
here so the reason is auditable.

None. The module and its examples pass the scan without waivers.

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here recording the reason. Both the file and
the table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
