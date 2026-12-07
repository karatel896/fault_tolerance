terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
  required_version = ">= 0.13"
}

provider "yandex" {
  token     = var.yc_token
  cloud_id  = var.yc_cloud_id
  folder_id = var.yc_folder_id
  zone      = var.zone
}

data "yandex_vpc_subnet" "existing_subnet" {
  subnet_id = var.subnet_id
}

# Debian 11 (bullseye) вышел из LTS в 2026-08: security-пул заморожен,
# cloud-init не может поставить nginx (404). Используем поддерживаемый debian-12.
data "yandex_compute_image" "debian" {
  family = "debian-12"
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
    subnet_id = data.yandex_vpc_subnet.existing_subnet.id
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
            - ${file(pathexpand(var.ssh_key_path))}
      package_update: true
      packages:
        - nginx
      runcmd:
        - systemctl enable --now nginx
    CLOUDINIT

    # Включает serial-консоль в веб-консоли YC — возможность
    # зайти и посмотреть логи cloud-init, даже если SSH не работает
    serial-port-enable = "1"
  }
}

resource "yandex_lb_target_group" "web_tg" {
  name      = "web-target-group-new"
  region_id = "ru-central1"

  dynamic "target" {
    for_each = yandex_compute_instance.vm
    content {
      subnet_id = data.yandex_vpc_subnet.existing_subnet.id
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
