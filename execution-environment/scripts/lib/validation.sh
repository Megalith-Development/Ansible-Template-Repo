#!/bin/bash
# Validation library for EE builder
# Pre-build validation checks for configuration, access, and requirements

# Source common library if not already loaded
if ! declare -f log_info &>/dev/null; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    # shellcheck source=./common.sh
    source "${SCRIPT_DIR}/common.sh"
fi

# Source registry library if not already loaded
if ! declare -f registry_test_access &>/dev/null; then
    # shellcheck source=./registry.sh
    source "${SCRIPT_DIR}/registry.sh"
fi

#######################################
# Validate required environment variables
# Globals:
#   EE_REGISTRY
#   EE_REGISTRY_USERNAME
#   EE_REGISTRY_PASSWORD
#   EE_IMAGE_NAME
#   EE_DIR
#   EE_FILE_NAME
# Returns:
#   0 if all required variables are set
#   1 if any required variable is missing
#######################################
validate_required_variables() {
    local all_valid=true

    print_section "Validating Required Variables"

    # Core build variables
    check_required_var "EE_DIR" "EE directory path" || all_valid=false
    check_required_var "EE_FILE_NAME" "EE definition filename" || all_valid=false
    check_required_var "EE_IMAGE_NAME" "EE image name" || all_valid=false

    # Destination registry (required for push)
    if [ "${EE_PUSH_IMAGE:-true}" = "true" ]; then
        check_required_var "EE_REGISTRY" "Destination registry" || all_valid=false
        check_required_var "EE_REGISTRY_USERNAME" "Destination registry username" || all_valid=false
        check_required_var "EE_REGISTRY_PASSWORD" "Destination registry password" || all_valid=false
    fi

    # Source registry (for base image)
    if [ -n "${EE_SOURCE_REGISTRY:-}" ]; then
        check_required_var "EE_SOURCE_REGISTRY_USERNAME" "Source registry username" || all_valid=false
        check_required_var "EE_SOURCE_REGISTRY_PASSWORD" "Source registry password" || all_valid=false
    fi

    # Private cloud variables (optional but log if present)
    if [ -n "${ANSIBLE_GALAXY_SERVER_URL:-}" ]; then
        log_info "✓ Private Automation Hub URL configured"
        if [ -z "${ANSIBLE_GALAXY_SERVER_TOKEN:-}" ]; then
            log_warn "ANSIBLE_GALAXY_SERVER_URL set but ANSIBLE_GALAXY_SERVER_TOKEN not set"
            log_warn "Collection installation from private hub may fail"
        fi
    fi

    if [ -n "${PIP_INDEX_URL:-}" ]; then
        log_info "✓ Private PyPI URL configured"
    fi

    if [ "${all_valid}" = "true" ]; then
        log_success "All required variables validated"
        return 0
    else
        log_error "Variable validation failed"
        return 1
    fi
}

#######################################
# Validate required commands are available
# Globals:
#   EE_BUILDER
#   EE_CONTAINER_RUNTIME
# Returns:
#   0 if all required commands are available
#   1 if any required command is missing
#######################################
validate_required_commands() {
    local all_valid=true

    print_section "Validating Required Commands"

    # Builder tool
    local builder="${EE_BUILDER:-ansible-builder}"
    check_command "${builder}" "pip install ansible-builder" || all_valid=false

    # Container runtime
    local runtime="${EE_CONTAINER_RUNTIME:-podman}"
    check_command "${runtime}" "Install podman or docker" || all_valid=false

    # Optional but useful
    if command -v python3 &>/dev/null; then
        log_info "✓ Python 3 available for YAML validation"
    else
        log_warn "Python 3 not available, YAML validation will be skipped"
    fi

    if [ "${all_valid}" = "true" ]; then
        log_success "All required commands validated"
        return 0
    else
        log_error "Command validation failed"
        return 1
    fi
}

