# Control index

Generated from [controls/controls.yaml](../controls/controls.yaml) by `scripts/build_index.py`. Do not edit by hand.

57 controls: 16 critical, 22 high, 19 medium.

Scope `Org` means it is set once from the management or delegated admin account. `Every account` means each member account must pass on its own.

## Organization and account structure

| ID | Control | Severity | Scope | Verify |
| --- | --- | --- | --- | --- |
| [AWS-ORG-01](01-organization-and-accounts.md) | Run every workload in AWS Organizations member accounts, split by environment, and keep the management account empty of workloads | critical | Org | `aws organizations list-accounts` matches the account register. Resource Explorer or Config in the management account shows no EC2, Lambda, RDS, or EKS resources. |
| [AWS-ORG-02](01-organization-and-accounts.md) | Create dedicated security tooling and log archive accounts that only the security team can administer | high | Org | Both accounts exist in a Security OU. Identity Center assignments for them list only security permission sets. |
| [AWS-ORG-03](01-organization-and-accounts.md) | Delegate administration of GuardDuty, Security Hub, Config, Access Analyzer, and Inspector to the security tooling account | high | Org | `aws organizations list-delegated-administrators` returns the security tooling account for each service principal. |
| [AWS-ORG-04](01-organization-and-accounts.md) | Attach a baseline SCP set that denies leaving the organization, disabling security services, and root user actions in member accounts | critical | Org | `aws organizations list-policies-for-target --target-id <root-id> --filter SERVICE_CONTROL_POLICY` shows the baseline policies. A test call to `cloudtrail:StopLogging` from a workload admin role is denied. |
| [AWS-ORG-05](01-organization-and-accounts.md) | Restrict usable regions with an SCP, exempting global services | medium | Org | A describe call in an unapproved region from a member account returns an explicit deny from the SCP. |
| [AWS-ORG-06](01-organization-and-accounts.md) | Apply resource control policies that keep S3, KMS, STS, SQS, and Secrets Manager resources reachable only by principals in your organization | high | Org | `aws organizations list-policies --filter RESOURCE_CONTROL_POLICY` shows the data perimeter RCP attached at the root, with documented exceptions. |
| [AWS-ORG-07](01-organization-and-accounts.md) | Centralize root access management and remove root credentials from member accounts | critical | Org | `aws iam list-organizations-features` shows RootCredentialsManagement and RootSessions enabled. Credential report for a sample member account shows no root password, keys, or MFA device. |
| [AWS-ORG-08](01-organization-and-accounts.md) | Set security, operations, and billing alternate contacts on every account to monitored team mailboxes | medium | Every account | `aws account get-alternate-contact --alternate-contact-type SECURITY --account-id <id>` returns a team mailbox for every account. |
| [AWS-ORG-09](01-organization-and-accounts.md) | Create accounts only through code that applies the baseline before workload teams get access | medium | Org | The three most recent accounts have a pipeline run or Control Tower record showing the baseline was applied before the first Identity Center assignment. |

## Identity and access

