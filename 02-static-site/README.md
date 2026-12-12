# 02 · Static site on S3 + CloudFront

A copy of Purely Earthbound served worldwide over HTTPS. The S3 bucket stays completely private: only this CloudFront distribution can read it.

```mermaid
flowchart LR
  user([Visitor]) -- HTTPS --> cf["CloudFront<br/>edge cache"]
  cf -- "signed request (OAC)" --> s3[("Private S3 bucket<br/>SSE-S3 encrypted")]
  user -. "direct S3 URL: 403 Access Denied" .-> s3
```

**Cost:** $0. CloudFront's always-free tier covers 1 TB and 10 million requests a month, and the bucket holds a few files. You could even leave it running. **Time:** about 1.5 hours, plus 5–15 minutes waiting for CloudFront to deploy.

## Run it (one sitting)

1. Replace the files in `site/` with your Purely Earthbound files (`index.html` must be at the top level).
2. Build it:

```bash
cd 02-static-site
terraform init
terraform apply          # CloudFront takes 5–15 minutes, don't cancel
terraform output site_url
terraform output direct_s3_url
```

3. Open `site_url`: the site loads over HTTPS. Open `direct_s3_url`: **Access Denied**. That's the point.
4. Change a page, run `terraform apply` again, then clear CloudFront's cache so visitors see it:

```bash
aws cloudfront create-invalidation --distribution-id $(terraform output -raw distribution_id) --paths "/*"
```

5. Tear down (CloudFront takes another 5–15 minutes to disable and delete):

```bash
terraform destroy
../scripts/check-leftovers.sh
```

## Screenshots to take

1. The site loading on the `https://...cloudfront.net` address.
2. The direct S3 URL showing AccessDenied.
3. The bucket's Permissions tab: Block Public Access all on, and the bucket policy.
4. The finished invalidation in the CloudFront console.

## Walkthrough

- **`random_id.suffix`**: bucket names are global across all AWS accounts, so a random suffix avoids clashes.
- **`aws_s3_bucket` + `public_access_block` + `ownership_controls`**: a private bucket with ACLs turned off. `force_destroy` lets `terraform destroy` delete it with files inside.
- **Encryption:** SSE-S3 (free) by default. The switch `use_customer_managed_key = true` uses your own KMS key instead, with a key policy that lets only this distribution decrypt. It's off because a customer managed key costs about $1/month and takes 7+ days to delete. **Why not the free `aws/s3` key?** CloudFront needs permission in the key policy to decrypt, and you can't edit an AWS managed key's policy. That's a classic exam trap.
- **`aws_s3_object.site` with `for_each = fileset(...)`**: uploads every file in `site/`, sets the right `Content-Type` from the extension, and uses `etag = filemd5(...)` so only changed files are re-uploaded.
- **`aws_cloudfront_origin_access_control`**: OAC makes CloudFront sign its requests to S3 (SigV4). It replaced the older Origin Access Identity (OAI).
- **`aws_cloudfront_distribution`**: `redirect-to-https` forces HTTPS, the AWS managed `CachingOptimized` policy caches at the edge, `compress` gzips text, `PriceClass_100` uses only the cheapest edge locations, and the default certificate gives free HTTPS on the `cloudfront.net` name. A custom domain would need an ACM certificate **in us-east-1**.
- **`aws_s3_bucket_policy`**: two statements. *Allow* `s3:GetObject` only to the CloudFront service, only when `AWS:SourceArn` is this distribution. *Deny* everything when `aws:SecureTransport` is false, so plain HTTP is refused even to you.

## Interview questions this answers

- *How do you stop users bypassing CloudFront to S3?* OAC plus a bucket policy scoped to the distribution's ARN.
- *How do you serve a static site fast worldwide over HTTPS?* CloudFront in front of a private S3 bucket, with ACM for custom domains (certificate in us-east-1).
- *Users see old content after a deploy. Why, and what's the fix?* The edge is caching it. Run an invalidation, or use versioned file names.
- *How do you force HTTPS to S3?* A bucket policy that denies requests where `aws:SecureTransport` is false.

## What I learned

The bucket is private so that no one can bypass CloudFront and access the bucket directly. Anyone can visit the site through CloudFront, but only my CloudFront distribution has permission to read the bucket, using Origin Access Control (OAC) and a bucket policy. The invalidation made CloudFront's cached files invalid, so the edge locations had to fetch fresh copies from S3. This is commonly used after updates so CloudFront's cache doesn't send users old information.
