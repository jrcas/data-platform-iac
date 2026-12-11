# Lakehouse storage: one bucket per layer, versioned, encrypted, never public.
variable "name_prefix" { type = string }
variable "layers" {
  type    = list(string)
  default = ["bronze", "silver", "gold"]
}
variable "tags" {
  type    = map(string)
  default = {}
}

resource "aws_s3_bucket" "layer" {
  for_each = toset(var.layers)
  bucket   = "${var.name_prefix}-${each.key}"
  tags     = merge(var.tags, { layer = each.key })
}

resource "aws_s3_bucket_versioning" "layer" {
  for_each = toset(var.layers)
  bucket   = aws_s3_bucket.layer[each.key].id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "layer" {
  for_each = toset(var.layers)
  bucket   = aws_s3_bucket.layer[each.key].id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "layer" {
  for_each                = toset(var.layers)
  bucket                  = aws_s3_bucket.layer[each.key].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Least privilege: the daily job may only write under bronze/ and read nothing else.
data "aws_iam_policy_document" "job_write_bronze" {
  statement {
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.layer["bronze"].arn}/events/*"]
  }
}

data "aws_iam_policy_document" "job_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "job" {
  name               = "${var.name_prefix}-daily-job"
  assume_role_policy = data.aws_iam_policy_document.job_trust.json
  tags               = var.tags
}

resource "aws_iam_role_policy" "job" {
  name   = "write-bronze"
  role   = aws_iam_role.job.id
  policy = data.aws_iam_policy_document.job_write_bronze.json
}

output "bucket_names" { value = { for k, b in aws_s3_bucket.layer : k => b.bucket } }
output "job_role_arn" { value = aws_iam_role.job.arn }
