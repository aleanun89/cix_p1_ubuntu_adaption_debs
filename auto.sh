#!/bin/bash
################################################################################
# auto.sh - Automated Ubuntu 25.10 Setup Script for CIX P1
################################################################################
# This script automates the installation and configuration of CIX P1 hardware
# support on Ubuntu 25.10 (Oracular Oriole). It performs the following tasks:
#
# 1. Verifies Ubuntu version (warns if not 25.10)
# 2. Installs all required dependencies via apt
# 3. Executes build and configuration steps
# 4. Prepares the system for CIX P1 hardware
#
# Usage: sudo ./auto.sh
################################################################################

set -e  # Exit immediately if any command fails
set -u  # Treat unset variables as an error
set -o pipefail  # Treat any failure in a pipeline as an error

# ====================== Error Handling ======================
# Trap errors and provide helpful message
trap 'log_error "Script failed at line $LINENO. Check log file: $LOG_FILE"' ERR

# ====================== Color Definitions ======================
readonly COLOR_RED='\033[0;31m'
readonly COLOR_GREEN='\033[0;32m'
readonly COLOR_YELLOW='\033[1;33m'
readonly COLOR_BLUE='\033[0;34m'
readonly COLOR_RESET='\033[0m'

# ====================== Configuration Variables ======================
readonly TARGET_UBUNTU_VERSION="25.10"
readonly TARGET_UBUNTU_CODENAME="oracular"
readonly DEBS_DIR="./debs"
readonly LOG_FILE="/tmp/cix_auto_install_$(date +%Y%m%d_%H%M%S).log"

# ====================== Logging Functions ======================
# Function to print informational messages
log_info() {
    local message="$1"
    echo -e "${COLOR_GREEN}[INFO]${COLOR_RESET} $message" | tee -a "$LOG_FILE"
}

# Function to print warning messages
log_warn() {
    local message="$1"
    echo -e "${COLOR_YELLOW}[WARN]${COLOR_RESET} $message" | tee -a "$LOG_FILE"
}

# Function to print error messages and exit
log_error() {
    local message="$1"
    echo -e "${COLOR_RED}[ERROR]${COLOR_RESET} $message" | tee -a "$LOG_FILE"
    exit 1
}

# Function to print section headers
log_section() {
    local message="$1"
    echo "" | tee -a "$LOG_FILE"
    echo -e "${COLOR_BLUE}========================================${COLOR_RESET}" | tee -a "$LOG_FILE"
    echo -e "${COLOR_BLUE}$message${COLOR_RESET}" | tee -a "$LOG_FILE"
    echo -e "${COLOR_BLUE}========================================${COLOR_RESET}" | tee -a "$LOG_FILE"
}

# ====================== Prerequisite Checks ======================
# Function to check if script is run with root privileges
check_root() {
    log_section "Checking Root Privileges"
    if [ "$(id -u)" -ne 0 ]; then
        log_error "This script must be run with root privileges. Please use: sudo ./auto.sh"
    fi
    log_info "Root privileges confirmed"
}

# Function to verify Ubuntu version
check_ubuntu_version() {
    log_section "Verifying Ubuntu Version"
    
    # Check if /etc/os-release exists
    if [ ! -f /etc/os-release ]; then
        log_error "Cannot detect OS version. /etc/os-release file not found."
    fi
    
    # Source the OS release file
    . /etc/os-release
    
    log_info "Detected OS: $NAME $VERSION_ID"
    log_info "Codename: ${UBUNTU_CODENAME:-unknown}"
    
    # Check if it's Ubuntu
    if [ "$ID" != "ubuntu" ]; then
        log_error "This script is designed for Ubuntu only. Detected: $ID"
    fi
    
    # Warn if not Ubuntu 25.10
    if [ "$VERSION_ID" != "$TARGET_UBUNTU_VERSION" ]; then
        log_warn "================================================"
        log_warn "WARNING: This script is optimized for Ubuntu $TARGET_UBUNTU_VERSION ($TARGET_UBUNTU_CODENAME)"
        log_warn "You are running: Ubuntu $VERSION_ID (${UBUNTU_CODENAME:-unknown})"
        log_warn "The installation may not work as expected."
        log_warn "================================================"
        
        # Ask user if they want to continue
        read -p "Do you want to continue anyway? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            log_info "Installation cancelled by user"
            exit 0
        fi
        log_info "Continuing with Ubuntu $VERSION_ID (${UBUNTU_CODENAME:-unknown})..."
    else
        log_info "Ubuntu version verified: $TARGET_UBUNTU_VERSION ($TARGET_UBUNTU_CODENAME)"
    fi
}

