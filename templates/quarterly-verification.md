# Quarterly verification

Covers AWS-DET-07. Pick a sample of accounts: the management account, `security-tooling`, `log-archive`, and at least three prod workload accounts, rotating each quarter.

| Field | Value |
| --- | --- |
| Quarter | |
| Reviewer | |
| Accounts sampled | |
| Date | |

## Org level

| Control | Result | Evidence (command output or screenshot link) |
| --- | --- | --- |
| AWS-ORG-03 delegated admins | | |
| AWS-ORG-04 baseline SCPs attached | | |
| AWS-ORG-06 RCP attached, exceptions reviewed | | |
| AWS-ORG-07 centralized root access on | | |
| AWS-IAM-03 break glass test in last 6 months | | |
| AWS-IAM-05 no stale Access Analyzer findings | | |
| AWS-LOG-01 org trail logging | | |
| AWS-LOG-02 archive retention and delete protection | | |
| AWS-DET-01 GuardDuty auto enable | | |
| AWS-DET-02 Security Hub central configuration | | |
| AWS-DET-04 each alert fired in a test | | |
| AWS-DATA-08 restore test done | | |

## Per sampled account

Paste the output of `scripts/aws-readonly-check.sh` for each account.

```text
(paste here)
```

## Failed items

| Control | Account | Ticket | Owner | Due |
| --- | --- | --- | --- | --- |
| | | | | |
