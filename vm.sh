#!/bin/bash
set -euo pipefail

# ============================================
# Zynex VE - Proxmox VE Power VM Creator
# Advanced Virtual Machine Management System
# ============================================

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color
BOLD='\033[1m'

# Zynex VE Configuration - User mode
ZYNEX_VERSION="3.0.1"
ZYNEX_HOME="$HOME/.zynex"
ZYNEX_CONFIG_DIR="$ZYNEX_HOME/config"
ZYNEX_VM_DIR="$ZYNEX_HOME/vms"
ZYNEX_TEMPLATE_DIR="$ZYNEX_HOME/templates"
ZYNEX_BACKUP_DIR="$ZYNEX_HOME/backups"
ZYNEX_LOG_DIR="$ZYNEX_HOME/logs"
ZYNEX_CACHE_DIR="$ZYNEX_HOME/cache"

# Proxmox specific paths
PROXMOX_CONFIG_DIR="/etc/pve"
QEMU_CONF_DIR="/etc/qemu-server"
VZDUMB_CONF_DIR="/etc/vzdump"

# Check if running as root
if [[ $EUID -eq 0 ]]; then
    # Root mode - use system paths
    ZYNEX_HOME="/opt/zynex"
    ZYNEX_CONFIG_DIR="/etc/zynex"
    ZYNEX_LOG_DIR="/var/log/zynex"
    ZYNEX_BACKUP_DIR="/var/lib/zynex/backups"
    IS_ROOT=true
else
    # User mode - use home directory
    IS_ROOT=false
fi

# Function to display Zynex VE header
display_header() {
    clear
    cat << "EOF"

╔═══════════════════════════════════════════════════════════════╗
║                                                               ║
║   ███████╗██╗   ██╗███╗   ██╗███████╗██╗  ██╗    ██╗   ██╗   ║
║   ╚══███╔╝╚██╗ ██╔╝████╗  ██║██╔════╝╚██╗██╔╝    ██║   ██║   ║
║     ███╔╝  ╚████╔╝ ██╔██╗ ██║█████╗   ╚███╔╝     ██║   ██║   ║
║    ███╔╝    ╚██╔╝  ██║╚██╗██║██╔══╝   ██╔██╗     ╚██╗ ██╔╝   ║
║   ███████╗   ██║   ██║ ╚████║███████╗██╔╝ ██╗     ╚████╔╝    ║
║   ╚══════╝   ╚═╝   ╚═╝  ╚═══╝╚══════╝╚═╝  ╚═╝      ╚═══╝     ║
║                                                               ║
║        P R O X M O X   V E   V M   M A N A G E R             ║
║        Version 3.0.1 | User-Friendly Edition                 ║
║                                                               ║
╚═══════════════════════════════════════════════════════════════╝
EOF
    echo -e "\n${CYAN}Running in ${BOLD}$([ "$IS_ROOT" = true ] && echo "ROOT" || echo "USER")${NC} mode\n"
}

# Function for colored output with timestamps
print_status() {
    local type=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    # Create log directory if it doesn't exist
    mkdir -p "$ZYNEX_LOG_DIR"
    
    case $type in
        "INFO") echo -e "${CYAN}[$timestamp]${NC} ${BLUE}[INFO]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" 2>/dev/null || echo -e "${CYAN}[$timestamp]${NC} ${BLUE}[INFO]${NC} $message" ;;
        "WARN") echo -e "${CYAN}[$timestamp]${NC} ${YELLOW}[WARN]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" 2>/dev/null || echo -e "${CYAN}[$timestamp]${NC} ${YELLOW}[WARN]${NC} $message" ;;
        "ERROR") echo -e "${CYAN}[$timestamp]${NC} ${RED}[ERROR]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" 2>/dev/null || echo -e "${CYAN}[$timestamp]${NC} ${RED}[ERROR]${NC} $message" ;;
        "SUCCESS") echo -e "${CYAN}[$timestamp]${NC} ${GREEN}[SUCCESS]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" 2>/dev/null || echo -e "${CYAN}[$timestamp]${NC} ${GREEN}[SUCCESS]${NC} $message" ;;
        "DEBUG") echo -e "${CYAN}[$timestamp]${NC} ${PURPLE}[DEBUG]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex-debug.log" 2>/dev/null || echo -e "${CYAN}[$timestamp]${NC} ${PURPLE}[DEBUG]${NC} $message" ;;
        "HEADER") echo -e "\n${BOLD}${CYAN}╔═══════════════════════════════════════════════════════╗${NC}" ;;
        "FOOTER") echo -e "${BOLD}${CYAN}╚═══════════════════════════════════════════════════════╝${NC}" ;;
        "INPUT") echo -e "${BOLD}${GREEN}[INPUT]${NC} $message" ;;
        *) echo -e "${CYAN}[$timestamp]${NC} [$type] $message" ;;
    esac
}

