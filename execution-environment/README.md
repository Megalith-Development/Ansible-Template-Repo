# Execution Environment

This directory contains the definition for building an Ansible Execution Environment (EE) using `ansible-builder`, configured for private cloud environments with self-hosted infrastructure.

## Contents

### Core Configuration
- `execution-environment.yml` - Main EE definition file with private cloud support
- `ansible.cfg` - Private Automation Hub configuration
- `requirements/` - Dependency files
  - `requirements.yml` - Ansible Galaxy collections/roles
  - `requirements.txt` - Python packages
  - `bindep.txt` - System packages

### Build Automation (Red Hat EE Builder Pattern)
- `scripts/build.sh` - Main build orchestration script
- `scripts/validate.sh` - Pre-build validation checks
- `scripts/test.sh` - Post-build testing
- `scripts/lib/` - Shared library functions
  - `common.sh` - Logging, error handling, utilities
  - `registry.sh` - Registry operations (login, push, tag)
  - `validation.sh` - Validation functions

### Private Cloud Support
- `build-context/pip.conf` - Private PyPI repository configuration
- `build-context/certificates/` - Custom CA certificates directory

### Documentation
- `docs/PRIVATE_CLOUD_SETUP.md` - Comprehensive private cloud setup guide
- `docs/SELF_HOSTED_RUNNERS.md` - Self-hosted runner configuration guide

## Quick Start

### Building Locally

**Simple build (using ansible-builder directly):**

```bash
cd execution-environment
ansible-builder build --tag my-ee:latest --verbosity 3
```

**Using the build orchestration scripts (recommended):**

```bash
# Set required environment variables
export EE_REGISTRY="quay.io"
export EE_REGISTRY_USERNAME="your-username"
export EE_REGISTRY_PASSWORD="your-token"
export EE_IMAGE_NAME="ansible-ee"
export EE_IMAGE_NAMESPACE="your-org"

# Optional: Private cloud configuration
export ANSIBLE_GALAXY_SERVER_URL="https://aap.example.com"
export ANSIBLE_GALAXY_SERVER_TOKEN="your-hub-token"
export PIP_INDEX_URL="https://pypi.example.com/simple"

# Run validation
./scripts/validate.sh

# Build (dry-run - validation only)
./scripts/build.sh --dry-run

# Build without pushing
./scripts/build.sh --no-push

# Full build and push
./scripts/build.sh

# Run tests
./scripts/test.sh
```

## Private Cloud Configuration

This EE builder is designed for private cloud environments with:

- **Private Automation Hub** - For Ansible collections
- **Private Container Registry** - For storing built images
- **Private PyPI Repository** - For Python packages
- **Self-Signed Certificates** - Custom CA certificate support
- **Air-Gapped Environments** - No public internet required

### Key Features

✅ Self-hosted GitHub Actions runners support  
✅ Private Automation Hub integration  
✅ Private container registry (Quay, Harbor, etc.)  
✅ Private PyPI repository support  
✅ Custom CA certificate injection  
✅ Proxy configuration support  
✅ 3-stage validation (pre-build, build, post-build)  
✅ Secure credential handling (build ARGs only)  
✅ Red Hat EE builder pattern alignment  

### Getting Started with Private Cloud

1. **Review Prerequisites**
   - Private Automation Hub running and accessible
   - Private container registry available
   - Self-hosted GitHub Actions runner configured
   - Network access from runner to all private infrastructure

2. **Follow Setup Guides**
   - [Private Cloud Setup Guide](docs/PRIVATE_CLOUD_SETUP.md) - Complete configuration walkthrough
   - [Self-Hosted Runners Guide](docs/SELF_HOSTED_RUNNERS.md) - Runner installation and configuration

