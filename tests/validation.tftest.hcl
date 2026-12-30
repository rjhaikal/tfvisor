# Every mistake here must be caught at plan time, before libvirt is touched.
mock_provider "libvirt" {}

variables {
  ssh_public_key_files = ["tests/fixtures/authorized_keys"]
}

run "rejects_typo" {
  command = plan
  variables {
    lab_file = "tests/fixtures/typo.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_bad_name" {
  command = plan
  variables {
    lab_file = "tests/fixtures/bad-name.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_bad_choice" {
  command = plan
  variables {
    lab_file = "tests/fixtures/bad-choice.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_unknown_network" {
  command = plan
  variables {
    lab_file = "tests/fixtures/unknown-network.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_unknown_image" {
  command = plan
  variables {
    lab_file = "tests/fixtures/unknown-image.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_ip_outside" {
  command = plan
  variables {
    lab_file = "tests/fixtures/ip-outside.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_ip_gateway" {
  command = plan
  variables {
    lab_file = "tests/fixtures/ip-gateway.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_duplicate_ip" {
  command = plan
  variables {
    lab_file = "tests/fixtures/duplicate-ip.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_too_much_ram" {
  command = plan
  variables {
    lab_file = "tests/fixtures/too-much-ram.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_missing_ssh_key" {
  command = plan
  variables {
    lab_file             = "labs/demo.yaml"
    ssh_public_key_files = ["tests/fixtures/does-not-exist"]
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_missing_lab" {
  command = plan
  variables {
    lab_file = "tests/fixtures/does-not-exist.yaml"
  }
  expect_failures = [terraform_data.validate]
}

run "rejects_duplicate_across_files" {
  command = plan
  variables {
    lab_file = "tests/fixtures/folder-duplicate.yaml"
  }
  expect_failures = [terraform_data.validate]
}
