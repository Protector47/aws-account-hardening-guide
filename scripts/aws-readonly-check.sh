#!/usr/bin/env bash
# shellcheck disable=SC2015  # pass, fail, info always return 0, so `test && pass || fail` is safe
# Read only posture check for one AWS account you own.
#
# Makes only Get, List, and Describe calls (plus generate-credential-report,
# which builds a report and changes no configuration). Run it with a read only
# role, for example the SecurityAudit managed policy.
#
# Usage:
#   scripts/aws-readonly-check.sh [region ...]
#   AWS_PROFILE=prod-audit scripts/aws-readonly-check.sh eu-west-1 us-east-1
#
# With no regions given, it checks the profile's default region.
# Exit code is the number of FAIL results (capped at 100).

set -uo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '3,14p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
fi

command -v aws >/dev/null || { echo "aws cli not found" >&2; exit 127; }

fails=0
pass() { printf 'PASS  %-12s %s\n' "$1" "$2"; }
fail() { printf 'FAIL  %-12s %s\n' "$1" "$2"; fails=$((fails + 1)); }
info() { printf 'INFO  %-12s %s\n' "$1" "$2"; }

account=$(aws sts get-caller-identity --query Account --output text) || { echo "cannot call sts" >&2; exit 2; }
regions=("$@")
if [[ ${#regions[@]} -eq 0 ]]; then
  regions=("$(aws configure get region || echo us-east-1)")
fi
echo "Account $account, regions: ${regions[*]}"
echo

# Root user (AWS-ORG-07 / management account root)
summary=$(aws iam get-account-summary --query '[SummaryMap.AccountMFAEnabled,SummaryMap.AccountAccessKeysPresent]' --output text 2>/dev/null)
if [[ -z "$summary" ]]; then
  info AWS-ORG-07 "could not read account summary"
else
  read -r root_mfa root_keys <<<"$summary"
  [[ "$root_keys" == "0" ]] && pass AWS-ORG-07 "root has no access keys" || fail AWS-ORG-07 "root access keys present"
  if [[ "$root_mfa" == "1" ]]; then
    pass AWS-ORG-07 "root MFA enabled"
  else
    info AWS-ORG-07 "root MFA not enabled (expected only if root credentials were removed centrally)"
  fi
fi

# Alternate security contact (AWS-ORG-08)
if aws account get-alternate-contact --alternate-contact-type SECURITY >/dev/null 2>&1; then
  pass AWS-ORG-08 "security alternate contact set"
else
  fail AWS-ORG-08 "security alternate contact missing or unreadable"
fi

# IAM users with passwords or old keys (AWS-IAM-01, AWS-IAM-02, AWS-IAM-11)
for _ in 1 2 3 4 5; do
  state=$(aws iam generate-credential-report --query State --output text 2>/dev/null)
  [[ "$state" == "COMPLETE" ]] && break
  sleep 2
done
report=$(aws iam get-credential-report --query Content --output text 2>/dev/null | base64 -d 2>/dev/null)
if [[ -z "$report" ]]; then
  info AWS-IAM-01 "credential report unavailable"
else
  now=$(date -u +%s)
  console_users=$(awk -F, 'NR>1 && $1!="<root_account>" && $4=="true" {print $1}' <<<"$report" | paste -sd, -)
  nomfa_users=$(awk -F, 'NR>1 && $1!="<root_account>" && $4=="true" && $8!="true" {print $1}' <<<"$report" | paste -sd, -)
  old_keys=$(awk -F, -v now="$now" '
    function age(ts,   cmd, s) { cmd = "date -u -d \"" ts "\" +%s"; cmd | getline s; close(cmd); return (now - s) / 86400 }
    NR>1 && $1!="<root_account>" {
      if ($9=="true"  && $10!="N/A" && age($10) > 90) print $1 ":key1"
      if ($14=="true" && $15!="N/A" && age($15) > 90) print $1 ":key2"
    }' <<<"$report" | paste -sd, -)
  [[ -z "$console_users" ]] && pass AWS-IAM-01 "no IAM users with console passwords" || info AWS-IAM-01 "IAM users with console passwords (confirm break glass): $console_users"
  [[ -z "$nomfa_users" ]] && pass AWS-IAM-11 "every console IAM user has MFA" || fail AWS-IAM-11 "console users without MFA: $nomfa_users"
  [[ -z "$old_keys" ]] && pass AWS-IAM-02 "no active access keys older than 90 days" || fail AWS-IAM-02 "active keys older than 90 days: $old_keys"
fi

# S3 account Block Public Access (AWS-DATA-01)
bpa=$(aws s3control get-public-access-block --account-id "$account" \
  --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]' \
  --output text 2>/dev/null)
if [[ "$bpa" == $'True\tTrue\tTrue\tTrue' ]]; then
  pass AWS-DATA-01 "S3 account Block Public Access fully on"
else
  fail AWS-DATA-01 "S3 account Block Public Access not fully on (${bpa:-not set})"
fi

for r in "${regions[@]}"; do
  echo
  echo "Region $r"

  ebs=$(aws ec2 get-ebs-encryption-by-default --region "$r" --query EbsEncryptionByDefault --output text 2>/dev/null)
  [[ "$ebs" == "True" ]] && pass AWS-DATA-05 "EBS encryption by default" || fail AWS-DATA-05 "EBS encryption by default is off"

  snap=$(aws ec2 get-snapshot-block-public-access-state --region "$r" --query State --output text 2>/dev/null)
  [[ "$snap" == "block-all-sharing" ]] && pass AWS-DATA-07 "snapshot public sharing blocked" || fail AWS-DATA-07 "snapshot block public access: ${snap:-unknown}"

  ami=$(aws ec2 get-image-block-public-access-state --region "$r" --query ImageBlockPublicAccessState --output text 2>/dev/null)
  [[ "$ami" == "block-new-sharing" ]] && pass AWS-DATA-07 "AMI public sharing blocked" || fail AWS-DATA-07 "AMI block public access: ${ami:-unknown}"

  imds=$(aws ec2 get-instance-metadata-defaults --region "$r" --query AccountLevel.HttpTokens --output text 2>/dev/null)
  [[ "$imds" == "required" ]] && pass AWS-COMP-01 "IMDSv2 required by account default" || fail AWS-COMP-01 "IMDS default HttpTokens: ${imds:-not set}"

  v1=$(aws ec2 describe-instances --region "$r" \
    --query "Reservations[].Instances[?MetadataOptions.HttpTokens!='required'][].InstanceId" --output text 2>/dev/null)
  [[ -z "$v1" || "$v1" == "None" ]] && pass AWS-COMP-01 "no instances allowing IMDSv1" || fail AWS-COMP-01 "instances allowing IMDSv1: $v1"

  dvpc=$(aws ec2 describe-vpcs --region "$r" --filters Name=isDefault,Values=true --query 'Vpcs[].VpcId' --output text 2>/dev/null)
  [[ -z "$dvpc" || "$dvpc" == "None" ]] && pass AWS-NET-03 "no default VPC" || info AWS-NET-03 "default VPC present: $dvpc"

  pubdb=$(aws rds describe-db-instances --region "$r" --query 'DBInstances[?PubliclyAccessible].DBInstanceIdentifier' --output text 2>/dev/null)
  [[ -z "$pubdb" || "$pubdb" == "None" ]] && pass AWS-NET-04 "no publicly accessible RDS instances" || fail AWS-NET-04 "public RDS instances: $pubdb"

  gd=$(aws guardduty list-detectors --region "$r" --query 'DetectorIds[0]' --output text 2>/dev/null)
  if [[ -n "$gd" && "$gd" != "None" ]]; then
    gds=$(aws guardduty get-detector --region "$r" --detector-id "$gd" --query Status --output text 2>/dev/null)
    [[ "$gds" == "ENABLED" ]] && pass AWS-DET-01 "GuardDuty enabled" || fail AWS-DET-01 "GuardDuty detector status: ${gds:-unknown}"
  else
    fail AWS-DET-01 "no GuardDuty detector"
  fi

  if aws securityhub describe-hub --region "$r" >/dev/null 2>&1; then
    pass AWS-DET-02 "Security Hub enabled"
  else
    fail AWS-DET-02 "Security Hub not enabled"
  fi

  cfg=$(aws configservice describe-configuration-recorder-status --region "$r" --query 'ConfigurationRecordersStatus[0].recording' --output text 2>/dev/null)
  [[ "$cfg" == "True" ]] && pass AWS-LOG-04 "Config recording" || fail AWS-LOG-04 "Config not recording"

  trails=$(aws cloudtrail describe-trails --region "$r" --include-shadow-trails \
    --query 'trailList[?IsMultiRegionTrail && LogFileValidationEnabled].TrailARN' --output text 2>/dev/null)
  logging=no
  for t in $trails; do
    [[ "$t" == "None" ]] && continue
    on=$(aws cloudtrail get-trail-status --region "$r" --name "$t" --query IsLogging --output text 2>/dev/null)
    [[ "$on" == "True" ]] && logging=yes && break
  done
  [[ "$logging" == "yes" ]] && pass AWS-LOG-01 "multi region trail with validation is logging" || fail AWS-LOG-01 "no logging multi region trail with log file validation"

  aa=$(aws accessanalyzer list-analyzers --region "$r" --query "analyzers[?status=='ACTIVE' && (type=='ORGANIZATION' || type=='ACCOUNT')].name" --output text 2>/dev/null)
  [[ -n "$aa" && "$aa" != "None" ]] && pass AWS-IAM-05 "external access analyzer active" || fail AWS-IAM-05 "no active external access analyzer"

  nolog=$(aws logs describe-log-groups --region "$r" --query 'length(logGroups[?retentionInDays==null])' --output text 2>/dev/null)
  [[ "${nolog:-0}" == "0" ]] && pass AWS-LOG-06 "every log group has retention" || fail AWS-LOG-06 "$nolog log groups without retention"
done

echo
echo "$fails failed check(s)."
exit $(( fails > 100 ? 100 : fails ))
