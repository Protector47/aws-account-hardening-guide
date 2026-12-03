"""Sanity checks for the example SCPs, RCPs, and EventBridge patterns.

This is not a replacement for `aws accessanalyzer validate-policy`. It catches
the mistakes that usually break a policy before anyone attaches it:
  - invalid JSON
  - an SCP or RCP over the 5,120 character limit (whitespace is not counted by
    AWS, so we measure the minified form)
  - an SCP statement that is not a Deny (examples here are deny lists only)
  - an RCP statement without Principal "*" (required for RCPs)
  - a real looking organization id instead of the placeholder
  - an EventBridge pattern without a source or detail-type
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIMIT = 5120
ORG_RE = re.compile(r"o-[a-z0-9]{10,32}")
PLACEHOLDER = "o-exampleorgid"


def load(path, errors):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        errors.append(f"{path.relative_to(ROOT)}: invalid JSON: {exc}")
        return None


def statements(doc):
    st = doc.get("Statement", [])
    return st if isinstance(st, list) else [st]


def check_policy(path, kind, errors):
    doc = load(path, errors)
    if doc is None:
        return
    rel = path.relative_to(ROOT)
    size = len(json.dumps(doc, separators=(",", ":")))
    if size > LIMIT:
        errors.append(f"{rel}: {size} characters minified, over the {LIMIT} limit")
    if doc.get("Version") != "2012-10-17":
        errors.append(f"{rel}: Version must be 2012-10-17")
    sids = set()
    for st in statements(doc):
        sid = st.get("Sid", "<no sid>")
        if sid in sids:
            errors.append(f"{rel}: duplicate Sid {sid}")
        sids.add(sid)
        if st.get("Effect") != "Deny":
            errors.append(f"{rel}: {sid} is not a Deny statement")
        if kind == "rcp" and st.get("Principal") != "*":
            errors.append(f"{rel}: {sid} must use Principal \"*\"")
        if kind == "scp" and "Principal" in st:
            errors.append(f"{rel}: {sid} SCPs do not take a Principal")
    for org in ORG_RE.findall(path.read_text(encoding="utf-8")):
        if org != PLACEHOLDER:
            errors.append(f"{rel}: real looking org id {org}, use {PLACEHOLDER}")
    return size


def main():
    errors = []
    count = 0
    for kind in ("scp", "rcp"):
        for path in sorted((ROOT / "policies" / kind).glob("*.json")):
            size = check_policy(path, kind, errors)
            count += 1
            if size:
                print(f"{path.relative_to(ROOT)}: {size} chars")
    for path in sorted((ROOT / "examples" / "eventbridge").glob("*.json")):
        count += 1
        doc = load(path, errors)
        if doc is None:
            continue
        pattern = doc.get("EventPattern")
        if not isinstance(pattern, dict) or not ({"source", "detail-type"} & pattern.keys()):
            errors.append(f"{path.relative_to(ROOT)}: EventPattern needs source or detail-type")
        if not doc.get("Description"):
            errors.append(f"{path.relative_to(ROOT)}: missing Description")
    if errors:
        print("\n".join(errors))
        sys.exit(1)
    print(f"Policies OK: {count} files checked.")


if __name__ == "__main__":
    main()
