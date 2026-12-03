# Contributing

Pull requests are welcome, especially from people who run AWS Organizations in production.

## Good contributions

- A setting, API, or Security Hub control id that changed, with a link to the AWS doc
- Verify commands that are faster or more reliable than the current ones
- Policy examples you have attached in a real org, with the breakage you hit and how you fixed it
- Checks for `scripts/aws-readonly-check.sh` that use only Get, List, or Describe calls
- Corrections where a control is wrong, weak, or causes outages you have seen

## Adding a control

1. Add it to `controls/controls.yaml` with the next number in its domain. Fill every field.
2. Explain it in the doc page named in `doc`, and mention the control id on that page.
3. Run the checks below and commit the regenerated `docs/control-index.md`.

## Out of scope

This repo is for people hardening AWS accounts they own. Tools or steps for enumerating, accessing, or testing accounts you do not control will not be merged. The check script must stay read only.

Use placeholder values: account ids `111122223333` and `444455556666`, org id `o-exampleorgid`, bucket names starting with `example-`. Never commit real account ids, ARNs, or exported logs.

## Checks

```bash
pip install -r requirements.txt
python scripts/validate_controls.py
python scripts/validate_policies.py
python scripts/build_index.py && git diff --exit-code docs/control-index.md
shellcheck scripts/*.sh
npx markdownlint-cli2 "**/*.md"
bash scripts/check-style.sh
```

## Style

- Short, direct sentences. Write like notes for your own team.
- No em dashes or en dashes as punctuation. Use commas, periods, or parentheses.
- Every control has a verify step someone can actually run.
