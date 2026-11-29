# One disposable VM for temporary network measurements. It is opt-in so the
# normal production configuration never creates it.
module "meas_vm" {
  source = "../modules/standalone-vm"
  count  = var.meas_enabled ? 1 : 0

  vm_name     = "meas-vm"
  description = "Temporary network measurement VM. Managed by Terraform + Ansible."

  proxmox_node     = var.proxmox_node
  template_vm_base = var.template_vm_base
  storage_pool     = var.storage_pool
  network_bridge   = var.network_bridge
  ssh_public_key   = file(var.ssh_public_key_path)

  ip_address     = var.meas_vm_ip
  network_prefix = var.network_prefix
  gateway        = var.gateway

  cores     = 4
  memory    = 8192
  disk_size = "64G"
}
