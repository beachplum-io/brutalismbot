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
  name = aws_iam_role.states.name
  role = aws_iam_role.states.id

  policy = jsonencode({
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
  })
}

resource "aws_sfn_state_machine" "states" {
  definition = jsonencode(yamldecode(file("${path.module}/states.asl.yaml")))
  name       = local.name
  role_arn   = aws_iam_role.states.arn
}

#############
#   PIPES   #
#############

resource "aws_iam_role" "pipes" {
  name = "${local.name}-pipes"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AssumeRole"
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "pipes.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "pipes" {
  for_each = {
    dynamodb = {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "ReadStream"
        Effect   = "Allow"
        Resource = data.aws_dynamodb_table.table.stream_arn
        Action = [
          "dynamodb:DescribeStream",
          "dynamodb:GetRecords",
          "dynamodb:GetShardIterator",
          "dynamodb:ListStreams",
        ]
      }]
    }
    states = {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "StartExection"
        Effect   = "Allow"
        Action   = "states:StartExecution"
        Resource = aws_sfn_state_machine.states.arn
      }]
    }
  }

  name   = each.key
  policy = jsonencode(each.value)
  role   = aws_iam_role.pipes.id
}

resource "aws_pipes_pipe" "pipes" {
  desired_state = "STOPPED"
  name          = local.name
  role_arn      = aws_iam_role.pipes.arn
  source        = data.aws_dynamodb_table.table.stream_arn
  target        = aws_sfn_state_machine.states.arn

  log_configuration {
    include_execution_data = []
    level                  = "OFF"
  }

  source_parameters {
    dynamodb_stream_parameters {
      batch_size                    = 1
      starting_position             = "LATEST"
      maximum_record_age_in_seconds = -1
      maximum_retry_attempts        = -1
    }

    filter_criteria {
      filter {
        pattern = jsonencode({
          eventName = ["INSERT"]
          dynamodb  = { Keys = { Kind = { S = ["reddit.post"] } } }
        })
      }
    }
  }

  target_parameters {
    step_function_state_machine_parameters {
      invocation_type = "FIRE_AND_FORGET"
    }
  }

  depends_on = [aws_iam_role_policy.pipes]
}
