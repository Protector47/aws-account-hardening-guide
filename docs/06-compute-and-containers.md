# 06. Compute and containers

The common failure here is a workload credential with too much reach. An SSRF in a web app becomes an AWS incident when the instance role can read every bucket.

## IMDSv2 (AWS-COMP-01)

IMDSv1 answers any GET to `169.254.169.254`, which is what makes SSRF to credential theft a one step bug. IMDSv2 needs a PUT for a session token first, which most SSRF primitives cannot send.

Set the account default per region, enforce on launch with the SCP in [policies/scp/require-imdsv2.json](../policies/scp/require-imdsv2.json), and fix existing instances:

```bash
aws ec2 modify-instance-metadata-defaults --http-tokens required --http-put-response-hop-limit 2 --region eu-west-1
aws ec2 get-instance-metadata-defaults --region eu-west-1
aws ec2 describe-instances --region eu-west-1 \
  --query "Reservations[].Instances[?MetadataOptions.HttpTokens!='required'][].InstanceId"
```

Hop limit 2 is needed for containers on EC2. Keep it at 1 where nothing runs in containers. Before enforcing, check the CloudWatch metric `MetadataNoToken` per instance to find software still using IMDSv1, and update old SDKs.

## Workload roles (AWS-COMP-02)

One role per workload. Scope by resource ARN, not `*`. Typical mistakes:

- `AmazonS3FullAccess` on a web tier that reads one bucket prefix
- `AdministratorAccess` on a CI runner instance
- A shared `ec2-default-role` used by every instance in the account

```bash
aws iam list-entities-for-policy --policy-arn arn:aws:iam::aws:policy/AdministratorAccess \
  --query 'PolicyRoles[].RoleName'
```

Check each role in that list. If an EC2, ECS, or Lambda service principal can assume it, fix it first.

## Inspector and patching (AWS-COMP-03)

Enable Amazon Inspector from the delegated admin for EC2, ECR, and Lambda (standard and code scanning), with auto enable for new accounts. EC2 scanning needs the SSM agent, or use agentless scanning.

```bash
aws inspector2 batch-get-account-status --account-ids 111122223333 \
  --query 'accounts[].resourceState'
```

Patch through SSM Patch Manager with patch baselines and maintenance windows. Track against your vulnerability SLA (for example critical in 7 days, high in 30). Rebuild images rather than patching long lived containers.

## ECR (AWS-COMP-04)

- `imageTagMutability IMMUTABLE`, so `:prod` cannot be silently replaced.
- Inspector enhanced scanning on push and continuous.
- Repository policies scoped to your org (`aws:PrincipalOrgID`). No `"Principal": "*"` without a condition.
- Lifecycle policies to expire untagged images.
- Sign images (Notation with AWS Signer, or cosign) and verify on deploy where your platform supports it.

## Lambda (AWS-COMP-05)

Function URLs with `AuthType NONE` are public HTTPS endpoints. Sometimes that is intended (a webhook receiver). It should be a decision, written down.

```bash
for f in $(aws lambda list-functions --query 'Functions[].FunctionName' --output text); do
  aws lambda list-function-url-configs --function-name "$f" \
    --query "FunctionUrlConfigs[].{fn:'$f',auth:AuthType}" --output text
done
```

Also check function resource policies for `lambda:InvokeFunction` granted to `*` or to a service principal without `aws:SourceArn` or `aws:SourceAccount`. Without those conditions, another account's S3 bucket or SNS topic can invoke your function.

## EKS (AWS-COMP-06)

- API endpoint private, or public with a short `publicAccessCidrs` list. Never `0.0.0.0/0` for a production cluster.
- `authenticationMode` `API` (access entries) instead of the `aws-auth` ConfigMap, which is easy to break and hard to audit.
- EKS Pod Identity or IRSA for pod credentials. Block pod access to the node's IMDS (hop limit 1 on nodes, or a network policy) so pods cannot use the node role.
- Control plane logs: at least `audit` and `authenticator`.
- Secrets encryption with a KMS key.

```bash
aws eks describe-cluster --name prod --query 'cluster.{public:resourcesVpcConfig.endpointPublicAccess,cidrs:resourcesVpcConfig.publicAccessCidrs,auth:accessConfig.authenticationMode,logs:logging.clusterLogging}'
```

## API Gateway (AWS-COMP-07)

Every route has an authorizer (IAM, Cognito, JWT, or Lambda) unless it is on a short documented public list. Set stage throttling and per client usage plans. Turn on access logs with `$context.identity.sourceIp`, `$context.authorizer.principalId`, and `$context.requestId` so app logs and gateway logs can be joined during an incident.
