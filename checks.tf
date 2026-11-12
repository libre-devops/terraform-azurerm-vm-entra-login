# check blocks run after every plan and apply and warn (without blocking).

# The module does nothing without at least one VM.
check "enables_at_least_one_vm" {
  assert {
    condition     = length(var.windows_virtual_machine_ids) + length(var.linux_virtual_machine_ids) > 0
    error_message = "No VMs would get Entra ID login: set windows_virtual_machine_ids and/or linux_virtual_machine_ids."
  }
}
