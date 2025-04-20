mock_provider "yandex" {}

run "private_interface" {
  command = plan
  variables {
    host = {
      zone              = "ru-central1-a"
      image_id          = "fixture-image"
      subnet_id         = "fixture-subnet"
      security_group_id = "fixture-group"
    }
  }
  assert {
    condition = (
      !yandex_compute_instance.clock.network_interface[0].nat &&
      !yandex_compute_instance.clock.network_interface[0].ipv6 &&
      yandex_compute_instance.clock.network_interface[0].subnet_id == var.host.subnet_id &&
      contains(yandex_compute_instance.clock.network_interface[0].security_group_ids, var.host.security_group_id)
    )
    error_message = "Use the supplied subnet and group without public NAT or IPv6."
  }
}

run "reject_missing_group" {
  command = plan
  variables {
    host = {
      zone              = "ru-central1-a"
      image_id          = "fixture-image"
      subnet_id         = "fixture-subnet"
      security_group_id = ""
    }
  }
  expect_failures = [var.host]
}