# Function to check and initialize Zynex VE environment
init_zynex_environment() {
    print_status "INFO" "Initializing Zynex VE environment..."
    print_status "INFO" "Mode: $([ "$IS_ROOT" = true ] && echo "System (Root)" || echo "User")"
    print_status "INFO" "Home directory: $ZYNEX_HOME"
    
    # Create necessary directories
    local dirs=("$ZYNEX_CONFIG_DIR" "$ZYNEX_VM_DIR" "$ZYNEX_TEMPLATE_DIR" 
                "$ZYNEX_BACKUP_DIR" "$ZYNEX_LOG_DIR" "$ZYNEX_CACHE_DIR")
    
    for dir in "${dirs[@]}"; do
        if [ ! -d "$dir" ]; then
            mkdir -p "$dir"
            print_status "DEBUG" "Created directory: $dir"
        fi
    done
    
    # Create configuration file if it doesn't exist
    if [ ! -f "$ZYNEX_CONFIG_DIR/zynex.conf" ]; then
        cat > "$ZYNEX_CONFIG_DIR/zynex.conf" << EOF
# Zynex VE Configuration File
# Version: $ZYNEX_VERSION
# Created: $(date)
# Mode: $([ "$IS_ROOT" = true ] && echo "System" || echo "User")

[DEFAULT]
auto_backup=false
backup_retention_days=7
enable_monitoring=true
default_storage=local
high_performance_mode=true
enable_ha=false
notification_email=
log_level=INFO
user_mode=$([ "$IS_ROOT" = true ] && echo "false" || echo "true")

[NETWORK]
default_bridge=vmbr0
enable_vlan=true
dns_servers=8.8.8.8,1.1.1.1
mtu=1500

[PERFORMANCE]
cpu_type=host
enable_numa=true
ballooning=true
enable_ksm=true
memory_sharing=true

[BACKUP]
compression=lzo
mode=snapshot
schedule=daily
max_backups=10

[TEMPLATES]
ubuntu_2204=https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img
ubuntu_2404=https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img
debian_12=https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-generic-amd64.qcow2
centos_9=https://cloud.centos.org/centos/9-stream/x86_64/images/CentOS-Stream-GenericCloud-9-latest.x86_64.qcow2
EOF
        print_status "SUCCESS" "Configuration file created at $ZYNEX_CONFIG_DIR/zynex.conf"
    fi
    
    # Check if running on Proxmox VE
    if [ ! -d "$PROXMOX_CONFIG_DIR" ]; then
        print_status "WARN" "Proxmox VE not detected. Running in standalone mode."
        export ZYNEX_STANDALONE=true
    else
        # Check if we have access to Proxmox tools
        if command -v qm &> /dev/null; then
            export ZYNEX_STANDALONE=false
            print_status "SUCCESS" "Proxmox VE integration enabled"
            
            # Check if we need sudo for Proxmox commands
            if [ "$IS_ROOT" = false ] && ! qm list &> /dev/null; then
                print_status "WARN" "User may need sudo privileges for Proxmox commands"
                export ZYNEX_NEED_SUDO=true
            else
                export ZYNEX_NEED_SUDO=false
            fi
        else
            export ZYNEX_STANDALONE=true
            print_status "WARN" "Proxmox tools not found. Running in standalone mode."
        fi
    fi
    
    # Load configuration
    source_config
}

