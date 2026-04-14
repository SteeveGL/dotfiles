#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Setting up dotfiles..."

# ── AWS ──────────────────────────────────────────────────────────────────────
setup_aws() {
    echo "Configuring AWS..."

    mkdir -p "$HOME/.aws"
    chmod 700 "$HOME/.aws"

    # AWS_CONFIG_* – Codespaces secrets for each AWS organization.
    # Use naming convention: AWS_CONFIG_<ORG_NAME> (e.g., AWS_CONFIG_MY_ORG)
    # Each secret contains a JSON (or YAML) object describing that organization.
    # Supports both SSO and static access key authentication.
    # YAML is accepted when python3 + pyyaml are available in the container.
    #
    # JSON format for each secret:
    #
    #   {
    #     "name": "my-org",
    #     "start_url": "https://my-org.awsapps.com/start",
    #     "sso_region": "us-east-1",
    #     "default_region": "eu-west-1",
    #     "accounts": [
    #       {
    #         "id": "111111111111",
    #         "role": "DevAccess",
    #         "profile": "dev",
    #         "region": "eu-west-1"
    #       },
    #       {
    #         "id": "222222222222",
    #         "role": "DevAccess",
    #         "profile": "staging"
    #       },
    #       {
    #         "id": "333333333333",
    #         "type": "access_key",
    #         "profile": "legacy",
    #         "access_key_id": "AKIAIOSFODNN7EXAMPLE",
    #         "secret_access_key": "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
    #       }
    #     ]
    #   }
    #
    # The first account of the first organization is also written as [default].
    # Each account "region" field is optional and falls back to the org's
    # "default_region", then to the org's "sso_region".
    # 
    # For access key accounts, set "type": "access_key" and provide access_key_id
    # and secret_access_key instead of role. SSO accounts use role and set type to
    # "sso" (or omit type to default to SSO).

    # Collect all AWS_CONFIG_* variables into a single array
    # Use indirect expansion to properly handle multi-line values
    local config_vars=()
    while IFS= read -r var_name; do
        config_vars+=("${!var_name}")
    done < <(compgen -e | grep '^AWS_CONFIG_')

    if [[ ${#config_vars[@]} -eq 0 ]]; then
        echo "WARNING: No AWS_CONFIG_* secrets found; skipping AWS SSO config." >&2
        echo "Add secrets in Settings → Codespaces → Secrets (e.g., AWS_CONFIG_MY_ORG) and rebuild the codespace." >&2
        return
    fi

    if ! command -v jq &> /dev/null; then
        echo "ERROR: jq is required but not installed. Install it with: sudo apt install -y jq" >&2
        return 1
    fi

    # Convert each config to JSON if needed (supports YAML when python3 + pyyaml are available)
    # then combine into a single array
    local combined_configs="["
    local first=true
    
    for raw_config in "${config_vars[@]}"; do
        # Convert YAML to JSON if needed
        local json_config="$raw_config"
        if [[ "${json_config:0:1}" != "[" && "${json_config:0:1}" != "{" ]]; then
            if command -v python3 &> /dev/null && python3 -c "import yaml" 2>/dev/null; then
                json_config=$(python3 -c "import sys, json, yaml; print(json.dumps(yaml.safe_load(sys.stdin.read())))" <<< "$json_config")
            else
                echo "ERROR: AWS_SSO_CONFIG appears to be YAML but python3+pyyaml is not available." >&2
                echo "Install pyyaml with: pip install pyyaml or use JSON format instead." >&2
                return 1
            fi
        fi
        
        if [[ "$first" == true ]]; then
            combined_configs+="$json_config"
            first=false
        else
            combined_configs+=",$json_config"
        fi
    done
    combined_configs+="]"
    
    local raw_config="$combined_configs"

    local config_path="$HOME/.aws/config"
    local config_output=""
    local first_block=true

    # Process JSON with jq to extract and generate config blocks.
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
      (.start_url // "") as $start_url |
      (.sso_region // "") as $sso_region |
      (.default_region // .sso_region) as $default_region |
      (.accounts // []) |
      .[] |
      select(.id and .profile) |
      select(((.type // "sso") == "access_key" and .access_key_id and .secret_access_key) or ((.type // "sso") == "sso" and .role and (.role != null))) |
      "\(.id)|\(.type // "sso")|\(.role // "")|\(.access_key_id // "")|\(.secret_access_key // "")|\(.profile)|\(.region // $default_region)|\($start_url)|\($sso_region)"
    ] | .[]
    ')

    if [[ -z "$config_output" ]]; then
        echo "ERROR: AWS_CONFIG produced no valid accounts." >&2
        return 1
    fi

    echo -n "$config_output" > "$config_path"
    chmod 600 "$config_path"
    echo "AWS SSO config written to ~/.aws/config"
    echo "Run 'aws sso login --profile <profile>' to authenticate."
}

quote_shell_value() {
    local value="$1"
    local escaped
    escaped=$(printf '%s' "$value" | sed "s/'/'\"'\"'/g")
    printf "'%s'" "$escaped"
}

format_export() {
    local key="$1"
    local value="$2"
    printf 'export %s=%s\n' "$key" "$(quote_shell_value "$value")"
}

setup_codespaces_env() {
    echo "Configuring Codespaces environment secret..."

    local secret_name="DOTFILES_ENV"
    local raw_env="${!secret_name-}"

    if [[ -z "$raw_env" ]]; then
        echo "No $secret_name secret found; skipping Codespaces environment config."
        return
    fi

    local env_path="$HOME/.codespaces_env"
    local converted=""
    local current_key=""
    local current_value=""

    flush_current_value() {
        if [[ -n "$current_key" ]]; then
            converted+="$(format_export "$current_key" "$current_value")"$'\n'
            current_key=""
            current_value=""
        fi
    }

    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^[[:space:]]*# ]] || [[ -z "$line" ]]; then
            flush_current_value
            converted+="$line"$'\n'
            continue
        fi

        if [[ "$line" =~ ^[[:space:]]*export[[:space:]]+([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
            flush_current_value
            current_key="${BASH_REMATCH[1]}"
            current_value="${BASH_REMATCH[2]}"
            continue
        fi

        if [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
            flush_current_value
            current_key="${BASH_REMATCH[1]}"
            current_value="${BASH_REMATCH[2]}"
            continue
        fi

        if [[ -n "$current_key" ]]; then
            current_value+=$'\n'"$line"
            continue
        fi

        converted+="$line"$'\n'
    done <<< "$raw_env"

    flush_current_value

    printf '%s' "$converted" > "$env_path"
    chmod 600 "$env_path"
    echo "Codespaces environment variables written to ~/.codespaces_env"

    local source_snippet='if [ -f "$HOME/.codespaces_env" ]; then . "$HOME/.codespaces_env"; fi'
    for rc in "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile" "$HOME/.zshrc"; do
        if [[ -f "$rc" ]]; then
            if ! grep -Fxq "$source_snippet" "$rc"; then
                printf '\n# Load personal Codespaces environment variables\n%s\n' "$source_snippet" >> "$rc"
            fi
        else
            printf '# Load personal Codespaces environment variables\n%s\n' "$source_snippet" > "$rc"
        fi
    done

    echo "Environment variables will be available in new shells after restart or after sourcing your shell rc file."
    echo "If you want them in the current shell immediately, run: source ~/.codespaces_env"
}

setup_aws
setup_codespaces_env

echo "Dotfiles setup complete."