| ID | Control | Severity | Scope | Verify |
| --- | --- | --- | --- | --- |
| [AWS-IAM-01](02-identity-and-access.md) | Give people access through IAM Identity Center federated to the corporate IdP, not IAM users | critical | Org | Credential report across accounts shows no IAM users with a console password, except documented break glass users. |
| [AWS-IAM-02](02-identity-and-access.md) | Remove long lived access keys from people and workloads that can use roles | critical | Every account | Credential report shows no active access keys, or each remaining key has an owner, a reason, and an age under 90 days. |
| [AWS-IAM-03](02-identity-and-access.md) | Keep a tested break glass path for when the IdP or Identity Center is down, with hardware MFA and an alert on use | high | Org | Last semi-annual break glass test record shows a successful sign-in and the alert ticket opened within 15 minutes. |
| [AWS-IAM-04](02-identity-and-access.md) | Grant administrator permission sets only through time bound elevation, not standing assignments | high | Org | `aws sso-admin list-account-assignments` for the admin permission set returns only the break glass group outside an active elevation window. |
| [AWS-IAM-05](02-identity-and-access.md) | Run an organization level IAM Access Analyzer for external access and triage every active finding | high | Org | `aws accessanalyzer list-analyzers --type ORGANIZATION` returns an ACTIVE analyzer. No ACTIVE finding is older than 30 days without an archive rule or ticket. |
| [AWS-IAM-06](02-identity-and-access.md) | Remove roles, keys, and permissions unused for 90 days, using unused access findings or last accessed data | medium | Every account | Unused access analyzer findings for roles and keys over 90 days are zero or ticketed. |
| [AWS-IAM-07](02-identity-and-access.md) | Lock cross account role trust to specific accounts, aws:PrincipalOrgID, or sts:ExternalId for vendors, never a bare wildcard principal | critical | Every account | Access Analyzer shows no role trusted by an unknown account. Every vendor role trust policy has an sts:ExternalId condition. |
| [AWS-IAM-08](02-identity-and-access.md) | Pin CI/CD OIDC role trust to the exact repository and branch or environment in the token subject claim | critical | Every account | Every role trusting token.actions.githubusercontent.com or another CI issuer has a StringEquals or tightly scoped StringLike condition on the sub claim and aud set to sts.amazonaws.com. |
| [AWS-IAM-09](02-identity-and-access.md) | Require a permissions boundary on roles that developers or pipelines can create, and deny passing admin roles | high | Every account | Attempting iam:CreateRole without the boundary from a developer permission set is denied. iam:PassRole on admin roles is denied. |
| [AWS-IAM-10](02-identity-and-access.md) | Validate IAM policies in CI with Access Analyzer policy checks and block wildcard IAM and STS actions on wildcard resources | high | Every account | The pipeline log shows `aws accessanalyzer validate-policy` and a custom check running, and a PR with `iam:*` on `*` fails. |
| [AWS-IAM-11](02-identity-and-access.md) | Enforce MFA and a strong password policy on any IAM user that must keep console access | medium | Every account | Credential report shows mfa_active true for every user with password_enabled true. `aws iam get-account-password-policy` meets your standard. |

## Logging

| ID | Control | Severity | Scope | Verify |
| --- | --- | --- | --- | --- |
| [AWS-LOG-01](03-logging.md) | Run one organization CloudTrail trail, multi region, with log file validation, delivering to the log archive account | critical | Org | `aws cloudtrail describe-trails` shows IsOrganizationTrail, IsMultiRegionTrail, and LogFileValidationEnabled true. `get-trail-status` shows IsLogging true. |
| [AWS-LOG-02](03-logging.md) | Protect the log archive bucket with Object Lock or a delete deny policy, KMS encryption, and no write access for workload accounts beyond delivery | high | Org | `aws s3api get-object-lock-configuration` returns a retention rule, or the bucket policy denies s3:DeleteObject for all principals except the retention role. |
| [AWS-LOG-03](03-logging.md) | Enable S3 and Lambda data events for buckets and functions that hold or process sensitive data | medium | Org | `aws cloudtrail get-event-selectors` lists advanced selectors covering the sensitive bucket and function ARNs. |
| [AWS-LOG-04](03-logging.md) | Record AWS Config in every account and enabled region, with an aggregator in the security tooling account | high | Org | `aws configservice describe-configuration-recorder-status` shows recording true in each region. The aggregator lists every account. |
| [AWS-LOG-05](03-logging.md) | Turn on VPC flow logs for every VPC | medium | Every account | Config rule vpc-flow-logs-enabled is compliant for all VPCs. |
| [AWS-LOG-06](03-logging.md) | Set retention on every CloudWatch log group and keep CloudTrail for at least one year | medium | Every account | `aws logs describe-log-groups --query 'logGroups[?retentionInDays==null].logGroupName'` returns an empty list. Log archive lifecycle keeps CloudTrail 365 days or more. |
| [AWS-LOG-07](03-logging.md) | Enable access logs for load balancers, CloudFront, and WAF, and Route 53 Resolver query logs for production VPCs | medium | Every account | Load balancer attributes show access_logs.s3.enabled true. WAF logging configuration exists for each web ACL. Resolver query log config is associated with production VPCs. |

## Network

