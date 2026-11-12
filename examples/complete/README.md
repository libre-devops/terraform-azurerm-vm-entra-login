<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

The full Entra ID login build: rg, vnet, NAT gateway egress, Log Analytics, a Windows 11 desktop and
a Windows Server 2025 VM (hotpatching) plus an Ubuntu VM, all with VM Insights so the Azure Monitor
agent installs alongside the Entra extensions (no `depends_on` between them is needed), Entra ID
login on all three, and administrator sign-in granted to the deployer through the role-assignment
module. The Linux VM reuses the Windows module's VM Insights rule, because both modules name the
rule they create after the resource group and two in one group conflict. Intune enrolment is off
(the self-test tenant has no Intune); the comment above the module call shows the shape with Intune.
Run it with `just e2e complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
# The full Entra ID login build: tags -> rg -> vnet -> NAT gateway egress (the join needs outbound
# HTTPS) -> Log Analytics -> a Windows 11 desktop and a Windows Server 2025 VM, plus an Ubuntu VM,
# all with VM Insights -> Entra ID login on all three -> the sign-in roles for the deployer.
locals {
  location    = lookup(var.regions, var.loc, "uksouth")
  rg_name     = "rg-${var.short}-${var.loc}-${terraform.workspace}-002"
  vnet_name   = "vnet-${var.short}-${var.loc}-${terraform.workspace}-002"
  pip_name    = "pip-${var.short}-${var.loc}-${terraform.workspace}-002"
  ng_name     = "ng-${var.short}-${var.loc}-${terraform.workspace}-002"
  law_name    = "log-${var.short}-${var.loc}-${terraform.workspace}-002"
  subnet_name = "snet-app-${local.vnet_name}"
  vm_desktop  = "vm-dsk-${var.short}-${var.loc}-${terraform.workspace}-002"
  vm_server   = "vm-srv-${var.short}-${var.loc}-${terraform.workspace}-002"
  vm_linux    = "vm-ops-${var.short}-${var.loc}-${terraform.workspace}-002"

  # Entra ID device names are computer names and must be unique in the tenant (a duplicate fails the
  # join); the derived 15-character name would collide with the minimal example's, so set them.
  computer_name_desktop = substr(upper("dsk${var.loc}${terraform.workspace}002"), 0, 15)
  computer_name_server  = substr(upper("srv${var.loc}${terraform.workspace}002"), 0, 15)
}

data "azurerm_client_config" "current" {}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  cost_centre     = "1888/67"
  owner           = "platform@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
  additional_tags = { Application = "terraform-azurerm-vm-entra-login" }
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 4.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

module "network" {
  source  = "libre-devops/network/azurerm"
  version = "~> 4.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  vnet_name     = local.vnet_name
  address_space = ["10.0.0.0/16"]
  subnets       = { (local.subnet_name) = { address_prefixes = ["10.0.1.0/24"] } }
}

# Egress through a NAT gateway: the subnet has no implicit outbound access, and both extensions need
# outbound HTTPS (Windows to enterpriseregistration.windows.net, login.microsoftonline.com and
# pas.windows.net; Linux to login.microsoftonline.com, pas.windows.net and packages.microsoft.com).
module "public_ip" {
  source  = "libre-devops/public-ip/azurerm"
  version = "~> 4.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  public_ips = { (local.pip_name) = {} }
}

module "nat_gateway" {
  source  = "libre-devops/nat-gateway/azurerm"
  version = "~> 4.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  name = local.ng_name

  public_ip_associations = { (local.pip_name) = module.public_ip.public_ip_ids[local.pip_name] }
  subnet_associations    = { (local.subnet_name) = module.network.subnet_ids[local.subnet_name] }
}

module "log_analytics" {
  source  = "libre-devops/log-analytics-workspace/azurerm"
  version = "~> 4.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  log_analytics_workspaces = { (local.law_name) = {} }
}

resource "random_password" "admin" {
  length  = 24
  special = true
}

# The Windows VMs, with VM Insights so the Azure Monitor agent installs alongside the Entra join.
module "windows_vm" {
  source  = "libre-devops/windows-vm/azurerm"
  version = "~> 4.1"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  vm_insights = {
    log_analytics_workspace_id = module.log_analytics.workspace_ids[local.law_name]
  }

  windows_virtual_machines = {
    (local.vm_desktop) = {
      size                = "Standard_D2lds_v6"
      admin_username      = "azureadmin"
      admin_password      = random_password.admin.result
      source_image_simple = "Windows11Enterprise25H2"
      computer_name       = local.computer_name_desktop
      subnet_id           = module.network.subnet_ids[local.subnet_name]
      timezone            = "GMT Standard Time"
    }
    (local.vm_server) = {
      size                = "Standard_D2lds_v6"
      admin_username      = "azureadmin"
      admin_password      = random_password.admin.result
      source_image_simple = "WindowsServer2025AzureEdition"
      computer_name       = local.computer_name_server
      subnet_id           = module.network.subnet_ids[local.subnet_name]
      patch_mode          = "AutomaticByPlatform"
      hotpatching_enabled = true
    }
  }

  depends_on = [module.nat_gateway]
}

# An Ubuntu VM. The SSH key is a placeholder nobody holds the private half of: Entra ID is the way in.
module "linux_vm" {
  source  = "libre-devops/linux-vm/azurerm"
  version = "~> 4.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  # Reuse the Windows module's VM Insights DCR (it is OS-agnostic): both modules name the one they
  # create dcr-vminsights-<rg>, so two in one resource group conflict (409) on the same name.
  vm_insights = {
    data_collection_rule_id = module.windows_vm.data_collection_rule_id
  }

  linux_virtual_machines = {
    (local.vm_linux) = {
      size                = "Standard_D2lds_v6"
      admin_username      = "azureuser"
      source_image_simple = "Ubuntu2404"
      subnet_id           = module.network.subnet_ids[local.subnet_name]
      admin_ssh_keys = [{
        public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQCtbmPhzCR+ZpI/Y4H1IvPEI+tvGT4R5ReLtj5QZVcRXJiRdIbYsb6sjaYu8JcR6vzSHAlJcx0zmcSP4SR7HqtuXbODv+OvVpBCoil9LWbCfOgOQ6XZ3oSFYe8lFllbFLiM7I+ok+s7Cygnu58fil7pDdBFrS7DZRjvT87RrOX0dp2LDNNN7LYFy5nwHvkBv9z36q9RFGcP4e0XDNtU0+LGnolz4oDWkJt/0POaHIxnJJX7ge0r0bReZq/t1XRr/RrhPYk6gkWsSkfbwwxGPA2UdxFRDVn2aMx6Hz8gQfcHRS2kEvKRMIgQfBOmB6OInLCLaUZRWm5YdEBZXwtdREor example"
      }]
    }
  }

  depends_on = [module.nat_gateway]
}

# Entra ID login on every VM, fed straight from the VM modules' ids outputs. Intune enrolment is on
# by default; this tenant has no Intune, so it is off. With Intune, leave it on and keep the server
# out instead (Windows Server does not support MDM enrolment):
#   intune_enrollment_overrides = { (local.vm_server) = false }
module "vm_entra_login" {
  source = "../../"

  tags = module.tags.tags

  windows_virtual_machine_ids = module.windows_vm.ids
  linux_virtual_machine_ids   = module.linux_vm.ids
  intune_enrollment_enabled   = false
}

# Sign-in is authorised by Azure RBAC, not by the extension: the deployer gets administrator sign-in
# across the resource group (Owner or Contributor alone does not grant it). Swap in Entra ID groups
# for real estates, and the user role for non-admin access.
module "role_assignment" {
  source  = "libre-devops/role-assignment/azurerm"
  version = "~> 4.0"

  role_assignments = {
    vm_admin_login = {
      scope         = module.rg.ids[local.rg_name]
      principal_ids = [data.azurerm_client_config.current.object_id]
      role_names    = [module.vm_entra_login.login_role_names.administrator]
    }
  }
}
```

## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 4.0.0, < 5.0.0 |
| <a name="requirement_random"></a> [random](#requirement\_random) | >= 3.5.0, < 4.0.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 4.0.0, < 5.0.0 |
| <a name="provider_random"></a> [random](#provider\_random) | >= 3.5.0, < 4.0.0 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_linux_vm"></a> [linux\_vm](#module\_linux\_vm) | libre-devops/linux-vm/azurerm | ~> 4.0 |
| <a name="module_log_analytics"></a> [log\_analytics](#module\_log\_analytics) | libre-devops/log-analytics-workspace/azurerm | ~> 4.0 |
| <a name="module_nat_gateway"></a> [nat\_gateway](#module\_nat\_gateway) | libre-devops/nat-gateway/azurerm | ~> 4.0 |
| <a name="module_network"></a> [network](#module\_network) | libre-devops/network/azurerm | ~> 4.0 |
| <a name="module_public_ip"></a> [public\_ip](#module\_public\_ip) | libre-devops/public-ip/azurerm | ~> 4.0 |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/rg/azurerm | ~> 4.0 |
| <a name="module_role_assignment"></a> [role\_assignment](#module\_role\_assignment) | libre-devops/role-assignment/azurerm | ~> 4.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/azurerm | ~> 4.0 |
| <a name="module_vm_entra_login"></a> [vm\_entra\_login](#module\_vm\_entra\_login) | ../../ | n/a |
| <a name="module_windows_vm"></a> [windows\_vm](#module\_windows\_vm) | libre-devops/windows-vm/azurerm | ~> 4.1 |

## Resources

| Name | Type |
|------|------|
| [random_password.admin](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |
| [azurerm_client_config.current](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short Azure region code used in resource names (for example uks). | `string` | `"uks"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to Azure region slugs. | `map(string)` | <pre>{<br/>  "eus": "eastus",<br/>  "euw": "westeurope",<br/>  "uks": "uksouth",<br/>  "ukw": "ukwest"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_intune_enrollment"></a> [intune\_enrollment](#output\_intune\_enrollment) | Map of Windows VM name to whether it enrols into Intune. |
| <a name="output_linux_extension_ids"></a> [linux\_extension\_ids](#output\_linux\_extension\_ids) | Map of Linux VM name to its AADSSHLoginForLinux extension id. |
| <a name="output_virtual_machine_ids"></a> [virtual\_machine\_ids](#output\_virtual\_machine\_ids) | Map of VM name to VM id for every VM with Entra ID login. |
| <a name="output_windows_extension_ids"></a> [windows\_extension\_ids](#output\_windows\_extension\_ids) | Map of Windows VM name to its AADLoginForWindows extension id. |
<!-- END_TF_DOCS -->