# Function to check if debs directory exists
check_debs_directory() {
    log_section "Checking Required Files"
    
    if [ ! -d "$DEBS_DIR" ]; then
        log_error "Required directory '$DEBS_DIR' not found. Please ensure you're running this script from the repository root."
    fi
    log_info "Found debs directory: $DEBS_DIR"
    
    # Check if cix_install.sh exists
    if [ ! -f "$DEBS_DIR/cix_install.sh" ]; then
        log_error "Required script '$DEBS_DIR/cix_install.sh' not found."
    fi
    log_info "Found installation script: $DEBS_DIR/cix_install.sh"
}

# ====================== System Preparation ======================
# Function to update system package lists
update_system() {
    log_section "Updating System Package Lists"
    
    log_info "Running apt update..."
    if apt update -y >> "$LOG_FILE" 2>&1; then
        log_info "Package lists updated successfully"
    else
        log_error "Failed to update package lists. Check log: $LOG_FILE"
    fi
}

# Function to install essential dependencies
install_dependencies() {
    log_section "Installing Essential Dependencies"
    
    # List of essential packages required for CIX P1
    local packages=(
        "build-essential"      # Compilation tools
        "dkms"                 # Dynamic Kernel Module Support
        "libxcb-dri2-0"       # X11 DRI2 library
        "python3-pip"          # Python package manager
        "ffmpeg"               # Multimedia framework
        "mpv"                  # Media player
        "gstreamer1.0-plugins-bad"  # GStreamer plugins
        "gstreamer1.0-libav"   # GStreamer libav plugin
        "gstreamer1.0-tools"   # GStreamer tools
        "git"                  # Version control (may be needed)
        "wget"                 # Download tool
        "curl"                 # Transfer tool
        "parted"               # Partition editor
        "e2fsprogs"            # ext2/ext3/ext4 file system utilities
    )
    
    log_info "Installing ${#packages[@]} essential packages..."
    
    for package in "${packages[@]}"; do
        log_info "Installing: $package"
        if apt install -y "$package" >> "$LOG_FILE" 2>&1; then
            log_info "  ✓ $package installed successfully"
        else
            log_warn "  ✗ Failed to install $package (may already be installed)"
        fi
    done
    
    log_info "Essential dependencies installation completed"
}

# ====================== CIX P1 Hardware Setup ======================
# Function to execute the main installation script
install_cix_packages() {
    log_section "Installing CIX P1 Hardware Support Packages"
    
    log_info "Changing to debs directory: $DEBS_DIR"
    cd "$DEBS_DIR" || log_error "Failed to change to directory: $DEBS_DIR"
    
    log_info "Making cix_install.sh executable..."
    chmod +x cix_install.sh
    
    log_info "Executing cix_install.sh..."
    log_info "This may take several minutes. Please be patient."
    
    # Execute the installation script
    # Note: The script handles its own logging and error checking
    if ./cix_install.sh 2>&1 | tee -a "$LOG_FILE"; then
        log_info "CIX P1 packages installed successfully"
    else
        log_error "CIX P1 package installation failed. Check log: $LOG_FILE"
    fi
    
    # Return to original directory
    cd - > /dev/null || true
}

