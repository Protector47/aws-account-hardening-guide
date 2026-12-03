# 01. Organization and account structure

The account is the strongest isolation boundary AWS gives you. Most of the controls later in this repo get easier, or only become possible, once the account layout is right. Fix this first.

## Account layout (AWS-ORG-01, AWS-ORG-02)

A layout that works for most teams:

| OU | Accounts | Who has access |
| --- | --- | --- |
| Root | Management account only | Two or three platform admins, break glass |
| Security | `security-tooling`, `log-archive` | Security team only |
| Infrastructure | `network`, `shared-services` | Platform team |
| Workloads/Prod | One account per product or service group | Product team (read), deploy pipeline (write) |
| Workloads/NonProd | Matching dev and staging accounts | Product team |
| Sandbox | Personal or team sandboxes, budget capped | Developers |
| Suspended | Closed or quarantined accounts, deny all SCP | Nobody |

Rules:

- The management account runs nothing. No EC2, no Lambda, no data. SCPs do not apply to the management account, so anything that runs there is outside your guardrails. (AWS-ORG-01)
- Prod and non-prod never share an account. A dev role should not be one misconfigured policy away from production data.
- `log-archive` holds CloudTrail, Config, and flow logs. `security-tooling` is the delegated admin for detection services. Workload teams have no write access to either. (AWS-ORG-02)
- Keep an account register: account id, owner team, environment, data classification, on call contact. The register is what you compare `aws organizations list-accounts` against.

## Delegated administrators (AWS-ORG-03)

Run security services from `security-tooling`, not the management account. Fewer people need management account access that way.

```bash
# Run from the management account
for svc in guardduty.amazonaws.com securityhub.amazonaws.com config.amazonaws.com \
           access-analyzer.amazonaws.com inspector2.amazonaws.com macie.amazonaws.com; do
  aws organizations list-delegated-administrators --service-principal "$svc" \
    --query 'DelegatedAdministrators[].Id' --output text
done
```

Each line should print the `security-tooling` account id.

## Service control policies (AWS-ORG-04, AWS-ORG-05)

SCPs set the maximum permissions for every principal in member accounts, including account admins and the root user. They never grant anything. Keep them as deny lists on top of the default `FullAWSAccess`.

Baseline set in [policies/scp/](../policies/scp/):

| File | What it stops |
| --- | --- |
| [protect-baseline.json](../policies/scp/protect-baseline.json) | Leaving the org, turning off CloudTrail, GuardDuty, Config, Security Hub, Access Analyzer, Inspector, Macie, root user actions, and IAM user or access key creation |
| [region-deny.json](../policies/scp/region-deny.json) | Any regional API call outside the approved regions |
| [require-imdsv2.json](../policies/scp/require-imdsv2.json) | Launching instances without IMDSv2, and changing metadata options later (see AWS-COMP-01) |

Notes from rolling these out:

- The exemption role is `org-security-admin`. Rename it to yours, and make sure only the security team can assume it. If anyone can assume it, the SCP protects nothing.
- Attach to OUs in order: Sandbox, NonProd, Prod. Watch CloudTrail for `AccessDenied` with the SCP in the error message for a week at each step.
- The root deny blocks root user actions in member accounts. If you use centralized root access (AWS-ORG-07) for tasks like unlocking a bucket policy, test those tasks with the SCP attached before you need them in an incident.
- SCPs have a 5,120 character limit and you can attach five per target. `scripts/validate_policies.py` checks size.
- The region list in `region-deny.json` exempts global services. Start from the current AWS example in the Organizations user guide, since AWS adds global services over time. Test new services in a sandbox OU before allowing them. (AWS-ORG-05)

## Resource control policies (AWS-ORG-06)

SCPs limit what your principals can do. RCPs limit what anyone can do to your resources, including principals from other accounts. Together they form the data perimeter: only your identities, on your resources, from expected networks.

[policies/rcp/data-perimeter.json](../policies/rcp/data-perimeter.json) does two things:

- Denies access to S3, SQS, KMS, Secrets Manager, and STS from principals outside your organization, unless the caller is an AWS service acting for you.
- Denies non TLS requests to the same services (also covers AWS-DATA-03).

Before attaching:

1. Replace `o-exampleorgid` with your org id.
2. List legitimate external access first. Access Analyzer external access findings (AWS-IAM-05) are the starting inventory. Common cases: a vendor reading a bucket, a partner account assuming a role, public website buckets behind CloudFront (use OAC, which arrives as a service principal).
3. Tag resources that must stay open with `dp:exclude:identity = true` and keep that list in review.
4. RCPs do not apply to the management account and do not affect service linked roles.

## Root user (AWS-ORG-07)

With centralized root access management turned on, member accounts do not need root credentials at all. The management account or a delegated admin can run the few root only tasks with `sts:AssumeRoot` for a short session.

```bash
aws iam list-organizations-features
# expect: EnabledFeatures contains RootCredentialsManagement and RootSessions
```

After enabling, delete root passwords, access keys, and MFA devices from existing member accounts. New accounts are created without root credentials.

For the management account root: hardware MFA (two keys, stored apart), no access keys, a team owned email alias, and an alert on every sign in (AWS-DET-04).

## Alternate contacts (AWS-ORG-08)

AWS sends abuse reports and security notices to the security contact. If that is a person who left two years ago, you will learn about a compromised key from your bill instead.

```bash
aws account get-alternate-contact --account-id 111122223333 --alternate-contact-type SECURITY
```

Set all three (SECURITY, OPERATIONS, BILLING) to team mailboxes. You can set them org wide from the management account with `put-alternate-contact --account-id`.

## Account vending (AWS-ORG-09)

Hand built accounts drift. Create accounts through Control Tower Account Factory, AFT, or your own Terraform pipeline, and apply the baseline (SCP placement, contacts, Config, GuardDuty membership, S3 and EBS defaults, budget) before anyone outside the platform team gets an Identity Center assignment.
