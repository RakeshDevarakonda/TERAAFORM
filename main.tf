terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    bitbucket = {
      source  = "DrFaust92/bitbucket"
      version = "~> 2.30"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

provider "bitbucket" {
  username = var.bitbucket_username
  password = var.bitbucket_password
}

# -----------------------
# VARIABLES
# -----------------------
variable "bitbucket_username" {
  description = "Bitbucket Username (email)"
  type        = string
}

variable "bitbucket_password" {
  description = "Bitbucket App Password"
  type        = string
  sensitive   = true
}

variable "bitbucket_workspace" {
  description = "Bitbucket Workspace Name"
  type        = string
}

variable "bitbucket_project" {
  description = "Bitbucket Project Key (optional)"
  type        = string
  default     = ""
}

# -----------------------
# S3 BUCKETS
# -----------------------

resource "aws_s3_bucket" "buckets" {

  for_each = local.buckets

  bucket = each.value.name

  tags = {
    Name = each.key
  }
}



# -----------------------
# IAM Role for each Lambda
# -----------------------
resource "aws_iam_role" "lambda_roles" {
  for_each = local.lambdas

  name = "${each.key}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

# Attach basic Lambda execution policy to each role
resource "aws_iam_role_policy_attachment" "lambda_basic_policy" {
  for_each = aws_iam_role.lambda_roles

  role       = each.value.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# -----------------------
# Zip the source code
# -----------------------
data "archive_file" "lambda_zips" {
  for_each = local.lambdas

  type        = "zip"
  source_dir  = "${path.module}/lamda"
  output_path = "${path.module}/${each.value.filename}"
}

# -----------------------
# Lambda functions dynamically
# -----------------------
resource "aws_lambda_function" "lambda_functions" {
  for_each = local.lambdas

  function_name = each.value.name
  role          = aws_iam_role.lambda_roles[each.key].arn
  runtime       = "nodejs18.x"
  handler       = each.value.handler
  filename      = data.archive_file.lambda_zips[each.key].output_path
  source_code_hash = data.archive_file.lambda_zips[each.key].output_base64sha256
}