variable "project_id" { type = string }
variable "region"     { type = string }
variable "network"    { type = string }
variable "subnetwork" { type = string }

resource "google_container_cluster" "this" {
  name                     = "inference-${var.region}"
  project                  = var.project_id
  location                 = var.region          # regional = 3 zones
  network                  = var.network
  subnetwork               = var.subnetwork
  remove_default_node_pool = true
  initial_node_count       = 1
  datapath_provider        = "ADVANCED_DATAPATH" # Dataplane V2 (NetworkPolicy)
  release_channel { channel = "REGULAR" }
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
  }
  workload_identity_config { workload_pool = "${var.project_id}.svc.id.goog" }
  gateway_api_config { channel = "CHANNEL_STANDARD" }
  binary_authorization { evaluation_mode = "PROJECT_SINGLETON_POLICY_ENFORCE" }
  monitoring_config { managed_prometheus { enabled = true } }
}

# One pool per hardware class. Skeleton shows CPU and L4; A100 follows the same pattern.
resource "google_container_node_pool" "cpu_general" {
  name     = "cpu-general"
  cluster  = google_container_cluster.this.id
  autoscaling {
    total_min_node_count = 1
    total_max_node_count = 30
  }
  node_config {
    machine_type = "e2-standard-8"
    labels       = { "inference.example.com/hardware" = "cpu-general" }
    gcfs_config { enabled = true } # image streaming
  }
}

resource "google_container_node_pool" "gpu_l4" {
  name     = "gpu-l4"
  cluster  = google_container_cluster.this.id
  autoscaling {
    total_min_node_count = 0
    total_max_node_count = 10
  }
  node_config {
    machine_type = "g2-standard-8"
    labels       = { "inference.example.com/hardware" = "gpu-l4" }
    taint {
      key    = "nvidia.com/gpu"
      value  = "present"
      effect = "NO_SCHEDULE"
    }
    guest_accelerator { type = "nvidia-l4", count = 1 }
    gcfs_config { enabled = true }
  }
}
