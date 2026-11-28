terraform {
  required_version = ">= 1.6.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.255.0"
    }
  }
}

locals {
  # Set these IDs for your Yandex Cloud folder, subnet, and imported image.
  folder_id = "b1ga1b2c3d4e5f6g7h8j"
  subnet_id = "e9ba1b2c3d4e5f6g7h8j"
  image_id  = "fd80l5e15phmk91tego2"
}

provider "yandex" {
  folder_id = local.folder_id
}

data "yandex_vpc_subnet" "selected" {
  subnet_id = local.subnet_id
}

resource "yandex_compute_instance" "node" {
  name        = "talos-demo-1"
  zone        = data.yandex_vpc_subnet.selected.zone
  platform_id = "standard-v3"

  resources {
    cores  = 2
    memory = 4
  }

  boot_disk {
    auto_delete = true

    initialize_params {
      image_id = local.image_id
      type     = "network-hdd"
      size     = 20
    }
  }

  network_interface {
    subnet_id = data.yandex_vpc_subnet.selected.id
    nat       = true
  }
}

output "node" {
  value = {
    name       = yandex_compute_instance.node.name
    private_ip = yandex_compute_instance.node.network_interface[0].ip_address
    public_ip  = yandex_compute_instance.node.network_interface[0].nat_ip_address
  }
}
