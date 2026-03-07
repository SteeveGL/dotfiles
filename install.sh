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
    # Supports both SSO and static access key authentication.
    # YAML is accepted when python3 + pyyaml are available in the container.
    #
    # JSON format:
    #
    #   [
    #     {
    #       "name":           "my-org",        // optional; used when auto-prefixing duplicate profile names
    #       "profile_prefix": "org1",          // optional; preferred prefix for this org
    #       "prefix_profiles": false,          // optional; true => always prefix this org profiles
    #       "start_url":      "https://my-org.awsapps.com/start",
    #       "sso_region":     "us-east-1",
    #       "default_region": "eu-west-1",    // optional; falls back to sso_region
    #       "accounts": [
    #         { "id": "111111111111", "role": "DevAccess",    "profile": "dev",     "region": "eu-west-1" },
    #         { "id": "222222222222", "role": "DevAccess",    "profile": "staging" },
    #         { "id": "333333333333", "type": "access_key", "profile": "legacy", "access_key_id": "AKIAIOSFODNN7EXAMPLE", "secret_access_key": "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY" }
    #       ]
    #     },
    #     {
    #       "name":       "other-org",
    #       "start_url":  "https://other-org.awsapps.com/start",
    #       "sso_region": "eu-west-1",
    #       "accounts": [
    #         { "id": "444444444444", "role": "ReadOnlyAccess", "profile": "prod", "region": "us-west-2" }
    #       ]
    #     }
    #   ]
    #
    # The first account of the first organization is also written as [default].
    # Each account "region" field is optional and falls back to the org's
    # "default_region", then to the org's "sso_region".
    # 
    # For access key accounts, set "type": "access_key" and provide access_key_id
    # and secret_access_key instead of role. SSO accounts use role and set type to
    # "sso" (or omit type to default to SSO).

    if [[ -z "${AWS_SSO_CONFIG:-}" ]]; then
        echo "WARNING: AWS_SSO_CONFIG is not set; skipping AWS SSO config." >&2
        echo "Add it in Settings → Codespaces → Secrets and rebuild the codespace." >&2
        return
    fi

    if ! command -v jq &> /dev/null; then
        echo "ERROR: jq is required but not installed. Install it with: sudo apt install -y jq" >&2
        return 1
    fi

    # Convert YAML to JSON if needed (requires python3 + pyyaml)
    local raw_config="$AWS_SSO_CONFIG"
    if [[ "${raw_config:0:1}" != "[" && "${raw_config:0:1}" != "{" ]]; then
        if command -v python3 &> /dev/null && python3 -c "import yaml" 2>/dev/null; then
            raw_config=$(python3 -c "import sys, json, yaml; print(json.dumps(yaml.safe_load(sys.stdin.read())))" <<< "$raw_config")
        else
            echo "ERROR: AWS_SSO_CONFIG appears to be YAML but python3+pyyaml is not available." >&2
            echo "Install pyyaml with: pip install pyyaml or use JSON format instead." >&2
            return 1
        fi
    fi

    local config_path="$HOME/.aws/config"
    local config_output=""
    local first_block=true

    # Process JSON with jq to extract and generate config blocks.
    # Duplicate profile names across organizations are automatically prefixed.
    # Organizations with prefix_profiles=true always use <prefix>-<profile> names.
    # Supports both SSO and access key authentication.
    while IFS='|' read -r account_id auth_type role_name access_key_id secret_access_key profile_name region start_url sso_region; do
        if [[ $first_block == true && "$auth_type" == "sso" ]]; then
            config_output+=$'[default]\n'
            config_output+="sso_start_url  = $start_url"$'\n'
            config_output+="sso_region     = $sso_region"$'\n'
            config_output+="sso_account_id = $account_id"$'\n'
            config_output+="sso_role_name  = $role_name"$'\n'
            config_output+="region         = $region"$'\n'
            config_output+="output         = json"$'\n\n'
            first_block=false
        fi

        config_output+="[profile $profile_name]"$'\n'
        if [[ "$auth_type" == "access_key" ]]; then
            config_output+="aws_access_key_id     = $access_key_id"$'\n'
            config_output+="aws_secret_access_key = $secret_access_key"$'\n'
        else
            # SSO authentication
            config_output+="sso_start_url  = $start_url"$'\n'
            config_output+="sso_region     = $sso_region"$'\n'
            config_output+="sso_account_id = $account_id"$'\n'
            config_output+="sso_role_name  = $role_name"$'\n'
        fi
        config_output+="region         = $region"$'\n'
        config_output+="output         = json"$'\n\n'
    done < <(echo "$raw_config" | jq -r '
    [.[] |
      if (.start_url | type) != "string" or (.sso_region | type) != "string" then
        empty
      else
        .start_url as $start_url |
        .sso_region as $sso_region |
        (.default_region // .sso_region) as $default_region |
        (.prefix_profiles // false) as $prefix_all |
        (.profile_prefix // .name // ($start_url | split(".")[0] | split("//")[1])) as $prefix |
        (.accounts // []) |
        .[] |
        select(.id and .profile) |
        select((.type // "sso") == "access_key" and .access_key_id and .secret_access_key) or ((.type // "sso") == "sso" and .role) |
        {
          id: .id,
          type: (.type // "sso"),
          role: (.role // ""),
          access_key_id: (.access_key_id // ""),
          secret_access_key: (.secret_access_key // ""),
          profile: .profile,
          region: (.region // $default_region),
          start_url: $start_url,
          sso_region: $sso_region,
          prefix: $prefix,
          prefix_all: $prefix_all
        }
      end
    ] |
    (map(.profile) | group_by(.) | map(select(length > 1) | .[0])) as $duplicates |
    .[] |
    ((.prefix_all == true) or (.profile | IN($duplicates[]))) as $should_prefix |
    "\(.id)|\(.type)|\(.role)|\(.access_key_id)|\(.secret_access_key)|\(if $should_prefix then "\(.prefix)-\(.profile)" else .profile end)|\(.region)|\(.start_url)|\(.sso_region)"
    ')

    if [[ -z "$config_output" ]]; then
        echo "ERROR: AWS_SSO_CONFIG produced no valid accounts." >&2
        return 1
    fi

    echo -n "$config_output" > "$config_path"
    chmod 600 "$config_path"
    echo "AWS SSO config written to ~/.aws/config"
    echo "Run 'aws sso login --profile <profile>' to authenticate."
}

setup_aws

echo "Dotfiles setup complete."
