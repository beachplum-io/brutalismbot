#################
#   TERRAFORM   #
#################

terraform {
  required_version = "~> 1.0"

  backend "s3" {
    bucket = "beachplum-terraform"
    key    = "beachplum-io/brutalismbot/screen/terraform.tfstate"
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

#################
#   VARIABLES   #
#################

variable "slack_api_token" {
  type      = string
  sensitive = true
}

##############
#   LOCALS   #
##############

locals {
  name   = "brutalismbot-screen"
  region = "us-west-2"

  tags = {
    "brutalismbot:app" = "screen"
    "git:repo"         = "beachplum-io/brutalismbot"
  }
}

############
#   DATA   #
############

data "aws_dynamodb_table" "table" {
  name = "brutalismbot"
}

data "aws_lambda_function" "s3_presign" {
  function_name = "brutalismbot-functions-s3-presign"
}

data "aws_lambda_function" "slice" {
  function_name = "brutalismbot-functions-slice"
}

###################
#   EVENTBRIDGE   #
###################

resource "aws_cloudwatch_event_connection" "slack" {
  name               = local.name
  description        = "${local.name} Slack API connection"
  authorization_type = "API_KEY"

  auth_parameters {
    api_key {
      key   = "authorization"
      value = "Bearer ${var.slack_api_token}"
    }
  }
}

######################
#   STEP FUNCTIONS   #
######################

resource "aws_iam_role" "states" {
  name = "${local.name}-states"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AssumeRole"
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "states.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "states" {
  for_each = {
    DynamoDB = {
      Version = "2012-10-17"
      Statement = [{
        Sid    = "DynamoDB"
        Effect = "Allow"
        Action = ["dynamodb:GetItem", "dynamodb:Query"]
        Resource = [
          data.aws_dynamodb_table.table.arn,
          "${data.aws_dynamodb_table.table.arn}/index/*",
        ]
      }]
    }
    EventBridge = {
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "InvokeHttp"
          Effect   = "Allow"
          Action   = "states:InvokeHTTPEndpoint"
          Resource = "*"
          Condition = {
            StringEquals = { "states:HTTPMethod" = ["GET", "POST"] }
            StringLike   = { "states:HTTPEndpoint" = "https://slack.com/api/*" }
          }
        },
        {
          Sid      = "GetConnection"
          Effect   = "Allow"
          Action   = "events:RetrieveConnectionCredentials"
          Resource = aws_cloudwatch_event_connection.slack.arn
        },
        {
          Sid      = "GetSecret"
          Effect   = "Allow"
          Action   = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
          Resource = aws_cloudwatch_event_connection.slack.secret_arn
        }
      ]
    }
    Lambda = {
      Version = "2012-10-17"
      Statement = [{
        Sid    = "S3Presign"
        Effect = "Allow"
        Action = "lambda:InvokeFunction"
        Resource = [
          data.aws_lambda_function.s3_presign.arn,
          data.aws_lambda_function.slice.arn,
        ]
      }]
    }
  }

  name   = each.key
  policy = jsonencode(each.value)
  role   = aws_iam_role.states.id
}

resource "aws_sfn_state_machine" "states" {
  name     = local.name
  role_arn = aws_iam_role.states.arn

  definition = jsonencode(yamldecode(templatefile("${path.module}/states.asl.yaml", {
    connection_arn = aws_cloudwatch_event_connection.slack.arn
    table_name     = data.aws_dynamodb_table.table.name
  })))
}
