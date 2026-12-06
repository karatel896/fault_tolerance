terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
  required_version = ">= 0.13"
}

provider "yandex" {
  cloud_id  = var.yc_cloud_id
  folder_id = var.yc_folder_id
  zone      = var.zone
}

data "yandex_vpc_subnet" "fl8r4bq32sislrsi7t6v" {
  subnet_id = "fl8r4bq32sislrsi7t6v"
}

data "yandex_compute_image" "debian" {
  family = "debian-11"
}

resource "yandex_compute_instance" "vm" {
  count                     = 2
  name                      = "web-vm-${count.index + 1}"
  platform_id               = "standard-v2"
  zone                      = "ru-central1-d"
  allow_stopping_for_update = true

resources {
  cores         = 2
  memory        = 2
  core_fraction = 20
}

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.debian.id
      size     = 10
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id = data.yandex_vpc_subnet.fl8r4bq32sislrsi7t6v.id
    nat       = true
  }

  metadata = {
    user-data = <<-CLOUDINIT
      #cloud-config
      users:
        - name: yc-user
          groups: sudo
          shell: /bin/bash
          sudo: ALL=(ALL) NOPASSWD:ALL
          ssh_authorized_keys:
            - ${file(pathexpand("/home/matthew/.ssh/id_ed25519.pub"))}

      package_update: true
      packages:
        - nginx
      runcmd:
        - systemctl enable --now nginx
    CLOUDINIT
  }
}

resource "yandex_lb_target_group" "web_tg" {
  name      = "web-target-group-new"
  region_id = "ru-central1"

  dynamic "target" {
    for_each = yandex_compute_instance.vm
    content {
      subnet_id = data.yandex_vpc_subnet.fl8r4bq32sislrsi7t6v.id
      address   = target.value.network_interface[0].ip_address
    }
  }
}

resource "yandex_lb_network_load_balancer" "web_nlb" {
  name = "web-nlb"

  listener {
    name        = "http-listener"
    port        = 80
    target_port = 80
    external_address_spec {
      ip_version = "ipv4"
    }
  }

  attached_target_group {
    target_group_id = yandex_lb_target_group.web_tg.id

    healthcheck {
      name = "http-check"
      http_options {
        port = 80
        path = "/"
      }
    }
  }
}

output "nlb_external_ip" {
  value = [
    for s in yandex_lb_network_load_balancer.web_nlb.listener :
    s.external_address_spec[*].address
  ]
}

output "vm_public_ips" {
  description = "153.51.165.153, 153.51.168.9"
  value       = [for vm in yandex_compute_instance.vm : vm.network_interface[0].nat_ip_address]
}
