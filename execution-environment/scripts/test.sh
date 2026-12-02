#!/bin/bash
# Post-build testing script for Execution Environment
# Verifies the built image has expected content and functionality

# Strict error handling
set -euo pipefail

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

# Source libraries
# shellcheck source=./lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

#######################################
# Setup test environment
#######################################
setup_test_env() {
    # Set defaults
    set_default "EE_REGISTRY" "localhost"
    set_default "EE_IMAGE_NAME" "ansible-ee"
    set_default "EE_IMAGE_NAMESPACE" "automation"
    set_default "EE_CONTAINER_RUNTIME" "podman"

    # Construct full image name
    if [ -n "${EE_IMAGE_NAMESPACE:-}" ]; then
        EE_IMAGE_FULL_NAME="${EE_IMAGE_NAMESPACE}/${EE_IMAGE_NAME}"
    else
        EE_IMAGE_FULL_NAME="${EE_IMAGE_NAME}"
    fi

    # Use latest tag for testing
    TEST_IMAGE="${EE_REGISTRY}/${EE_IMAGE_FULL_NAME}:latest"

    export TEST_IMAGE
}

#######################################
# Test: Image exists locally
#######################################
test_image_exists() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Verifying image exists locally"

    if ${runtime} image exists "${TEST_IMAGE}"; then
        log_success "✓ Image exists: ${TEST_IMAGE}"
        return 0
    else
        log_error "✗ Image not found: ${TEST_IMAGE}"
        return 1
    fi
}

#######################################
# Test: Ansible is executable
#######################################
test_ansible_version() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Checking Ansible version"

    local output
    output=$(${runtime} run --rm "${TEST_IMAGE}" ansible --version 2>&1) || {
        log_error "✗ Failed to run 'ansible --version'"
        return 1
    }

    log_success "✓ Ansible is executable"
    echo "${output}" | head -n 3 | while IFS= read -r line; do
        log_info "  ${line}"
    done

    return 0
}

#######################################
# Test: ansible-playbook is executable
#######################################
test_ansible_playbook() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Checking ansible-playbook"

    local output
    output=$(${runtime} run --rm "${TEST_IMAGE}" ansible-playbook --version 2>&1) || {
        log_error "✗ Failed to run 'ansible-playbook --version'"
        return 1
    }

    log_success "✓ ansible-playbook is executable"

    return 0
}

#######################################
# Test: ansible-galaxy is executable
#######################################
test_ansible_galaxy() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Checking ansible-galaxy"

    local output
    output=$(${runtime} run --rm "${TEST_IMAGE}" ansible-galaxy --version 2>&1) || {
        log_error "✗ Failed to run 'ansible-galaxy --version'"
        return 1
    }

    log_success "✓ ansible-galaxy is executable"

    return 0
}

#######################################
# Test: List installed collections
#######################################
test_collections_installed() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Listing installed collections"

    local output
    output=$(${runtime} run --rm "${TEST_IMAGE}" ansible-galaxy collection list 2>&1) || {
        log_error "✗ Failed to list collections"
        return 1
    }

    # Count collections (excluding header lines)
    local collection_count
    collection_count=$(echo "${output}" | grep -c "^[a-z]" || echo "0")

    if [ "${collection_count}" -gt 0 ]; then
        log_success "✓ Found ${collection_count} installed collections"

        # Show first few collections
        echo "${output}" | grep "^[a-z]" | head -n 5 | while IFS= read -r line; do
            log_info "  ${line}"
        done

        if [ "${collection_count}" -gt 5 ]; then
            log_info "  ... and $((collection_count - 5)) more"
        fi
    else
        log_warn "⚠ No collections found (this may be expected for minimal EE)"
    fi

    return 0
}

