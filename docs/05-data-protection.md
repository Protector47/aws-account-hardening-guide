# 05. Data protection

Public buckets and public snapshots are still the most common AWS data exposure. Both have account level switches now. Turn them on and keep them on.

## S3 Block Public Access (AWS-DATA-01)

Set all four account level settings in every account, as part of account vending:

```bash
aws s3control put-public-access-block --account-id 111122223333 \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3control get-public-access-block --account-id 111122223333
```

Public websites go through CloudFront with Origin Access Control, so the bucket stays private. If a team says they need a public bucket, that is a design review, not a ticket. Protect the setting with an SCP that denies `s3:PutAccountPublicAccessBlock` outside the security role.

## ACLs off (AWS-DATA-02)

ACLs are a second, hard to audit permission system. Set Object Ownership to `BucketOwnerEnforced` on every bucket. It is the default for new buckets since April 2023. Older buckets need a check:

```bash
for b in $(aws s3api list-buckets --query 'Buckets[].Name' --output text); do
  printf '%s ' "$b"
  aws s3api get-bucket-ownership-controls --bucket "$b" \
    --query 'OwnershipControls.Rules[0].ObjectOwnership' --output text 2>/dev/null || echo "none"
done
```

## TLS only (AWS-DATA-03)

Deny requests where `aws:SecureTransport` is false. The RCP in AWS-ORG-06 does this org wide. Without the RCP, add this to each bucket policy:

```json
{
  "Sid": "DenyInsecureTransport",
  "Effect": "Deny",
  "Principal": "*",
  "Action": "s3:*",
  "Resource": ["arn:aws:s3:::example-bucket", "arn:aws:s3:::example-bucket/*"],
  "Condition": { "Bool": { "aws:SecureTransport": "false" } }
}
```

## KMS (AWS-DATA-04)

AWS managed keys are fine for low risk data. For regulated or customer data, use customer managed keys because you control the key policy, and the key policy is a second access check that a broad IAM policy cannot skip.

Key policy rules:

- Keep the account root statement, or you can lock yourself out of the key.
- Separate administrators (`kms:Create*`, `kms:Put*`, `kms:ScheduleKeyDeletion`) from users (`kms:Encrypt`, `kms:Decrypt`, `kms:GenerateDataKey*`). Nobody gets both except the root statement.
- Use `kms:ViaService` so the key can only be used through the service it protects, for example `s3.eu-west-1.amazonaws.com`.
- Turn on automatic rotation.
- Alert on `ScheduleKeyDeletion` and `DisableKey`. A deleted key is permanent data loss.

```bash
aws kms get-key-rotation-status --key-id <key-id>
aws kms get-key-policy --key-id <key-id> --policy-name default --output text | jq .
```

## EBS encryption by default (AWS-DATA-05)

It is a per region setting. Turn it on in every enabled region:

```bash
for r in $(aws ec2 describe-regions --query 'Regions[].RegionName' --output text); do
  aws ec2 enable-ebs-encryption-by-default --region "$r" >/dev/null
  printf '%s %s\n' "$r" "$(aws ec2 get-ebs-encryption-by-default --region "$r" --query EbsEncryptionByDefault)"
done
```

Existing unencrypted volumes need a snapshot, encrypted copy, and replacement.

## Secrets (AWS-DATA-06)

Where secrets end up when nobody decides:

- Lambda environment variables (readable by anyone with `lambda:GetFunctionConfiguration`)
- EC2 user data (readable from the instance metadata and with `ec2:DescribeInstanceAttribute`)
- ECS task definitions in plain `environment` instead of `secrets`
- CloudFormation parameters without `NoEcho`
- Terraform state in S3

Put them in Secrets Manager (with rotation for database credentials) or SSM Parameter Store `SecureString`. Reference them from task definitions and Lambda through the SDK or extensions. Run secret scanning in CI and on the repo history. Encrypt and restrict the Terraform state bucket like it holds credentials, because it does.

## Snapshots and AMIs (AWS-DATA-07)

Both have account level, per region block public access settings:

```bash
aws ec2 enable-snapshot-block-public-access --state block-all-sharing --region eu-west-1
aws ec2 enable-image-block-public-access --image-block-public-access-state block-new-sharing --region eu-west-1
aws ec2 get-snapshot-block-public-access-state --region eu-west-1
aws ec2 get-image-block-public-access-state --region eu-west-1
```

`block-new-sharing` on AMIs does not unshare existing public AMIs. Find those with `aws ec2 describe-images --owners self --query 'Images[?Public].ImageId'` and unshare them. RDS snapshots are separate: check `aws rds describe-db-snapshot-attributes` for `restore` containing `all`.

## Backups (AWS-DATA-08)

Ransomware in AWS usually means deleting backups first. Use AWS Backup with:

- A central vault in a separate backup account, with cross account copy from workload accounts.
- Vault Lock in compliance mode with a minimum retention, so even an admin in the backup account cannot delete recovery points early.
- Backup policies at the org level so new resources get tagged plans.
- A restore test each quarter. A backup you have never restored is a guess.

```bash
aws backup describe-backup-vault --backup-vault-name central-vault --query '{locked:Locked,minDays:MinRetentionDays}'
```

## Data discovery (AWS-DATA-09)

You cannot protect customer data you do not know about. Enable Macie through the delegated admin with automated sensitive data discovery, at least on buckets in prod accounts. Review findings for CNIC, card numbers, and credentials in buckets that are not classified as sensitive.
