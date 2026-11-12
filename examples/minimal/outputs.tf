output "intune_enrollment" {
  description = "Map of Windows VM name to whether it enrols into Intune."
  value       = module.vm_entra_login.intune_enrollment
}

output "virtual_machine_ids" {
  description = "Map of VM name to VM id for every VM with Entra ID login."
  value       = module.vm_entra_login.virtual_machine_ids
}
