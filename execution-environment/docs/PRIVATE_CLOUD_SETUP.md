# Private Cloud Setup Guide

This guide provides step-by-step instructions for configuring the Execution Environment builder for private cloud environments with self-hosted infrastructure.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Self-Hosted Runner Setup](#self-hosted-runner-setup)
- [GitHub Repository Secrets](#github-repository-secrets)
- [Private Automation Hub Configuration](#private-automation-hub-configuration)
- [Private Container Registry](#private-container-registry)
- [Private PyPI Repository](#private-pypi-repository)
- [Custom CA Certificates](#custom-ca-certificates)
- [Network and Firewall Requirements](#network-and-firewall-requirements)
- [Testing the Configuration](#testing-the-configuration)
- [Troubleshooting](#troubleshooting)

## Prerequisites

Before setting up the private cloud environment, ensure you have:

- **Private Automation Hub**: Running and accessible with API access
- **Private Container Registry**: Quay, Harbor, or similar registry
- **Private PyPI Repository** (optional): Nexus, Artifactory, or similar
- **Self-Hosted GitHub Actions Runner**: Linux machine with Docker or Podman
- **Network Access**: Runners must reach all private infrastructure
- **Credentials**: Admin access to create tokens/credentials

## Self-Hosted Runner Setup

### Runner Requirements

- **Operating System**: Linux (Ubuntu 20.04+ or RHEL 8+)
- **Container Runtime**: Podman (recommended) or Docker
- **Python**: 3.9 or later
- **Disk Space**: 20GB minimum
- **Memory**: 4GB minimum
- **Network**: Access to private hub, registry, and PyPI

### Installation Steps

1. **Install Runner Software**

   Follow the GitHub documentation for self-hosted runners:
   https://docs.github.com/en/actions/hosting-your-own-runners/adding-self-hosted-runners

   ```bash
   # Example for Linux x64
   mkdir actions-runner && cd actions-runner
   curl -o actions-runner-linux-x64-2.311.0.tar.gz -L \
     https://github.com/actions/runner/releases/download/v2.311.0/actions-runner-linux-x64-2.311.0.tar.gz
   tar xzf ./actions-runner-linux-x64-2.311.0.tar.gz
   ```

2. **Configure Runner**

   ```bash
   # Configure with repository or organization
   ./config.sh --url https://github.com/YOUR_ORG/YOUR_REPO --token YOUR_TOKEN

   # Add labels for targeting
   # When prompted for labels, add: ansible-builder,linux
   ```

3. **Install Dependencies**

   ```bash
   # Install Podman (RHEL/CentOS)
   sudo dnf install -y podman

   # Or Docker (Ubuntu)
   sudo apt-get update
   sudo apt-get install -y docker.io

   # Install Python and pip
   sudo dnf install -y python3 python3-pip  # RHEL/CentOS
   sudo apt-get install -y python3 python3-pip  # Ubuntu

   # Install ansible-builder
   pip3 install ansible-builder
   ```

4. **Configure Runner as Service**

   ```bash
   # Install as systemd service
   sudo ./svc.sh install
   sudo ./svc.sh start
   sudo ./svc.sh status
   ```

5. **Update Workflow**

   Edit `.github/workflows/build-execution-environment.yml`:

   ```yaml
   runs-on: [self-hosted, linux, ansible-builder]
   ```

See [SELF_HOSTED_RUNNERS.md](SELF_HOSTED_RUNNERS.md) for detailed runner configuration.

## GitHub Repository Secrets

Configure the following secrets in your GitHub repository:

**Settings → Secrets and variables → Actions → New repository secret**

### Required Secrets

#### Destination Registry (Where built EEs are pushed)

```
DEST_REGISTRY
  Example: quay.io
  Description: Private container registry URL

DEST_REGISTRY_USERNAME
  Example: robot$ansible-builder
  Description: Registry username or robot account

DEST_REGISTRY_PASSWORD
  Example: <token>
  Description: Registry password or token
```

#### Source Registry (Where base images are pulled from)

```
SOURCE_REGISTRY
  Example: registry.redhat.io
  Description: Source registry for base images

SOURCE_REGISTRY_USERNAME
  Example: your-rhn-username
  Description: Source registry username

SOURCE_REGISTRY_PASSWORD
  Example: <password>
  Description: Source registry password
```

#### Private Automation Hub

```
PRIVATE_AUTOMATION_HUB_URL
  Example: https://aap.example.com
  Description: Private Automation Hub base URL (without /api/galaxy)

PRIVATE_AUTOMATION_HUB_TOKEN
  Example: <token>
  Description: Hub API token for content access
```

**How to get hub token:**

```bash
# Login to Private Automation Hub
# Navigate to: Collections → API token management
# Or use the CLI:
ansible-galaxy collection list --server https://aap.example.com/api/galaxy/
```

#### Private PyPI (Optional)

```
PRIVATE_PYPI_URL
  Example: https://pypi.example.com/simple
  Description: Private PyPI index URL

PRIVATE_PYPI_HOSTNAME
  Example: pypi.example.com
  Description: PyPI hostname (for TLS trust)
```

#### Custom CA Certificate (Optional)

```
CUSTOM_CA_CERT
  Example: <base64-encoded-cert>
  Description: Base64-encoded CA certificate for self-signed certs
```

**How to encode certificate:**

```bash
# Encode CA certificate to base64
base64 -w 0 /path/to/ca-cert.crt

# Or on macOS
base64 -i /path/to/ca-cert.crt | tr -d '\n'
```

### Optional Repository Variables

**Settings → Secrets and variables → Actions → Variables**

```
EE_IMAGE_NAME
  Default: Repository name
  Description: Custom image name

EE_IMAGE_NAMESPACE
  Default: Repository owner
  Description: Image namespace/organization
```

## Private Automation Hub Configuration

### Verify Hub Access

1. **Test API Access**

   ```bash
   curl -H "Authorization: Bearer YOUR_TOKEN" \
     https://aap.example.com/api/galaxy/
   ```

2. **List Available Content**

   ```bash
   ansible-galaxy collection list \
     --server https://aap.example.com/api/galaxy/content/published/
   ```

### Content Sources

The builder is configured to use multiple content types:

- **rh-certified**: Red Hat Certified collections
- **validated**: Ansible validated collections
- **published**: Organization-published collections
- **community**: Community collections synced to hub

These are configured in `execution-environment/ansible.cfg`.

### Hub Configuration File

The `ansible.cfg` file is automatically injected at build time:

```ini
[galaxy]
server_list = private_hub_rh_certified, private_hub_validated, private_hub_published, private_hub_community

[galaxy_server.private_hub_rh_certified]
url = ${ANSIBLE_GALAXY_SERVER_URL}/api/galaxy/content/rh-certified/
token = ${ANSIBLE_GALAXY_SERVER_TOKEN}
validate_certs = true
```

Variables are substituted at build time from environment variables.

## Private Container Registry

### Supported Registries

- Quay (quay.io or on-premise)
- Harbor
- GitLab Container Registry
- Nexus
- Artifactory
- Any OCI-compliant registry

### Registry Setup

1. **Create Robot/Service Account**

   ```bash
   # Example for Quay
   # Navigate to: Organization → Robot Accounts → Create Robot Account
   # Permissions: Write to repositories
   ```

2. **Test Registry Access**

   ```bash
   # Test login
   podman login quay.io

   # Test push/pull
   podman pull quay.io/ansible/creator-ee:latest
   ```

3. **Configure GitHub Secrets**

   Add `DEST_REGISTRY`, `DEST_REGISTRY_USERNAME`, `DEST_REGISTRY_PASSWORD`

## Private PyPI Repository

### When to Use

Configure private PyPI if you:

- Need to install proprietary Python packages
- Want to cache public packages internally
- Have air-gapped environments
- Need to control Python package versions

### PyPI Repository Options

- **Nexus Repository Manager**
- **JFrog Artifactory**
- **Azure Artifacts**
- **AWS CodeArtifact**
- **devpi**

### Configuration

1. **Get PyPI Index URL**

   ```bash
   # Example URLs
   https://nexus.example.com/repository/pypi-proxy/simple
   https://artifactory.example.com/artifactory/api/pypi/pypi-local/simple
   ```

2. **Test PyPI Access**

   ```bash
   # Test pip install
   pip install --index-url https://pypi.example.com/simple requests
   ```

3. **Configure GitHub Secrets**

   Add `PRIVATE_PYPI_URL` and `PRIVATE_PYPI_HOSTNAME`

## Custom CA Certificates

### When Needed

Configure custom CA certificates if your infrastructure uses self-signed certificates:

- Private Automation Hub with self-signed cert
- Private container registry with self-signed cert
- Private PyPI with self-signed cert

### Certificate Preparation

1. **Obtain CA Certificate**

   ```bash
   # From server
   openssl s_client -showcerts -connect aap.example.com:443 </dev/null 2>/dev/null | \
     openssl x509 -outform PEM > ca-cert.crt

   # Or from file
   cp /etc/pki/ca-trust/source/anchors/example-ca.crt ca-cert.crt
   ```

2. **Encode to Base64**

   ```bash
   # Linux
   base64 -w 0 ca-cert.crt

   # macOS
   base64 -i ca-cert.crt | tr -d '\n'
   ```

3. **Add to GitHub Secrets**

   Secret name: `CUSTOM_CA_CERT`
   Value: Base64-encoded certificate (single line, no line breaks)

### Certificate Injection

The certificate is automatically:

1. Decoded from base64 during build
2. Installed to `/etc/pki/ca-trust/source/anchors/`
3. Added to system trust store with `update-ca-trust`

## Network and Firewall Requirements

### Required Outbound Access

The self-hosted runner must access:

| Destination | Port | Protocol | Purpose |
|-------------|------|----------|---------|
| Private Automation Hub | 443 | HTTPS | Collection downloads |
| Private Container Registry | 443 | HTTPS | Image push/pull |
| Private PyPI Repository | 443 | HTTPS | Python packages |
| Source Registry | 443 | HTTPS | Base image pull |
| GitHub | 443 | HTTPS | Workflow triggers |

### DNS Requirements

Ensure DNS resolution for:

- Private Automation Hub hostname
- Private container registry hostname
- Private PyPI hostname
- Source registry hostname

### Proxy Configuration

If using an HTTP proxy, configure environment variables in runner:

```bash
# In runner's .env file or systemd service
export HTTP_PROXY=http://proxy.example.com:8080
export HTTPS_PROXY=http://proxy.example.com:8080
export NO_PROXY=localhost,127.0.0.1,.example.com
```

Proxy variables are automatically passed to the build process.

## Testing the Configuration

### Local Testing

Before running in CI/CD, test locally:

```bash
# Set environment variables
export EE_REGISTRY="quay.io"
export EE_REGISTRY_USERNAME="robot\$ansible-builder"
export EE_REGISTRY_PASSWORD="<token>"
export ANSIBLE_GALAXY_SERVER_URL="https://aap.example.com"
export ANSIBLE_GALAXY_SERVER_TOKEN="<token>"
export EE_IMAGE_NAME="ansible-ee"
export EE_IMAGE_NAMESPACE="your-org"

# Run validation
cd execution-environment
./scripts/validate.sh

# Run build (dry-run)
./scripts/build.sh --dry-run

# Run full build (without push)
./scripts/build.sh --no-push

# Run tests
./scripts/test.sh
```

### CI/CD Testing

1. **Trigger Manual Workflow**

   - Go to: Actions → Build Execution Environment → Run workflow
   - Select branch
   - Set `push_image` to `false` for initial test
   - Click "Run workflow"

2. **Review Logs**

   Check each stage:
   - Pre-build validation
   - Build execution
   - Post-build tests

3. **Enable Push**

   Once build succeeds, re-run with `push_image` set to `true`

## Troubleshooting

### Authentication Failures

**Problem**: "unauthorized: authentication required"

**Solution**:
1. Verify registry credentials are correct
2. Check token hasn't expired
3. Ensure robot account has write permissions
4. Test login manually: `podman login <registry>`

### Hub Connection Errors

**Problem**: "Failed to download collection"

**Solution**:
1. Verify hub URL is correct (without trailing slash)
2. Check hub token is valid
3. Test API access: `curl -H "Authorization: Bearer TOKEN" HUB_URL/api/galaxy/`
4. Check DNS resolution
5. Verify firewall allows outbound HTTPS

### Certificate Errors

**Problem**: "x509: certificate signed by unknown authority"

**Solution**:
1. Ensure `CUSTOM_CA_CERT` secret is set
2. Verify certificate is properly base64-encoded
3. Check certificate is valid: `openssl x509 -in cert.crt -text -noout`
4. Ensure no line breaks in base64 string

### Base Image Pull Failures

**Problem**: "Failed to pull base image"

**Solution**:
1. Verify source registry credentials
2. Check base image name in `execution-environment.yml`
3. Test pull manually: `podman pull <base-image>`
4. Ensure runner has network access to source registry

### Runner Not Picking Up Jobs

**Problem**: Workflow queued but not running

**Solution**:
1. Check runner status: `sudo ./svc.sh status`
2. Verify runner labels match workflow: `runs-on: [self-hosted, linux, ansible-builder]`
3. Check runner logs: `journalctl -u actions.runner.*`
4. Restart runner: `sudo ./svc.sh restart`

### Python Package Install Failures

**Problem**: "Could not find a version that satisfies the requirement"

**Solution**:
1. Verify PyPI URL includes `/simple` path
2. Check package exists in private PyPI
3. Test pip install manually from runner
4. Verify network access to PyPI repository

### Build Script Permission Errors

**Problem**: "Permission denied: ./scripts/build.sh"

**Solution**:

Scripts are made executable in workflow, but if running locally:

```bash
chmod +x execution-environment/scripts/*.sh
chmod +x execution-environment/scripts/lib/*.sh
```

## Additional Resources

- [Red Hat EE Builder Pattern](https://github.com/BBGrimmett2/EE-Builder-Test/tree/bgrimmet-test-ee-cc1b)
- [ansible-builder Documentation](https://ansible-builder.readthedocs.io/)
- [Self-Hosted Runners Guide](./SELF_HOSTED_RUNNERS.md)
- [AAP Configuration Guide](../../aap_config/README.md)

## Support

For issues specific to this implementation, check:

1. GitHub Actions workflow logs
2. Build script output: `./scripts/build.sh --verbose`
3. Validation output: `./scripts/validate.sh`
4. Test output: `./scripts/test.sh`

For infrastructure issues, contact your platform team.
