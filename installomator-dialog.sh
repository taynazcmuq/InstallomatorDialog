#!/bin/bash

#
# Installomator Dialog Script
# ===========================
# Installomator script for Jamf Pro and Jamf School with Dialog app integration.
# This script installs an application using Installomator and provides user feedback
# via the Dialog app.
#
# REQUIREMENTS:
#   - Dialog app installed at /usr/local/bin/dialog
#   - Setup Manager app at /Applications/Utilities/Setup Manager.app
#   - Installomator.sh within Setup Manager at:
#     /Applications/Utilities/Setup Manager.app/Contents/Resources/Installomator.sh
#
# PARAMETERS (Jamf Pro/School):
#   $4  - APP_NAME: Display name for the application (e.g., "Docker")
#   $5  - APP_ICON: Icon path (local file) or URL (http/https)
#         Examples:
#           - Local: "/Applications/Docker.app/Contents/Resources/AppIcon.icns"
#           - URL:   "https://example.com/icons/docker.png"
#           - SF Symbol: "sf=app.badge.checkmark" (Dialog's SF Symbol syntax)
#   $6  - DIALOG_LOG_FILE: Path to Dialog command file (e.g., "/var/tmp/dialog.log")
#   $7  - INSTALLOMATOR_LABEL: Installomator app label (e.g., "docker")
#   $8  - NOTIFY: Notification option - "success" | "silent" | "all" (default: "silent")
#   $9  - BLOCKING_PROCESS_ACTION: Action for blocking processes (default: "prompt_user")
#         Options: "ignore" | "silent_fail" | "prompt_user" | "prompt_user_then_kill" | "kill"
#   $10 - INSTALL: Install command - "force" | "" (default: "")
#   $11 - PROMPT_TIMEOUT: Timeout in seconds for user prompts (default: "300")
#
# EXIT CODES:
#   0   - Success
#   1   - General error (missing dependencies, parameter validation failed)
#   2   - Icon fetch failed
#   3   - Dialog app not found
#   4   - Setup Manager not found
#   5   - Installomator script not found
#   *   - Installomator exit code (passed through)
#
# USAGE EXAMPLES:
#   # Local icon
#   ./installomator-dialog.sh "" "" "" "Docker" "/Applications/Docker.app/Contents/Resources/AppIcon.icns" \
#       "/var/tmp/dialog.log" "docker" "silent" "prompt_user" "" "300"
#
#   # Remote icon (URL)
#   ./installomator-dialog.sh "" "" "" "Slack" "https://example.com/slack-icon.png" \
#       "/var/tmp/dialog.log" "slack" "success" "prompt_user" "force" "300"
#
#   # SF Symbol (no download needed)
#   ./installomator-dialog.sh "" "" "" "Zoom" "sf=video.fill" \
#       "/var/tmp/dialog.log" "zoom" "silent" "prompt_user" "" "300"
#

# Strict error handling
set -uo pipefail

# =============================================================================
# CONFIGURATION
# =============================================================================

# Paths
readonly DIALOG_BIN_PATH="/usr/local/bin/dialog"
readonly SETUP_MANAGER_PATH="/Applications/Utilities/Setup Manager.app"
readonly INSTALLOMATOR_SCRIPT_PATH="$SETUP_MANAGER_PATH/Contents/Resources/Installomator.sh"

# Timeouts (seconds)
readonly CURL_CONNECT_TIMEOUT=10
readonly CURL_MAX_TIME=30
readonly DIALOG_SETTLE_TIME=0.1
readonly DIALOG_CLOSE_WAIT=0.5

# =============================================================================
# PARAMETERS
# =============================================================================

APP_NAME="${4:-}"
APP_ICON="${5:-}"
DIALOG_LOG_FILE="${6:-}"
INSTALLOMATOR_LABEL="${7:-}"
NOTIFY="${8:-silent}"
BLOCKING_PROCESS_ACTION="${9:-prompt_user}"
INSTALL="${10:-}"
PROMPT_TIMEOUT="${11:-300}"

