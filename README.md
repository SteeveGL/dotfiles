# dotfiles

Personal dotfiles for [GitHub Codespaces](https://docs.github.com/en/codespaces/customizing-your-codespace/personalizing-github-codespaces-for-your-account#dotfiles).

## AWS SSO

`install.sh` automatically writes `~/.aws/config` at container startup from
a **Codespaces secret** — no credentials are ever stored in this repository.

Multiple AWS organizations, each with their own SSO portal, region, and
accounts, are supported.

### Secret

Set **`AWS_SSO_CONFIG`** in **GitHub → Settings → Codespaces → Secrets**.

Its value is a **JSON array** of organization objects (YAML is also accepted
when `pyyaml` is installed in the container):

```json
[
  {
    "name":           "my-org",
    "profile_prefix": "org1",
    "prefix_profiles": false,
    "start_url":      "https://my-org.awsapps.com/start",
    "sso_region":     "us-east-1",
    "default_region": "eu-west-1",
    "accounts": [
      { "id": "111111111111", "role": "DevAccess",     "profile": "dev",     "region": "eu-west-1" },
      { "id": "222222222222", "role": "DevAccess",     "profile": "staging" },
      { "id": "333333333333", "type": "access_key",    "profile": "legacy", "access_key_id": "AKIAIOSFODNN7EXAMPLE", "secret_access_key": "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY" }
    ]
  },
  {
    "name":       "other-org",
    "start_url":  "https://other-org.awsapps.com/start",
    "sso_region": "eu-west-1",
    "accounts": [
      { "id": "444444444444", "role": "ReadOnlyAccess", "profile": "prod", "region": "us-west-2" }
    ]
  }
]
```

#### Organization fields

| Field | Required | Description |
|---|---|---|
| `start_url` | ⚠️ | IAM Identity Center portal URL (required for SSO accounts; not needed for access key accounts) |
| `sso_region` | ⚠️ | Region where IAM Identity Center is configured (required for SSO accounts; not needed for access key accounts) |
| `default_region` | ➖ | Default region for API calls; falls back to `sso_region` |
| `name` | ➖ | Organization label used when deriving profile prefixes |
| `profile_prefix` | ➖ | Explicit prefix to use for profile names from this org |
| `prefix_profiles` | ➖ | If `true`, all profiles in this org become `<prefix>-<profile>` |
| `accounts` | ✅ | Array of account objects (see below) |

#### Account fields

| Field | Required | Description |
|---|---|---|
| `id` | ✅ | 12-digit AWS account ID |
| `profile` | ✅ | Profile name used in `~/.aws/config` |
| `role` | ⚠️ | IAM Identity Center permission-set name (required for SSO, not for access keys) |
| `type` | ➖ | Authentication type: `sso` (default) or `access_key` |
| `access_key_id` | ⚠️ | AWS Access Key ID (required if `type` is `access_key`) |
| `secret_access_key` | ⚠️ | AWS Secret Access Key (required if `type` is `access_key`) |
| `region` | ➖ | Region override; falls back to the org's `default_region` |

The **first account of the first organization** is also written as `[default]`,
so plain `aws` commands work without specifying a profile.

### Profile naming and duplicates

By default, profiles keep the account `profile` value.

If the same profile name appears in multiple organizations (for example, `dev` in
two orgs), the generator automatically prefixes each duplicate profile as:

`<org-prefix>-<profile>`

Prefix resolution order:

1. `profile_prefix` (if set)
2. `name` (if set)
3. Start URL hostname first label (for example `my-org` from `my-org.awsapps.com`)

You can also force prefixing for an entire org with `prefix_profiles: true`.

### YAML format (optional)

If `pyyaml` is available in the container, the secret value can also be
written as YAML — which is more readable for many accounts:

```yaml
- start_url: https://my-org.awsapps.com/start
  name: my-org
  profile_prefix: org1
  prefix_profiles: false
  sso_region: us-east-1
  default_region: eu-west-1
  accounts:
    - id: "111111111111"
      role: DevAccess
      profile: dev
      region: eu-west-1
    - id: "222222222222"
      role: DevAccess
      profile: staging
    - id: "333333333333"
      type: access_key
      profile: legacy
      access_key_id: AKIAIOSFODNN7EXAMPLE
      secret_access_key: wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY

- start_url: https://other-org.awsapps.com/start
  name: other-org
  sso_region: eu-west-1
  accounts:
    - id: "444444444444"
      role: ReadOnlyAccess
      profile: prod
      region: us-west-2
```

### Authentication

Each organization has its own SSO portal and requires a separate login:

```bash
aws sso login --profile dev   # authenticates org 1 (when no duplicate names exist)
aws sso login --profile prod  # authenticates org 2

# if duplicate profile names exist across orgs, use the generated prefixed name
aws sso login --profile my-org-dev
```

### Switching profiles

```bash
AWS_PROFILE=staging aws s3 ls
aws --profile prod sts get-caller-identity
```

### Reference template

`aws/config` contains a template showing the expected output structure.
The actual file is generated at container startup by `install.sh`.
