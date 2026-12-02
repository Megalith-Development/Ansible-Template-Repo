#!/bin/bash
# Main build orchestration script for Execution Environment
# Coordinates validation, build, test, and push operations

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
# Display usage information
#######################################
usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Build an Ansible Execution Environment for private cloud environments.

OPTIONS:
    -h, --help              Show this help message
    -d, --dry-run          Run validation only, do not build or push
    -s, --skip-validation  Skip pre-build validation
    -t, --skip-test        Skip post-build testing
    -p, --no-push          Build but do not push to registry
    -v, --verbose          Enable verbose output

ENVIRONMENT VARIABLES:
    See documentation for full list of configuration variables.
    Key variables:
        EE_REGISTRY                    - Destination registry URL
        EE_REGISTRY_USERNAME          - Destination registry username
        EE_REGISTRY_PASSWORD          - Destination registry password
        EE_IMAGE_NAME                 - Image name
        ANSIBLE_GALAXY_SERVER_URL     - Private Automation Hub URL
        ANSIBLE_GALAXY_SERVER_TOKEN   - Hub authentication token

EXAMPLES:
    # Full build and push
    ./build.sh

    # Dry-run (validation only)
    ./build.sh --dry-run

    # Build without pushing
    ./build.sh --no-push

EOF
}

#######################################
# Parse command line arguments
#######################################
parse_args() {
    DRY_RUN=false
    SKIP_VALIDATION=false
    SKIP_TEST=false
    NO_PUSH=false
    VERBOSE=false

    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                usage
                exit 0
                ;;
            -d|--dry-run)
                DRY_RUN=true
                shift
                ;;
            -s|--skip-validation)
                SKIP_VALIDATION=true
                shift
                ;;
            -t|--skip-test)
                SKIP_TEST=true
                shift
                ;;
            -p|--no-push)
                NO_PUSH=true
                shift
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            *)
                log_error "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
    done
}

