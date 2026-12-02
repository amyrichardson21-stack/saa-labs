output "bucket" {
  value = aws_s3_bucket.uploads.bucket
}

output "table" {
  value = aws_dynamodb_table.uploads.name
}

output "upload_command" {
  value = "aws s3 cp ./README.md s3://${aws_s3_bucket.uploads.bucket}/"
}

output "scan_command" {
  value = "aws dynamodb scan --table-name ${aws_dynamodb_table.uploads.name} --output table"
}

output "dlq_count_command" {
  value = "aws sqs get-queue-attributes --queue-url ${aws_sqs_queue.dlq.id} --attribute-names ApproximateNumberOfMessages"
}