#######################################
# Test: List installed Python packages
#######################################
test_python_packages() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Checking Python packages"

    local output
    output=$(${runtime} run --rm "${TEST_IMAGE}" pip3 list 2>&1) || {
        log_error "✗ Failed to list Python packages"
        return 1
    }

    # Count packages
    local package_count
    package_count=$(echo "${output}" | tail -n +3 | wc -l | tr -d ' ')

    log_success "✓ Found ${package_count} installed Python packages"

    # Check for key packages
    if echo "${output}" | grep -q "ansible"; then
        log_info "  ✓ ansible package found"
    fi

    if echo "${output}" | grep -q "jinja2"; then
        log_info "  ✓ jinja2 package found"
    fi

    return 0
}

#######################################
# Test: Python interpreter path
#######################################
test_python_interpreter() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Checking Python interpreter"

    local output
    output=$(${runtime} run --rm "${TEST_IMAGE}" which python3 2>&1) || {
        log_error "✗ Python3 not found in PATH"
        return 1
    }

    log_success "✓ Python3 interpreter: ${output}"

    # Check Python version
    local version
    version=$(${runtime} run --rm "${TEST_IMAGE}" python3 --version 2>&1)
    log_info "  ${version}"

    return 0
}

#######################################
# Test: Run a simple ansible command
#######################################
test_simple_playbook() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Running simple Ansible task"

    # Create a simple playbook to test
    local playbook='---
- name: Test playbook
  hosts: localhost
  gather_facts: false
  tasks:
    - name: Debug message
      ansible.builtin.debug:
        msg: "EE test successful"
'

    local output
    output=$(echo "${playbook}" | ${runtime} run --rm -i "${TEST_IMAGE}" ansible-playbook /dev/stdin 2>&1) || {
        log_error "✗ Failed to run test playbook"
        echo "${output}"
        return 1
    }

    if echo "${output}" | grep -q "EE test successful"; then
        log_success "✓ Test playbook executed successfully"
        return 0
    else
        log_error "✗ Test playbook did not produce expected output"
        return 1
    fi
}

#######################################
# Test: Container user and permissions
#######################################
test_container_user() {
    local runtime="${EE_CONTAINER_RUNTIME}"

    log_info "Test: Checking container user and permissions"

    local whoami
    whoami=$(${runtime} run --rm "${TEST_IMAGE}" whoami 2>&1)
    log_info "  Container user: ${whoami}"

    local home
    home=$(${runtime} run --rm "${TEST_IMAGE}" sh -c 'echo $HOME' 2>&1)
    log_info "  Home directory: ${home}"

    # Check if home directory is writable
    if ${runtime} run --rm "${TEST_IMAGE}" sh -c "touch ${home}/.test && rm ${home}/.test" &>/dev/null; then
        log_success "✓ Home directory is writable"
    else
        log_warn "⚠ Home directory is not writable"
    fi

    return 0
}

#######################################
# Run all tests
#######################################
run_all_tests() {
    local test_failed=false

    print_section "Post-Build Testing"

    log_info "Testing image: ${TEST_IMAGE}"
    echo ""

    # Run all test functions
    test_image_exists || test_failed=true
    echo ""

    test_ansible_version || test_failed=true
    echo ""

    test_ansible_playbook || test_failed=true
    echo ""

    test_ansible_galaxy || test_failed=true
    echo ""

    test_collections_installed || test_failed=true
    echo ""

    test_python_packages || test_failed=true
    echo ""

    test_python_interpreter || test_failed=true
    echo ""

    test_simple_playbook || test_failed=true
    echo ""

    test_container_user || test_failed=true
    echo ""

    if [ "${test_failed}" = "true" ]; then
        log_error "Some tests failed"
        return 1
    else
        log_success "All tests passed"
        return 0
    fi
}

#######################################
# Main test entry point
#######################################
main() {
    setup_test_env

    if run_all_tests; then
        log_success "Post-build testing completed successfully"
        exit 0
    else
        log_error "Post-build testing failed"
        exit 1
    fi
}

# Run main function
main "$@"
