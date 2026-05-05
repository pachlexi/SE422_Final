terraform {
  required_version = ">= 1.0.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 4.0.0" 
    }
  }

  # This is the remote state management
  backend "gcs" {
    bucket  = "se4220-terraform-state-apach" 
    prefix  = "terraform/state"
  }
}