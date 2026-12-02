# Ansible Template Repo (WIP)

[![Contribute](https://www.eclipse.org/che/contribute.svg)](https://devspaces.apps.ocp.shadowman.dev/#https://github.com/Megalith-Development/Ansible-Template-Repo)

**Status: In Development**  
This repository is a working template for building and standardizing Ansible projects.

---

## Purpose

Provide a reusable starting point for:
- Ansible playbooks
- Roles and collections
- Inventory structure
- CI/CD integration
- Development workflows

This repo is intended to evolve into a **golden path** for consistent Ansible development.

---

## Structure

```
.
├── inventories/            # Inventory definitions (dev, prod, etc.)
├── group_vars/             # Group-level variables
├── host_vars/              # Host-specific variables
├── roles/                  # Reusable roles
├── playbooks/              # Playbooks to execute automation
├── execution-environment/  # Execution Environment builder (private cloud ready)
│   ├── scripts/            # Build automation (Red Hat EE pattern)
│   ├── docs/               # Private cloud setup guides
│   └── build-context/      # Private cloud configuration
├── aap_config/             # AAP configuration as code
│   ├── all/                # Global configuration
│   ├── controller/         # Controller-specific config
│   └── eda/                # EDA-specific config
├── .github/workflows/      # CI pipelines (linting, testing, EE builds)
├── ansible.cfg             # Ansible configuration
├── requirements.yml        # Galaxy collections/roles
└── README.md
```

---

## Getting Started

Clone the repo:

```bash
git clone https://github.com/Megalith-Development/Ansible-Template-Repo.git
cd Ansible-Template-Repo
```

Install dependencies:

```bash
ansible-galaxy install -r requirements.yml
```

Run a playbook:

```bash
ansible-playbook -i inventories/dev/hosts playbooks/example.yml
```

---

## Execution Environments

This repository includes a production-ready Execution Environment builder designed for **private cloud environments** with self-hosted infrastructure.

### Features

✅ **Private Cloud Ready**
- Private Automation Hub integration
- Private container registry support
- Private PyPI repository support
- Self-signed certificate handling
- Air-gapped environment support

✅ **Red Hat EE Builder Pattern**
- 3-stage validation (pre-build, build, post-build)
- Shell script orchestration for local and CI/CD builds
- Secure credential handling (build ARGs only)
- Automated testing and verification

✅ **Self-Hosted GitHub Actions Runners**
- Support for self-hosted runners in private networks
- No public internet dependency
- Complete documentation and setup guides

### Quick Start

**Build locally:**

```bash
cd execution-environment

# Configure for your private cloud
export EE_REGISTRY="quay.io"
export ANSIBLE_GALAXY_SERVER_URL="https://aap.example.com"
export ANSIBLE_GALAXY_SERVER_TOKEN="your-token"

# Run build
./scripts/build.sh
```

**Deploy to AAP:**

See [AAP Integration Guide](aap_config/README.md) for registering EEs in Controller and EDA.

### Documentation

- **[Private Cloud Setup Guide](execution-environment/docs/PRIVATE_CLOUD_SETUP.md)** - Complete configuration walkthrough
- **[Self-Hosted Runners Guide](execution-environment/docs/SELF_HOSTED_RUNNERS.md)** - Runner installation and setup
- **[EE Builder README](execution-environment/README.md)** - Build process and customization
- **[AAP Integration Guide](aap_config/README.md)** - Using EEs in AAP Controller and EDA

---

## Development Goals

- [x] Standardized repo structure
- [ ] CI with linting (ansible-lint, yamllint, molecule)
- [ ] Example roles and playbooks
- [x] Integration with AAP (configuration as code)
- [x] Execution Environment support (private cloud ready)
- [x] Documentation improvements (private cloud guides)
- [ ] Virtualization test servers via DevFile
- [ ] Group Var support with playbooks/ dir

---

## CI / Quality (Planned)

- Ansible Lint
- YAML Lint
- GitHub Actions validation
- Syntax checks for playbooks

---

## Contributing

Contributions welcome (once structure stabilizes).

For now:
- Open issues for ideas
- Submit PRs for improvements

---

## Notes

This is a living template — expect frequent changes as patterns are refined.
