terraform {
  required_version = ">= 1.12.0"
}
/*
    Jetbrains Teamcity (deployed as a container on Flatcar Linux)

    Before creating the VM, the following ZFS based directory is used for Teamcity data:
      zfs create -o quota=10G -o mountpoint=/droplet/data/jetbrains-teamcity-data droplet/141-olive-jetbrains-teamcity-data
    The data directory is put into the Flatcar Linux VM using virtiofs, then it
    is mounted using 2 paths into the hub docker container.

*/
module "olive" {
  # source = "../terraform-proxmox-flatcar-vm"
  source  = "lucidsolns/flatcar-vm/proxmox"
  version = "1.0.20"

  node_name      = var.target_node
  vm_id          = 141
  vm_name        = "olive.lucidsolutions.co.nz"
  vm_description = <<-EOT
      Jetbrains Teamcity running as a container on Flatcar Linux with virtiofs for data/logs/conf/backup
  EOT
  tags           = ["flatcar", "jetbrains", "teamcity", "development"]

  butane_conf         = "${path.module}/butane.tftpl"
  butane_snippet_path = "${path.module}/config"
  butane_variables = {
    DB_TEAMCITY_PASSWORD = random_password.db_teamcity_password.result
  }

  cpu = {
    cores = 4
    // Broadwell Xeon-D
    // see: https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_vm#type-11
    type = "x86-64-v3"
  }
  memory = {
    dedicated = 6000
  }

  bridge  = var.bridge
  vlan_id = 120

  storage_images       = var.storage_images
  storage_root         = var.storage_root
  storage_path_mapping = var.storage_path_mapping

  //  The 'Data Center' directory mappings must be created manually before
  //  running this script. Create a mapping:
  //      - with the mapping name 'teamcity-data'
  //      - with a directory '/droplet/data/jetbrains-teamcity-data' or where ever there is disk
  //
  //  The directory is backed by a ZFS volume. To set the quota on the storage:
  //         zfs set quota=<size>G droplet/141-olive-jetbrains-teamcity-data
  //
  directories = [
    {
      name = "teamcity-data"
    }
  ]

  persistent_disks = [
    // A persistent data disk outside of the Proxmox lifecycle. This is mounted
    // inside the vm as /var/lib/postgresql for postgres
    {
      datastore_id = var.storage_data
      size         = 2 # gigabytes
      iothread     = true
      discard      = "on"
      backup       = true
    }
  ]
}


/*
  Generate a random password to be used for the 'teamcity' user for the db
  server. This password will be needed if performing an initial setup of a
  Teamcity server.

  If this password changes, then the following places will need to be manually updated:
     - the teamcity configuration
     - the postgres database user passwords

  To get the password from the state file:
     `terraform output -raw db_teamcity_password`

  To update teamcity put the password into the file `/var/lib/teamcity/data/config/database.properties`
  and change the property `connectionProperties.password` with the new password.

  To update the postgres database execute the following command (from the
  flatcar VM) with the password obtained from the command above:
  ```shell
      docker exec -it postgres psql -U teamcity -d postgres -c "ALTER USER teamcity WITH PASSWORD 'newpassword';"
  ```
*/
resource "random_password" "db_teamcity_password" {
  length  = 32    # number of characters
  special = false # include special chars
}