# Function to load configuration
source_config() {
    if [ -f "$ZYNEX_CONFIG_DIR/zynex.conf" ]; then
        # Parse configuration
        AUTO_BACKUP=$(grep -E "^auto_backup=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2 || echo "false")
        BACKUP_RETENTION=$(grep -E "^backup_retention_days=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2 || echo "7")
        HIGH_PERFORMANCE_MODE=$(grep -E "^high_performance_mode=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2 || echo "true")
        DEFAULT_STORAGE=$(grep -E "^default_storage=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2 || echo "local")
        
        print_status "DEBUG" "Configuration loaded: Performance Mode=$HIGH_PERFORMANCE_MODE"
    else
        # Default values
        AUTO_BACKUP="false"
        BACKUP_RETENTION="7"
        HIGH_PERFORMANCE_MODE="true"
        DEFAULT_STORAGE="local"
    fi
}

# Function to check dependencies
check_dependencies() {
    print_status "INFO" "Checking system dependencies..."
    
    local deps=("wget" "curl" "jq")
    local missing_deps=()
    
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &> /dev/null; then
            missing_deps+=("$dep")
        fi
    done
    
    if [ ${#missing_deps[@]} -ne 0 ]; then
        print_status "ERROR" "Missing dependencies: ${missing_deps[*]}"
        print_status "INFO" "Install with: sudo apt update && sudo apt install ${missing_deps[*]}"
        
        read -p "$(print_status "INPUT" "Attempt to install missing dependencies? (y/N): ")" -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            if command -v apt &> /dev/null; then
                sudo apt update && sudo apt install -y "${missing_deps[@]}"
                if [ $? -eq 0 ]; then
                    print_status "SUCCESS" "Dependencies installed successfully"
                else
                    print_status "ERROR" "Failed to install dependencies"
                    exit 1
                fi
            else
                print_status "ERROR" "Package manager not found. Please install dependencies manually."
                exit 1
            fi
        else
            print_status "WARN" "Some features may not work without dependencies"
        fi
    else
        print_status "SUCCESS" "All dependencies satisfied"
    fi
}

# Function to get next available VMID
get_next_vmid() {
    if [ "$ZYNEX_STANDALONE" = false ] && [ "$ZYNEX_NEED_SUDO" = false ]; then
        # Try to get VMID from Proxmox
        if command -v qm &> /dev/null; then
            local last_vmid=$(qm list 2>/dev/null | tail -n +2 | awk '{print $1}' | sort -n | tail -1)
            local next_vmid=$((last_vmid + 1))
            
            # Ensure VMID is between 100 and 999999
            if [ "$next_vmid" -lt 100 ]; then
                next_vmid=100
            fi
            
            echo "$next_vmid"
            return
        fi
    fi
    
    # Fallback: use local counter
    local counter_file="$ZYNEX_CONFIG_DIR/vmid_counter"
    if [ ! -f "$counter_file" ]; then
        echo "100" > "$counter_file"
    fi
    
    local next_vmid=$(cat "$counter_file")
    echo $((next_vmid + 1)) > "$counter_file"
    echo "$next_vmid"
}

# Function to create VM using QEMU directly (user mode)
create_qemu_vm() {
    local vm_id=$1
    local vm_name=$2
    local os_type=$3
    local memory=$4
    local cores=$5
    local disk_size=$6
    local template_url=$7
    
    print_status "INFO" "Creating QEMU VM: $vm_name (ID: $vm_id)"
    
    local vm_dir="$ZYNEX_VM_DIR/$vm_id"
    mkdir -p "$vm_dir"
    
    # Download template if URL provided
    local disk_file="$vm_dir/disk.qcow2"
    if [ -n "$template_url" ]; then
        print_status "INFO" "Downloading template: $template_url"
        wget -q --show-progress -O "$disk_file" "$template_url"
        if [ $? -ne 0 ]; then
            print_status "ERROR" "Failed to download template"
            return 1
        fi
    else
        # Create empty disk
        qemu-img create -f qcow2 "$disk_file" "$disk_size"
    fi
    
    # Create cloud-init ISO
    local cloud_init_dir="$vm_dir/cloud-init"
    mkdir -p "$cloud_init_dir"
    
    # Create user-data
    cat > "$cloud_init_dir/user-data" << EOF
#cloud-config
hostname: $vm_name
manage_etc_hosts: true
users:
  - name: zynex
    sudo: ALL=(ALL) NOPASSWD:ALL
    groups: sudo
    shell: /bin/bash
    lock_passwd: false
    passwd: $(openssl passwd -6 zynex123)
ssh_pwauth: true
disable_root: false
chpasswd:
  list: |
    root:zynex123
    zynex:zynex123
  expire: false
package_update: true
packages:
  - qemu-guest-agent
  - cloud-init
runcmd:
  - systemctl enable qemu-guest-agent
  - systemctl start qemu-guest-agent
EOF
    
    # Create meta-data
    cat > "$cloud_init_dir/meta-data" << EOF
instance-id: $vm_id
local-hostname: $vm_name
EOF
    
    # Create network-config
    cat > "$cloud_init_dir/network-config" << EOF
version: 2
ethernets:
  eth0:
    dhcp4: true
    dhcp6: false
EOF
    
    # Create cloud-init ISO
    local seed_file="$vm_dir/seed.iso"
    if command -v genisoimage &> /dev/null; then
        genisoimage -output "$seed_file" -volid cidata -joliet -rock \
            "$cloud_init_dir/user-data" "$cloud_init_dir/meta-data" "$cloud_init_dir/network-config"
    elif command -v mkisofs &> /dev/null; then
        mkisofs -output "$seed_file" -volid cidata -joliet -rock \
            "$cloud_init_dir/user-data" "$cloud_init_dir/meta-data" "$cloud_init_dir/network-config"
    else
        print_status "WARN" "genisoimage/mkisofs not found, cannot create cloud-init ISO"
        seed_file=""
    fi
    
    # Save VM configuration
    cat > "$vm_dir/config.sh" << EOF
#!/bin/bash
VM_ID="$vm_id"
VM_NAME="$vm_name"
OS_TYPE="$os_type"
MEMORY="$memory"
CORES="$cores"
DISK_SIZE="$disk_size"
DISK_FILE="$disk_file"
SEED_FILE="$seed_file"
TEMPLATE_URL="$template_url"
CREATED="$(date)"
EOF
    
    chmod +x "$vm_dir/config.sh"
    
    # Create start script
    cat > "$vm_dir/start.sh" << 'EOF'
#!/bin/bash
source config.sh

echo "Starting VM: $VM_NAME"

# Find available port for VNC
VNC_PORT=$(comm -23 <(seq 5900 6000) <(ss -tln 2>/dev/null | awk '{print $4}' | grep -oE ":[0-9]+$" | tr -d ':' | sort -n) | head -1)
SSH_PORT=$(comm -23 <(seq 2222 2322) <(ss -tln 2>/dev/null | awk '{print $4}' | grep -oE ":[0-9]+$" | tr -d ':' | sort -n) | head -1)

echo "VNC Port: $VNC_PORT"
echo "SSH Port: $SSH_PORT"

qemu-system-x86_64 \
  -name "$VM_NAME" \
  -machine type=q35,accel=kvm \
  -cpu host \
  -smp "$CORES" \
  -m "${MEMORY}M" \
  -drive file="$DISK_FILE",format=qcow2,if=virtio \
  $( [ -f "$SEED_FILE" ] && echo "-drive file=$SEED_FILE,format=raw,if=virtio" ) \
  -netdev user,id=net0,hostfwd=tcp::$SSH_PORT-:22 \
  -device virtio-net-pci,netdev=net0 \
  -vnc ":$((VNC_PORT - 5900))" \
  -daemonize

echo "VM started!"
echo "Connect via:"
echo "  VNC: localhost:$VNC_PORT"
echo "  SSH: ssh -p $SSH_PORT zynex@localhost (password: zynex123)"
EOF
    
    chmod +x "$vm_dir/start.sh"
    
    # Create stop script
    cat > "$vm_dir/stop.sh" << 'EOF'
#!/bin/bash
source config.sh

echo "Stopping VM: $VM_NAME"
pkill -f "qemu-system.*$VM_NAME"
sleep 2
echo "VM stopped"
EOF
    
    chmod +x "$vm_dir/stop.sh"
    
    print_status "SUCCESS" "QEMU VM created in: $vm_dir"
    print_status "INFO" "To start VM: cd $vm_dir && ./start.sh"
    print_status "INFO" "To stop VM: cd $vm_dir && ./stop.sh"
    
    return 0
}

# Function to create high-performance VM
create_high_performance_vm() {
    print_status "HEADER"
    print_status "INFO" "Creating Virtual Machine"
    print_status "FOOTER"
    
    local VM_NAME=""
    local OS_TYPE=""
    local MEMORY=""
    local CORES=""
    local DISK_SIZE=""
    local TEMPLATE=""
    
    # Get VM details
    while [ -z "$VM_NAME" ]; do
        read -p "$(print_status "INPUT" "Enter VM name: ")" VM_NAME
        if [ -z "$VM_NAME" ]; then
            print_status "ERROR" "VM name cannot be empty"
        fi
    done
    
    # Get VMID
    local VMID=$(get_next_vmid)
    print_status "INFO" "Assigned VM ID: $VMID"
    
    # OS Selection
    print_status "INFO" "Select Operating System:"
    echo "  1) Ubuntu 22.04 LTS (Jammy)"
    echo "  2) Ubuntu 24.04 LTS (Noble)"
    echo "  3) Debian 12 (Bookworm)"
    echo "  4) CentOS Stream 9"
    echo "  5) Custom/Other"
    
    while true; do
        read -p "$(print_status "INPUT" "Enter choice (1-5): ")" os_choice
        case $os_choice in
            1)
                OS_TYPE="ubuntu"
                TEMPLATE="https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img"
                break
                ;;
            2)
                OS_TYPE="ubuntu"
                TEMPLATE="https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
                break
                ;;
            3)
                OS_TYPE="debian"
                TEMPLATE="https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-generic-amd64.qcow2"
                break
                ;;
            4)
                OS_TYPE="centos"
                TEMPLATE="https://cloud.centos.org/centos/9-stream/x86_64/images/CentOS-Stream-GenericCloud-9-latest.x86_64.qcow2"
                break
                ;;
            5)
                OS_TYPE="other"
                read -p "$(print_status "INPUT" "Enter custom image URL (or press Enter for empty disk): ")" TEMPLATE
                break
                ;;
            *)
                print_status "ERROR" "Invalid selection"
                ;;
        esac
    done
    
    # Memory configuration
    while true; do
        read -p "$(print_status "INPUT" "Enter memory in MB (min 512, recommended 2048): ")" MEMORY
        if [[ "$MEMORY" =~ ^[0-9]+$ ]] && [ "$MEMORY" -ge 512 ]; then
            break
        else
            print_status "ERROR" "Invalid memory size"
        fi
    done
    
    # CPU configuration
    while true; do
        read -p "$(print_status "INPUT" "Enter number of CPU cores (min 1, recommended 2): ")" CORES
        if [[ "$CORES" =~ ^[0-9]+$ ]] && [ "$CORES" -ge 1 ]; then
            break
        else
            print_status "ERROR" "Invalid core count"
        fi
    done
    
    # Disk configuration
    while true; do
        read -p "$(print_status "INPUT" "Enter disk size (e.g., 20G): ")" DISK_SIZE
        if [[ "$DISK_SIZE" =~ ^[0-9]+[GgMm]$ ]]; then
            break
        else
            print_status "ERROR" "Invalid disk size format"
        fi
    done
    
    # Confirm creation
    print_status "HEADER"
    print_status "INFO" "VM Configuration Summary:"
    echo "  VM Name:      $VM_NAME"
    echo "  VM ID:        $VMID"
    echo "  OS Type:      $OS_TYPE"
    echo "  Memory:       ${MEMORY}MB"
    echo "  CPU Cores:    $CORES"
    echo "  Disk Size:    $DISK_SIZE"
    echo "  Template:     $( [ -n "$TEMPLATE" ] && basename "$TEMPLATE" || echo "Empty disk" )"
    print_status "FOOTER"
    
    read -p "$(print_status "INPUT" "Create this VM? (y/N): ")" -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_status "INFO" "VM creation cancelled"
        return 1
    fi
    
    # Create VM based on mode
    if [ "$ZYNEX_STANDALONE" = false ] && [ "$ZYNEX_NEED_SUDO" = false ]; then
        # Try Proxmox mode
        create_proxmox_vm "$VMID" "$VM_NAME" "$OS_TYPE" "$MEMORY" "$CORES" "$DISK_SIZE" "$TEMPLATE"
    else
        # Use QEMU mode
        create_qemu_vm "$VMID" "$VM_NAME" "$OS_TYPE" "$MEMORY" "$CORES" "$DISK_SIZE" "$TEMPLATE"
    fi
}