| ID | Control | Severity | Scope | Verify |
| --- | --- | --- | --- | --- |
| [AWS-NET-01](04-network.md) | Allow no security group ingress from 0.0.0.0/0 or ::/0 to admin or database ports | critical | Every account | Config rules restricted-ssh and vpc-sg-open-only-to-authorized-ports are compliant. Security Hub control EC2.19 has no failed resources. |
| [AWS-NET-02](04-network.md) | Use SSM Session Manager for shell access instead of internet reachable bastions and SSH keys | high | Every account | No security group allows port 22 or 3389 from outside the VPC. Session Manager preferences log sessions to the log archive. |
| [AWS-NET-03](04-network.md) | Remove default VPCs, or leave them unused with a default security group that allows no traffic | medium | Every account | `aws ec2 describe-vpcs --filters Name=isDefault,Values=true` returns nothing, or Security Hub EC2.2 is passing. |
| [AWS-NET-04](04-network.md) | Keep databases, caches, and search clusters off public endpoints | critical | Every account | `aws rds describe-db-instances --query 'DBInstances[?PubliclyAccessible].DBInstanceIdentifier'` returns an empty list. Security Hub RDS.2 and OpenSearch.2 pass. |
| [AWS-NET-05](04-network.md) | Put public HTTP endpoints behind CloudFront or an ALB with AWS WAF managed rule groups and rate limits | high | Every account | Every internet facing ALB and CloudFront distribution has an associated web ACL with at least the core rule set and a rate based rule. |
| [AWS-NET-06](04-network.md) | Use VPC endpoints with endpoint policies for S3, STS, KMS, and Secrets Manager from private subnets | medium | Every account | `aws ec2 describe-vpc-endpoints` lists the endpoints in each production VPC, each with a policy narrower than the default full access policy. |
| [AWS-NET-07](04-network.md) | Filter egress for sensitive workloads with Network Firewall domain lists or a proxy, not open NAT | medium | Every account | A curl from a sensitive workload to a domain off the allow list fails and shows in the firewall alert log. |

## Data protection

| ID | Control | Severity | Scope | Verify |
| --- | --- | --- | --- | --- |
| [AWS-DATA-01](05-data-protection.md) | Turn on S3 Block Public Access at the account level in every account | critical | Every account | `aws s3control get-public-access-block --account-id <id>` shows all four settings true. |
| [AWS-DATA-02](05-data-protection.md) | Disable S3 ACLs with Bucket owner enforced object ownership | medium | Every account | `aws s3api get-bucket-ownership-controls` returns BucketOwnerEnforced for every bucket. |
| [AWS-DATA-03](05-data-protection.md) | Deny non TLS requests in bucket policies or through the data perimeter RCP | medium | Every account | Security Hub S3.5 passes, or the RCP from AWS-ORG-06 includes the aws:SecureTransport deny. |
| [AWS-DATA-04](05-data-protection.md) | Use customer managed KMS keys for sensitive data, with key administrators separate from key users and rotation enabled | high | Every account | Key policy review shows no principal with both kms:PutKeyPolicy and kms:Decrypt except the account root statement. `aws kms get-key-rotation-status` is true. |
| [AWS-DATA-05](05-data-protection.md) | Turn on EBS encryption by default in every enabled region | high | Every account | `aws ec2 get-ebs-encryption-by-default --region <r>` returns true for each enabled region. |
| [AWS-DATA-06](05-data-protection.md) | Keep secrets in Secrets Manager or SecureString parameters with rotation, not in code, user data, or plain environment variables | critical | Every account | Secret scanning in CI is green. A sample of Lambda configurations and launch templates shows no credentials in environment or user data. |
| [AWS-DATA-07](05-data-protection.md) | Block public sharing of EBS snapshots and AMIs at the account level | critical | Every account | `aws ec2 get-snapshot-block-public-access-state` returns block-all-sharing and `aws ec2 get-image-block-public-access-state` returns block-new-sharing in each region. |
| [AWS-DATA-08](05-data-protection.md) | Back up production data with AWS Backup into a locked vault in a separate account | high | Org | `aws backup describe-backup-vault` shows Locked true for the central vault. A restore test from the last quarter is recorded. |
| [AWS-DATA-09](05-data-protection.md) | Run Macie or an equivalent classifier on buckets that may hold customer data | medium | Org | Macie is enabled through the delegated admin and has a job or automated discovery covering the in scope buckets. |

