# 04. Network

Network controls in AWS are a backstop. Identity is the main boundary. Still, an open SSH port or a public database is the fastest path to an incident, and these are cheap to fix.

## Security groups (AWS-NET-01)

No ingress from `0.0.0.0/0` or `::/0` to:

- 22, 3389 (admin)
- 3306, 5432, 1433, 1521, 27017, 6379, 9200, 5601 (data stores and dashboards)
- 2375, 2376, 10250 (container runtimes and kubelet)

Enforce with Config rules `restricted-ssh`, `restricted-common-ports`, and `vpc-sg-open-only-to-authorized-ports`, or Security Hub controls EC2.13, EC2.14, and EC2.19. Firewall Manager security group policies can auto remediate across the org.

Find violations in one account:

```bash
aws ec2 describe-security-groups \
  --query "SecurityGroups[?IpPermissions[?IpRanges[?CidrIp=='0.0.0.0/0']]].{id:GroupId,name:GroupName}" \
  --output table
```

Then check the ports on each result. Port 443 open to the world on a load balancer group is expected.

## No bastions (AWS-NET-02)

SSM Session Manager gives shell access over the SSM agent with IAM auth, no inbound port, and session logging. Configure the session preferences document:

- Log to S3 in `log-archive` and to CloudWatch, with KMS encryption.
- Set an idle timeout.
- Use `ssm:StartSession` conditions on resource tags so teams can only reach their own instances.

Port forwarding through Session Manager covers database admin access without a public endpoint.

## Default VPCs (AWS-NET-03)

Default VPCs have public subnets and an internet gateway. Engineers launch into them by accident. Delete them in every region of every account during account vending (AWS-ORG-09). If something depends on them, at least make the default security group deny all traffic, which Security Hub EC2.2 checks.

```bash
aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[].VpcId'
```

## Data stores off the internet (AWS-NET-04)

RDS, Aurora, ElastiCache, OpenSearch, MSK, DocumentDB, and Redshift go in private subnets with no public endpoint.

```bash
aws rds describe-db-instances --query 'DBInstances[?PubliclyAccessible].DBInstanceIdentifier'
aws redshift describe-clusters --query 'Clusters[?PubliclyAccessible].ClusterIdentifier'
```

Both lists should be empty. Also check that RDS snapshots are not shared publicly (AWS-DATA-07 covers EBS and AMIs, RDS is separate: `aws rds describe-db-snapshot-attributes`).

## WAF in front of public apps (AWS-NET-05)

For every internet facing ALB, API Gateway stage, and CloudFront distribution:

- A web ACL with `AWSManagedRulesCommonRuleSet` and `AWSManagedRulesKnownBadInputsRuleSet`, plus the SQLi and Linux or Windows sets that match the stack.
- A rate based rule on login, OTP, and password reset paths. Start with a count action and tune.
- Logging on (AWS-LOG-07).
- Origin locked down so the ALB only accepts traffic from CloudFront (managed prefix list plus a secret header), or the bypass makes WAF pointless.

WAF reduces noise. It does not fix broken access control. Pair it with the application controls in [appsec-hardening-checklist](https://github.com/Protector47/appsec-hardening-checklist).

## VPC endpoints (AWS-NET-06)

Gateway endpoints for S3 and DynamoDB are free. Interface endpoints for STS, KMS, Secrets Manager, ECR, and CloudWatch Logs keep that traffic off NAT. Endpoint policies are part of the data perimeter: allow only your org's principals and buckets.

```json
{
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": "*",
      "Action": "s3:*",
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "aws:PrincipalOrgID": "o-exampleorgid",
          "aws:ResourceOrgID": "o-exampleorgid"
        }
      }
    }
  ]
}
```

Add explicit exceptions for AWS owned buckets you need (for example the Amazon Linux repo buckets and ECR layer storage), or package installs will break.

## Egress filtering (AWS-NET-07)

Open NAT lets any compromised workload reach anything. For card data, payment, and identity workloads, use AWS Network Firewall with a domain allow list (TLS SNI and HTTP host), or an egress proxy. Log alerts and drops. Route 53 Resolver DNS Firewall is a cheaper first step that blocks known bad domains and lets you allow list DNS.
