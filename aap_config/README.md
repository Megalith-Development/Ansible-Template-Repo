# AAP Configuration - Execution Environment Integration

This guide explains how to integrate the built execution environments with Ansible Automation Platform (AAP) Controller and Event-Driven Ansible (EDA).

## Overview

Execution Environments built by this repository can be registered in AAP Controller and EDA Controller for use in job templates, workflows, and event-driven rulebooks.

## AAP Configuration as Code

This repository uses the `infra.aap_configuration` collection for managing AAP configuration as code. See the [aap-config-as-code skill documentation](../.claude/skills/aap-config-as-code/) for detailed patterns and best practices.

## Directory Structure

```
aap_config/
├── README.md                           # This file
├── all/                                # Global configuration (all environments)
│   └── execution_environments.yml      # EE definitions
├── controller/                         # Controller-specific config
│   ├── credentials.yml                 # Credentials (vaulted)
│   ├── projects.yml                    # Projects
│   ├── job_templates.yml               # Job templates
│   └── workflows.yml                   # Workflow job templates
└── eda/                                # EDA-specific config
    ├── decision_environments.yml       # Decision environments
    ├── projects.yml                    # EDA projects
    └── rulebook_activations.yml        # Rulebook activations
```

## Registering Execution Environments

### Controller Execution Environments

Create or update `aap_config/all/execution_environments.yml`:

```yaml
---
# Execution Environments for AAP Controller

controller_execution_environments:
  # Custom EE built from this repository
  - name: "Custom Ansible EE"
    image: "quay.io/your-org/ansible-template-repo:latest"
    description: "Custom execution environment with private cloud support"
    pull: "missing"  # Pull policy: always, missing, or never
    credential: "Private Registry Credential"  # Reference to container registry credential

  # Specific version of custom EE
  - name: "Custom Ansible EE - v1.0.0"
    image: "quay.io/your-org/ansible-template-repo:v1.0.0"
    description: "Custom EE - stable release v1.0.0"
    pull: "missing"
    credential: "Private Registry Credential"

  # Build-specific EE (for testing)
  - name: "Custom Ansible EE - Build 20260101-120000-abc1234"
    image: "quay.io/your-org/ansible-template-repo:build-20260101-120000-abc1234"
    description: "Custom EE - specific build for testing"
    pull: "missing"
    credential: "Private Registry Credential"
```

**Pull Policy:**
- `always` - Always pull latest image before job runs (recommended for `:latest` tag)
- `missing` - Pull only if image doesn't exist locally (recommended for versioned tags)
- `never` - Never pull, use local image only

**Credential Reference:**
- Must match a container registry credential defined in `controller/credentials.yml`
- Credential provides authentication to private registry

### EDA Decision Environments

Create or update `aap_config/eda/decision_environments.yml`:

```yaml
---
# Decision Environments for Event-Driven Ansible

eda_decision_environments:
  - name: "Custom EDA Decision Environment"
    image_url: "quay.io/your-org/ansible-template-repo:latest"
    description: "Custom decision environment for EDA rulebooks"
    credential: "Private Registry Credential"
```

## Container Registry Credentials

### Create Registry Credential in AAP

**Option 1: Via AAP UI**

1. Navigate to: Resources → Credentials → Add
2. Fill in:
   - **Name**: `Private Registry Credential`
   - **Organization**: Your organization
   - **Credential Type**: Container Registry
   - **Authentication URL**: `https://quay.io` (or your registry URL)
   - **Username**: Your registry username or robot account
   - **Password/Token**: Your registry password or token
   - **Verify SSL**: Checked (unless using self-signed certs)

**Option 2: Via Configuration as Code**

Create or update `aap_config/controller/credentials.yml`:

