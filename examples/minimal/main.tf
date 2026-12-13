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
