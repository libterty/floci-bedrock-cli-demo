terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # Pinned to a release published before HashiCorp's CI incident (HCSEC-2026-64, December 2026).
      # Raise it only after checking the new release; see "Provider version" in README.md.
      version = "6.75.0"
    }
  }
}