# Function to create Proxmox VM
create_proxmox_vm() {
    local vm_id=$1
    local vm_name=$2
    local os_type=$3
    local memory=$4
    local cores=$5
    local disk_size=$6
    local template=$7
    
    print_status "INFO" "Creating Proxmox VM $vm_id ($vm_name)..."
    
    # Check if we can run qm command
    if ! command -v qm &> /dev/null; then
        print_status "ERROR" "qm command not found. Switching to QEMU mode."
        create_qemu_vm "$vm_id" "$vm_name" "$os_type" "$memory" "$cores" "$disk_size" "$template"
        return
    fi
    
    # Try to create VM with qm
    if qm create "$vm_id" --name "$vm_name" --memory "$memory" --cores "$cores" --net0 virtio,bridge=vmbr0 2>/dev/null; then
        print_status "SUCCESS" "Proxmox VM $vm_id created successfully"
        
        # Add disk
        qm set "$vm_id" --scsi0 "local:$disk_size"
        
        # Download and import template if provided
        if [ -n "$template" ]; then
            print_status "INFO" "Downloading template..."
            local template_file="/tmp/$(basename "$template")"
            wget -q --show-progress -O "$template_file" "$template"
            
            if [ -f "$template_file" ]; then
                print_status "INFO" "Importing template..."
                qm importdisk "$vm_id" "$template_file" local
                rm -f "$template_file"
            fi
        fi
        
        # Save VM configuration
        save_vm_config "$vm_id" "$vm_name" "$os_type" "$memory" "$cores" "$disk_size" "$template"
        
        # Ask to start VM
        read -p "$(print_status "INPUT" "Start VM now? (y/N): ")" -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            qm start "$vm_id"
            print_status "SUCCESS" "VM $vm_id started"
        fi
        
        return 0
    else
        print_status "WARN" "Failed to create Proxmox VM. Falling back to QEMU mode."
        create_qemu_vm "$vm_id" "$vm_name" "$os_type" "$memory" "$cores" "$disk_size" "$template"
        return 1
    fi
}