#######################################
# Set up build environment and defaults
#######################################
setup_environment() {
    print_section "Setting Up Build Environment"

    # Set defaults
    set_default "EE_DIR" "execution-environment"
    set_default "EE_FILE_NAME" "execution-environment.yml"
    set_default "EE_CONTAINER_RUNTIME" "podman"
    set_default "EE_BUILDER" "ansible-builder"
    set_default "EE_VERBOSITY" "3"
    set_default "EE_IMAGE_NAMESPACE" "automation"

    # Convert relative EE_DIR to absolute
    if [[ "${EE_DIR}" != /* ]]; then
        EE_DIR="${PROJECT_ROOT}/${EE_DIR}"
    fi

    # Build tag generation
    if [ -z "${EE_BUILD_TAG:-}" ]; then
        local timestamp
        timestamp=$(date -u +%Y%m%d-%H%M%S)
        local short_sha=""

        # Try to get git commit SHA
        if git rev-parse --short HEAD &>/dev/null; then
            short_sha=$(git rev-parse --short HEAD)
        fi

        if [ -n "${short_sha}" ]; then
            EE_BUILD_TAG="build-${timestamp}-${short_sha}"
        else
            EE_BUILD_TAG="build-${timestamp}"
        fi
    fi

    # Construct full image names
    if [ -n "${EE_IMAGE_NAMESPACE:-}" ]; then
        EE_IMAGE_FULL_NAME="${EE_IMAGE_NAMESPACE}/${EE_IMAGE_NAME}"
    else
        EE_IMAGE_FULL_NAME="${EE_IMAGE_NAME}"
    fi

    # Set push flag
    if [ "${NO_PUSH}" = "true" ]; then
        export EE_PUSH_IMAGE=false
    else
        export EE_PUSH_IMAGE=${EE_PUSH_IMAGE:-true}
    fi

    # Export for use in validation and other functions
    export EE_DIR
    export EE_FILE_NAME
    export EE_CONTAINER_RUNTIME
    export EE_BUILDER
    export EE_BUILD_TAG
    export EE_IMAGE_FULL_NAME

    log_info "Build Configuration:"
    log_info "  EE Directory: ${EE_DIR}"
    log_info "  EE File: ${EE_FILE_NAME}"
    log_info "  Image Name: ${EE_IMAGE_FULL_NAME}"
    log_info "  Build Tag: ${EE_BUILD_TAG}"
    log_info "  Container Runtime: ${EE_CONTAINER_RUNTIME}"
    log_info "  Builder: ${EE_BUILDER}"
    log_info "  Push Enabled: ${EE_PUSH_IMAGE}"
}

#######################################
# Run pre-build validation
#######################################
run_validation() {
    if [ "${SKIP_VALIDATION}" = "true" ]; then
        log_warn "Skipping pre-build validation (--skip-validation)"
        return 0
    fi

    print_section "Pre-Build Validation"

    if run_all_validations; then
        log_success "Pre-build validation passed"
        return 0
    else
        log_error "Pre-build validation failed"
        return 1
    fi
}

#######################################
# Authenticate to registries
#######################################
authenticate_registries() {
    print_section "Authenticating to Container Registries"

    local runtime="${EE_CONTAINER_RUNTIME}"

    # Register cleanup for registry logouts
    register_cleanup registry_cleanup

    # Login to source registry (if configured)
    if [ -n "${EE_SOURCE_REGISTRY:-}" ]; then
        if [ -n "${EE_SOURCE_REGISTRY_USERNAME:-}" ] && [ -n "${EE_SOURCE_REGISTRY_PASSWORD:-}" ]; then
            registry_login "${EE_SOURCE_REGISTRY}" "${EE_SOURCE_REGISTRY_USERNAME}" "${EE_SOURCE_REGISTRY_PASSWORD}" "${runtime}" || return 1
        fi
    fi

    # Login to destination registry (if pushing)
    if [ "${EE_PUSH_IMAGE}" = "true" ]; then
        registry_login "${EE_REGISTRY}" "${EE_REGISTRY_USERNAME}" "${EE_REGISTRY_PASSWORD}" "${runtime}" || return 1
    fi

    return 0
}

#######################################
# Build the execution environment
#######################################
build_ee() {
    print_section "Building Execution Environment"

    local runtime="${EE_CONTAINER_RUNTIME}"
    local builder="${EE_BUILDER}"
    local verbosity="${EE_VERBOSITY}"

    # Change to EE directory
    cd "${EE_DIR}" || {
        log_error "Failed to change to EE directory: ${EE_DIR}"
        return 1
    }

    log_info "Building execution environment..."
    log_info "  Using ${builder} with ${runtime}"

    # Build command with private cloud build args
    local build_args=""

    # Add private Automation Hub args
    if [ -n "${ANSIBLE_GALAXY_SERVER_URL:-}" ]; then
        build_args="${build_args} --build-arg ANSIBLE_GALAXY_SERVER_URL=${ANSIBLE_GALAXY_SERVER_URL}"
    fi

    if [ -n "${ANSIBLE_GALAXY_SERVER_TOKEN:-}" ]; then
        build_args="${build_args} --build-arg ANSIBLE_GALAXY_SERVER_TOKEN=${ANSIBLE_GALAXY_SERVER_TOKEN}"
    fi

    # Add private PyPI args
    if [ -n "${PIP_INDEX_URL:-}" ]; then
        build_args="${build_args} --build-arg PIP_INDEX_URL=${PIP_INDEX_URL}"
    fi

    if [ -n "${PIP_TRUSTED_HOST:-}" ]; then
        build_args="${build_args} --build-arg PIP_TRUSTED_HOST=${PIP_TRUSTED_HOST}"
    fi

    # Add custom CA cert
    if [ -n "${CUSTOM_CA_CERT:-}" ]; then
        build_args="${build_args} --build-arg CUSTOM_CA_CERT=${CUSTOM_CA_CERT}"
    fi

    # Add proxy settings if present
    if [ -n "${HTTP_PROXY:-}" ]; then
        build_args="${build_args} --build-arg HTTP_PROXY=${HTTP_PROXY}"
    fi

    if [ -n "${HTTPS_PROXY:-}" ]; then
        build_args="${build_args} --build-arg HTTPS_PROXY=${HTTPS_PROXY}"
    fi

    if [ -n "${NO_PROXY:-}" ]; then
        build_args="${build_args} --build-arg NO_PROXY=${NO_PROXY}"
    fi

    # Construct image tag
    local image_tag="${EE_REGISTRY}/${EE_IMAGE_FULL_NAME}:${EE_BUILD_TAG}"

    # Build command
    local build_cmd="${builder} build \
        --file ${EE_FILE_NAME} \
        --tag ${image_tag} \
        --container-runtime ${runtime} \
        --verbosity ${verbosity}"

    # Add build args if any
    if [ -n "${build_args}" ]; then
        build_cmd="${build_cmd} ${build_args}"
    fi

    log_info "Build command: ${build_cmd}"

    # Execute build
    if eval "${build_cmd}"; then
        log_success "Execution environment built successfully"
        log_success "  Image: ${image_tag}"

        # Also tag as latest
        registry_tag "${image_tag}" "${EE_REGISTRY}/${EE_IMAGE_FULL_NAME}:latest" "${runtime}"

        # Tag with release tag if provided
        if [ -n "${EE_RELEASE_TAG:-}" ]; then
            registry_tag "${image_tag}" "${EE_REGISTRY}/${EE_IMAGE_FULL_NAME}:${EE_RELEASE_TAG}" "${runtime}"
        fi

        return 0
    else
        log_error "Execution environment build failed"
        return 1
    fi
}

#######################################
# Run post-build tests
#######################################
run_tests() {
    if [ "${SKIP_TEST}" = "true" ]; then
        log_warn "Skipping post-build tests (--skip-test)"
        return 0
    fi

    print_section "Running Post-Build Tests"

    # Run test script
    if [ -x "${SCRIPT_DIR}/test.sh" ]; then
        "${SCRIPT_DIR}/test.sh" || return 1
    else
        log_warn "Test script not found or not executable: ${SCRIPT_DIR}/test.sh"
    fi

    return 0
}

#######################################
# Push images to registry
#######################################
push_images() {
    if [ "${EE_PUSH_IMAGE}" != "true" ]; then
        log_info "Skipping image push (EE_PUSH_IMAGE=false)"
        return 0
    fi

    print_section "Pushing Images to Registry"

    local runtime="${EE_CONTAINER_RUNTIME}"
    local build_image="${EE_REGISTRY}/${EE_IMAGE_FULL_NAME}:${EE_BUILD_TAG}"
    local latest_image="${EE_REGISTRY}/${EE_IMAGE_FULL_NAME}:latest"

    # Push build tag
    registry_push "${build_image}" "${runtime}" || return 1

    # Push latest tag
    registry_push "${latest_image}" "${runtime}" || return 1

    # Push release tag if provided
    if [ -n "${EE_RELEASE_TAG:-}" ]; then
        local release_image="${EE_REGISTRY}/${EE_IMAGE_FULL_NAME}:${EE_RELEASE_TAG}"
        registry_push "${release_image}" "${runtime}" || return 1
    fi

    return 0
}

#######################################
# Display build summary
#######################################
build_summary() {
    print_section "Build Summary"

    local image_base="${EE_REGISTRY}/${EE_IMAGE_FULL_NAME}"

    log_success "Execution Environment build completed!"
    echo ""
    log_info "Image Details:"
    log_info "  Registry: ${EE_REGISTRY}"
    log_info "  Image: ${EE_IMAGE_FULL_NAME}"
    echo ""
    log_info "Tags:"
    log_info "  Build:   ${EE_BUILD_TAG}"
    log_info "  Latest:  latest"

    if [ -n "${EE_RELEASE_TAG:-}" ]; then
        log_info "  Release: ${EE_RELEASE_TAG}"
    fi

    echo ""

    if [ "${EE_PUSH_IMAGE}" = "true" ]; then
        log_info "Images pushed to registry"
        echo ""
        log_info "Pull command:"
        echo "  podman pull ${image_base}:latest"
        echo "  # or"
        echo "  podman pull ${image_base}:${EE_BUILD_TAG}"
    else
        log_info "Images available locally (not pushed to registry)"
        echo ""
        log_info "Local image:"
        echo "  ${image_base}:latest"
    fi

    echo ""
}

#######################################
# Main build orchestration
#######################################
main() {
    # Parse command line arguments
    parse_args "$@"

    print_section "Execution Environment Builder"
    log_info "Red Hat EE Builder Pattern - Private Cloud Edition"
    echo ""

    # Setup environment
    setup_environment

    # Dry run - validation only
    if [ "${DRY_RUN}" = "true" ]; then
        log_info "Dry-run mode: Running validation only"
        run_validation
        exit $?
    fi

    # Run validation
    run_validation || exit 1

    # Authenticate to registries
    authenticate_registries || exit 1

    # Build EE
    build_ee || exit 1

    # Run tests
    run_tests || exit 1

    # Push images
    push_images || exit 1

    # Display summary
    build_summary

    log_success "Build process completed successfully"
    exit 0
}

# Run main function
main "$@"
