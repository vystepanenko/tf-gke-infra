# GKE cluster infrastructure (Terraform)

Creates a zonal Google Kubernetes Engine cluster with a custom node pool, using the
[tf-google-gke-cluster](https://github.com/vystepanenko/tf-google-gke-cluster) module.
Terraform state is stored remotely in a Google Cloud Storage bucket.

## Files

| File | Purpose |
|---|---|
| `main.tf` | GCS backend and the `gke_cluster` module call |
| `variables.tf` | Input variables: `GOOGLE_PROJECT`, `GOOGLE_REGION`, `GKE_NUM_NODES` |
| `vars.tfvars` | Values for the variables |
| `.terraform.lock.hcl` | Provider versions pinned by `terraform init` |
| `.gitignore` | Files that must never be committed (see below) |
| `README.md` | This document |

## Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `GOOGLE_PROJECT` | GCP project ID | string | — | yes |
| `GOOGLE_REGION` | Cluster location; a zone (e.g. `us-central1-c`) creates a zonal cluster | string | `us-central1-c` | no |
| `GKE_NUM_NODES` | Number of nodes in the node pool | number | `2` | no |

The machine type comes from the module default (`g1-small`).

## Prerequisites

- Terraform, Google Cloud SDK (`gcloud`)
- A GCP project with billing and the `container`, `compute` and `storage` APIs enabled
- A GCS bucket for the state, e.g.:

  ```sh
  gcloud storage buckets create gs://<state-bucket> --project <project-id> \
    --location us-central1 --uniform-bucket-level-access --public-access-prevention
  gcloud storage buckets update gs://<state-bucket> --versioning
  ```

  Set the bucket name in the `backend "gcs"` block in `main.tf`, and your project in `vars.tfvars`.

## Usage

Terraform reads credentials from Application Default Credentials, or from a short-lived token.
The token lives about an hour, so export it again before a later run in the same shell:

```sh
export GOOGLE_OAUTH_ACCESS_TOKEN="$(gcloud auth print-access-token)"

terraform init
terraform fmt -check
terraform validate
terraform plan -var-file=vars.tfvars
terraform apply -var-file=vars.tfvars
terraform show
terraform destroy -var-file=vars.tfvars
```

Cost estimate with [Infracost](https://www.infracost.io/docs/):

```sh
infracost breakdown --path . --terraform-var-file vars.tfvars
```

## Terraform state and secrets

The state contains values read by data sources, including the OAuth access token of whoever ran
Terraform (`google_client_config`). Therefore:

- state is kept only in the GCS bucket: private, uniform bucket-level access, public access
  prevention enforced, object versioning on (previous state versions can be restored);
- grant access to the bucket only to the people who run Terraform: everyone with a project-wide
  Owner / Editor / Storage role can read it, so keep those roles to a minimum;
- `*.tfstate*`, `.terraform/`, saved plans and kubeconfig files are listed in `.gitignore` and
  must never be committed;
- `terraform show` masks sensitive values, `terraform show -json` and the raw state do not —
  don't paste them anywhere.

`vars.tfvars` holds no secrets (project ID, location, node count), so it is committed.
Credentials are never stored in the repository: they come from the environment.