# Function to save VM configuration
save_vm_config() {
    local vm_id=$1
    local vm_name=$2
    local os_type=$3
    local memory=$4
    local cores=$5
    local disk_size=$6
    local template=$7
    
    local config_file="$ZYNEX_VM_DIR/${vm_id}_${vm_name}.conf"
    
    cat > "$config_file" << EOF
# Zynex VE VM Configuration
# Generated: $(date)

VM_ID=$vm_id
VM_NAME=$vm_name
OS_TYPE=$os_type
MEMORY=$memory
CORES=$cores
DISK_SIZE=$disk_size
TEMPLATE=$template
CREATED=$(date)
STATUS=created
MODE=$([ "$ZYNEX_STANDALONE" = false ] && echo "proxmox" || echo "qemu")

# Connection Info
SSH_PORT=$(($vm_id % 10000 + 2222))
VNC_PORT=$((5900 + ($vm_id % 100)))

# Default credentials
USERNAME=zynex
PASSWORD=zynex123
EOF
    
    print_status "DEBUG" "VM configuration saved to $config_file"
}

# Function to list all VMs
list_vms() {
    print_status "HEADER"
    print_status "INFO" "Virtual Machines List"
    print_status "FOOTER"
    
    local vm_count=0
    
    # List Proxmox VMs
    if [ "$ZYNEX_STANDALONE" = false ] && command -v qm &> /dev/null; then
        print_status "INFO" "Proxmox VMs:"
        qm list 2>/dev/null || print_status "WARN" "Cannot list Proxmox VMs"
        echo
    fi
    
    # List Zynex VMs
    print_status "INFO" "Zynex VMs:"
    if ls "$ZYNEX_VM_DIR"/*.conf 2>/dev/null > /dev/null; then
        for config in "$ZYNEX_VM_DIR"/*.conf; do
            local vm_id=$(grep "^VM_ID=" "$config" | cut -d'=' -f2)
            local vm_name=$(grep "^VM_NAME=" "$config" | cut -d'=' -f2)
            local vm_status=$(grep "^STATUS=" "$config" | cut -d'=' -f2)
            local vm_mode=$(grep "^MODE=" "$config" | cut -d'=' -f2)
            printf "  %-6s %-20s %-10s %s\n" "$vm_id" "$vm_name" "$vm_status" "$vm_mode"
            ((vm_count++))
        done
    else
        print_status "INFO" "No Zynex VMs found"
    fi
    
    # List QEMU VMs in directories
    print_status "INFO" "QEMU VM Directories:"
    for dir in "$ZYNEX_VM_DIR"/*/; do
        if [ -d "$dir" ] && [ -f "$dir/config.sh" ]; then
            local vm_id=$(basename "$dir")
            source "$dir/config.sh" 2>/dev/null
            printf "  %-6s %-20s %-10s %s\n" "$VM_ID" "$VM_NAME" "qemu" "$dir"
            ((vm_count++))
        fi
    done
    
    if [ "$vm_count" -eq 0 ]; then
        print_status "INFO" "No virtual machines found"
    else
        print_status "INFO" "Total VMs found: $vm_count"
    fi
}

