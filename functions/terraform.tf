#################
#   TERRAFORM   #
#################

terraform {
  required_version = "~> 1.0"

  backend "s3" {
    bucket = "beachplum-terraform"
    key    = "beachplum-io/brutalismbot/functions/terraform.tfstate"
    region = "us-west-2"
  }
}

###########
#   AWS   #
###########

provider "aws" {
  region = local.region

  default_tags {
    tags = local.tags
  }
}

##############
#   LOCALS   #
##############

locals {
  name   = "brutalismbot-functions"
  region = "us-west-2"

  tags = {
    "brutalismbot:app" = "functions"
    "git:repo"         = "beachplum-io/brutalismbot"
  }
}

###################
#   S3 DOWNLOAD   #
###################

data "archive_file" "s3_download" {
  type        = "zip"
  source_file = "${path.module}/s3-download/index.rb"
  output_path = "${path.module}/s3-download/package.zip"
}

resource "aws_iam_role" "s3_download" {
  name = "${local.name}-s3-download"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AssumeRole"
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "s3_download" {
  for_each = {
    S3 = {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "S3Write"
        Effect   = "Allow"
        Action   = "s3:PutObject"
        Resource = "arn:aws:s3:::brutalismbot/*"
      }]
    }
  }

  name   = each.key
  policy = jsonencode(each.value)
  role   = aws_iam_role.s3_download.id
}

resource "aws_lambda_function" "s3_download" {
  architectures    = ["arm64"]
  filename         = data.archive_file.s3_download.output_path
  function_name    = "${local.name}-s3-download"
  handler          = "index.download"
  memory_size      = 1024
  role             = aws_iam_role.s3_download.arn
  runtime          = "ruby4.0"
  source_code_hash = data.archive_file.s3_download.output_base64sha256
  timeout          = 60
}

##################
#   S3 PRESIGN   #
##################

data "archive_file" "s3_presign" {
  type        = "zip"
  source_file = "${path.module}/s3-presign/index.rb"
  output_path = "${path.module}/s3-presign/package.zip"
}

resource "aws_iam_role" "s3_presign" {
  name = "${local.name}-s3-presign"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AssumeRole"
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "s3_presign" {
  for_each = {
    S3 = {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "S3Write"
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "arn:aws:s3:::brutalismbot/*"
      }]
    }
  }

  name   = each.key
  policy = jsonencode(each.value)
  role   = aws_iam_role.s3_presign.id
}

resource "aws_lambda_function" "s3_presign" {
  architectures    = ["arm64"]
  filename         = data.archive_file.s3_presign.output_path
  function_name    = "${local.name}-s3-presign"
  handler          = "index.presign"
  role             = aws_iam_role.s3_presign.arn
  runtime          = "ruby4.0"
  source_code_hash = data.archive_file.s3_presign.output_base64sha256
}

#############
#   SLICE   #
#############

data "archive_file" "slice" {
  type        = "zip"
  source_file = "${path.module}/slice/index.rb"
  output_path = "${path.module}/slice/package.zip"
}

resource "aws_iam_role" "slice" {
  name = "${local.name}-slice"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AssumeRole"
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_lambda_function" "slice" {
  architectures    = ["arm64"]
  filename         = data.archive_file.slice.output_path
  function_name    = "${local.name}-slice"
  handler          = "index.slice"
  role             = aws_iam_role.slice.arn
  runtime          = "ruby4.0"
  source_code_hash = data.archive_file.slice.output_base64sha256
}

###############
#   OUTPUTS   #
###############

output "s3_download" { value = aws_lambda_function.s3_download.arn }
output "s3_presign" { value = aws_lambda_function.s3_presign.arn }
output "slice" { value = aws_lambda_function.slice.arn }
