# 07. Detection and response

Preventive controls fail quietly. Detection is how you find out. Keep the alert set small and high signal, and make sure each alert lands with someone who will act.

## GuardDuty (AWS-DET-01)

Enable from the delegated admin in every enabled region, with auto enable for all accounts. Turn on the protection plans that match your workloads: S3, EKS audit logs, Runtime Monitoring, Malware Protection for EC2 and S3, RDS login activity, and Lambda network activity.

```bash
aws guardduty list-detectors --region eu-west-1
aws guardduty describe-organization-configuration --detector-id <id> --region eu-west-1 \
  --query '{autoEnable:AutoEnableOrganizationMembers}'
```

Regions you do not use still need GuardDuty. An attacker with your keys will pick the region you are not watching. The region deny SCP (AWS-ORG-05) and GuardDuty in all regions cover that from both sides.

## Security Hub (AWS-DET-02)

Use central configuration from the delegated admin so standards and controls are the same everywhere. Enable AWS Foundational Security Best Practices. Add CIS AWS Foundations if auditors ask for it. Disable controls only with a recorded reason, in the central policy, not account by account.

Security Hub is where the posture controls in this repo show up as pass or fail. Map your quarterly review (AWS-DET-07) to it.

## Routing findings (AWS-DET-03)

A finding nobody sees did not happen. Send GuardDuty high and critical, Security Hub critical, Access Analyzer new external access, and Inspector critical to your ticketing or SOAR tool through EventBridge. Each ticket carries the account id, which maps to an owner in the account register (AWS-ORG-01).

Test the path:

```bash
aws guardduty create-sample-findings --detector-id <id> --finding-types Recon:EC2/PortProbeUnprotectedPort
```

## High signal alerts (AWS-DET-04)

These events should almost never happen in a healthy org. Each one gets a page or a priority ticket. EventBridge patterns are in [examples/eventbridge/](../examples/eventbridge/).

| Alert | Pattern file | Deploy in |
| --- | --- | --- |
| Root user sign in | `root-sign-in.json` | Each account, us-east-1, or org wide via the org trail |
| IAM user console sign in without MFA | `console-sign-in-without-mfa.json` | Same as above |
| CloudTrail, GuardDuty, Config, Security Hub stopped or weakened | `security-service-tampering.json` | Every region |
| SCP or RCP changed, account removed | `organization-policy-change.json` | Management account, us-east-1 |
| IAM user, password, or access key created, role trust changed | `iam-user-and-key-creation.json` | us-east-1 (IAM is global) |
| GuardDuty severity 7 or above | `guardduty-high-severity.json` | Delegated admin, every region |

Console sign in events are delivered in the region where the sign in endpoint lives, which is often us-east-1 but not always. If you alert from a SIEM fed by the org trail instead, you avoid that problem.

Example CloudTrail Lake queries for the same signals (replace the event data store id, and check field names against your own events before alerting):

```sql
-- Calls made with long lived IAM user keys in the last 24 hours, by key and source IP.
-- Compare against the known IPs for each key owner. Geo or ASN checks need enrichment.
SELECT userIdentity.accessKeyId, userIdentity.userName, sourceIPAddress, count(*) AS calls
FROM <event-data-store-id>
WHERE userIdentity.type = 'IAMUser'
  AND userIdentity.accessKeyId LIKE 'AKIA%'
  AND eventTime > date_add('hour', -24, now())
GROUP BY 1, 2, 3
ORDER BY calls DESC;

-- Denied calls by principal, a cheap signal for someone probing with stolen credentials
SELECT userIdentity.arn, eventSource, eventName, count(*) AS denied
FROM <event-data-store-id>
WHERE errorCode IN ('AccessDenied', 'Client.UnauthorizedOperation', 'AccessDeniedException')
  AND eventTime > date_add('hour', -1, now())
GROUP BY 1, 2, 3
HAVING count(*) > 20
ORDER BY denied DESC;
```

## Incident runbooks (AWS-DET-05)

Two scenarios cover most AWS incidents: a leaked access key and a stolen role session (for example from SSRF or a compromised CI job). [templates/access-key-incident-runbook.md](../templates/access-key-incident-runbook.md) covers both.

Key points:

- Deactivate the key, do not delete it. Deleting loses the key id link in some tooling, and you need it for the CloudTrail search.
- Role sessions cannot be revoked one by one. Use "Revoke active sessions" on the role, which adds a deny for tokens issued before now (`aws:TokenIssueTime`). Then fix whatever leaked the session, or it happens again.
- Search CloudTrail for the key id or the role session name across all regions, from first use, not from when you noticed.
- Look for persistence: new IAM users, keys, roles, trust policy changes, Lambda functions, EC2 instances in unused regions, and SSO or IdP changes.

## Cost as a signal (AWS-DET-06)

Crypto mining on stolen keys shows up on the bill before most teams notice anything else. Set an AWS Budget per account with alerts at 80 and 100 percent of the expected spend, and Cost Anomaly Detection with a linked account monitor. Send both to the security mailbox, not only finance.

```bash
aws ce get-anomaly-monitors --query 'AnomalyMonitors[].{name:MonitorName,type:MonitorType,dim:MonitorDimension}'
aws ce get-anomaly-subscriptions --query 'AnomalySubscriptions[].{name:SubscriptionName,subs:Subscribers}'
```

## Quarterly verification (AWS-DET-07)

Once a quarter, walk [templates/quarterly-verification.md](../templates/quarterly-verification.md), run [scripts/aws-readonly-check.sh](../scripts/aws-readonly-check.sh) in a sample of accounts, and record evidence. Open a ticket for every failed item. The point is to catch drift, so the evidence needs dates and command output, not ticks.
