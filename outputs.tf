output "intune_enrollment" {
  description = "Map of Windows VM name to whether it enrols into Intune (the module default with per-VM overrides applied)."
  value       = local.intune_enrollment
}

output "linux_extension_ids" {
  description = "Map of Linux VM name to its AADSSHLoginForLinux extension id."
  value       = { for k, v in azurerm_virtual_machine_extension.linux : k => v.id }
}

output "login_role_names" {
  description = "The built-in roles that authorise Entra ID sign-in to these VMs, for the role-assignment module: administrator (Virtual Machine Administrator Login) and user (Virtual Machine User Login). Owner or Contributor alone does not grant sign-in."
  value = {
    administrator = "Virtual Machine Administrator Login"
    user          = "Virtual Machine User Login"
  }
}

output "virtual_machine_ids" {
  description = "Map of VM name to VM resource id for every VM with Entra ID login, Windows and Linux together. Read from the extensions, so anything referencing it waits until the join has finished."
  value = merge(
    { for k, v in azurerm_virtual_machine_extension.windows : k => v.virtual_machine_id },
    { for k, v in azurerm_virtual_machine_extension.linux : k => v.virtual_machine_id },
  )
}

output "windows_extension_ids" {
  description = "Map of Windows VM name to its AADLoginForWindows extension id."
  value       = { for k, v in azurerm_virtual_machine_extension.windows : k => v.id }
}