```yaml
---
controller_credentials:
  - name: "Private Registry Credential"
    description: "Authentication for private container registry"
    organization: "Default"
    credential_type: "Container Registry"
    inputs:
      host: "quay.io"  # Or your private registry URL
      username: "robot$ansible-builder"
      password: "{{ vault_registry_token }}"  # Use Ansible Vault
      verify_ssl: true

  # For EDA (if different credential needed)
  - name: "EDA Registry Credential"
    description: "Authentication for EDA decision environment registry"
    organization: "Default"
    credential_type: "Container Registry"
    inputs:
      host: "quay.io"
      username: "robot$eda-builder"
      password: "{{ vault_eda_registry_token }}"
      verify_ssl: true
```

**Note**: Use Ansible Vault to encrypt sensitive values:

```bash
# Create vault password file
echo 'your-vault-password' > .vault_pass

# Encrypt sensitive value
ansible-vault encrypt_string 'your-registry-token' --name 'vault_registry_token'

# Add to vars/vault.yml
ansible-vault create aap_config/vars/vault.yml
```

## Using EEs in Job Templates

Create or update `aap_config/controller/job_templates.yml`:

```yaml
---
controller_templates:
  - name: "Deploy Application"
    description: "Deploy application using custom EE"
    organization: "Default"
    project: "Infrastructure Playbooks"
    playbook: "playbooks/deploy.yml"
    inventory: "Production"
    execution_environment: "Custom Ansible EE"  # Reference to EE name
    ask_variables_on_launch: true
    extra_vars:
      ansible_python_interpreter: "/usr/bin/python3"

  - name: "Network Configuration"
    description: "Configure network devices"
    organization: "Default"
    project: "Network Automation"
    playbook: "playbooks/configure_network.yml"
    inventory: "Network Devices"
    execution_environment: "Custom Ansible EE - v1.0.0"  # Use specific version
```

## Using Decision Environments in EDA Rulebook Activations

Create or update `aap_config/eda/rulebook_activations.yml`:

```yaml
---
eda_rulebook_activations:
  - name: "Process Webhooks"
    description: "Process incoming webhooks from monitoring system"
    project: "EDA Automation"
    rulebook: "rulebooks/webhook_processor.yml"
    decision_environment: "Custom EDA Decision Environment"
    enabled: true
    awx_token: "EDA AWX Token"
    extra_vars:
      webhook_port: 5000
```

## Applying AAP Configuration

### Prerequisites

1. **Install infra.aap_configuration collection**:

   ```bash
   ansible-galaxy collection install infra.aap_configuration
   ```

2. **Configure AAP connection**:

   Set environment variables or use inventory:

   ```bash
   export CONTROLLER_HOST="https://aap.example.com"
   export CONTROLLER_USERNAME="admin"
   export CONTROLLER_PASSWORD="your-password"
   # Or use token
   export CONTROLLER_OAUTH_TOKEN="your-oauth-token"
   ```

### Apply Configuration

**Option 1: Use the included playbook**:

```bash
cd /path/to/repo
ansible-playbook playbooks/configure_aap.yml \
  --extra-vars "aap_config_dir=aap_config"
```

**Option 2: Manual application**:

```bash
# Apply execution environments
ansible-playbook -i inventory \
  infra.aap_configuration.controller_configuration \
  -e @aap_config/all/execution_environments.yml

# Apply credentials
ansible-playbook -i inventory \
  infra.aap_configuration.controller_configuration \
  -e @aap_config/controller/credentials.yml \
  --vault-password-file .vault_pass

# Apply job templates
ansible-playbook -i inventory \
  infra.aap_configuration.controller_configuration \
  -e @aap_config/controller/job_templates.yml
```

## Best Practices

### Image Tagging Strategy

**For Production:**
- Use semantic versioning tags: `v1.0.0`, `v1.1.0`
- Configure EEs with specific version tags
- Avoid using `:latest` in production

**For Development:**
- Use `:latest` or build tags
- Pull policy: `always`
- Test thoroughly before promoting

**For Testing:**
- Use build-specific tags: `build-YYYYMMDD-HHMMSS-SHA`
- Create temporary EE definition for testing
- Remove after validation

### EE Lifecycle Management

