# Self-Hosted GitHub Actions Runner Configuration

This guide provides detailed instructions for setting up and configuring self-hosted GitHub Actions runners for building Execution Environments in private cloud environments.

## Table of Contents

- [Why Self-Hosted Runners](#why-self-hosted-runners)
- [System Requirements](#system-requirements)
- [Runner Installation](#runner-installation)
- [Runner Configuration](#runner-configuration)
- [Security Considerations](#security-considerations)
- [Maintenance and Monitoring](#maintenance-and-monitoring)
- [Troubleshooting](#troubleshooting)

## Why Self-Hosted Runners

Self-hosted runners are required for private cloud environments because:

- **Private Network Access**: Access to internal automation hub, registries, and PyPI
- **Custom Certificates**: Support for self-signed certificates on internal infrastructure
- **Air-Gapped Environments**: Build without public internet access
- **Resource Control**: Dedicated compute resources for builds
- **Compliance**: Keep sensitive data within your network

GitHub-hosted runners (`ubuntu-latest`) cannot access private infrastructure.

## System Requirements

### Hardware Requirements

| Component | Minimum | Recommended |
|-----------|---------|-------------|
| CPU | 2 cores | 4+ cores |
| RAM | 4 GB | 8+ GB |
| Disk | 20 GB | 50+ GB |
| Network | 100 Mbps | 1 Gbps |

### Software Requirements

| Software | Version | Notes |
|----------|---------|-------|
| Operating System | Ubuntu 20.04+, RHEL 8+, Rocky Linux 8+ | Linux x86_64 |
| Container Runtime | Podman 3.4+ or Docker 20.10+ | Podman recommended |
| Python | 3.9+ | Required for ansible-builder |
| Git | 2.20+ | Required by runner |
| systemd | Latest | For runner service |

### Network Requirements

The runner must have network access to:

- **GitHub.com**: HTTPS (443) - Workflow triggers and updates
- **Private Automation Hub**: HTTPS (443) - Collection downloads
- **Private Container Registry**: HTTPS (443) - Image push/pull
- **Private PyPI** (if used): HTTPS (443) - Python packages
- **Source Registry**: HTTPS (443) - Base image pulls

DNS resolution required for all services.

## Runner Installation

### Step 1: Prepare the System

```bash
# Update system packages
# RHEL/Rocky Linux
sudo dnf update -y

# Ubuntu
sudo apt-get update && sudo apt-get upgrade -y
```

### Step 2: Install Container Runtime

**Option A: Podman (Recommended)**

```bash
# RHEL/Rocky Linux
sudo dnf install -y podman podman-plugins

# Ubuntu
sudo apt-get install -y podman

# Verify installation
podman --version
podman info
```

**Option B: Docker**

```bash
# RHEL/Rocky Linux
sudo dnf config-manager --add-repo=https://download.docker.com/linux/centos/docker-ce.repo
sudo dnf install -y docker-ce docker-ce-cli containerd.io
sudo systemctl start docker
sudo systemctl enable docker

# Ubuntu
sudo apt-get install -y docker.io
sudo systemctl start docker
sudo systemctl enable docker

# Add user to docker group
sudo usermod -aG docker $(whoami)
# Log out and back in for group change to take effect
```

### Step 3: Install Python and Dependencies

```bash
# RHEL/Rocky Linux
sudo dnf install -y python3 python3-pip git

# Ubuntu
sudo apt-get install -y python3 python3-pip git

# Verify Python
python3 --version

# Install ansible-builder
pip3 install --user ansible-builder

# Add to PATH if needed
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc

# Verify ansible-builder
ansible-builder --version
```

### Step 4: Create Runner User (Optional but Recommended)

```bash
# Create dedicated user for GitHub Actions
sudo useradd -m -s /bin/bash github-runner
sudo usermod -aG docker github-runner  # if using Docker
# Or configure podman for rootless if using Podman

# Switch to runner user
sudo su - github-runner
```

### Step 5: Download and Install Runner

```bash
# Create a directory for the runner
mkdir -p ~/actions-runner && cd ~/actions-runner

# Download the latest runner package
# Check https://github.com/actions/runner/releases for latest version
RUNNER_VERSION="2.311.0"
curl -o actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz -L \
  https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz

# Extract the installer
tar xzf ./actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz

# Clean up download
rm actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz
```

## Runner Configuration

### Step 1: Obtain Registration Token

**For Repository Runners:**

1. Go to your repository on GitHub
2. Navigate to: Settings → Actions → Runners
3. Click "New self-hosted runner"
4. Select "Linux" and copy the registration token

**For Organization Runners:**

1. Go to your organization on GitHub
2. Navigate to: Settings → Actions → Runners
3. Click "New runner" → "New self-hosted runner"
4. Select "Linux" and copy the registration token

### Step 2: Configure the Runner

```bash
# Configure the runner (from ~/actions-runner directory)
./config.sh \
  --url https://github.com/YOUR_ORG/YOUR_REPO \
  --token YOUR_REGISTRATION_TOKEN \
  --name "ansible-ee-builder-01" \
  --labels "ansible-builder,linux,self-hosted" \
  --work _work

# Configuration prompts:
# - Runner group: Default
# - Runner name: ansible-ee-builder-01 (or custom name)
# - Additional labels: ansible-builder,linux
# - Work folder: _work (default)
```

### Step 3: Configure Runner Labels

Labels are used to target specific runners in workflows. Configure these labels:

**Required Labels:**
- `self-hosted` (automatically added)
- `linux` (automatically added)
- `ansible-builder` (custom, for targeting this runner)

**Optional Labels:**
- `x64` (architecture)
- `private-cloud` (environment indicator)
- `podman` or `docker` (container runtime indicator)

### Step 4: Install Runner as a Service

```bash
# Install the service (requires sudo)
sudo ./svc.sh install

# Start the service
sudo ./svc.sh start

# Check status
sudo ./svc.sh status

# Enable auto-start on boot
sudo systemctl enable actions.runner.*
```

### Step 5: Verify Runner Registration

1. Go to GitHub repository/organization Settings → Actions → Runners
2. Verify runner appears with "Idle" status
3. Check labels are correct

### Step 6: Update Workflow to Use Runner

Edit `.github/workflows/build-execution-environment.yml`:

```yaml
jobs:
  build:
    runs-on: [self-hosted, linux, ansible-builder]
```

## Security Considerations

### Runner Isolation

**Best Practices:**

1. **Dedicated Machine**: Use dedicated VMs/containers for runners
2. **Separate Runners**: Different runners for different projects/teams
3. **Limited Permissions**: Runner user should have minimal system privileges
4. **No Shared Secrets**: Each runner should have its own credentials

### Network Security

**Firewall Configuration:**

```bash
# Example firewall rules (adjust for your environment)

# Allow outbound HTTPS to GitHub
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" \
  destination address="140.82.112.0/20" port protocol="tcp" port="443" accept'

# Allow outbound to private infrastructure
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" \
  destination address="10.0.0.0/8" port protocol="tcp" port="443" accept'

# Reload firewall
firewall-cmd --reload
```

**Network Segmentation:**

- Place runners in isolated network segment
- Use dedicated VLAN for CI/CD infrastructure
- Restrict inbound access (only SSH for administration)
- Control outbound access via firewall/proxy

### Secrets Management

**Token Scoping:**

- **Registry Tokens**: Read-only for source, write for destination
- **Hub Tokens**: Read-only access to collections
- **PyPI Tokens**: Read-only access to packages
- **Never** commit tokens to code or logs

**Secret Rotation:**

```bash
# Rotate secrets regularly (quarterly recommended)
# Update in GitHub Settings → Secrets and variables → Actions
```

### Rootless Containers

**Podman Rootless Configuration:**

```bash
# Enable rootless podman for runner user
loginctl enable-linger github-runner

# Configure subuid/subgid
sudo usermod --add-subuids 100000-165535 github-runner
sudo usermod --add-subgids 100000-165535 github-runner

# Test rootless podman
podman --version
podman info | grep rootless
```

**Benefits:**

- No root privileges required
- Reduced attack surface
- Better isolation

### Runner Updates

```bash
# Check for runner updates regularly
cd ~/actions-runner
./run.sh --version

# Update runner (stop service first)
sudo ./svc.sh stop
# Download and extract new version
# Reconfigure if needed
./config.sh remove --token REMOVAL_TOKEN
./config.sh --url ... --token NEW_TOKEN
sudo ./svc.sh install
sudo ./svc.sh start
```

## Maintenance and Monitoring

### Monitoring Runner Health

**Check Runner Status:**

```bash
# Service status
sudo systemctl status actions.runner.*

# View runner logs
sudo journalctl -u actions.runner.* -f

# Check resource usage
top -u github-runner
df -h ~/actions-runner/_work
```

**Key Metrics to Monitor:**

- CPU usage during builds
- Memory usage during builds
- Disk space in work directory
- Network connectivity
- Build success rate

### Log Management

**Runner Logs Location:**

```bash
# Service logs
sudo journalctl -u actions.runner.* --since "1 day ago" > runner.log

# Workflow logs
# Visible in GitHub Actions UI
```

**Log Rotation:**

```bash
# Configure journald log rotation
sudo vi /etc/systemd/journald.conf

# Set limits
SystemMaxUse=1G
SystemKeepFree=2G
MaxRetentionSec=7day
```

### Disk Space Management

**Clean Up Work Directory:**

```bash
# Work directory can grow over time
cd ~/actions-runner/_work

# Clean old artifacts (automated by runner, but can be manual)
# Safe to delete contents of _work during idle time

# Clean container images
podman system prune -a --force

# Clean build cache
podman volume prune --force
```

**Automated Cleanup Script:**

```bash
#!/bin/bash
# /usr/local/bin/cleanup-runner.sh

# Clean podman images older than 7 days
podman image prune --filter "until=168h" --force

# Clean volumes
podman volume prune --force

# Clean build cache
podman system prune --force

# Clean work directory (only if runner is idle)
if systemctl is-active --quiet actions.runner.*; then
  if pgrep -u github-runner Runner.Listener > /dev/null; then
    if ! pgrep -u github-runner Runner.Worker > /dev/null; then
      find /home/github-runner/actions-runner/_work -mindepth 1 -maxdepth 1 -mtime +7 -exec rm -rf {} \;
    fi
  fi
fi
```

**Add to Cron:**

```bash
# Run cleanup weekly
sudo crontab -e
0 2 * * 0 /usr/local/bin/cleanup-runner.sh
```

### Backup and Recovery

**Backup Runner Configuration:**

```bash
# Backup runner configuration
sudo tar czf runner-config-backup-$(date +%Y%m%d).tar.gz \
  ~/actions-runner/.runner \
  ~/actions-runner/.credentials \
  ~/actions-runner/.env

# Store securely (not on the same machine)
```

**Disaster Recovery:**

1. Install fresh OS and dependencies
2. Install runner software
3. Restore configuration from backup
4. Or reconfigure from scratch with new registration token

## Troubleshooting

### Runner Won't Start

**Check Service Status:**

```bash
sudo systemctl status actions.runner.*
sudo journalctl -u actions.runner.* -n 50
```

**Common Issues:**

1. **Port conflict**: Check if another service is using runner's ports
2. **Permission issues**: Verify runner user has necessary permissions
3. **Missing dependencies**: Ensure all dependencies are installed
4. **Network issues**: Test connectivity to GitHub

### Runner Offline in GitHub

**Check Connection:**

```bash
# Test GitHub connectivity
curl -v https://api.github.com

# Check runner process
ps aux | grep Runner.Listener

# Restart runner
sudo ./svc.sh stop
sudo ./svc.sh start
```

### Build Failures

**Common Causes:**

1. **Missing commands**: ansible-builder, podman/docker not in PATH
2. **Permission errors**: Runner can't access container socket
3. **Network timeouts**: Can't reach private infrastructure
4. **Disk full**: Work directory out of space

**Debug Steps:**

```bash
# Check PATH
sudo -u github-runner bash -c 'echo $PATH'

# Check ansible-builder
sudo -u github-runner ansible-builder --version

# Check container runtime
sudo -u github-runner podman version

# Check disk space
df -h
```

### High Resource Usage

**Limit Resources:**

```bash
# Limit runner via systemd
sudo systemctl edit actions.runner.*

# Add resource limits
[Service]
CPUQuota=200%
MemoryLimit=4G
```

### Certificate Errors

**Trust Custom CA:**

```bash
# RHEL/Rocky Linux
sudo cp custom-ca.crt /etc/pki/ca-trust/source/anchors/
sudo update-ca-trust

# Ubuntu
sudo cp custom-ca.crt /usr/local/share/ca-certificates/
sudo update-ca-certificates

# Verify
openssl s_client -showcerts -connect aap.example.com:443
```

## Advanced Configuration

### Multiple Runners

Run multiple runners on the same machine:

```bash
# Create separate directories
mkdir ~/actions-runner-01
mkdir ~/actions-runner-02

# Configure each separately
cd ~/actions-runner-01
./config.sh ...

cd ~/actions-runner-02
./config.sh ...

# Install as separate services
sudo ~/actions-runner-01/svc.sh install
sudo ~/actions-runner-02/svc.sh install
```

### Ephemeral Runners

For enhanced security, use ephemeral runners:

```bash
# Configure with --ephemeral flag
./config.sh \
  --url https://github.com/YOUR_ORG/YOUR_REPO \
  --token TOKEN \
  --ephemeral

# Runner will deregister after each job
```

### Runner Groups

Organize runners into groups (organization-level):

1. GitHub Organization → Settings → Actions → Runner groups
2. Create group (e.g., "EE Builders")
3. Configure runners to join specific group
4. Control repository access to runner groups

## Additional Resources

- [GitHub Self-Hosted Runners Documentation](https://docs.github.com/en/actions/hosting-your-own-runners)
- [Private Cloud Setup Guide](./PRIVATE_CLOUD_SETUP.md)
- [Runner Security Hardening](https://docs.github.com/en/actions/security-guides/security-hardening-for-github-actions)

## Support

For runner-specific issues:

1. Check GitHub Actions runner logs: `sudo journalctl -u actions.runner.*`
2. Review GitHub Actions UI for workflow errors
3. Verify network connectivity to all required services
4. Check resource usage and disk space

For infrastructure issues, contact your platform team.
