# Plan-time tests for the module. The azurerm provider is mocked, so no credentials, no features
# block, and no cloud calls are needed:
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  tags = { Environment = "tst" }
}

# Windows defaults: the AADLoginForWindows extension, minor versions auto-upgrading, and Intune
# enrolment on (the mdmId setting carries the Intune application id).
run "windows_defaults_enrol_into_intune" {
  command = apply

  variables {
    windows_virtual_machine_ids = {
      "vm-dsk-ldo-uks-tst-001" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Compute/virtualMachines/vm-dsk-ldo-uks-tst-001"
    }
  }

  assert {
    condition = (
      azurerm_virtual_machine_extension.windows["vm-dsk-ldo-uks-tst-001"].publisher == "Microsoft.Azure.ActiveDirectory" &&
      azurerm_virtual_machine_extension.windows["vm-dsk-ldo-uks-tst-001"].type == "AADLoginForWindows" &&
      azurerm_virtual_machine_extension.windows["vm-dsk-ldo-uks-tst-001"].type_handler_version == "2.0" &&
      azurerm_virtual_machine_extension.windows["vm-dsk-ldo-uks-tst-001"].auto_upgrade_minor_version == true
    )
    error_message = "Windows VMs should get the AADLoginForWindows extension with minor auto-upgrade."
  }

  assert {
    condition     = jsondecode(azurerm_virtual_machine_extension.windows["vm-dsk-ldo-uks-tst-001"].settings).mdmId == "0000000a-0000-0000-c000-000000000000"
    error_message = "Intune enrolment should be on by default (mdmId set to the Intune application id)."
  }

  assert {
    condition     = output.intune_enrollment["vm-dsk-ldo-uks-tst-001"] == true
    error_message = "The intune_enrollment output should report the default."
  }

  assert {
    condition     = azurerm_virtual_machine_extension.windows["vm-dsk-ldo-uks-tst-001"].tags["Environment"] == "tst"
    error_message = "Tags should pass through."
  }
}

# Intune off module-wide (a tenant without Intune): no settings at all on the extension.
run "intune_disabled" {
  command = apply

  variables {
    intune_enrollment_enabled = false
    windows_virtual_machine_ids = {
      "vm-dsk" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Compute/virtualMachines/vm-dsk"
    }
  }

  assert {
    condition     = azurerm_virtual_machine_extension.windows["vm-dsk"].settings == null
    error_message = "With Intune off the extension should carry no settings."
  }
}

# Per-VM overrides win over the module-wide default, both ways.
run "intune_overrides_per_vm" {
  command = apply

  variables {
    windows_virtual_machine_ids = {
      "vm-dsk" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Compute/virtualMachines/vm-dsk"
      "vm-srv" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Compute/virtualMachines/vm-srv"
    }
    intune_enrollment_overrides = { "vm-srv" = false }
  }

  assert {
    condition     = azurerm_virtual_machine_extension.windows["vm-dsk"].settings != null && azurerm_virtual_machine_extension.windows["vm-srv"].settings == null
    error_message = "The desktop should enrol and the overridden server should not."
  }

  assert {
    condition     = output.intune_enrollment == { "vm-dsk" = true, "vm-srv" = false }
    error_message = "The intune_enrollment output should reflect the overrides."
  }
}

# Linux: the AADSSHLoginForLinux extension, no settings, and the merged virtual_machine_ids output
# covering both operating systems.
run "linux_and_merged_outputs" {
  command = apply

  variables {
    windows_virtual_machine_ids = {
      "vm-dsk" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Compute/virtualMachines/vm-dsk"
    }
    linux_virtual_machine_ids = {
      "vm-ops" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Compute/virtualMachines/vm-ops"
    }
  }

  assert {
    condition = (
      azurerm_virtual_machine_extension.linux["vm-ops"].type == "AADSSHLoginForLinux" &&
      azurerm_virtual_machine_extension.linux["vm-ops"].type_handler_version == "1.0" &&
      azurerm_virtual_machine_extension.linux["vm-ops"].settings == null
    )
    error_message = "Linux VMs should get the AADSSHLoginForLinux extension with no settings."
  }

  assert {
    condition     = keys(output.virtual_machine_ids) == ["vm-dsk", "vm-ops"]
    error_message = "virtual_machine_ids should cover the Windows and Linux VMs together."
  }

  assert {
    condition     = output.login_role_names.administrator == "Virtual Machine Administrator Login" && output.login_role_names.user == "Virtual Machine User Login"
    error_message = "login_role_names should name the built-in sign-in roles."
  }
}

# An override for a VM the call does not manage is rejected.
run "rejects_override_for_unknown_vm" {
  command = plan

  variables {
    windows_virtual_machine_ids = {
      "vm-dsk" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Compute/virtualMachines/vm-dsk"
    }
    intune_enrollment_overrides = { "vm-typo" = false }
  }

  expect_failures = [var.intune_enrollment_overrides]
}

# A VM name in both maps is rejected.
run "rejects_vm_in_both_maps" {
  command = plan

  variables {
    windows_virtual_machine_ids = {
      "vm-x" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Compute/virtualMachines/vm-x"
    }
    linux_virtual_machine_ids = {
      "vm-x" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t/providers/Microsoft.Compute/virtualMachines/vm-x"
    }
  }

  expect_failures = [var.linux_virtual_machine_ids]
}

# Something that is not a VM id (here a resource group id) is rejected.
run "rejects_non_vm_id" {
  command = plan

  variables {
    windows_virtual_machine_ids = {
      "vm-dsk" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-t"
    }
  }

  expect_failures = [var.windows_virtual_machine_ids]
}

# An empty call trips the advisory check.
run "flags_empty_call" {
  command = plan

  expect_failures = [check.enables_at_least_one_vm]
}