# Function to start a VM
start_vm() {
    local vm_id=$1
    
    # Check if it's a Zynex VM directory
    local vm_dir="$ZYNEX_VM_DIR/$vm_id"
    if [ -d "$vm_dir" ] && [ -f "$vm_dir/start.sh" ]; then
        print_status "INFO" "Starting QEMU VM from directory: $vm_dir"
        cd "$vm_dir" && ./start.sh
        return
    fi
    
    # Check if it's a Proxmox VM
    if [ "$ZYNEX_STANDALONE" = false ] && command -v qm &> /dev/null; then
        print_status "INFO" "Attempting to start Proxmox VM $vm_id"
        if qm start "$vm_id" 2>/dev/null; then
            print_status "SUCCESS" "Proxmox VM $vm_id started"
        else
            print_status "ERROR" "Failed to start VM $vm_id"
        fi
        return
    fi
    
    print_status "ERROR" "VM $vm_id not found or cannot be started"
}

# Function to stop a VM
stop_vm() {
    local vm_id=$1
    
    # Check if it's a Zynex VM directory
    local vm_dir="$ZYNEX_VM_DIR/$vm_id"
    if [ -d "$vm_dir" ] && [ -f "$vm_dir/stop.sh" ]; then
        print_status "INFO" "Stopping QEMU VM from directory: $vm_dir"
        cd "$vm_dir" && ./stop.sh
        return
    fi
    
    # Check if it's a Proxmox VM
    if [ "$ZYNEX_STANDALONE" = false ] && command -v qm &> /dev/null; then
        print_status "INFO" "Attempting to stop Proxmox VM $vm_id"
        if qm stop "$vm_id" 2>/dev/null; then
            print_status "SUCCESS" "Proxmox VM $vm_id stopped"
        else
            print_status "ERROR" "Failed to stop VM $vm_id"
        fi
        return
    fi
    
    # Try to kill QEMU process
    pkill -f "qemu.*$vm_id"
    print_status "INFO" "Sent stop signal to VM $vm_id"
}

# Function to delete a VM
delete_vm() {
    local vm_id=$1
    
    print_status "WARN" "This will delete VM $vm_id and all its data!"
    read -p "$(print_status "INPUT" "Are you sure? (y/N): ")" -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_status "INFO" "Deletion cancelled"
        return
    fi
    
    # Stop VM first
    stop_vm "$vm_id"
    sleep 2
    
    # Delete Zynex VM directory
    local vm_dir="$ZYNEX_VM_DIR/$vm_id"
    if [ -d "$vm_dir" ]; then
        rm -rf "$vm_dir"
        print_status "SUCCESS" "Deleted VM directory: $vm_dir"
    fi
    
    # Delete Zynex VM config
    rm -f "$ZYNEX_VM_DIR/${vm_id}_"*.conf
    
    # Delete Proxmox VM
    if [ "$ZYNEX_STANDALONE" = false ] && command -v qm &> /dev/null; then
        qm destroy "$vm_id" 2>/dev/null && print_status "SUCCESS" "Deleted Proxmox VM $vm_id"
    fi
    
    print_status "SUCCESS" "VM $vm_id deleted"
}

# Function to backup VM
backup_vm() {
    local vm_id=$1
    
    print_status "INFO" "Creating backup of VM $vm_id..."
    
    local backup_dir="$ZYNEX_BACKUP_DIR/$vm_id"
    mkdir -p "$backup_dir"
    
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local backup_file="$backup_dir/vm_${vm_id}_${timestamp}.tar.gz"
    
    # Backup Zynex VM directory
    local vm_dir="$ZYNEX_VM_DIR/$vm_id"
    if [ -d "$vm_dir" ]; then
        tar -czf "$backup_file" -C "$ZYNEX_VM_DIR" "$vm_id"
        print_status "SUCCESS" "Backup created: $backup_file"
        
        # Cleanup old backups
        find "$backup_dir" -name "*.tar.gz" -mtime +$BACKUP_RETENTION -delete
    else
        print_status "ERROR" "VM directory not found: $vm_dir"
    fi
}

