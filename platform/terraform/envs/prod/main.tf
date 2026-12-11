terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
  backend "gcs" {
    bucket = "REPLACE-tfstate-prod"
    prefix = "inference"
  }
}

module "gke_inference" {
  source     = "../../modules/gke-inference"   # pin to a tag/version in a real repo
  project_id = "REPLACE-prod-project"
  region     = "europe-west1"
  network    = "inference-vpc"
  subnetwork = "inference-subnet"
}
