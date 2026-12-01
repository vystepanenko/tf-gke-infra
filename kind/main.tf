# Local test environment: the same Flux setup as the GKE root, on a kind
# cluster. State stays local (gitignored); run it before touching GKE.

module "kind_cluster" {
  source          = "github.com/vystepanenko/tf-kind-cluster"
  cluster_name    = var.KIND_CLUSTER_NAME
  kubeconfig_path = var.KIND_KUBECONFIG_PATH
}

module "tls_private_key" {
  source = "github.com/den-vasyliev/tf-hashicorp-tls-keys"
}

module "github_repository" {
  source                   = "github.com/den-vasyliev/tf-github-repository"
  github_owner             = var.GITHUB_OWNER
  github_token             = var.GITHUB_TOKEN
  repository_name          = var.FLUX_GITHUB_REPO
  repository_visibility    = "public"
  public_key_openssh       = module.tls_private_key.public_key_openssh
  public_key_openssh_title = "flux"
}

module "flux_bootstrap" {
  source                            = "github.com/vystepanenko/tf-fluxcd-flux-bootstrap"
  github_repository                 = "${var.GITHUB_OWNER}/${var.FLUX_GITHUB_REPO}"
  target_path                       = var.FLUX_GITHUB_TARGET_PATH
  private_key                       = module.tls_private_key.private_key_pem
  kubernetes_host                   = module.kind_cluster.endpoint
  kubernetes_cluster_ca_certificate = module.kind_cluster.ca
  kubernetes_client_certificate     = module.kind_cluster.crt
  kubernetes_client_key             = module.kind_cluster.client_key
  # The test repository is removed by hand, so destroy must not push to it
  delete_git_manifests = false
}
