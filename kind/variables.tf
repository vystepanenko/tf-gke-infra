variable "GITHUB_OWNER" {
  type        = string
  default     = "vystepanenko"
  description = "GitHub account that owns the Flux repository (must match the token's user)"
}

variable "GITHUB_TOKEN" {
  type        = string
  sensitive   = true
  description = "GitHub personal access token with the repo scope; pass it as TF_VAR_GITHUB_TOKEN"
}

variable "FLUX_GITHUB_REPO" {
  type        = string
  default     = "flux-gitops-kind"
  description = "Repository created for the Flux manifests of the test cluster"
}

variable "FLUX_GITHUB_TARGET_PATH" {
  type        = string
  default     = "clusters"
  description = "Path in the repository for the cluster manifests"
}

variable "KIND_CLUSTER_NAME" {
  type        = string
  default     = "flux-test"
  description = "kind cluster name; the kind provider removes a kind-<name> context from ~/.kube/config on destroy, so keep it unique"
}

variable "KIND_KUBECONFIG_PATH" {
  type        = string
  default     = "~/.kube/kind-flux"
  description = "Kubeconfig file written for the kind cluster"
}