#######################################
# Validate EE definition file and requirements
# Globals:
#   EE_DIR
#   EE_FILE_NAME
# Returns:
#   0 if all files are valid
#   1 if any file is invalid or missing
#######################################
validate_ee_definition() {
    local all_valid=true

    print_section "Validating EE Definition Files"

    # EE definition file
    local ee_file="${EE_DIR}/${EE_FILE_NAME}"
    if ! check_file_exists "${ee_file}" "EE definition file"; then
        all_valid=false
    else
        validate_yaml "${ee_file}" "EE definition file" || all_valid=false
    fi

    # Requirements files (may be empty but should exist)
    local requirements_yml="${EE_DIR}/requirements/requirements.yml"
    if [ -f "${requirements_yml}" ]; then
        validate_yaml "${requirements_yml}" "Galaxy requirements" || all_valid=false
    else
        log_info "Galaxy requirements file not found (optional): ${requirements_yml}"
    fi

    local requirements_txt="${EE_DIR}/requirements/requirements.txt"
    if [ -f "${requirements_txt}" ]; then
        log_info "✓ Python requirements file exists"
    else
        log_info "Python requirements file not found (optional): ${requirements_txt}"
    fi

    local bindep_txt="${EE_DIR}/requirements/bindep.txt"
    if [ -f "${bindep_txt}" ]; then
        log_info "✓ System dependencies file exists"
    else
        log_info "System dependencies file not found (optional): ${bindep_txt}"
    fi

    # ansible.cfg (for private hub)
    local ansible_cfg="${EE_DIR}/ansible.cfg"
    if [ -f "${ansible_cfg}" ]; then
        log_info "✓ ansible.cfg exists for private hub configuration"
    else
        log_info "ansible.cfg not found (optional for private hub)"
    fi

    # pip.conf (for private PyPI)
    local pip_conf="${EE_DIR}/build-context/pip.conf"
    if [ -f "${pip_conf}" ]; then
        log_info "✓ pip.conf exists for private PyPI configuration"
    else
        log_info "pip.conf not found (optional for private PyPI)"
    fi

    if [ "${all_valid}" = "true" ]; then
        log_success "EE definition files validated"
        return 0
    else
        log_error "EE definition validation failed"
        return 1
    fi
}

#######################################
# Validate destination registry access
# Globals:
#   EE_REGISTRY
#   EE_REGISTRY_USERNAME
#   EE_REGISTRY_PASSWORD
#   EE_CONTAINER_RUNTIME
#   EE_PUSH_IMAGE
# Returns:
#   0 if registry is accessible
#   1 if registry is not accessible
#######################################
validate_destination_registry() {
    # Skip if not pushing
    if [ "${EE_PUSH_IMAGE:-true}" != "true" ]; then
        log_info "Skipping destination registry validation (push disabled)"
        return 0
    fi

    print_section "Validating Destination Registry Access"

    local registry="${EE_REGISTRY}"
    local username="${EE_REGISTRY_USERNAME}"
    local password="${EE_REGISTRY_PASSWORD}"
    local runtime="${EE_CONTAINER_RUNTIME:-podman}"

    if registry_test_access "${registry}" "${username}" "${password}" "${runtime}"; then
        log_success "Destination registry validation successful"
        return 0
    else
        log_error "Destination registry validation failed"
        log_error "Cannot authenticate to ${registry}"
        return 1
    fi
}

#######################################
# Validate source registry access and base image
# Globals:
#   EE_SOURCE_REGISTRY
#   EE_SOURCE_REGISTRY_USERNAME
#   EE_SOURCE_REGISTRY_PASSWORD
#   EE_CONTAINER_RUNTIME
#   EE_DIR
#   EE_FILE_NAME
# Returns:
#   0 if source registry and base image are accessible
#   1 if validation failed
#######################################
validate_source_registry() {
    print_section "Validating Source Registry and Base Image"

    local runtime="${EE_CONTAINER_RUNTIME:-podman}"

    # If source registry is configured, test authentication
    if [ -n "${EE_SOURCE_REGISTRY:-}" ]; then
        local username="${EE_SOURCE_REGISTRY_USERNAME}"
        local password="${EE_SOURCE_REGISTRY_PASSWORD}"

        if ! registry_test_access "${EE_SOURCE_REGISTRY}" "${username}" "${password}" "${runtime}"; then
            log_error "Source registry validation failed"
            return 1
        fi
    fi

    # Extract base image from EE definition
    local ee_file="${EE_DIR}/${EE_FILE_NAME}"
    if [ -f "${ee_file}" ] && command -v python3 &>/dev/null; then
        local base_image
        base_image=$(python3 -c "import yaml; data=yaml.safe_load(open('${ee_file}')); print(data.get('images', {}).get('base_image', {}).get('name', ''))" 2>/dev/null || echo "")

        if [ -n "${base_image}" ]; then
            log_info "Base image: ${base_image}"

            # Test if we can pull the base image (or if it exists locally)
            if image_exists_locally "${base_image}" "${runtime}"; then
                log_success "Base image exists locally"
            else
                log_info "Base image not found locally, testing pull access..."

                # Login to source registry if configured
                if [ -n "${EE_SOURCE_REGISTRY:-}" ]; then
                    registry_login "${EE_SOURCE_REGISTRY}" "${EE_SOURCE_REGISTRY_USERNAME}" "${EE_SOURCE_REGISTRY_PASSWORD}" "${runtime}" || return 1
                fi

                # Test pull (without actually pulling - inspect manifest)
                if ${runtime} manifest inspect "${base_image}" &>/dev/null; then
                    log_success "Base image is accessible"
                else
                    log_warn "Cannot verify base image accessibility"
                    log_warn "Build may fail if base image cannot be pulled"
                fi

                # Logout
                if [ -n "${EE_SOURCE_REGISTRY:-}" ]; then
                    registry_logout "${EE_SOURCE_REGISTRY}" "${runtime}"
                fi
            fi
        else
            log_warn "Could not extract base image from EE definition"
        fi
    fi

    return 0
}

