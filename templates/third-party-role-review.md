# Third party access review

Use when a vendor asks for access to an AWS account (monitoring, cost tools, backup, security scanners). Covers AWS-IAM-07.

## Request

| Field | Value |
| --- | --- |
| Vendor | |
| Product | |
| Business owner | |
| Accounts requested | |
| Vendor AWS account id (from vendor docs, not email) | |
| ExternalId (unique to us) | |
| Requested policy (link or paste) | |
| Data the vendor can read | |
| Contract and DPA reference | |

## Checks

- [ ] Trust policy principal is the vendor account id only, not `*`.
- [ ] Trust policy requires `sts:ExternalId`, and the value is unique to us.
- [ ] Permissions are read only unless the product cannot work without writes. Writes listed and justified below.
- [ ] No `iam:*`, `sts:AssumeRole` on `*`, `kms:Decrypt` on `*`, or `s3:GetObject` on all buckets.
- [ ] Role name starts with `vendor-` so the data perimeter RCP exceptions (AWS-ORG-06) and alerting can target it.
- [ ] Access Analyzer finding for the role is archived with this review linked (AWS-IAM-05).
- [ ] Role has a tag with the review date and owner.
- [ ] Offboarding step recorded: who deletes the role when the contract ends.

## Write permissions and why

| Action | Resource | Reason |
| --- | --- | --- |
| | | |

## Decision

Approved / rejected by: ______________ Date: ______________ Next review: ______________
