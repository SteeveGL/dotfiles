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
    "start_url":      "https://my-org.awsapps.com/start",
    "sso_region":     "us-east-1",
    "default_region": "eu-west-1",
    "accounts": [
      { "id": "111111111111", "role": "DevAccess",     "profile": "dev",     "region": "eu-west-1" },
      { "id": "222222222222", "role": "DevAccess",     "profile": "staging" }
    ]
  },
  {
    "start_url":  "https://other-org.awsapps.com/start",
    "sso_region": "eu-west-1",
    "accounts": [
      { "id": "333333333333", "role": "ReadOnlyAccess", "profile": "prod", "region": "us-west-2" }
    ]
  }
]
```

#### Organization fields

| Field | Required | Description |
|---|---|---|
| `start_url` | ✅ | IAM Identity Center portal URL |
| `sso_region` | ✅ | Region where IAM Identity Center is configured |
| `default_region` | ➖ | Default region for API calls; falls back to `sso_region` |
| `accounts` | ✅ | Array of account objects (see below) |

#### Account fields

| Field | Required | Description |
|---|---|---|
| `id` | ✅ | 12-digit AWS account ID |
| `role` | ✅ | IAM Identity Center permission-set name |
| `profile` | ✅ | Profile name used in `~/.aws/config` |
| `region` | ➖ | Region override; falls back to the org's `default_region` |

The **first account of the first organization** is also written as `[default]`,
so plain `aws` commands work without specifying a profile.

### YAML format (optional)

If `pyyaml` is available in the container, the secret value can also be
written as YAML — which is more readable for many accounts:

```yaml
- start_url: https://my-org.awsapps.com/start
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

- start_url: https://other-org.awsapps.com/start
  sso_region: eu-west-1
  accounts:
    - id: "333333333333"
      role: ReadOnlyAccess
      profile: prod
      region: us-west-2
```

### Authentication

Each organization has its own SSO portal and requires a separate login:

```bash
aws sso login --profile dev   # authenticates org 1 (covers dev + staging)
aws sso login --profile prod  # authenticates org 2
```

### Switching profiles

```bash
AWS_PROFILE=staging aws s3 ls
aws --profile prod sts get-caller-identity
```

### Reference template

`aws/config` contains a template showing the expected output structure.
The actual file is generated at container startup by `install.sh`.
