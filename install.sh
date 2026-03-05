#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Setting up dotfiles..."

# ── AWS ──────────────────────────────────────────────────────────────────────
setup_aws() {
    echo "Configuring AWS..."

    mkdir -p "$HOME/.aws"
    chmod 700 "$HOME/.aws"

    # AWS_SSO_CONFIG – Codespaces secret containing a JSON (or YAML) array
    # that describes every AWS organization and its accounts.
    #
    # JSON format (YAML is also accepted when python3-yaml / pyyaml is installed):
    #
    #   [
    #     {
    #       "start_url":      "https://my-org.awsapps.com/start",
    #       "sso_region":     "us-east-1",
    #       "default_region": "eu-west-1",    // optional; falls back to sso_region
    #       "accounts": [
    #         { "id": "111111111111", "role": "DevAccess",    "profile": "dev",     "region": "eu-west-1" },
    #         { "id": "222222222222", "role": "DevAccess",    "profile": "staging" }
    #       ]
    #     },
    #     {
    #       "start_url":  "https://other-org.awsapps.com/start",
    #       "sso_region": "eu-west-1",
    #       "accounts": [
    #         { "id": "333333333333", "role": "ReadOnlyAccess", "profile": "prod", "region": "us-west-2" }
    #       ]
    #     }
    #   ]
    #
    # The first account of the first organization is also written as [default].
    # Each account "region" field is optional and falls back to the org's
    # "default_region", then to the org's "sso_region".

    if [[ -z "${AWS_SSO_CONFIG:-}" ]]; then
        echo "WARNING: AWS_SSO_CONFIG is not set; skipping AWS SSO config." >&2
        echo "Add it in Settings → Codespaces → Secrets and rebuild the codespace." >&2
        return
    fi

    python3 - "$HOME/.aws/config" <<'PYEOF'
import sys, os, json

config_path = sys.argv[1]
raw = os.environ["AWS_SSO_CONFIG"]

# Accept YAML when pyyaml is available; fall back to JSON (stdlib).
try:
    import yaml
    try:
        orgs = yaml.safe_load(raw)
    except yaml.YAMLError as e:
        print(f"ERROR: Failed to parse AWS_SSO_CONFIG as YAML: {e}", file=sys.stderr)
        sys.exit(1)
except ImportError:
    try:
        orgs = json.loads(raw)
    except json.JSONDecodeError as e:
        print(f"ERROR: Failed to parse AWS_SSO_CONFIG as JSON: {e}", file=sys.stderr)
        sys.exit(1)

if not isinstance(orgs, list) or len(orgs) == 0:
    print("ERROR: AWS_SSO_CONFIG must be a non-empty JSON/YAML array of organization objects.", file=sys.stderr)
    sys.exit(1)

def profile_block(header, start_url, sso_region, account_id, role_name, region):
    return (
        f"[{header}]\n"
        f"sso_start_url  = {start_url}\n"
        f"sso_region     = {sso_region}\n"
        f"sso_account_id = {account_id}\n"
        f"sso_role_name  = {role_name}\n"
        f"region         = {region}\n"
        f"output         = json\n"
    )

blocks = []
first_org = True

for org in orgs:
    start_url  = str(org.get("start_url",  "") or "").strip()
    sso_region = str(org.get("sso_region", "") or "").strip()

    if not start_url or not sso_region:
        print(f"WARNING: Skipping org missing start_url or sso_region: {org}", file=sys.stderr)
        continue

    default_region = str(org.get("default_region", "") or "").strip() or sso_region
    accounts = org.get("accounts") or []

    if not accounts:
        print(f"WARNING: Org {start_url!r} has no accounts; skipping.", file=sys.stderr)
        continue

    first_account = True
    for acct in accounts:
        account_id   = str(acct.get("id",      "") or "").strip()
        role_name    = str(acct.get("role",     "") or "").strip()
        profile_name = str(acct.get("profile",  "") or "").strip()
        region       = str(acct.get("region",   "") or "").strip() or default_region

        if not account_id or not role_name or not profile_name:
            print(f"WARNING: Skipping account missing id/role/profile: {acct}", file=sys.stderr)
            continue

        if first_org and first_account:
            blocks.append(profile_block("default", start_url, sso_region, account_id, role_name, region))

        blocks.append(profile_block(f"profile {profile_name}", start_url, sso_region, account_id, role_name, region))
        first_account = False

    first_org = False

with open(config_path, "w") as f:
    output = "\n".join(blocks)
    f.write(output if output.endswith("\n") else output + "\n")
PYEOF

    chmod 600 "$HOME/.aws/config"
    echo "AWS SSO config written to ~/.aws/config"
    echo "Run 'aws sso login --profile <profile>' to authenticate."
}

setup_aws

echo "Dotfiles setup complete."
