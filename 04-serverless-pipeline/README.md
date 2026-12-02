# 04 · Serverless upload pipeline

Every file uploaded to S3 gets recorded in DynamoDB, through a queue that absorbs spikes and a dead-letter queue that catches failures. No servers anywhere.

```mermaid
flowchart LR
  you([You]) -- "aws s3 cp" --> s3[("S3 uploads bucket")]
  s3 -- "ObjectCreated event" --> sqs["SQS queue"]
  sqs -- "batches of 5" --> fn["Lambda<br/>Python 3.13"]
  fn -- PutItem --> ddb[("DynamoDB<br/>on-demand")]
  sqs -- "failed 3 times" --> dlq["Dead-letter queue"]
```

**Cost:** $0. S3, SQS, Lambda and DynamoDB all stay well inside the free tier. **Time:** about 1.5 hours.

## Run it (one sitting)

```bash
cd 04-serverless-pipeline
terraform init
terraform apply
eval "$(terraform output -raw upload_command)"     # uploads this README
aws s3 cp ../README.md s3://$(terraform output -raw bucket)/another-file.md
eval "$(terraform output -raw scan_command)"       # both files are in the table within seconds
```

**Break it on purpose:**

```bash
terraform apply -var break_lambda=true
aws s3 cp ../SETUP.md s3://$(terraform output -raw bucket)/will-fail.md
# wait about 3 minutes: 3 tries x 60-second visibility timeout
eval "$(terraform output -raw dlq_count_command)"  # ApproximateNumberOfMessages = 1
terraform apply -var break_lambda=false     # fixed again
```

Then:

```bash
terraform destroy
../scripts/check-leftovers.sh
```

## Screenshots to take

1. The DynamoDB table's items in the console.
2. The Lambda's CloudWatch logs showing `{"saved": 1}`.
3. The dead-letter queue holding the failed message.
4. The Lambda role's policy, showing it can only touch this queue, table and log group.

## Walkthrough

- **`aws_s3_bucket_notification`** sends an event to SQS on every `ObjectCreated`. The **queue policy** lets only the S3 service, and only for this bucket (`aws:SourceArn`), send to the queue. `depends_on` makes sure the policy exists first, or S3 refuses to save the notification.
- **Why a queue between S3 and Lambda?** It decouples them. If Lambda is slow, failing or throttled, messages wait safely in SQS instead of being lost.
- **`aws_sqs_queue.uploads`**: `visibility_timeout_seconds = 60` is 6 times the Lambda timeout, so a message being processed doesn't reappear and get processed twice. `receive_wait_time_seconds = 20` turns on long polling. The `redrive_policy` moves a message to the DLQ after 3 failed receives.
- **`aws_dynamodb_table`**: on-demand (`PAY_PER_REQUEST`), so there's no capacity to plan and it costs nothing when idle. The partition key is the object key.
- **`data.archive_file`** zips `lambda/handler.py`, and `source_code_hash` makes Terraform redeploy the function whenever the code changes.
- **`aws_cloudwatch_log_group`** is created by Terraform with 1-day retention. Otherwise Lambda would create it with logs kept forever, and `terraform destroy` wouldn't remove it.
- **IAM role, least privilege:** receive and delete on this one queue, `PutItem` on this one table, write to this one log group. Nothing else.
- **`lambda/handler.py`** loops over SQS records, skips S3's one-time test event, URL-decodes the key (S3 sends spaces as `+`), and writes one item per file. With `FAIL_ON_PURPOSE` set it raises an error, which tells SQS to keep the message for a retry.
- **`aws_lambda_event_source_mapping`**: Lambda polls the queue for you and calls the function with up to 5 messages at a time.

## Interview questions this answers

- *Messages are being processed twice. Why?* The visibility timeout is shorter than the processing time.
- *How do you keep failing messages from blocking a queue forever?* A dead-letter queue with a `maxReceiveCount`.
- *SQS vs SNS vs EventBridge?* SQS queues work for one consumer, SNS pushes copies to many subscribers, and EventBridge routes events by rules.
- *Lambda vs Fargate?* Lambda for event-driven work under 15 minutes. Fargate for long-running or container-based work.
- *DynamoDB on-demand vs provisioned?* On-demand for spiky or unknown traffic. Provisioned (with auto scaling) for steady, predictable traffic at a lower price.

## What I learned

_Write 3–5 sentences in your own words here._
