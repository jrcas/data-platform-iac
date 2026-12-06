terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
}

# Points the AWS provider at LocalStack. Dummy credentials are fine locally.
# For real AWS, a separate env (infra/envs/dev) drops the endpoints and uses a role.
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true
  endpoints {
    s3  = "http://localhost:4566"
    iam = "http://localhost:4566"
    sts = "http://localhost:4566"
  }
}

module "storage" {
  source      = "../../modules/storage"
  name_prefix = "dataplat-local"
  tags        = { project = "data-platform-iac", env = "local", owner = "data-eng" }
}

output "buckets" { value = module.storage.bucket_names }
output "job_role_arn" { value = module.storage.job_role_arn }
