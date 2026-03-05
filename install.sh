#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Setting up dotfiles..."

# ── AWS ──────────────────────────────────────────────────────────────────────
setup_aws() {
    echo "Configuring AWS..."

    mkdir -p "$HOME/.aws"
    chmod 700 "$HOME/.aws"

    # AWS_SSO_CONFIG – Codespaces secret containing a JSON array
    # that describes every AWS organization and its accounts.
    #
    # JSON format (YAML is NOT supported with jq; use JSON only):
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
    #         { "id": "222222222222", "role": "DevAccess",    "profile": "staging" }
    #       ]
    #     },
    #     {
    #       "name":       "other-org",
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

    if ! command -v jq &> /dev/null; then
        echo "ERROR: jq is required but not installed. Install it with: sudo apt install -y jq" >&2
        return 1
    fi

    local config_path="$HOME/.aws/config"
    local config_output=""
    local first_block=true

    # Process JSON with jq to extract and generate config blocks
    echo "$AWS_SSO_CONFIG" | jq -r '.[] | 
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
      select(.id and .role and .profile) |
      "\(.id)|\(.role)|\(.profile)|\(.region // $default_region)|\($start_url)|\($sso_region)|\($prefix)|\($prefix_all)"
    end' | while IFS='|' read -r account_id role_name profile_name region start_url sso_region prefix prefix_all; do
        if [[ $first_block == true ]]; then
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
        config_output+="sso_start_url  = $start_url"$'\n'
        config_output+="sso_region     = $sso_region"$'\n'
        config_output+="sso_account_id = $account_id"$'\n'
        config_output+="sso_role_name  = $role_name"$'\n'
        config_output+="region         = $region"$'\n'
        config_output+="output         = json"$'\n\n'
    done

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