```yaml
# Example: Multiple versions for testing and production

controller_execution_environments:
  # Production (stable)
  - name: "Custom EE - Production"
    image: "quay.io/org/ee:v1.0.0"
    pull: "missing"

  # Staging (release candidate)
  - name: "Custom EE - Staging"
    image: "quay.io/org/ee:v1.1.0-rc1"
    pull: "missing"

  # Development (latest)
  - name: "Custom EE - Development"
    image: "quay.io/org/ee:latest"
    pull: "always"
```

### Credential Management

- **Use Ansible Vault** for sensitive values
- **Rotate credentials** regularly
- **Use robot/service accounts** (not personal accounts)
- **Minimum permissions**: Read-only access to container registry
- **Separate credentials** for different environments

### Configuration as Code Workflow

1. **Make changes** to YAML files in `aap_config/`
2. **Test locally** (if possible)
3. **Commit to version control**
4. **Apply via playbook** or CI/CD pipeline
5. **Verify in AAP UI**

## Example: Complete EE Registration

This example shows the complete flow from building to using an EE:

### Step 1: Build EE

```bash
# Trigger build in GitHub Actions
# Or build locally
cd execution-environment
./scripts/build.sh
```

Result: Image pushed to `quay.io/your-org/ansible-template-repo:v1.2.0`

### Step 2: Register in AAP

**Update aap_config/all/execution_environments.yml:**

```yaml
controller_execution_environments:
  - name: "Custom Ansible EE v1.2.0"
    image: "quay.io/your-org/ansible-template-repo:v1.2.0"
    description: "Custom EE with updated collections"
    pull: "missing"
    credential: "Private Registry Credential"
```

**Apply configuration:**

```bash
ansible-playbook playbooks/configure_aap.yml
```

### Step 3: Use in Job Template

**Update aap_config/controller/job_templates.yml:**

```yaml
controller_templates:
  - name: "Deploy Web Application"
    execution_environment: "Custom Ansible EE v1.2.0"
    # ... other fields
```

**Apply configuration:**

```bash
ansible-playbook playbooks/configure_aap.yml
```

### Step 4: Test

1. Navigate to AAP Controller UI
2. Go to: Resources → Execution Environments
3. Verify new EE appears
4. Go to: Resources → Templates
5. Launch "Deploy Web Application" job
6. Verify job uses correct EE

## Troubleshooting

### EE Not Appearing in AAP

**Check:**
1. Configuration applied successfully (no errors)
2. EE defined in correct file (`all/execution_environments.yml`)
3. AAP connection variables set correctly
4. User has permissions to create EEs

### Image Pull Failures

**Problem**: "Failed to pull image"

**Solutions:**
- Verify registry credential is correct
- Check image name and tag are correct
- Test pull manually: `podman pull <image>`
- Verify registry is accessible from AAP nodes
- Check network/firewall rules

### Certificate Errors

**Problem**: "x509: certificate signed by unknown authority"

**Solutions:**
- Add custom CA to AAP nodes' trust store
- Or disable SSL verification (not recommended):
  ```yaml
  inputs:
    verify_ssl: false
  ```

### Wrong EE Used in Job

**Problem**: Job uses different EE than specified

**Check:**
- Job template configuration
- Project default EE settings
- Organization default EE settings
- Inventory default EE settings

**Priority (highest to lowest):**
1. Job template EE
2. Project default EE
3. Inventory default EE
4. Organization default EE
5. System default EE

## Additional Resources

- [infra.aap_configuration Documentation](https://github.com/redhat-cop/aap_configuration)
- [AAP Execution Environments Guide](https://access.redhat.com/documentation/en-us/red_hat_ansible_automation_platform/)
- [aap-config-as-code Skill](../.claude/skills/aap-config-as-code/)
- [Private Cloud Setup](../execution-environment/docs/PRIVATE_CLOUD_SETUP.md)

## Related Files

- `playbooks/configure_aap.yml` - Main playbook for applying AAP configuration
- `execution-environment/` - EE builder configuration
- `.claude/skills/aap-config-as-code/` - Detailed patterns and examples
