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
