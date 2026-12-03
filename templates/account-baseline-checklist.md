# New account baseline

Fill this in during account vending (AWS-ORG-09). The account does not get workload team access until every line has evidence.

| Field | Value |
| --- | --- |
| Account id | |
| Account name | |
| OU | |
| Owner team | |
| Environment | prod / nonprod / sandbox |
| Data classification | |
| Created by (pipeline run) | |
| Date | |

## Baseline

| Control | Check | Evidence |
| --- | --- | --- |
| AWS-ORG-04 | Account sits in an OU with the baseline SCPs | |
| AWS-ORG-07 | No root password, keys, or MFA device (centralized root access) | |
| AWS-ORG-08 | SECURITY, OPERATIONS, BILLING contacts set to team mailboxes | |
| AWS-DET-01 | GuardDuty member in all enabled regions | |
| AWS-DET-02 | Security Hub member, central configuration applied | |
| AWS-LOG-04 | Config recording in all enabled regions | |
| AWS-NET-03 | Default VPCs deleted in all regions | |
| AWS-DATA-01 | S3 account Block Public Access, all four true | |
| AWS-DATA-05 | EBS encryption by default in all enabled regions | |
| AWS-DATA-07 | Snapshot and AMI block public access in all enabled regions | |
| AWS-COMP-01 | IMDS defaults: HttpTokens required | |
| AWS-DET-06 | Budget and anomaly monitor subscription | |
| AWS-IAM-01 | Identity Center assignments only, no IAM users | |

Output of `scripts/aws-readonly-check.sh` for this account:

```text
(paste here)
```

Approved by: ______________ Date: ______________
