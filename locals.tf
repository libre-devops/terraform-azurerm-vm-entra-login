locals {
  # The Microsoft Intune application id: the AADLoginForWindows extension's mdmId setting takes it to
  # enrol the device into Intune as part of the Entra join.
  intune_mdm_id = "0000000a-0000-0000-c000-000000000000"

  # Effective Intune enrolment per Windows VM: a per-VM override wins over the module-wide default.
  intune_enrollment = {
    for k in keys(var.windows_virtual_machine_ids) : k => lookup(var.intune_enrollment_overrides, k, var.intune_enrollment_enabled)
  }
}
