#!/bin/bash
# Registry operations library for EE builder
# Handles container registry authentication, pushing, and tagging

# Source common library if not already loaded
if ! declare -f log_info &>/dev/null; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    # shellcheck source=./common.sh
    source "${SCRIPT_DIR}/common.sh"
fi

#######################################
# Login to a container registry
# Arguments:
#   Registry URL
#   Username
#   Password/Token
#   Container runtime (podman or docker)
# Returns:
#   0 if login successful
#   1 if login failed
#######################################
registry_login() {
    local registry="$1"
    local username="$2"
    local password="$3"
    local runtime="${4:-podman}"

    log_info "Logging in to registry: ${registry}"

    # Login using the specified container runtime
    if echo "${password}" | ${runtime} login \
        --username "${username}" \
        --password-stdin \
        "${registry}" &>/dev/null; then
        log_success "Successfully logged in to ${registry}"
        return 0
    else
        log_error "Failed to login to ${registry}"
        return 1
    fi
}

#######################################
# Logout from a container registry
# Arguments:
#   Registry URL
#   Container runtime (podman or docker)
# Returns:
#   0 if logout successful
#   1 if logout failed
#######################################
registry_logout() {
    local registry="$1"
    local runtime="${2:-podman}"

    log_info "Logging out from registry: ${registry}"

    if ${runtime} logout "${registry}" &>/dev/null; then
        log_success "Successfully logged out from ${registry}"
        return 0
    else
        log_warn "Logout from ${registry} returned an error (may not have been logged in)"
        return 0  # Don't fail on logout errors
    fi
}

#######################################
# Tag a container image
# Arguments:
#   Source image (with tag)
#   Destination image (with tag)
#   Container runtime (podman or docker)
# Returns:
#   0 if tag successful
#   1 if tag failed
#######################################
registry_tag() {
    local source_image="$1"
    local dest_image="$2"
    local runtime="${3:-podman}"

    log_info "Tagging image: ${source_image} -> ${dest_image}"

    if ${runtime} tag "${source_image}" "${dest_image}"; then
        log_success "Successfully tagged: ${dest_image}"
        return 0
    else
        log_error "Failed to tag image"
        return 1
    fi
}

#######################################
# Push an image to registry with retry logic
# Arguments:
#   Image name (with registry and tag)
#   Container runtime (podman or docker)
#   Max retries (default: 3)
# Returns:
#   0 if push successful
#   1 if push failed after retries
#######################################
registry_push() {
    local image="$1"
    local runtime="${2:-podman}"
    local max_retries="${3:-3}"
    local retry_count=0

    log_info "Pushing image: ${image}"

    while [ ${retry_count} -lt ${max_retries} ]; do
        if [ ${retry_count} -gt 0 ]; then
            log_info "Retry ${retry_count}/${max_retries} for push: ${image}"
            sleep $((retry_count * 2))  # Exponential backoff
        fi

        if ${runtime} push "${image}"; then
            log_success "Successfully pushed: ${image}"
            return 0
        else
            retry_count=$((retry_count + 1))
            if [ ${retry_count} -ge ${max_retries} ]; then
                log_error "Failed to push ${image} after ${max_retries} attempts"
                return 1
            fi
            log_warn "Push failed, will retry..."
        fi
    done

    return 1
}

#######################################
# Test registry connectivity and authentication
# Arguments:
#   Registry URL
#   Username
#   Password/Token
#   Container runtime (podman or docker)
# Returns:
#   0 if registry is accessible
#   1 if registry is not accessible
#######################################
registry_test_access() {
    local registry="$1"
    local username="$2"
    local password="$3"
    local runtime="${4:-podman}"

    log_info "Testing access to registry: ${registry}"

    # Try to login
    if ! registry_login "${registry}" "${username}" "${password}" "${runtime}"; then
        return 1
    fi

    # Try to pull a minimal manifest (doesn't actually download layers)
    # This is a lightweight test of registry access
    log_info "Registry authentication successful"

    # Logout after test
    registry_logout "${registry}" "${runtime}"

    return 0
}

#######################################
# Pull a container image
# Arguments:
#   Image name (with registry and tag)
#   Container runtime (podman or docker)
# Returns:
#   0 if pull successful
#   1 if pull failed
#######################################
registry_pull() {
    local image="$1"
    local runtime="${2:-podman}"

    log_info "Pulling image: ${image}"

    if ${runtime} pull "${image}"; then
        log_success "Successfully pulled: ${image}"
        return 0
    else
        log_error "Failed to pull image: ${image}"
        return 1
    fi
}

#######################################
# Check if image exists locally
# Arguments:
#   Image name (with or without tag)
#   Container runtime (podman or docker)
# Returns:
#   0 if image exists
#   1 if image does not exist
#######################################
image_exists_locally() {
    local image="$1"
    local runtime="${2:-podman}"

    if ${runtime} image exists "${image}" &>/dev/null; then
        log_info "✓ Image exists locally: ${image}"
        return 0
    else
        log_info "Image not found locally: ${image}"
        return 1
    fi
}

#######################################
# Cleanup function for registry logouts
# Should be registered with register_cleanup from common.sh
# Globals:
#   EE_REGISTRY
#   EE_SOURCE_REGISTRY
#   EE_CONTAINER_RUNTIME
#######################################
registry_cleanup() {
    local runtime="${EE_CONTAINER_RUNTIME:-podman}"

    log_info "Registry cleanup: Logging out from registries"

    # Logout from destination registry
    if [ -n "${EE_REGISTRY:-}" ]; then
        registry_logout "${EE_REGISTRY}" "${runtime}" || true
    fi

    # Logout from source registry
    if [ -n "${EE_SOURCE_REGISTRY:-}" ]; then
        registry_logout "${EE_SOURCE_REGISTRY}" "${runtime}" || true
    fi
}

# Export functions for use in other scripts
export -f registry_login
export -f registry_logout
export -f registry_tag
export -f registry_push
export -f registry_test_access
export -f registry_pull
export -f image_exists_locally
export -f registry_cleanup
