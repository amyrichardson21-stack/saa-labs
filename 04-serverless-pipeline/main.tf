# Project 04: S3 upload -> SQS (with a dead-letter queue) -> Lambda -> DynamoDB.
# Everything here is serverless and well inside the free tier.

locals {
  name = "saa-04"
}

resource "random_id" "suffix" {
  byte_length = 3
}

# ---------- the upload bucket ----------
resource "aws_s3_bucket" "uploads" {
  bucket        = "${local.name}-uploads-${random_id.suffix.hex}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "uploads" {
  bucket                  = aws_s3_bucket.uploads.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---------- queues ----------
resource "aws_sqs_queue" "dlq" {
  name                      = "${local.name}-uploads-dlq"
  message_retention_seconds = 345600 # 4 days, plenty of time to look at failures
}

resource "aws_sqs_queue" "uploads" {
  name = "${local.name}-uploads"
  # Must be longer than the Lambda timeout, or a message being worked on
  # becomes visible again and gets processed twice. AWS suggests 6x.
  visibility_timeout_seconds = 60
  receive_wait_time_seconds  = 20 # long polling: fewer empty receives
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 3
  })
}

# Let S3 (and only this bucket) send messages to the queue.
resource "aws_sqs_queue_policy" "uploads" {
  queue_url = aws_sqs_queue.uploads.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "s3.amazonaws.com" }
      Action    = "sqs:SendMessage"
      Resource  = aws_sqs_queue.uploads.arn
      Condition = { ArnEquals = { "aws:SourceArn" = aws_s3_bucket.uploads.arn } }
    }]
  })
}

resource "aws_s3_bucket_notification" "uploads" {
  bucket = aws_s3_bucket.uploads.id
  queue {
    queue_arn = aws_sqs_queue.uploads.arn
    events    = ["s3:ObjectCreated:*"]
  }
  depends_on = [aws_sqs_queue_policy.uploads]
}

# ---------- DynamoDB ----------
resource "aws_dynamodb_table" "uploads" {
  name         = "${local.name}-uploads"
  billing_mode = "PAY_PER_REQUEST" # on-demand: no capacity to plan, pay per request
  hash_key     = "object_key"
  attribute {
    name = "object_key"
    type = "S"
  }
}

# ---------- Lambda ----------
data "archive_file" "lambda" {
  type        = "zip"
  source_file = "${path.module}/lambda/handler.py"
  output_path = "${path.module}/.build/lambda.zip"
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.name}-record-upload"
  retention_in_days = 1 # logs delete themselves after a day
}

resource "aws_iam_role" "lambda" {
  name = "${local.name}-record-upload"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Least privilege: exactly what the function needs, on exactly these resources.
resource "aws_iam_role_policy" "lambda" {
  name = "least-privilege"
  role = aws_iam_role.lambda.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadTheQueue"
        Effect   = "Allow"
        Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
        Resource = aws_sqs_queue.uploads.arn
      },
      {
        Sid      = "WriteTheTable"
        Effect   = "Allow"
        Action   = "dynamodb:PutItem"
        Resource = aws_dynamodb_table.uploads.arn
      },
      {
        Sid      = "WriteItsLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.lambda.arn}:*"
      }
    ]
  })
}

resource "aws_lambda_function" "record_upload" {
  function_name    = "${local.name}-record-upload"
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.13"
  handler          = "handler.handler"
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  timeout          = 10
  memory_size      = 128

  environment {
    variables = {
      TABLE_NAME      = aws_dynamodb_table.uploads.name
      FAIL_ON_PURPOSE = var.break_lambda ? "true" : "false"
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda, aws_iam_role_policy.lambda]
}

resource "aws_lambda_event_source_mapping" "uploads" {
  event_source_arn = aws_sqs_queue.uploads.arn
  function_name    = aws_lambda_function.record_upload.arn
  batch_size       = 5
}
