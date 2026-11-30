#################
#   TERRAFORM   #
#################

terraform {
  required_version = "~> 1.0"

  backend "s3" {
    bucket = "beachplum-terraform"
    key    = "beachplum-io/brutalismbot/db/terraform.tfstate"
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
    "brutalismbot:app" = "db"
    "git:repo"         = "beachplum-io/brutalismbot"
  }
}

#############
#   TABLE   #
#############

resource "aws_dynamodb_table" "table" {
  name = "brutalismbot"

  hash_key  = "Id"
  range_key = "Kind"

  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  billing_mode   = "PAY_PER_REQUEST"
  read_capacity  = 0
  write_capacity = 0

  dynamic "attribute" {
    for_each = {
      Id        = "S"
      Kind      = "S"
      CreatedAt = "S"
    }

    content {
      name = attribute.key
      type = attribute.value
    }
  }

  global_secondary_index {
    name            = "Kind"
    projection_type = "ALL"
    read_capacity   = 0
    write_capacity  = 0

    key_schema {
      attribute_name = "Kind"
      key_type       = "HASH"
    }

    key_schema {
      attribute_name = "CreatedAt"
      key_type       = "RANGE"
    }
  }

  ttl {
    attribute_name = "TTL"
    enabled        = true
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_dynamodb_table_item" "cursor" {
  table_name = aws_dynamodb_table.table.name
  hash_key   = aws_dynamodb_table.table.hash_key
  range_key  = aws_dynamodb_table.table.range_key

  item = jsonencode({
    Id        = { S = "r/brutalism" }
    Kind      = { S = "cursor" }
    CreatedAt = { S = "1970-01-01T00:00:00Z" }
  })

  lifecycle {
    ignore_changes = [item]
  }
}
