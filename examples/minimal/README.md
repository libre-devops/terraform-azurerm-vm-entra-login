<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The smallest useful call: a Windows 11 desktop from the windows-vm module, joined to Entra ID by
passing the module's `ids` output straight in. The subnet egresses through a NAT gateway, because
the join needs outbound HTTPS and the network module's subnets have no implicit outbound access.
Intune enrolment is on by default and turned off here (the self-test tenant has no Intune), and the
computer name is set explicitly because Entra ID device names must be unique. The environment comes
from the Terraform workspace (`terraform.workspace`). Run it with `just e2e minimal`, which applies
the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
locals {
  location    = lookup(var.regions, var.loc, "uksouth")
  rg_name     = "rg-${var.short}-${var.loc}-${terraform.workspace}-001"
  vnet_name   = "vnet-${var.short}-${var.loc}-${terraform.workspace}-001"
  pip_name    = "pip-${var.short}-${var.loc}-${terraform.workspace}-001"
  ng_name     = "ng-${var.short}-${var.loc}-${terraform.workspace}-001"
  subnet_name = "snet-app-${local.vnet_name}"
  vm_name     = "vm-dsk-${var.short}-${var.loc}-${terraform.workspace}-001"

  # The Entra ID device name is the computer name, and a duplicate fails the join. The windows-vm
  # module's derived name truncates the VM name to 15 characters (dropping the -001 that tells the
  # examples apart), so set a short unique one.
  computer_name = substr(upper("dsk${var.loc}${terraform.workspace}001"), 0, 15)
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  cost_centre     = "1888/67"
  owner           = "platform@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

module "network" {
  source  = "libre-devops/network/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  vnet_name     = local.vnet_name
  address_space = ["10.0.0.0/16"]
  subnets       = { (local.subnet_name) = { address_prefixes = ["10.0.1.0/24"] } }
}

# Egress. The network module's subnets have no implicit outbound access (Azure is retiring it), and
# the Entra join needs outbound HTTPS to enterpriseregistration.windows.net, login.microsoftonline.com
# and pas.windows.net, so the subnet egresses through a NAT gateway.
module "public_ip" {
  source  = "libre-devops/public-ip/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  public_ips = { (local.pip_name) = {} }
}

module "nat_gateway" {
  source  = "libre-devops/nat-gateway/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  name = local.ng_name

  public_ip_associations = { (local.pip_name) = module.public_ip.public_ip_ids[local.pip_name] }
  subnet_associations    = { (local.subnet_name) = module.network.subnet_ids[local.subnet_name] }
}

resource "random_password" "admin" {
  length  = 24
  special = true
}

# A Windows 11 desktop with the windows-vm module's secure defaults, including the system-assigned
# identity the Entra join authenticates with. Serialized after the NAT gateway so the subnet has
# egress before the extension runs.
module "windows_vm" {
  source  = "libre-devops/windows-vm/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  windows_virtual_machines = {
    (local.vm_name) = {
      size                = "Standard_D2lds_v6"
      admin_username      = "azureadmin"
      admin_password      = random_password.admin.result
      source_image_simple = "Windows11Enterprise25H2"
      computer_name       = local.computer_name
      subnet_id           = module.network.subnet_ids[local.subnet_name]
    }
  }

  depends_on = [module.nat_gateway]
}

# Minimal call: the windows-vm module's ids output straight in. Intune enrolment is on by default;
# this tenant has no Intune, so it is off here.
module "vm_entra_login" {
  source = "../../"

  tags = module.tags.tags

  windows_virtual_machine_ids = module.windows_vm.ids
  intune_enrollment_enabled   = false
}
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |
| <a name="requirement_random"></a> [random](#requirement\_random) | >= 3.5.0, < 4.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_random"></a> [random](#provider\_random) | >= 3.5.0, < 4.0.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_nat_gateway"></a> [nat\_gateway](#module\_nat\_gateway) | libre-devops/nat-gateway/azurerm | ~> 5.0 |
| <a name="module_network"></a> [network](#module\_network) | libre-devops/network/azurerm | ~> 5.0 |
| <a name="module_public_ip"></a> [public\_ip](#module\_public\_ip) | libre-devops/public-ip/azurerm | ~> 5.0 |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/rg/azurerm | ~> 5.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/azurerm | ~> 4.0 |
| <a name="module_vm_entra_login"></a> [vm\_entra\_login](#module\_vm\_entra\_login) | ../../ | n/a |
| <a name="module_windows_vm"></a> [windows\_vm](#module\_windows\_vm) | libre-devops/windows-vm/azurerm | ~> 5.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [random_password.admin](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short Azure region code used in resource names (for example uks). | `string` | `"uks"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to Azure region slugs. | `map(string)` | <pre>{<br/>  "eus": "eastus",<br/>  "euw": "westeurope",<br/>  "uks": "uksouth",<br/>  "ukw": "ukwest"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_intune_enrollment"></a> [intune\_enrollment](#output\_intune\_enrollment) | Map of Windows VM name to whether it enrols into Intune. |
| <a name="output_virtual_machine_ids"></a> [virtual\_machine\_ids](#output\_virtual\_machine\_ids) | Map of VM name to VM id for every VM with Entra ID login. |
<!-- END_TF_DOCS -->
