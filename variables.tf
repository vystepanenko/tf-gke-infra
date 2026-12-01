variable "GOOGLE_PROJECT" {
  type        = string
  description = "GCP project ID"
}

variable "GOOGLE_REGION" {
  type        = string
  default     = "us-central1-c"
  description = "GCP location of the cluster; a zone (e.g. us-central1-c) creates a zonal cluster"
}

variable "GKE_NUM_NODES" {
  type        = number
  default     = 2
  description = "Number of nodes in the GKE node pool"
}

variable "GKE_MACHINE_TYPE" {
  type        = string
  default     = "g1-small"
  description = "Machine type of the node pool; Flux needs more memory than g1-small leaves after GKE system pods"
}

variable "GITHUB_OWNER" {
  type        = string
  description = "GitHub account that owns the Flux repository (must match the token's user)"
}

variable "GITHUB_TOKEN" {
  type        = string
  sensitive   = true
  description = "GitHub personal access token with the repo scope; pass it as TF_VAR_GITHUB_TOKEN"
}

variable "FLUX_GITHUB_REPO" {
  type        = string
  default     = "flux-gitops"
  description = "Repository created for the Flux manifests"
}

variable "FLUX_GITHUB_TARGET_PATH" {
  type        = string
  default     = "clusters"
  description = "Path in the repository for the cluster manifests"
}
