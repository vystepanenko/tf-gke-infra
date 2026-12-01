# GKE + Flux infrastructure (Terraform)

Creates a zonal Google Kubernetes Engine cluster, a GitHub repository for GitOps and bootstraps
[Flux](https://fluxcd.io/) into the cluster. From then on everything inside the cluster is managed by
commits to that repository: the application [gBot](https://github.com/vystepanenko/gBot) is delivered
by a Flux `HelmRelease` defined in [flux-gitops](https://github.com/vystepanenko/flux-gitops).
Terraform state is stored remotely in a Google Cloud Storage bucket.

## What it creates

| Module | Source | Creates |
|---|---|---|
| `gke_cluster` | [vystepanenko/tf-google-gke-cluster](https://github.com/vystepanenko/tf-google-gke-cluster) | GKE cluster without a default pool + a custom node pool |
| `tls_private_key` | [den-vasyliev/tf-hashicorp-tls-keys](https://github.com/den-vasyliev/tf-hashicorp-tls-keys) | ECDSA P-256 key pair for Flux |
| `github_repository` | [den-vasyliev/tf-github-repository](https://github.com/den-vasyliev/tf-github-repository) | public repository `flux-gitops` + the public key as a deploy key with write access |
| `flux_bootstrap` | [vystepanenko/tf-fluxcd-flux-bootstrap](https://github.com/vystepanenko/tf-fluxcd-flux-bootstrap) | Flux controllers in `flux-system`, their manifests committed to `flux-gitops/clusters/flux-system` |

How the pieces connect:

- Flux reaches the cluster with the GKE module outputs (API endpoint, CA, access token) — no
  kubeconfig file is read or written.
- Flux reaches GitHub over SSH with the deploy key. The GitHub token is used only by Terraform to
  create the repository and the key; it never reaches the cluster.
- After the bootstrap Flux checks `flux-gitops` every minute and applies `./clusters` on every new
  commit (and every 10 minutes anyway), including its own manifests.

The forks of the GKE, Flux bootstrap and kind modules differ from the originals: the cluster has
`deletion_protection = false` and no default node pool, Flux uses explicit credentials and SSH, kind
writes its kubeconfig to a separate file.

## Layout

| Path | Purpose |
|---|---|
| `main.tf` | GCS backend and the four module calls |
| `variables.tf` | Input variables (below) |
| `vars.tfvars` | Values for the variables, without secrets |
| `.terraform.lock.hcl` | Provider versions pinned by `terraform init` |
| `kind/` | The same Flux setup on a local [kind](https://kind.sigs.k8s.io/) cluster, for tests before GKE (local state) |
| `.gitignore` | Files that must never be committed (see below) |
| `README.md` | This document |

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `GOOGLE_PROJECT` | GCP project ID | string | — | yes |
| `GOOGLE_REGION` | Cluster location; a zone (e.g. `us-central1-c`) creates a zonal cluster | string | `us-central1-c` | no |
| `GKE_NUM_NODES` | Number of nodes in the node pool | number | `2` | no |
| `GKE_MACHINE_TYPE` | Node machine type | string | `g1-small` | no |
| `GITHUB_OWNER` | GitHub account that owns the Flux repository | string | — | yes |
| `GITHUB_TOKEN` | GitHub personal access token (`repo` scope), sensitive | string | — | yes |
| `FLUX_GITHUB_REPO` | Repository created for the Flux manifests | string | `flux-gitops` | no |
| `FLUX_GITHUB_TARGET_PATH` | Path in the repository for the cluster manifests | string | `clusters` | no |

`vars.tfvars` sets `GKE_MACHINE_TYPE = "e2-medium"`: on `g1-small` the GKE system pods take almost all
allocatable memory and two Flux controllers stay `Pending`, so the bootstrap times out.

## Prerequisites

- Terraform, Google Cloud SDK (`gcloud`), the [Flux CLI](https://fluxcd.io/flux/installation/) and `kubectl` for checks
- A GCP project with billing and the `container`, `compute` and `storage` APIs enabled
- A GCS bucket for the state, e.g.:

  ```sh
  gcloud storage buckets create gs://<state-bucket> --project <project-id> \
    --location us-central1 --uniform-bucket-level-access --public-access-prevention
  gcloud storage buckets update gs://<state-bucket> --versioning
  ```

  Set the bucket name in the `backend "gcs"` block in `main.tf`, your project and GitHub account in `vars.tfvars`.
- A classic GitHub personal access token with only the `repo` scope (creates the repository and the
  deploy key). Without `delete_repo` Terraform cannot delete the GitOps repository by accident.
  `repo` still covers all repositories of the account, so give the token a short expiry and revoke it
  when the setup is done.

## Usage

Credentials come from the environment, never from files in the repository. The Google access token
lives about an hour, so export it again before a later run in the same shell:

```sh
export GOOGLE_OAUTH_ACCESS_TOKEN="$(gcloud auth print-access-token)"
read -rsp 'GitHub token: ' TF_VAR_GITHUB_TOKEN; echo; export TF_VAR_GITHUB_TOKEN

terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -var-file=vars.tfvars
terraform apply -var-file=vars.tfvars

unset TF_VAR_GITHUB_TOKEN GOOGLE_OAUTH_ACCESS_TOKEN
```

If `flux_bootstrap_git` fails with a timeout or a connection error right after the cluster was created,
run `apply` again: Terraform keeps the created resources and retries only the bootstrap.

Check the cluster with a separate kubeconfig, so the default `~/.kube/config` is not touched:

```sh
export KUBECONFIG=~/.kube/<cluster>-gke
gcloud container clusters get-credentials main --zone us-central1-c --project <project-id>
flux check
flux get all -A
```

Applications are added by commits to `flux-gitops` — see its README for gBot.

## Local test on kind

`kind/` is a separate root module with local state: the forked kind module (cluster `flux-test`,
kubeconfig `~/.kube/kind-flux`), the same TLS / GitHub / Flux modules and a test repository
`flux-gitops-kind`. It needs Docker and the GitHub token, no cloud credentials:

```sh
cd kind
terraform init
terraform apply
flux --kubeconfig ~/.kube/kind-flux get all -A
```

Tear down: `terraform state rm module.github_repository` (the token can't delete repositories),
`terraform destroy`, then delete the test repository on GitHub. The kind provider removes a
`kind-flux-test` context from `~/.kube/config` on destroy if one exists there.

## Tear down

Destroy only the cluster and Flux; the GitOps repository, its deploy key and the key pair stay:

```sh
terraform destroy -var-file=vars.tfvars -target=module.flux_bootstrap -target=module.gke_cluster
```

`delete_git_manifests = false` keeps `clusters/flux-system` in `flux-gitops`.

Don't run a plain `terraform destroy`: it removes Flux, the cluster, the deploy key and the key pair
first and only then fails with `403` on the repository (a `repo`-only token can't delete it), leaving
a half-destroyed state.

The deploy key keeps write access to `flux-gitops`, and its private key stays in the state (and in the
bucket's old object versions). When the cluster is gone for good, delete the deploy key in the
repository settings (*Deploy keys*) or destroy it explicitly:

```sh
terraform destroy -var-file=vars.tfvars \
  -target=module.github_repository.github_repository_deploy_key.this -target=module.tls_private_key
```

## Cost estimate

With [Infracost](https://www.infracost.io/docs/):

```sh
infracost breakdown --path . --terraform-var-file vars.tfvars
```

## Terraform state and secrets

The state contains the Flux deploy key's private key (write access to `flux-gitops`) and values read by
data sources, including the OAuth access token of whoever ran Terraform (`google_client_config`). Therefore:

- state is kept only in the GCS bucket: private, uniform bucket-level access, public access
  prevention enforced, object versioning on (previous state versions can be restored); `kind/` keeps
  its test state locally and ignored by git;
- grant access to the bucket only to the people who run Terraform: everyone with a project-wide
  Owner / Editor / Storage role can read it, so keep those roles to a minimum;
- `*.tfstate*`, `.terraform/`, saved plans and kubeconfig files are listed in `.gitignore` and
  must never be committed;
- `terraform show` masks sensitive values, `terraform show -json` and the raw state do not —
  don't paste them anywhere.

`vars.tfvars` holds no secrets (project ID, location, node settings, GitHub account and repository
name), so it is committed. The GitHub token is passed as `TF_VAR_GITHUB_TOKEN` only.
