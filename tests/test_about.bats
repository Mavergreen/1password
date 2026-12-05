#!/usr/bin/env bats
# platform: host-agnostic

@test "1Password's About installer leaves unsupported vendor bundles intact" {
  PYTHONDONTWRITEBYTECODE=1 python3 "$BATS_TEST_DIRNAME/test-about-install.py"
}

@test "1Password advertises About and handles the fixed vendor link over the menu wire" {
  node "$BATS_TEST_DIRNAME/test-about-bridge.cjs"
}
