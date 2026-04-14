# dotfiles

Personal dotfiles for [GitHub Codespaces](https://docs.github.com/en/codespaces/customizing-your-codespace/personalizing-github-codespaces-for-your-account#dotfiles).

## AWS SSO

`install.sh` automatically writes `~/.aws/config` at container startup from
a **Codespaces secret** — no credentials are ever stored in this repository.

Multiple AWS organizations, each with their own SSO portal, region, and
accounts, are supported.

### Secret

Set one secret per organization in **GitHub → Settings → Codespaces → Secrets**.

Secret naming convention: **`AWS_CONFIG_<ORG_NAME>`** (e.g., `AWS_CONFIG_MY_ORG`)

Each secret's value is a **JSON object** containing the organization configuration (YAML is also accepted
when `pyyaml` is installed in the container):

```json
{
  "name": "my-org",
  "start_url": "https://my-org.awsapps.com/start",
  "sso_region": "us-east-1",
  "default_region": "eu-west-1",
  "accounts": [
    {
      "id": "111111111111",
      "role": "DevAccess",
      "profile": "dev",
      "region": "eu-west-1"
    },
    {
      "id": "222222222222",
      "role": "DevAccess",
      "profile": "staging"
    },
    {
      "id": "333333333333",
      "type": "access_key",
      "profile": "legacy",
      "access_key_id": "AKIAIOSFODNN7EXAMPLE",
      "secret_access_key": "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
    }
  ]
}
```

#### Organization fields

| Field | Required | Description |
|---|---|---|
| `start_url` | ⚠️ | IAM Identity Center portal URL (required for SSO accounts; not needed for access key accounts) |
| `sso_region` | ⚠️ | Region where IAM Identity Center is configured (required for SSO accounts; not needed for access key accounts) |
| `default_region` | ➖ | Default region for API calls; falls back to `sso_region` |
| `name` | ➖ | Organization label (informational) |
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

### YAML format (optional)

If `pyyaml` is available in the container, the secret value can also be
written as YAML — which is more readable for many accounts:

```yaml
start_url: https://my-org.awsapps.com/start
name: my-org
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
```

### Authentication

Each organization has its own SSO portal and requires a separate login:

```bash
aws sso login --profile dev      # authenticates my-org
aws sso login --profile prod     # authenticates other-org
aws sso login --profile legacy   # access key authentication
```

### Switching profiles

```bash
AWS_PROFILE=staging aws s3 ls
aws --profile prod sts get-caller-identity
```

### Codespaces environment secret

Set a personal Codespaces secret named `DOTFILES_ENV` in GitHub and paste your environment block as its value.

This secret can contain comments, single-line variables, and multiline values such as private keys.

Example secret value:

```bash
# Database Configuration
DATABASE_DSN=postgres://quickspaces:quickspaces@postgres:5432/quickspaces?sslmode=disable

# GitHub App Configuration (Modern way)
GITHUB_APP_ID=3287533
GITHUB_APP_PRIVATE_KEY="-----BEGIN RSA PRIVATE KEY-----
...multi-line key...
-----END RSA PRIVATE KEY-----"
GITHUB_WEBHOOK_SECRET=your_github_webhook_secret
```

The install script writes the secret into `~/.codespaces_env` and ensures new shells source it from your shell startup files like `~/.bashrc`, `~/.bash_profile`, `~/.profile`, or `~/.zshrc`.

Multiline values such as `Authentication__GitHubApp__PrivateKey` are supported, and the values are exported in a shell-safe way so `dotnet run`, `dotnet test`, Visual Studio Code terminals, and other CLI-launched .NET processes inherit them after you open a new terminal or source your shell rc file.

### Reference template

`aws/config` contains a template showing the expected output structure.
The actual file is generated at container startup by `install.sh`.