# Function to monitor system
monitor_system() {
    print_status "HEADER"
    print_status "INFO" "System Monitoring"
    print_status "FOOTER"
    
    echo -e "${BOLD}System Information:${NC}"
    echo "  Hostname: $(hostname)"
    echo "  Uptime: $(uptime -p)"
    echo "  Load: $(uptime | awk -F'load average:' '{print $2}')"
    echo ""
    
    echo -e "${BOLD}Memory Usage:${NC}"
    free -h | awk '
        /^Mem:/ {printf "  Total: %s, Used: %s, Free: %s\n", $2, $3, $4}
        /^Swap:/ {printf "  Swap Total: %s, Used: %s\n", $2, $3}
    '
    echo ""
    
    echo -e "${BOLD}Disk Usage:${NC}"
    df -h "$HOME" "$ZYNEX_HOME" 2>/dev/null | awk '
        NR==1 {print "  " $0}
        NR>1 {printf "  %-20s %-10s %-10s %-10s %s\n", $1, $2, $3, $4, $6}
    '
    echo ""
    
    echo -e "${BOLD}Running VMs:${NC}"
    local running_vms=$(pgrep -c qemu-system)
    echo "  QEMU VMs running: $running_vms"
    
    if [ "$ZYNEX_STANDALONE" = false ] && command -v qm &> /dev/null; then
        local proxmox_running=$(qm list 2>/dev/null | grep running | wc -l)
        echo "  Proxmox VMs running: $proxmox_running"
    fi
}

# Function to show system information
show_system_info() {
    print_status "HEADER"
    print_status "INFO" "Zynex VE System Information"
    print_status "FOOTER"
    
    echo -e "${BOLD}Zynex VE:${NC}"
    echo "  Version: $ZYNEX_VERSION"
    echo "  Mode: $([ "$IS_ROOT" = true ] && echo "Root" || echo "User")"
    echo "  Home: $ZYNEX_HOME"
    echo "  Standalone: $([ "$ZYNEX_STANDALONE" = true ] && echo "Yes" || echo "No")"
    echo ""
    
    echo -e "${BOLD}System:${NC}"
    echo "  OS: $(lsb_release -ds 2>/dev/null || cat /etc/os-release | grep PRETTY_NAME | cut -d'"' -f2)"
    echo "  Kernel: $(uname -r)"
    echo "  Architecture: $(uname -m)"
    echo ""
    
    echo -e "${BOLD}CPU:${NC}"
    echo "  Cores: $(nproc)"
    echo "  Model: $(grep -m1 "model name" /proc/cpuinfo | cut -d':' -f2 | xargs)"
    echo ""
    
    echo -e "${BOLD}Directories:${NC}"
    echo "  Config: $ZYNEX_CONFIG_DIR"
    echo "  VMs: $ZYNEX_VM_DIR"
    echo "  Logs: $ZYNEX_LOG_DIR"
    echo "  Backups: $ZYNEX_BACKUP_DIR"
    echo "  Templates: $ZYNEX_TEMPLATE_DIR"
}

# Function to edit settings
edit_settings() {
    print_status "HEADER"
    print_status "INFO" "Zynex VE Settings"
    print_status "FOOTER"
    
    echo "Current Settings:"
    echo "  1) Auto Backup: $AUTO_BACKUP"
    echo "  2) Backup Retention: $BACKUP_RETENTION days"
    echo "  3) High Performance Mode: $HIGH_PERFORMANCE_MODE"
    echo "  4) Default Storage: $DEFAULT_STORAGE"
    echo "  5) View Configuration"
    echo "  6) Edit Configuration"
    echo "  0) Back"
    echo
    
    read -p "$(print_status "INPUT" "Choose option: ")" setting_choice
    
    case $setting_choice in
        1)
            toggle_setting "auto_backup"
            ;;
        2)
            read -p "$(print_status "INPUT" "Enter backup retention days: ")" new_retention
            if [[ "$new_retention" =~ ^[0-9]+$ ]]; then
                sed -i "s/^backup_retention_days=.*/backup_retention_days=$new_retention/" "$ZYNEX_CONFIG_DIR/zynex.conf"
                BACKUP_RETENTION=$new_retention
                print_status "SUCCESS" "Backup retention updated to $new_retention days"
            fi
            ;;
        3)
            toggle_setting "high_performance_mode"
            ;;
        4)
            read -p "$(print_status "INPUT" "Enter default storage: ")" new_storage
            sed -i "s/^default_storage=.*/default_storage=$new_storage/" "$ZYNEX_CONFIG_DIR/zynex.conf"
            DEFAULT_STORAGE=$new_storage
            print_status "SUCCESS" "Default storage updated to $new_storage"
            ;;
        5)
            echo ""
            cat "$ZYNEX_CONFIG_DIR/zynex.conf"
            echo ""
            ;;
        6)
            if command -v nano &> /dev/null; then
                nano "$ZYNEX_CONFIG_DIR/zynex.conf"
            elif command -v vim &> /dev/null; then
                vim "$ZYNEX_CONFIG_DIR/zynex.conf"
            else
                vi "$ZYNEX_CONFIG_DIR/zynex.conf"
            fi
            source_config
            ;;
        0)
            return
            ;;
        *)
            print_status "ERROR" "Invalid selection"
            ;;
    esac
}

