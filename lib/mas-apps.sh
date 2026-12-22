#!/bin/bash

# ============================================
# Mac App Store Applications (via mas)
# ============================================
#
# Format: "APP_STORE_ID|Display name|type"
#   - (empty) = installed by mas
#   - heavy   = installed by mas, asks for confirmation first (multi-GB)
#   - manual  = Mac app that mas fails to install: opens its App Store page
#   - ios     = iPhone/iPad app (Apple Silicon only): mas can't list or
#               install it, so opens its App Store page
#
# To add a new app: `mas search <name>`, or take the number after "id" in the
# app's App Store URL, and append a line below.

MAS_APPS=(
    "1168254295|AmorphousDiskMark"
    "425264550|Blackmagic Disk Speed Test"
    "1466185689|Blackmagic RAW Speed Test"
    "571213070|DaVinci Resolve|heavy"
    "640199958|Developer"
    "682658836|GarageBand|heavy"
    "1099568401|Home Assistant"
    "899247664|TestFlight|manual"
    "1450874784|Transporter"
    "1278508951|Trello"
    "6745342698|uBlock Origin Lite"
    "310633997|WhatsApp"
    "497799835|Xcode|heavy"
    "1475387142|Tailscale"
    "6741758667|Proton Authenticator|ios"
)

# Returns 0 if the app is already installed: either mas knows it, or an app
# bundle with that name already sits in /Applications.
mas_is_installed() {
    local id="$1"
    local name="$2"
    mas list 2>/dev/null | awk '{print $1}' | grep -qx "$id" && return 0
    [ -n "$name" ] && [ -d "/Applications/$name.app" ] && return 0
    return 1
}

# Install one App Store app if not already installed
mas_install() {
    local id="$1"
    local desc="$2"

    if mas_is_installed "$id" "$desc"; then
        print_info "$desc already installed"
        return 0
    fi

    if ! run_command "mas install $id" "$desc installed (App Store)"; then
        print_warning "If this keeps failing: make sure you're signed in to the App Store app and that '$desc' is already in your purchased/downloaded list (Apple ID)."
        return 1
    fi
}

# Apps that must be installed by hand in the App Store ("manual" and "ios")
store_install() {
    local id="$1"
    local name="$2"
    local type="$3"
    local app="/Applications/$name.app"

    if [ "$type" = "ios" ]; then
        if [ "$(uname -m)" != "arm64" ]; then
            print_warning "$name requires an Apple Silicon Mac. Skipped."
            return 0
        fi
        # iOS apps have no Contents/_MASReceipt, so only check the bundle
        if [ -d "$app" ]; then
            print_info "$name already installed"
            return 0
        fi
    else
        # A failed mas install leaves the bundle behind without a receipt
        if [ -f "$app/Contents/_MASReceipt/receipt" ]; then
            print_info "$name already installed"
            return 0
        fi
        [ -d "$app" ] && print_warning "$name is incomplete (no receipt). Delete it in Finder before reinstalling."
    fi

    print_info "Opening the App Store: click Get/Install for $name."
    open "macappstore://apps.apple.com/app/id$id"
    read -r -p "Press ENTER when the installation finishes..."

    if [ -d "$app" ]; then
        print_success "$name installed (App Store)"
        log_action "$name installed (App Store)"
    else
        print_warning "$name not found in /Applications"
        log_action "PENDING: $name (install from the App Store)"
    fi
}

install_mas_apps() {
    print_section "Installing Mac App Store Applications"

    # mas itself is installed in dev-tools.sh; bootstrap it here if someone
    # runs this option on its own.
    if ! command_exists mas; then
        brew_install "mas" "mas (Mac App Store CLI)" || return 1
    fi

    print_info "mas can't sign in for you - open the App Store app and log in with your Apple ID first."

    local entry id name type
    for entry in "${MAS_APPS[@]}"; do
        IFS='|' read -r id name type <<< "$entry"

        case "$type" in
            manual|ios)
                store_install "$id" "$name" "$type"
                continue
                ;;
            heavy)
                if ! mas_is_installed "$id" "$name" && ! confirm "$name is a large download. Install it now?"; then
                    print_info "Skipped: $name"
                    continue
                fi
                ;;
        esac

        mas_install "$id" "$name"
    done

    # Xcode just landed? Accept its license + first launch NOW, before any later
    # brew step (pyenv, fvm, android-studio...) trips over the unaccepted license.
    ensure_xcode_ready

    log_action "Mac App Store apps step finished"
}
