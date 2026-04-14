# dotfiles

Personal dotfiles for [GitHub Codespaces](https://docs.github.com/en/codespaces/customizing-your-codespace/personalizing-github-codespaces-for-your-account#dotfiles).

## AWS SSO

`install.sh` automatically writes `~/.aws/config` at container startup from a **Codespaces secret** — no credentials are checked into this repository.

### Secret format

Set one GitHub Codespaces secret per organization:

- Name: `AWS_CONFIG_<ORG_NAME>`
- Value: JSON object (YAML is also supported when `pyyaml` is installed)

Example JSON value:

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

Example YAML value:

```yaml
name: my-org
start_url: https://my-org.awsapps.com/start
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

### Notes

- The first account in the first organization is also written as `[default]`.
- The generated `~/.aws/config` file is protected with `chmod 600`.
- Run `aws sso login --profile <profile>` to authenticate.

## Codespaces environment secret

Set a personal GitHub Codespaces secret named `DOTFILES_ENV` and paste your environment block as its value.

### Example secret value

```bash
# Database Configuration
ConnectionStrings__DefaultConnection=Host=localhost;Port=5432;Database=quickspaces;Username=postgres;Password=postgres;

# GitHub App Configuration
Authentication__GitHubApp__AppId=3287533
Authentication__GitHubApp__PrivateKey=-----BEGIN RSA PRIVATE KEY-----
...multi-line key...
-----END RSA PRIVATE KEY-----
Authentication__GitHubApp__Slug=your-github-app-slug

# GitHub OAuth Configuration (for user identity)
Authentication__GitHub__ClientId=Iv23li8H0tjqLKGL9k8h
Authentication__GitHub__ClientSecret=f276d2a3f8769ae32be7a68e99d0204c5ad7187b

# JWT Configuration
Authentication__Jwt__SigningKey=your-jwt-signing-key-change-in-production
```

### How it works

- `install.sh` reads the `DOTFILES_ENV` secret value.
- It writes `~/.codespaces_env` and converts each env line into a separate `export` statement.
- It appends a shell snippet to `~/.bashrc`, `~/.bash_profile`, `~/.profile`, and `~/.zshrc` to source `~/.codespaces_env`.

That means the secret value becomes real environment variables such as:

- `ConnectionStrings__DefaultConnection`
- `Authentication__GitHubApp__AppId`
- `Authentication__GitHubApp__PrivateKey`
- `Authentication__GitHubApp__Slug`
- `Authentication__GitHub__ClientId`
- `Authentication__GitHub__ClientSecret`
- `Authentication__Jwt__SigningKey`

### Important behavior

- New terminals should inherit these variables automatically after the dotfiles install finishes.
- If the terminal was already open before the repo was applied, run:

```bash
source ~/.codespaces_env
```

- The `DOTFILES_ENV` secret itself remains present only during the install process; the useful values are the converted exported variables.

## Reference template

`aws/config` contains a template showing the expected output structure.
The actual file is generated at container startup by `install.sh`.