# ====================== Post-Installation Configuration ======================
# Function to perform additional system configuration
post_install_config() {
    log_section "Performing Post-Installation Configuration"
    
    # Disable automatic updates to prevent GPU malfunctions
    log_info "Disabling unattended upgrades..."
    if systemctl disable unattended-upgrades >> "$LOG_FILE" 2>&1; then
        log_info "Automatic updates disabled successfully"
    else
        log_warn "Failed to disable unattended-upgrades (may not be critical)"
    fi
    
    # Set environment variables for better compatibility
    log_info "Setting up environment variables..."
    
    # Create environment configuration file
    # GSK_GPU_DISABLE=mipmap: Fixes memory leak issue in Clapper playback
    # QT_QPA_PLATFORM=wayland: Required for Qt applications (e.g., SMPlayer) on Ubuntu 25.x with Wayland
    cat > /etc/profile.d/cix-env.sh << 'EOF'
# CIX P1 Environment Variables
# GSK_GPU_DISABLE=mipmap - Prevents memory leak in GTK4 applications using GPU
export GSK_GPU_DISABLE=mipmap
# QT_QPA_PLATFORM=wayland - Ensures Qt applications work correctly with Wayland compositor
export QT_QPA_PLATFORM=wayland
EOF
    
    if [ -f /etc/profile.d/cix-env.sh ]; then
        log_info "Environment variables configured in /etc/profile.d/cix-env.sh"
    else
        log_warn "Failed to create environment configuration file"
    fi
    
    log_info "Post-installation configuration completed"
}

# ====================== System Verification ======================
# Function to verify the installation
verify_installation() {
    log_section "Verifying Installation"
    
    log_info "Checking installed kernel modules..."
    
    # Check for GPU driver
    if [ -d "/sys/module/mali" ] || lsmod | grep -q mali; then
        log_info "✓ GPU driver module found"
    else
        log_warn "✗ GPU driver module not detected (will be available after reboot)"
    fi
    
    # Check for NPU driver
    if [ -d "/sys/module/aipu" ] || lsmod | grep -q aipu; then
        log_info "✓ NPU driver module found"
    else
        log_warn "✗ NPU driver module not detected (will be available after reboot)"
    fi
    
    # Check DKMS modules
    log_info "Checking DKMS modules..."
    if dkms status | grep -q "aipu"; then
        log_info "✓ AIPU DKMS module registered"
    else
        log_warn "✗ AIPU DKMS module not found"
    fi
    
    log_info "Installation verification completed"
}

# ====================== Completion and Reboot ======================
# Function to display completion message and handle reboot
complete_installation() {
    log_section "Installation Complete"
    
    echo ""
    log_info "================================================================"
    log_info "CIX P1 Ubuntu 25.10 Installation Completed Successfully!"
    log_info "================================================================"
    log_info ""
    log_info "Installation log saved to: $LOG_FILE"
    log_info ""
    log_info "IMPORTANT NOTES:"
    log_info "1. A system reboot is REQUIRED for all changes to take effect"
    log_info "2. After reboot, verify GPU/NPU functionality"
    log_info "3. Automatic updates have been disabled to prevent GPU issues"
    log_info "4. Review the README.md for additional configuration options"
    log_info ""
    log_info "================================================================"
    echo ""
    
    # Ask user if they want to reboot now
    read -p "Do you want to reboot the system now? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        log_info "System will reboot in 10 seconds..."
        log_info "Press Ctrl+C to cancel"
        sleep 10
        log_info "Rebooting system..."
        reboot
    else
        log_warn "Reboot postponed. Please remember to reboot manually for changes to take effect."
        log_info "Use: sudo reboot"
    fi
}

# ====================== Main Execution Flow ======================
main() {
    # Print script header
    echo "================================================================"
    echo "  CIX P1 Ubuntu 25.10 Automated Installation Script"
    echo "================================================================"
    echo "  This script will:"
    echo "  - Verify system requirements"
    echo "  - Install all necessary dependencies"
    echo "  - Configure CIX P1 hardware support"
    echo "  - Prepare the system for immediate use"
    echo "================================================================"
    echo ""
    
    # Create log file
    touch "$LOG_FILE"
    log_info "Installation log: $LOG_FILE"
    log_info "Starting installation process..."
    
    # Execute installation steps in sequence
    check_root
    check_ubuntu_version
    check_debs_directory
    update_system
    install_dependencies
    install_cix_packages
    post_install_config
    verify_installation
    complete_installation
}

# ====================== Script Entry Point ======================
# Execute main function
main "$@"
