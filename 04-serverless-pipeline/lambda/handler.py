"""Project 04 Lambda: record every file uploaded to S3 in a DynamoDB table.

Flow: S3 upload -> S3 event notification -> SQS queue -> this function -> DynamoDB.
"""
import json
import os
from urllib.parse import unquote_plus

import boto3

TABLE = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
FAIL_ON_PURPOSE = os.environ.get("FAIL_ON_PURPOSE") == "true"


def handler(event, context):
    if FAIL_ON_PURPOSE:
        # Raising an error means SQS keeps the messages. After 3 failed tries
        # (maxReceiveCount in the redrive policy) they move to the DLQ.
        raise RuntimeError("Failing on purpose to test the dead-letter queue")

    saved = 0
    for record in event["Records"]:            # one record per SQS message
        body = json.loads(record["body"])
        if body.get("Event") == "s3:TestEvent":  # S3 sends this once when the notification is set up
            continue
        for s3_record in body.get("Records", []):  # one record per uploaded object
            obj = s3_record["s3"]["object"]
            TABLE.put_item(Item={
                "object_key": unquote_plus(obj["key"]),  # S3 URL-encodes keys, e.g. spaces become +
                "size_bytes": obj.get("size", 0),
                "bucket": s3_record["s3"]["bucket"]["name"],
                "uploaded_at": s3_record["eventTime"],
            })
            saved += 1

    print(json.dumps({"saved": saved}))
    return {"saved": saved}