# Function to toggle settings
toggle_setting() {
    local setting=$1
    local current_value=$(grep -E "^$setting=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2)
    local new_value=""
    
    if [ "$current_value" = "true" ]; then
        new_value="false"
    else
        new_value="true"
    fi
    
    sed -i "s/^$setting=.*/$setting=$new_value/" "$ZYNEX_CONFIG_DIR/zynex.conf"
    
    # Update variable
    case $setting in
        "auto_backup") AUTO_BACKUP=$new_value ;;
        "high_performance_mode") HIGH_PERFORMANCE_MODE=$new_value ;;
    esac
    
    print_status "SUCCESS" "$setting set to $new_value"
}

# Function to show help
show_help() {
    print_status "HEADER"
    print_status "INFO" "Zynex VE Help"
    print_status "FOOTER"
    
    cat << EOF
Zynex VE - Virtual Machine Manager v$ZYNEX_VERSION

USAGE:
  This script provides an easy way to create and manage virtual machines.

MAIN FEATURES:
  1. Create VM - Create new virtual machines with various OS templates
  2. List VMs - Show all available virtual machines
  3. Start/Stop VM - Control VM power state
  4. Delete VM - Remove VM and its data
  5. Backup VM - Create backups of VMs
  6. Monitor - View system resource usage
  7. System Info - Display system information
  8. Settings - Configure Zynex VE
  9. Help - Show this help message

MODES:
  • Proxmox Mode - Integrates with Proxmox VE (if available)
  • QEMU Mode - Uses local QEMU/KVM (no Proxmox required)
  • User Mode - Runs without root privileges

DEFAULT CREDENTIALS:
  Username: zynex
  Password: zynex123

QUICK START:
  1. Run the script
  2. Select "Create VM"
  3. Choose OS template
  4. Configure resources
  5. Start and connect to your VM

CONNECTION:
  • VNC: Connect via VNC viewer to localhost:590X
  • SSH: ssh -p 22XX zynex@localhost

DIRECTORIES:
  Config: $ZYNEX_CONFIG_DIR
  VMs: $ZYNEX_VM_DIR
  Logs: $ZYNEX_LOG_DIR
  Backups: $ZYNEX_BACKUP_DIR

TROUBLESHOOTING:
  • Ensure KVM is enabled in BIOS
  • Check /var/log/zynex/zynex.log for errors
  • Verify network connectivity for template downloads
  • Make sure you have sufficient disk space

SUPPORT:
  For issues and feature requests, please check the documentation.
EOF
}

# Function to show main menu
main_menu() {
    while true; do
        display_header
        
        echo -e "${BOLD}${CYAN}Main Menu:${NC}"
        echo "  1) Create Virtual Machine"
        echo "  2) List All VMs"
        echo "  3) Start VM"
        echo "  4) Stop VM"
        echo "  5) Delete VM"
        echo "  6) Backup VM"
        echo "  7) System Monitor"
        echo "  8) System Information"
        echo "  9) Settings"
        echo "  10) Help"
        echo "  0) Exit"
        echo
        
        read -p "$(print_status "INPUT" "Enter your choice (0-10): ")" choice
        
        case $choice in
            1)
                create_high_performance_vm
                ;;
            2)
                list_vms
                ;;
            3)
                read -p "$(print_status "INPUT" "Enter VM ID to start: ")" vm_id
                if [[ "$vm_id" =~ ^[0-9]+$ ]]; then
                    start_vm "$vm_id"
                else
                    print_status "ERROR" "Invalid VM ID"
                fi
                ;;
            4)
                read -p "$(print_status "INPUT" "Enter VM ID to stop: ")" vm_id
                if [[ "$vm_id" =~ ^[0-9]+$ ]]; then
                    stop_vm "$vm_id"
                else
                    print_status "ERROR" "Invalid VM ID"
                fi
                ;;
            5)
                read -p "$(print_status "INPUT" "Enter VM ID to delete: ")" vm_id
                if [[ "$vm_id" =~ ^[0-9]+$ ]]; then
                    delete_vm "$vm_id"
                else
                    print_status "ERROR" "Invalid VM ID"
                fi
                ;;
            6)
                read -p "$(print_status "INPUT" "Enter VM ID to backup: ")" vm_id
                if [[ "$vm_id" =~ ^[0-9]+$ ]]; then
                    backup_vm "$vm_id"
                else
                    print_status "ERROR" "Invalid VM ID"
                fi
                ;;
            7)
                monitor_system
                ;;
            8)
                show_system_info
                ;;
            9)
                edit_settings
                ;;
            10)
                show_help
                ;;
            0)
                print_status "INFO" "Thank you for using Zynex VE!"
                exit 0
                ;;
            *)
                print_status "ERROR" "Invalid option"
                ;;
        esac
        
        echo
        read -p "$(print_status "INPUT" "Press Enter to continue...")"
    done
}

# Main execution
main() {
    # Initialize environment
    init_zynex_environment
    
    # Check dependencies
    check_dependencies
    
    # Show welcome message
    print_status "SUCCESS" "Zynex VE $ZYNEX_VERSION initialized successfully"
    
    # Start main menu
    main_menu
}

# Cleanup function
cleanup() {
    print_status "INFO" "Cleaning up..."
    # Add any cleanup tasks here
}

# Set trap for cleanup
trap cleanup EXIT INT TERM

# Run main function
main "$@"
