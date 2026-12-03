# 03. Logging

If you cannot answer "which principal made this call, from where, and when" within an hour, every other incident step slows down. Logs also have to survive the attacker. Store them where workload admins cannot delete them.

## Organization trail (AWS-LOG-01)

One organization trail from the management account (or a delegated admin for CloudTrail) covers every member account, including new ones.

```bash
aws cloudtrail describe-trails --query 'trailList[].{name:Name,org:IsOrganizationTrail,multi:IsMultiRegionTrail,validation:LogFileValidationEnabled,bucket:S3BucketName}'
aws cloudtrail get-trail-status --name org-trail --query '{logging:IsLogging,lastDelivery:LatestDeliveryTime,lastError:LatestDeliveryError}'
```

Expect `org`, `multi`, and `validation` true, and no delivery error. Include global service events (the default for multi region trails). Encrypt with a KMS key owned by `log-archive`.

Member accounts can still create their own trails. That is fine. They cannot stop the org trail.

## Protect the archive (AWS-LOG-02)

The log archive bucket:

- Lives in `log-archive`, not the management account.
- Bucket policy allows `s3:PutObject` only from the CloudTrail and Config service principals with `aws:SourceOrgID` set to your org.
- Object Lock in compliance mode for your retention period, or at least a bucket policy that denies `s3:DeleteObject*` and `s3:PutLifecycleConfiguration` to everyone except a named retention role.
- Versioning on, MFA delete if you manage it with the root user.
- Block Public Access on (AWS-DATA-01). Access logs for this bucket go to a second bucket in the same account.

```bash
aws s3api get-object-lock-configuration --bucket example-org-log-archive
aws s3api get-bucket-policy --bucket example-org-log-archive --query Policy --output text | jq .
```

## Data events (AWS-LOG-03)

Management events show `PutBucketPolicy`. They do not show `GetObject`. If a bucket holds customer data, you need data events to answer "what was read".

Use advanced event selectors and scope them. Logging every S3 data event in a busy org gets expensive fast.

```json
[
  {
    "Name": "Sensitive S3 objects",
    "FieldSelectors": [
      { "Field": "eventCategory", "Equals": ["Data"] },
      { "Field": "resources.type", "Equals": ["AWS::S3::Object"] },
      { "Field": "resources.ARN", "StartsWith": ["arn:aws:s3:::example-customer-exports/"] }
    ]
  }
]
```

Add Lambda invoke events for functions that move money or handle authentication.

## AWS Config (AWS-LOG-04)

Config gives you resource history ("what did this security group look like on Tuesday") and powers most compliance rules referenced in this repo. Record all supported resource types in every enabled region. Record global resources (IAM) in one region only to avoid duplicates. Aggregate in `security-tooling`.

```bash
for r in $(aws ec2 describe-regions --query 'Regions[].RegionName' --output text); do
  printf '%s ' "$r"
  aws configservice describe-configuration-recorder-status --region "$r" \
    --query 'ConfigurationRecordersStatus[0].recording' --output text
done
```

## VPC flow logs (AWS-LOG-05)

Flow logs at the VPC level, all traffic (accept and reject), to S3 in `log-archive` or to CloudWatch with retention. Use a custom format with `pkt-srcaddr`, `pkt-dstaddr`, `flow-direction`, and `tcp-flags` so NAT and load balancer traffic is readable.

## Retention (AWS-LOG-06)

CloudWatch log groups default to never expire, which is a cost problem. Teams then delete them by hand, which is a forensics problem. Set retention explicitly on every group, and enforce it with the Config rule `cw-loggroup-retention-period-check`.

```bash
aws logs describe-log-groups --query 'logGroups[?retentionInDays==null].logGroupName'
```

Keep CloudTrail at least 365 days. Banking and payments regulators often require longer. Move to Glacier tiers after 90 days if cost matters.

## Edge and DNS logs (AWS-LOG-07)

Application incidents need edge logs:

| Source | Setting |
| --- | --- |
| ALB and NLB | `access_logs.s3.enabled = true` |
| CloudFront | Standard logging or real time logs |
| AWS WAF | Logging configuration to S3, CloudWatch, or Firehose, with redacted fields for auth headers |
| Route 53 Resolver | Query logging config associated with production VPCs |

Resolver query logs are the cheapest way to spot an instance talking to a mining pool or an exfil domain.
