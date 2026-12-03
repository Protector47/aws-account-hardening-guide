<p align="center">
  <img src="assets/banner.svg" alt="AWS Account Hardening Guide" width="100%">
</p>

# AWS Account Hardening Guide

[![CI](https://github.com/Protector47/aws-account-hardening-guide/actions/workflows/ci.yml/badge.svg)](https://github.com/Protector47/aws-account-hardening-guide/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Hardening notes for teams that own an AWS Organization. Org level guardrails first, then the settings every member account needs, with a command to prove each one.

The AWS incidents I see rarely need a zero day. They need a leaked access key, a CI role that trusts every branch, an instance still answering IMDSv1, a public snapshot, or a trail someone turned off. This repo is the list of controls that close those paths and the evidence to collect for each.

What you get:

- **57 controls** in a machine readable catalog ([controls/controls.yaml](controls/controls.yaml)), each with severity, scope (org or every account), and a verify step.
- **Seven guides** that explain the controls, with CLI checks, policy snippets, and rollout notes.
- **Guardrail policies**: baseline SCPs (security service protection, root deny, no IAM users, region deny, IMDSv2) and a data perimeter RCP, in [policies/](policies/).
- **EventBridge patterns** for the six alerts every org should have, in [examples/eventbridge/](examples/eventbridge/).
- **A read only check script** ([scripts/aws-readonly-check.sh](scripts/aws-readonly-check.sh)) that reports PASS or FAIL per control for one account.
- **Templates** for account vending, vendor access review, a leaked key runbook, and quarterly verification.

It is for owners of the accounts. Nothing here scans or touches accounts you do not control.

## Guides

| Guide | Covers |
| --- | --- |
| [01-organization-and-accounts.md](docs/01-organization-and-accounts.md) | Account layout, delegated admins, SCPs, RCPs, root access, contacts, account vending |
| [02-identity-and-access.md](docs/02-identity-and-access.md) | Identity Center, access keys, break glass, elevation, Access Analyzer, trust policies, CI OIDC, boundaries, policy checks in CI |
| [03-logging.md](docs/03-logging.md) | Org trail, log archive protection, data events, Config, flow logs, retention, edge and DNS logs |
| [04-network.md](docs/04-network.md) | Security groups, Session Manager, default VPCs, private data stores, WAF, VPC endpoints, egress |
| [05-data-protection.md](docs/05-data-protection.md) | S3 Block Public Access, ACLs, TLS, KMS key policies, EBS encryption, secrets, snapshots and AMIs, backups, Macie |
| [06-compute-and-containers.md](docs/06-compute-and-containers.md) | IMDSv2, workload roles, Inspector and patching, ECR, Lambda URLs, EKS, API Gateway |
| [07-detection-and-response.md](docs/07-detection-and-response.md) | GuardDuty, Security Hub, finding routing, high signal alerts, incident runbooks, cost signals, quarterly review |
| [control-index.md](docs/control-index.md) | Every control in one table, generated from the catalog |

## Where to start

If you only get through part of this, do it in this order. These close the paths I see used most.

1. **Remove long lived access keys** and move people to Identity Center (AWS-IAM-01, AWS-IAM-02).
2. **Pin CI OIDC trust policies** to repo and environment (AWS-IAM-08).
3. **Turn on S3, snapshot, and AMI block public access** in every account and region (AWS-DATA-01, AWS-DATA-07).
4. **Require IMDSv2** as the account default and in an SCP (AWS-COMP-01).
5. **Org trail plus GuardDuty everywhere**, protected by the baseline SCP (AWS-LOG-01, AWS-DET-01, AWS-ORG-04).
6. **Alert on root sign in, tampering, and new keys** (AWS-DET-04).

## Run the account check

Use a read only role (the `SecurityAudit` managed policy covers every call):

```bash
AWS_PROFILE=prod-audit scripts/aws-readonly-check.sh eu-west-1 us-east-1
```

```text
Account 111122223333, regions: eu-west-1 us-east-1

PASS  AWS-ORG-07   root has no access keys
PASS  AWS-DATA-01  S3 account Block Public Access fully on
FAIL  AWS-IAM-02   active keys older than 90 days: ci-legacy:key1

Region eu-west-1
PASS  AWS-DATA-05  EBS encryption by default
FAIL  AWS-COMP-01  instances allowing IMDSv1: i-0abc1234def567890
...
```

The exit code is the number of failures, so you can run it from a scheduled job and alert on non zero. It covers the controls that one account can answer about itself. Org level controls (SCP placement, delegated admins, RCPs) need the guides and the management account.

## Using the policies

The SCP and RCP files are starting points, not drop in configs. Before attaching any of them:

1. Replace `org-security-admin` with your security role and `o-exampleorgid` with your org id.
2. Run `aws accessanalyzer validate-policy --policy-type SERVICE_CONTROL_POLICY` (or `RESOURCE_CONTROL_POLICY`) on your edited copy.
3. Attach to a sandbox OU first, then non-prod, then prod, and watch CloudTrail for new `AccessDenied` errors at each step.

Guide 01 has the rollout notes and the cases that usually break.

## Validating the catalog

```bash
pip install -r requirements.txt
python scripts/validate_controls.py
python scripts/validate_policies.py
python scripts/build_index.py
```

`validate_controls.py` fails if a control is missing a field, an id is duplicated or out of sequence, a doc page does not mention its control, or a doc references a control that does not exist. `validate_policies.py` checks the policy and pattern files for JSON errors, SCP size limits, non Deny statements, RCP principals, and real looking org ids. CI also rebuilds the index, runs shellcheck, lints Markdown and workflows, and rejects em and en dashes.

## Scope and assumptions

- Assumes AWS Organizations with all features enabled. Control Tower is optional. Where it does something for you, the guide says so.
- Service names, API fields, and Security Hub control ids are as of late 2026. AWS renames things. If something moved, the intent still applies.
- CloudTrail Lake queries and EventBridge patterns are starting points. Check field names against real events in your org before paging anyone on them.

## Related

- [identity-hardening-guide](https://github.com/Protector47/identity-hardening-guide) for the Entra ID or Okta tenant that Identity Center federates to.
- [secure-sdlc-playbook](https://github.com/Protector47/secure-sdlc-playbook) for the pipeline gates that run the IAM policy checks in guide 02.
- [appsec-detection-reference](https://github.com/Protector47/appsec-detection-reference) for application side detections that pair with the AWS alerts here.
- [appsec-hardening-checklist](https://github.com/Protector47/appsec-hardening-checklist) for the application layer controls that WAF does not replace.

## Contributing

Corrections, settings that have moved, and verify steps that worked in production are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE).

---

Maintained by [Protector47](https://github.com/Protector47) | <https://www.protector47.com/>
