terraform {
  required_version = ">= 1.7.0"
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "0.272.0"
    }
  }
}

# A plan-only comparison with the AWS host. All identifiers come from the caller.
variable "host" {
  type = object({
    zone              = string
    image_id          = string
    subnet_id         = string
    security_group_id = string
  })
  validation {
    condition     = alltrue([for id in values(var.host) : trimspace(id) != ""])
    error_message = "Supply a zone, image, subnet and explicit security group."
  }
}

resource "yandex_compute_instance" "clock" {
  name = "clock"
  zone = var.host.zone

  resources {
    cores  = 2
    memory = 4
  }

  boot_disk {
    initialize_params {
      image_id = var.host.image_id
      size     = 20
    }
  }

  network_interface {
    subnet_id          = var.host.subnet_id
    security_group_ids = [var.host.security_group_id]
    nat                = false
    ipv6               = false
  }
}