3. **Configure GitHub Secrets**
   - See [Private Cloud Setup](docs/PRIVATE_CLOUD_SETUP.md#github-repository-secrets) for required secrets

4. **Test Configuration**
   - Run validation locally: `./scripts/validate.sh`
   - Trigger manual workflow in GitHub Actions

## Automated Builds (GitHub Actions)

This repository includes a GitHub Actions workflow that automatically builds the execution environment.

### Required Configuration

**For Public Cloud (GitHub Container Registry):**

See original setup instructions above.

**For Private Cloud (Self-Hosted Infrastructure):**

1. **Configure Self-Hosted Runner**
   - See [Self-Hosted Runners Guide](docs/SELF_HOSTED_RUNNERS.md)
   - Update workflow: `runs-on: [self-hosted, linux, ansible-builder]`

2. **Add Registry Secrets**

   Go to: `Settings → Secrets and variables → Actions → New repository secret`

   **Required Secrets:**
   - `DEST_REGISTRY` - Private container registry URL
   - `DEST_REGISTRY_USERNAME` - Registry username/robot account
   - `DEST_REGISTRY_PASSWORD` - Registry password/token
   - `SOURCE_REGISTRY` - Source registry for base images
   - `SOURCE_REGISTRY_USERNAME` - Source registry username
   - `SOURCE_REGISTRY_PASSWORD` - Source registry password

   **Private Cloud Secrets:**
   - `PRIVATE_AUTOMATION_HUB_URL` - Hub URL (e.g., `https://aap.example.com`)
   - `PRIVATE_AUTOMATION_HUB_TOKEN` - Hub API token
   - `PRIVATE_PYPI_URL` - PyPI index URL (optional)
   - `PRIVATE_PYPI_HOSTNAME` - PyPI hostname (optional)
   - `CUSTOM_CA_CERT` - Base64-encoded CA certificate (optional)

   See [Complete Secrets Reference](docs/PRIVATE_CLOUD_SETUP.md#github-repository-secrets)

3. **Trigger the Workflow**

   - **Automatically:** Every Sunday at 2 AM UTC
   - **On Pull Requests:** When PR targets `main` branch
   - **Manually:** Actions → Build Execution Environment → Run workflow

### Image Tags

Built images are tagged with:
- `latest` - Most recent successful build
- `build-YYYYMMDD-HHMMSS-SHA` - Build tag with timestamp and git SHA
- `v1.0.0` - Release tag (optional, via manual workflow dispatch)

### Build Process

The workflow executes three stages:

1. **Pre-Build Validation**
   - Verify required variables and secrets
   - Test registry authentication
   - Validate EE definition files
   - Check base image accessibility

2. **Build**
   - Authenticate to source and destination registries
   - Inject private cloud configuration (hub, PyPI, certificates)
   - Execute ansible-builder with build arguments
   - Tag images (build tag, latest, release)

3. **Post-Build Tests**
   - Verify image exists and is runnable
   - Test Ansible commands (ansible, ansible-playbook, ansible-galaxy)
   - Validate installed collections and Python packages
   - Run simple test playbook

4. **Push**
   - Push all tags to destination registry
   - Generate build summary with pull commands

## Security Best Practices

### Credential Management

✅ **DO:**
- Store all credentials in GitHub Secrets
- Use read-only tokens where possible (source registry, hub)
- Use robot/service accounts for registry access
- Rotate tokens quarterly
- Use scoped tokens (minimal permissions)

❌ **DON'T:**
- Commit tokens to code or configuration files
- Use personal user accounts for automation
- Share tokens across environments
- Log sensitive values

### Certificate Handling

**For self-signed certificates:**

1. Encode certificate to base64:
   ```bash
   base64 -w 0 /path/to/ca-cert.crt
   ```

2. Add to GitHub Secrets as `CUSTOM_CA_CERT`

3. Certificate is automatically:
   - Decoded during build
   - Installed to system trust store
   - Applied to all HTTPS connections

**Certificate validation:**
- Enabled by default (`validate_certs = true`)
- Only disable for development/testing environments
- Never disable in production

### Build Security

The build process ensures:

- **Tokens as build ARGs** - Don't persist in image layers
- **Multi-stage builds** - Secrets only in intermediate stages
- **No credentials in final image** - Verified in post-build tests
- **Configuration injection** - Files substituted at build time
- **Minimal base images** - Red Hat EE-minimal-rhel9

### Network Security

For self-hosted runners:

- Isolate runner network segment
- Restrict inbound access (SSH only)
- Control outbound via firewall/proxy
- Use TLS for all connections
- Monitor network traffic

## Customization

See the comments in `execution-environment.yml` for examples of:
- Alternative base images
- Custom build steps
- Python and system dependencies
- Build arguments and proxy settings

## Troubleshooting

### Common Issues

**Build fails with "unauthorized: authentication required"**
- Verify registry credentials are correct in GitHub Secrets
- Check that tokens haven't expired
- Test manual login: `podman login <registry>`

**"Failed to download collection" from Private Hub**
- Verify `PRIVATE_AUTOMATION_HUB_URL` is correct (without trailing slash)
- Check hub token is valid and has read permissions
- Test API access: `curl -H "Authorization: Bearer TOKEN" HUB_URL/api/galaxy/`

**Certificate errors ("x509: certificate signed by unknown authority")**
- Ensure `CUSTOM_CA_CERT` secret is set
- Verify certificate is properly base64-encoded (no line breaks)
- Check certificate is valid: `openssl x509 -in cert.crt -text -noout`

**Runner not picking up workflow**
- Check runner status: `sudo systemctl status actions.runner.*`
- Verify runner labels match workflow `runs-on` values
- Review runner logs: `sudo journalctl -u actions.runner.* -f`

**"Permission denied" errors**
- Ensure scripts are executable: `chmod +x scripts/*.sh scripts/lib/*.sh`
- Check runner user has necessary permissions
- For Docker, verify user is in docker group

### Debug Mode

Enable verbose output for troubleshooting:

```bash
# Local build with verbose output
./scripts/build.sh --verbose

# Validation with detailed output
./scripts/validate.sh

# Check specific validation
export EE_SKIP_REGISTRY_VALIDATION=false
export EE_SKIP_TOKEN_VALIDATION=false
./scripts/validate.sh
```

### Getting Help

1. **Check Build Logs**
   - GitHub Actions UI for workflow logs
   - Local: `./scripts/build.sh 2>&1 | tee build.log`

2. **Review Validation Output**
   - `./scripts/validate.sh` shows all checks

3. **Test Components**
   - Registry: `podman login <registry>`
   - Hub: `ansible-galaxy collection list --server <hub-url>`
   - PyPI: `pip install --index-url <pypi-url> requests`

4. **Documentation**
   - [Private Cloud Setup Guide](docs/PRIVATE_CLOUD_SETUP.md)
   - [Self-Hosted Runners Guide](docs/SELF_HOSTED_RUNNERS.md)

## Documentation

**Local Documentation:**
- [Private Cloud Setup Guide](docs/PRIVATE_CLOUD_SETUP.md) - Complete private cloud configuration
- [Self-Hosted Runners Guide](docs/SELF_HOSTED_RUNNERS.md) - Runner installation and setup
- [AAP Integration Guide](../aap_config/README.md) - Using built EEs in AAP Controller

**External Documentation:**
- [ansible-builder documentation](https://docs.ansible.com/projects/builder/)
- [Execution Environment definition](https://docs.ansible.com/projects/builder/en/latest/definition/)
- [Red Hat EE Builder Pattern](https://github.com/BBGrimmett2/EE-Builder-Test/tree/bgrimmet-test-ee-cc1b)
