#!/bin/bash
# Common utilities for EE builder scripts
# This library provides logging, error handling, and utility functions

# Strict error handling
set -euo pipefail

# Color codes for output
readonly COLOR_RED='\033[0;31m'
readonly COLOR_GREEN='\033[0;32m'
readonly COLOR_YELLOW='\033[1;33m'
readonly COLOR_BLUE='\033[0;34m'
readonly COLOR_RESET='\033[0m'

# Log levels
readonly LOG_INFO="INFO"
readonly LOG_WARN="WARN"
readonly LOG_ERROR="ERROR"
readonly LOG_SUCCESS="SUCCESS"

#######################################
# Log an informational message
# Arguments:
#   Message to log
# Outputs:
#   Writes message to stdout with timestamp
#######################################
log_info() {
    local message="$1"
    echo -e "${COLOR_BLUE}[$(date -u +"%Y-%m-%d %H:%M:%S UTC")] [${LOG_INFO}]${COLOR_RESET} ${message}"
}

#######################################
# Log a warning message
# Arguments:
#   Message to log
# Outputs:
#   Writes message to stdout with timestamp
#######################################
log_warn() {
    local message="$1"
    echo -e "${COLOR_YELLOW}[$(date -u +"%Y-%m-%d %H:%M:%S UTC")] [${LOG_WARN}]${COLOR_RESET} ${message}"
}

#######################################
# Log an error message
# Arguments:
#   Message to log
# Outputs:
#   Writes message to stderr with timestamp
#######################################
log_error() {
    local message="$1"
    echo -e "${COLOR_RED}[$(date -u +"%Y-%m-%d %H:%M:%S UTC")] [${LOG_ERROR}]${COLOR_RESET} ${message}" >&2
}

#######################################
# Log a success message
# Arguments:
#   Message to log
# Outputs:
#   Writes message to stdout with timestamp
#######################################
log_success() {
    local message="$1"
    echo -e "${COLOR_GREEN}[$(date -u +"%Y-%m-%d %H:%M:%S UTC")] [${LOG_SUCCESS}]${COLOR_RESET} ${message}"
}

#######################################
# Check if a required variable is set
# Arguments:
#   Variable name
#   Optional: Variable description
# Returns:
#   0 if variable is set and non-empty
#   1 if variable is unset or empty
#######################################
check_required_var() {
    local var_name="$1"
    local var_description="${2:-$var_name}"

    if [ -z "${!var_name:-}" ]; then
        log_error "Required variable not set: ${var_description} (${var_name})"
        return 1
    fi

    log_info "✓ ${var_description}: ${!var_name}"
    return 0
}

#######################################
# Check if a command exists
# Arguments:
#   Command name
#   Optional: Installation hint
# Returns:
#   0 if command exists
#   1 if command does not exist
#######################################
check_command() {
    local cmd="$1"
    local hint="${2:-}"

    if command -v "${cmd}" &>/dev/null; then
        log_info "✓ Command available: ${cmd}"
        return 0
    else
        log_error "Required command not found: ${cmd}"
        if [ -n "${hint}" ]; then
            log_error "  Installation hint: ${hint}"
        fi
        return 1
    fi
}

#######################################
# Check if a file exists and is readable
# Arguments:
#   File path
#   Optional: File description
# Returns:
#   0 if file exists and is readable
#   1 if file does not exist or is not readable
#######################################
check_file_exists() {
    local file_path="$1"
    local file_description="${2:-$file_path}"

    if [ -f "${file_path}" ] && [ -r "${file_path}" ]; then
        log_info "✓ File exists: ${file_description}"
        return 0
    else
        log_error "File not found or not readable: ${file_description} (${file_path})"
        return 1
    fi
}

#######################################
# Validate YAML file syntax
# Arguments:
#   YAML file path
#   Optional: File description
# Returns:
#   0 if YAML is valid
#   1 if YAML is invalid
#######################################
validate_yaml() {
    local yaml_file="$1"
    local description="${2:-$yaml_file}"

    if ! check_file_exists "${yaml_file}" "${description}"; then
        return 1
    fi

    # Try Python yaml validation if available
    if command -v python3 &>/dev/null; then
        if python3 -c "import yaml; yaml.safe_load(open('${yaml_file}'))" 2>/dev/null; then
            log_info "✓ Valid YAML: ${description}"
            return 0
        else
            log_error "Invalid YAML syntax: ${description}"
            return 1
        fi
    else
        log_warn "Python not available, skipping YAML validation for ${description}"
        return 0
    fi
}

#######################################
# Set default value for a variable if not set
# Arguments:
#   Variable name
#   Default value
# Outputs:
#   Sets the variable to default if not already set
#######################################
set_default() {
    local var_name="$1"
    local default_value="$2"

    if [ -z "${!var_name:-}" ]; then
        eval "${var_name}='${default_value}'"
        log_info "Using default for ${var_name}: ${default_value}"
    fi
}

#######################################
# Cleanup function to be called on exit
# This should be registered with trap
# Globals:
#   CLEANUP_FUNCTIONS - Array of cleanup function names
#######################################
cleanup_on_exit() {
    local exit_code=$?

    if [ ${exit_code} -eq 0 ]; then
        log_info "Cleanup: Exit successful"
    else
        log_warn "Cleanup: Exit with error code ${exit_code}"
    fi

    # Execute registered cleanup functions
    if [ -n "${CLEANUP_FUNCTIONS:-}" ]; then
        for cleanup_func in ${CLEANUP_FUNCTIONS}; do
            if declare -f "${cleanup_func}" &>/dev/null; then
                log_info "Running cleanup function: ${cleanup_func}"
                ${cleanup_func} || log_warn "Cleanup function failed: ${cleanup_func}"
            fi
        done
    fi

    exit ${exit_code}
}

#######################################
# Register a cleanup function
# Arguments:
#   Function name
# Globals:
#   CLEANUP_FUNCTIONS - Array of cleanup function names
#######################################
register_cleanup() {
    local func_name="$1"

    if [ -z "${CLEANUP_FUNCTIONS:-}" ]; then
        CLEANUP_FUNCTIONS="${func_name}"
    else
        CLEANUP_FUNCTIONS="${CLEANUP_FUNCTIONS} ${func_name}"
    fi
}

#######################################
# Print a section header
# Arguments:
#   Section title
#######################################
print_section() {
    local title="$1"
    echo ""
    echo "========================================"
    echo " ${title}"
    echo "========================================"
    echo ""
}

#######################################
# Confirm action with user (for local execution)
# Arguments:
#   Prompt message
# Returns:
#   0 if user confirms (y/yes)
#   1 if user declines (n/no)
#######################################
confirm_action() {
    local prompt="$1"

    # Skip confirmation in CI/CD environments
    if [ -n "${CI:-}" ] || [ -n "${GITHUB_ACTIONS:-}" ]; then
        log_info "CI/CD environment detected, auto-confirming: ${prompt}"
        return 0
    fi

    read -r -p "${prompt} [y/N] " response
    case "$response" in
        [yY][eE][sS]|[yY])
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

# Register the main cleanup handler
trap cleanup_on_exit EXIT

# Export functions for use in other scripts
export -f log_info
export -f log_warn
export -f log_error
export -f log_success
export -f check_required_var
export -f check_command
export -f check_file_exists
export -f validate_yaml
export -f set_default
export -f register_cleanup
export -f print_section
export -f confirm_action
