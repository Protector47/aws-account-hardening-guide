# Runbook: leaked access key or stolen role session

Covers AWS-DET-05. Work top to bottom and record timestamps (PKT or UTC, pick one and say which).

## 0. Open the incident

| Field | Value |
| --- | --- |
| Incident id | |
| Detected by | GuardDuty / secret scanner / AWS abuse notice / bill / other |
| Credential | Access key id `AKIA...` or role ARN and session name |
| Account id | |
| Incident lead | |
| Start time | |

## 1. Contain (target: 15 minutes)

Access key:

```bash
aws iam update-access-key --user-name <user> --access-key-id <AKIA...> --status Inactive
```

Role session:

- Console: IAM, Roles, the role, Revoke sessions. This attaches `AWSRevokeOlderSessions`, which denies tokens issued before now.
- If the session came from an instance, isolate the instance (move to a security group with no rules, keep it running for forensics, snapshot volumes).
- If the session came from CI, disable the workflow and rotate any other secrets the job had.

Do not delete the user, the key, or the instance yet.

## 2. Scope (target: 2 hours)

Search CloudTrail across all regions from the first use of the credential:

```sql
SELECT eventTime, awsRegion, eventSource, eventName, sourceIPAddress, userAgent, errorCode
FROM <event-data-store-id>
WHERE userIdentity.accessKeyId = '<AKIA... or ASIA...>'
ORDER BY eventTime;
```

For a role, also search by `userIdentity.sessionContext.sessionIssuer.arn` and the session name.

Record:

- [ ] First and last use, source IPs, user agents
- [ ] Regions touched (check regions you do not use)
- [ ] Data accessed (S3 data events, Secrets Manager `GetSecretValue`, KMS `Decrypt`)
- [ ] Resources created

## 3. Look for persistence

- [ ] New IAM users, access keys, login profiles
- [ ] New or changed roles and trust policies
- [ ] New Identity Center users, groups, permission set assignments, or IdP changes
- [ ] New Lambda functions, EventBridge rules, or Step Functions
- [ ] EC2 instances, spot requests, or launch templates in any region
- [ ] Changes to SCPs, CloudTrail, GuardDuty, Config (these should have alerted, see AWS-DET-04)
- [ ] Resource policies opened to external accounts (Access Analyzer new findings)

## 4. Eradicate and recover

- [ ] Remove everything found in step 3
- [ ] Delete the leaked key, or remove the leak path for the role (patch SSRF, fix CI trust policy per AWS-IAM-08)
- [ ] Rotate secrets the credential could read
- [ ] Confirm billing has stopped growing, open an AWS support case if resources ran up cost

## 5. Close

- [ ] Root cause written in plain language
- [ ] Control gaps mapped to ids in this repo, with tickets
- [ ] Notifications done (internal, regulator, customers) per your incident policy
