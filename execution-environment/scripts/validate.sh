#!/bin/bash
# Pre-build validation script for Execution Environment builder
# Validates configuration, access, and requirements before building

# Strict error handling
set -euo pipefail

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

# Source libraries
# shellcheck source=./lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"
# shellcheck source=./lib/registry.sh
source "${SCRIPT_DIR}/lib/registry.sh"
# shellcheck source=./lib/validation.sh
source "${SCRIPT_DIR}/lib/validation.sh"

#######################################
# Main validation entry point
#######################################
main() {
    print_section "Execution Environment - Pre-Build Validation"

    # Set defaults for required variables
    set_default "EE_DIR" "execution-environment"
    set_default "EE_FILE_NAME" "execution-environment.yml"
    set_default "EE_CONTAINER_RUNTIME" "podman"
    set_default "EE_BUILDER" "ansible-builder"
    set_default "EE_PUSH_IMAGE" "true"

    # Convert relative EE_DIR to absolute if needed
    if [[ "${EE_DIR}" != /* ]]; then
        EE_DIR="${PROJECT_ROOT}/${EE_DIR}"
    fi

    log_info "EE Directory: ${EE_DIR}"
    log_info "EE Definition: ${EE_FILE_NAME}"
    log_info "Container Runtime: ${EE_CONTAINER_RUNTIME}"
    log_info "Builder Tool: ${EE_BUILDER}"
    echo ""

    # Run all validations
    if run_all_validations; then
        log_success "Pre-build validation completed successfully"
        exit 0
    else
        log_error "Pre-build validation failed"
        log_error "Please fix the errors above and try again"
        exit 1
    fi
}

# Run main function
main "$@"