# Derived values
APP_NAME_NORMALIZED=""
TMP_ICON_PATH=""
ICON_IS_SF_SYMBOL=false

# =============================================================================
# LOGGING
# =============================================================================

log_message() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp=$(date "+%Y-%m-%d %H:%M:%S")
    echo "[$timestamp] [$level] $message"
}

log_info() {
    log_message "INFO" "$1"
}

log_warn() {
    log_message "WARN" "$1"
}

log_error() {
    log_message "ERROR" "$1"
}

# =============================================================================
# CLEANUP
# =============================================================================

cleanup() {
    local exit_code=$?
    
    log_info "Performing cleanup..."
    
    # Remove temporary icon file if it exists
    if [[ -n "$TMP_ICON_PATH" && -f "$TMP_ICON_PATH" ]]; then
        rm -f "$TMP_ICON_PATH"
        log_info "Removed temporary icon: $TMP_ICON_PATH"
    fi
    
    # Kill Dialog if still running (use pkill for precision)
    if pgrep -x "Dialog" > /dev/null 2>&1; then
        pkill -x "Dialog" 2>/dev/null || true
        log_info "Terminated Dialog process"
    fi
    
    return $exit_code
}

# Register cleanup trap for all exit scenarios
trap cleanup EXIT INT TERM

# =============================================================================
# DIALOG FUNCTIONS
# =============================================================================

dialog_update() {
    local command="$1"
    
    if [[ -n "$DIALOG_LOG_FILE" ]]; then
        echo "$command" >> "$DIALOG_LOG_FILE"
        log_info "Dialog command: $command"
    fi
}

dialog_show_progress() {
    local icon_arg="$1"
    local message="$2"
    
    "$DIALOG_BIN_PATH" \
        --title none \
        --icon "$icon_arg" \
        --message "$message" \
        --mini \
        --progress 100 \
        --position bottomright \
        --ontop \
        --movable \
        --commandfile "${DIALOG_LOG_FILE}" &
    
    # Give Dialog a moment to initialize
    sleep "$DIALOG_SETTLE_TIME"
}

dialog_complete() {
    dialog_update "progress: complete"
    dialog_update "progresstext: Done"
    sleep "$DIALOG_CLOSE_WAIT"
    dialog_update "quit:"
    sleep "$DIALOG_CLOSE_WAIT"
}

# =============================================================================
# ICON HANDLING
# =============================================================================

# Detect icon type and return appropriate category
# Returns: "url", "local", "sf_symbol", or "unknown"
detect_icon_type() {
    local icon_source="$1"
    
    if [[ "$icon_source" =~ ^sf= ]]; then
        echo "sf_symbol"
    elif [[ "$icon_source" =~ ^https?:// ]]; then
        echo "url"
    elif [[ -f "$icon_source" ]]; then
        echo "local"
    else
        echo "unknown"
    fi
}

# Fetch icon from various sources (local file or URL)
# Args: $1 = icon source (path or URL), $2 = destination path
# Returns: 0 on success, non-zero on failure
fetch_icon() {
    local icon_source="$1"
    local dest_path="$2"
    local icon_type
    
    icon_type=$(detect_icon_type "$icon_source")
    
    case "$icon_type" in
        "sf_symbol")
            # SF Symbols are handled directly by Dialog, no file needed
            ICON_IS_SF_SYMBOL=true
            log_info "Using SF Symbol: $icon_source"
            return 0
            ;;
        "url")
            log_info "Downloading icon from URL: $icon_source"
            if ! curl -fsSL \
                --connect-timeout "$CURL_CONNECT_TIMEOUT" \
                --max-time "$CURL_MAX_TIME" \
                -o "$dest_path" \
                "$icon_source" 2>/dev/null; then
                log_error "Failed to download icon from: $icon_source"
                return 1
            fi
            
            # Verify the downloaded file is not empty
            if [[ ! -s "$dest_path" ]]; then
                log_error "Downloaded icon file is empty"
                rm -f "$dest_path"
                return 1
            fi
            
            log_info "Icon downloaded successfully to: $dest_path"
            return 0
            ;;
        "local")
            log_info "Copying local icon: $icon_source"
            if ! cp "$icon_source" "$dest_path"; then
                log_error "Failed to copy icon from: $icon_source"
                return 1
            fi
            log_info "Icon copied to: $dest_path"
            return 0
            ;;
        *)
            log_error "Icon not found or unsupported: $icon_source"
            return 1
            ;;
    esac
}

