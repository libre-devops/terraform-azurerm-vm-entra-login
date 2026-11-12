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
