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