# Get the appropriate file extension based on icon source
get_icon_extension() {
    local icon_source="$1"
    local extension
    
    # Extract extension from the source
    extension="${icon_source##*.}"
    
    # Convert to lowercase (compatible with Bash 3.2 on macOS)
    extension=$(echo "$extension" | tr '[:upper:]' '[:lower:]')
    
    # Normalize common extensions
    case "$extension" in
        icns|png|jpg|jpeg|gif|tiff|pdf)
            echo "$extension"
            ;;
        *)
            # Default to icns for unknown types
            echo "icns"
            ;;
    esac
}

# =============================================================================
# VALIDATION
# =============================================================================

validate_parameters() {
    local errors=()
    
    # Required parameters
    [[ -z "$APP_NAME" ]] && errors+=("APP_NAME (parameter 4) is required")
    [[ -z "$APP_ICON" ]] && errors+=("APP_ICON (parameter 5) is required")
    [[ -z "$DIALOG_LOG_FILE" ]] && errors+=("DIALOG_LOG_FILE (parameter 6) is required")
    [[ -z "$INSTALLOMATOR_LABEL" ]] && errors+=("INSTALLOMATOR_LABEL (parameter 7) is required")
    
    # Validate NOTIFY option
    case "$NOTIFY" in
        success|silent|all) ;;
        *)
            errors+=("NOTIFY (parameter 8) must be 'success', 'silent', or 'all' (got: '$NOTIFY')")
            ;;
    esac
    
    # Validate BLOCKING_PROCESS_ACTION option
    case "$BLOCKING_PROCESS_ACTION" in
        ignore|silent_fail|prompt_user|prompt_user_then_kill|kill) ;;
        *)
            errors+=("BLOCKING_PROCESS_ACTION (parameter 9) invalid value: '$BLOCKING_PROCESS_ACTION'")
            ;;
    esac
    
    # Validate PROMPT_TIMEOUT is a number
    if ! [[ "$PROMPT_TIMEOUT" =~ ^[0-9]+$ ]]; then
        errors+=("PROMPT_TIMEOUT (parameter 11) must be a number (got: '$PROMPT_TIMEOUT')")
    fi
    
    # Report all errors
    if [[ ${#errors[@]} -gt 0 ]]; then
        log_error "Parameter validation failed:"
        for err in "${errors[@]}"; do
            log_error "  - $err"
        done
        return 1
    fi
    
    log_info "All parameters validated successfully"
    return 0
}

validate_dependencies() {
    # Check Dialog app
    if [[ ! -f "$DIALOG_BIN_PATH" ]]; then
        log_error "Dialog app not found at: $DIALOG_BIN_PATH"
        return 3
    fi
    log_info "Dialog app found: $DIALOG_BIN_PATH"
    
    # Check Setup Manager
    if [[ ! -d "$SETUP_MANAGER_PATH" ]]; then
        log_error "Setup Manager.app not found at: $SETUP_MANAGER_PATH"
        return 4
    fi
    log_info "Setup Manager found: $SETUP_MANAGER_PATH"
    
    # Check Installomator script
    if [[ ! -f "$INSTALLOMATOR_SCRIPT_PATH" ]]; then
        log_error "Installomator script not found at: $INSTALLOMATOR_SCRIPT_PATH"
        return 5
    fi
    log_info "Installomator script found: $INSTALLOMATOR_SCRIPT_PATH"
    
    return 0
}

# =============================================================================
# MAIN
# =============================================================================

main() {
    log_info "=========================================="
    log_info "Installomator Dialog Script Started"
    log_info "=========================================="
    
    # Validate parameters
    if ! validate_parameters; then
        exit 1
    fi
    
    # Validate dependencies
    validate_dependencies
    local dep_exit_code=$?
    if [[ $dep_exit_code -ne 0 ]]; then
        exit $dep_exit_code
    fi
    
    # Normalize app name for temp file naming
    APP_NAME_NORMALIZED=$(echo "$APP_NAME" | tr '[:upper:]' '[:lower:]' | tr -d ' ' | tr -cd '[:alnum:]')
    
    # Determine icon extension and set temp path
    local icon_extension
    icon_extension=$(get_icon_extension "$APP_ICON")
    TMP_ICON_PATH="/var/tmp/${APP_NAME_NORMALIZED}_icon.${icon_extension}"
    
    # Fetch/prepare icon
    log_info "Preparing icon from: $APP_ICON"
    if ! fetch_icon "$APP_ICON" "$TMP_ICON_PATH"; then
        log_error "Failed to prepare icon"
        exit 2
    fi
    
    # Determine which icon argument to pass to Dialog
    local dialog_icon_arg
    if [[ "$ICON_IS_SF_SYMBOL" == true ]]; then
        dialog_icon_arg="$APP_ICON"
    else
        dialog_icon_arg="$TMP_ICON_PATH"
    fi
    
    # Display progress dialog
    local dialog_message="$APP_NAME is Updating..."
    log_info "Showing progress dialog: $dialog_message"
    dialog_show_progress "$dialog_icon_arg" "$dialog_message"
    
    # Run Installomator
    log_info "Starting Installomator with label: $INSTALLOMATOR_LABEL"
    log_info "  NOTIFY: $NOTIFY"
    log_info "  BLOCKING_PROCESS_ACTION: $BLOCKING_PROCESS_ACTION"
    log_info "  INSTALL: ${INSTALL:-<default>}"
    log_info "  PROMPT_TIMEOUT: $PROMPT_TIMEOUT"
    
    # Determine logo argument for Installomator
    local installomator_logo
    if [[ "$ICON_IS_SF_SYMBOL" == true ]]; then
        # Installomator doesn't support SF Symbols, use default
        installomator_logo=""
    else
        installomator_logo="$TMP_ICON_PATH"
    fi
    
    # Build Installomator command
    # Note: IGNORE_DND_APPS with spaces in app names triggers a harmless eval warning
    # in Installomator due to their unquoted eval usage - this is an upstream bug
    # but does not affect functionality
    local installomator_exit_code=0
    "$INSTALLOMATOR_SCRIPT_PATH" "$INSTALLOMATOR_LABEL" \
        DEBUG=0 \
        NOTIFY="$NOTIFY" \
        BLOCKING_PROCESS_ACTION="$BLOCKING_PROCESS_ACTION" \
        LOGO="$installomator_logo" \
        INSTALL="$INSTALL" \
        DIALOG_CMD_FILE="$DIALOG_LOG_FILE" \
        PROMPT_TIMEOUT="$PROMPT_TIMEOUT" \
        INTERRUPT_DND=no \
        IGNORE_DND_APPS="firefox,Google\ Chrome,Safari,Microsoft\ Edge,Opera,Amphetamine,caffeinate" \
        || installomator_exit_code=$?
    
    log_info "Installomator completed with exit code: $installomator_exit_code"
    
    # Complete dialog
    dialog_complete
    
    log_info "=========================================="
    log_info "Installomator Dialog Script Finished"
    log_info "Exit code: $installomator_exit_code"
    log_info "=========================================="
    
    return $installomator_exit_code
}

# Run main function
main
exit $?
