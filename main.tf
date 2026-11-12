# Windows: Entra ID join plus Entra ID RDP login, optionally enrolling into Intune. The extension
# authenticates with the VM's system-assigned identity and joins the device to the tenant that
# identity lives in. Uninstalling it (a destroy) disconnects the device from Entra ID.
resource "azurerm_virtual_machine_extension" "windows" {
  for_each = var.windows_virtual_machine_ids

  name                       = "AADLoginForWindows"
  virtual_machine_id         = each.value
  publisher                  = "Microsoft.Azure.ActiveDirectory"
  type                       = "AADLoginForWindows"
  type_handler_version       = var.windows_type_handler_version
  auto_upgrade_minor_version = true
  tags                       = var.tags

  settings = local.intune_enrollment[each.key] ? jsonencode({ mdmId = local.intune_mdm_id }) : null
}

# Linux: Entra ID SSH login (az ssh vm, or a bastion with Entra ID authentication). No device join.
resource "azurerm_virtual_machine_extension" "linux" {
  for_each = var.linux_virtual_machine_ids

  name                       = "AADSSHLoginForLinux"
  virtual_machine_id         = each.value
  publisher                  = "Microsoft.Azure.ActiveDirectory"
  type                       = "AADSSHLoginForLinux"
  type_handler_version       = var.linux_type_handler_version
  auto_upgrade_minor_version = true
  tags                       = var.tags
}
