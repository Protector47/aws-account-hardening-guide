"""Shared loader for controls/controls.yaml."""
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "controls" / "controls.yaml"

DOMAINS = {
    "ORG": "Organization and account structure",
    "IAM": "Identity and access",
    "LOG": "Logging",
    "NET": "Network",
    "DATA": "Data protection",
    "COMP": "Compute and containers",
    "DET": "Detection and response",
}
SEVERITIES = ("critical", "high", "medium")
SCOPES = ("org", "account")
FIELDS = ("id", "title", "severity", "scope", "doc", "verify")


def load():
    with CATALOG.open(encoding="utf-8") as fh:
        data = yaml.safe_load(fh)
    return data["controls"]


def domain_of(control_id):
    return control_id.split("-")[1]