## Compute and containers

| ID | Control | Severity | Scope | Verify |
| --- | --- | --- | --- | --- |
| [AWS-COMP-01](06-compute-and-containers.md) | Require IMDSv2 on every EC2 instance and set it as the account default | critical | Every account | `aws ec2 get-instance-metadata-defaults` shows HttpTokens required. `aws ec2 describe-instances --query "Reservations[].Instances[?MetadataOptions.HttpTokens!='required'][].InstanceId"` is empty. |
| [AWS-COMP-02](06-compute-and-containers.md) | Give each workload its own instance profile or task role scoped to what it calls, never AdministratorAccess | high | Every account | No role attached to an instance profile, ECS task, or Lambda function has AdministratorAccess, PowerUserAccess, or iam:* attached. |
| [AWS-COMP-03](06-compute-and-containers.md) | Enable Amazon Inspector for EC2, ECR, and Lambda and patch through SSM Patch Manager with an SLA | high | Org | `aws inspector2 batch-get-account-status` shows EC2, ECR, and LAMBDA enabled for every account. Patch compliance report meets the SLA. |
| [AWS-COMP-04](06-compute-and-containers.md) | Use immutable tags and scanning on ECR repositories and allow no public repository policies | medium | Every account | `aws ecr describe-repositories` shows imageTagMutability IMMUTABLE. No repository policy has a wildcard principal without an org condition. |
| [AWS-COMP-05](06-compute-and-containers.md) | Use AWS_IAM auth on Lambda function URLs unless the function is public by design, and review function resource policies | high | Every account | `aws lambda list-function-url-configs` returns AuthType AWS_IAM, or NONE with a documented design review. Access Analyzer shows no unexpected public functions. |
| [AWS-COMP-06](06-compute-and-containers.md) | Restrict the EKS API endpoint, use access entries and Pod Identity or IRSA, and turn on control plane audit logs | high | Every account | `aws eks describe-cluster` shows endpointPublicAccess false or a narrow publicAccessCidrs list, authenticationMode API, and audit logging enabled. |
| [AWS-COMP-07](06-compute-and-containers.md) | Require an authorizer, throttling, and access logging on every API Gateway route | medium | Every account | A script over `aws apigatewayv2 get-routes` and `aws apigateway get-resources` finds no route with authorization type NONE outside the documented public list. |

## Detection and response

| ID | Control | Severity | Scope | Verify |
| --- | --- | --- | --- | --- |
| [AWS-DET-01](07-detection-and-response.md) | Enable GuardDuty in every account and region through the delegated admin, with auto enable for new accounts | critical | Org | `aws guardduty describe-organization-configuration` shows AutoEnableOrganizationMembers ALL. Member list covers every account in every enabled region. |
| [AWS-DET-02](07-detection-and-response.md) | Run Security Hub with central configuration and the AWS Foundational Security Best Practices standard | high | Org | `aws securityhub describe-organization-configuration` shows CENTRAL configuration. The FSBP standard is enabled in every account and region. |
| [AWS-DET-03](07-detection-and-response.md) | Route high and critical findings to the ticketing system with an owner and an SLA | high | Org | A GuardDuty sample finding generated in a test account creates a ticket assigned to the account owner. |
| [AWS-DET-04](07-detection-and-response.md) | Alert on root sign in, CloudTrail or GuardDuty tampering, SCP changes, IAM user or key creation, and console sign in without MFA | critical | Org | The EventBridge rules in examples/eventbridge are deployed and each fired during the last quarterly test. |
| [AWS-DET-05](07-detection-and-response.md) | Keep a tested runbook for a leaked access key and a compromised role session | high | Org | The last tabletop or real incident record walks through templates/access-key-incident-runbook.md with timestamps. |
| [AWS-DET-06](07-detection-and-response.md) | Set budgets and Cost Anomaly Detection per account as a signal for resource abuse | medium | Org | `aws ce get-anomaly-monitors` returns a monitor covering linked accounts, with a subscription that reaches the security mailbox. |
| [AWS-DET-07](07-detection-and-response.md) | Run a quarterly verification of this catalog and keep the evidence | medium | Org | The last completed templates/quarterly-verification.md is less than 100 days old and every failed item has a ticket. |