#######################################
# Validate private Automation Hub token (if configured)
# Globals:
#   ANSIBLE_GALAXY_SERVER_URL
#   ANSIBLE_GALAXY_SERVER_TOKEN
# Returns:
#   0 if token is valid or not configured
#   1 if token validation failed
#######################################
validate_galaxy_token() {
    if [ -z "${ANSIBLE_GALAXY_SERVER_URL:-}" ]; then
        log_info "Private Automation Hub not configured, skipping token validation"
        return 0
    fi

    print_section "Validating Private Automation Hub Access"

    if [ -z "${ANSIBLE_GALAXY_SERVER_TOKEN:-}" ]; then
        log_error "ANSIBLE_GALAXY_SERVER_URL set but ANSIBLE_GALAXY_SERVER_TOKEN not set"
        return 1
    fi

    # Test hub connectivity (basic curl test)
    local hub_url="${ANSIBLE_GALAXY_SERVER_URL}"

    # Remove trailing slash
    hub_url="${hub_url%/}"

    # Test API endpoint
    local test_url="${hub_url}/api/"

    log_info "Testing connectivity to: ${hub_url}"

    if command -v curl &>/dev/null; then
        if curl -s -f -H "Authorization: Bearer ${ANSIBLE_GALAXY_SERVER_TOKEN}" "${test_url}" &>/dev/null; then
            log_success "Private Automation Hub is accessible"
            return 0
        else
            log_warn "Could not verify Private Automation Hub access"
            log_warn "Build may fail if hub is not accessible"
            return 0  # Don't fail validation, just warn
        fi
    else
        log_warn "curl not available, skipping hub connectivity test"
        return 0
    fi
}

#######################################
# Run all validation checks
# Returns:
#   0 if all validations pass
#   1 if any validation fails
#######################################
run_all_validations() {
    local validation_failed=false

    log_info "Starting pre-build validation"
    echo ""

    # Run all validation functions
    validate_required_variables || validation_failed=true
    validate_required_commands || validation_failed=true
    validate_ee_definition || validation_failed=true

    # Registry validations (can be skipped with EE_SKIP_REGISTRY_VALIDATION)
    if [ "${EE_SKIP_REGISTRY_VALIDATION:-false}" != "true" ]; then
        validate_destination_registry || validation_failed=true
        validate_source_registry || validation_failed=true
    else
        log_warn "Registry validation skipped (EE_SKIP_REGISTRY_VALIDATION=true)"
    fi

    # Token validation (can be skipped)
    if [ "${EE_SKIP_TOKEN_VALIDATION:-false}" != "true" ]; then
        validate_galaxy_token || validation_failed=true
    else
        log_warn "Token validation skipped (EE_SKIP_TOKEN_VALIDATION=true)"
    fi

    echo ""
    if [ "${validation_failed}" = "true" ]; then
        log_error "Pre-build validation failed"
        return 1
    else
        log_success "All pre-build validations passed"
        return 0
    fi
}

# Export functions for use in other scripts
export -f validate_required_variables
export -f validate_required_commands
export -f validate_ee_definition
export -f validate_destination_registry
export -f validate_source_registry
export -f validate_galaxy_token
export -f run_all_validations
