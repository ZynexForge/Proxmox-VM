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

# Zynex VE Configuration
ZYNEX_VERSION="3.0.0"
ZYNEX_CONFIG_DIR="/etc/zynex"
ZYNEX_VM_DIR="/var/lib/zynex/vms"
ZYNEX_TEMPLATE_DIR="/var/lib/zynex/templates"
ZYNEX_BACKUP_DIR="/var/lib/zynex/backups"
ZYNEX_LOG_DIR="/var/log/zynex"
ZYNEX_CACHE_DIR="/var/cache/zynex"

# Proxmox specific paths
PROXMOX_CONFIG_DIR="/etc/pve"
QEMU_CONF_DIR="/etc/qemu-server"
VZDUMB_CONF_DIR="/etc/vzdump"

# Function to display Zynex VE header
display_header() {
    clear
    cat << "EOF"

███████╗██╗   ██╗███╗   ██╗███████╗██╗  ██╗    ██╗   ██╗███████╗
╚══███╔╝╚██╗ ██╔╝████╗  ██║██╔════╝╚██╗██╔╝    ██║   ██║██╔════╝
  ███╔╝  ╚████╔╝ ██╔██╗ ██║█████╗   ╚███╔╝     ██║   ██║█████╗  
 ███╔╝    ╚██╔╝  ██║╚██╗██║██╔══╝   ██╔██╗     ╚██╗ ██╔╝██╔══╝  
███████╗   ██║   ██║ ╚████║███████╗██╔╝ ██╗     ╚████╔╝ ███████╗
╚══════╝   ╚═╝   ╚═╝  ╚═══╝╚══════╝╚═╝  ╚═╝      ╚═══╝  ╚══════╝
                                                                 
   ╔═══════════════════════════════════════════════════════╗
   ║  P R O X M O X   V E   P O W E R   M A N A G E R      ║
   ║  Version 3.0.0 | Enterprise Virtualization Suite      ║
   ╚═══════════════════════════════════════════════════════╝
EOF
    echo
}

# Function for colored output with timestamps
print_status() {
    local type=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    case $type in
        "INFO") echo -e "${CYAN}[$timestamp]${NC} ${BLUE}[INFO]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" ;;
        "WARN") echo -e "${CYAN}[$timestamp]${NC} ${YELLOW}[WARN]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" ;;
        "ERROR") echo -e "${CYAN}[$timestamp]${NC} ${RED}[ERROR]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" ;;
        "SUCCESS") echo -e "${CYAN}[$timestamp]${NC} ${GREEN}[SUCCESS]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" ;;
        "DEBUG") echo -e "${CYAN}[$timestamp]${NC} ${PURPLE}[DEBUG]${NC} $message" | tee -a "$ZYNEX_LOG_DIR/zynex-debug.log" ;;
        "HEADER") echo -e "\n${BOLD}${CYAN}╔═══════════════════════════════════════════════════════╗${NC}" ;;
        "FOOTER") echo -e "${BOLD}${CYAN}╚═══════════════════════════════════════════════════════╝${NC}" ;;
        *) echo -e "${CYAN}[$timestamp]${NC} [$type] $message" | tee -a "$ZYNEX_LOG_DIR/zynex.log" ;;
    esac
}

# Function to check and initialize Zynex VE environment
init_zynex_environment() {
    print_status "INFO" "Initializing Zynex VE environment..."
    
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

[DEFAULT]
auto_backup=true
backup_retention_days=7
enable_monitoring=true
default_storage=local
high_performance_mode=true
enable_ha=false
notification_email=
log_level=INFO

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
EOF
        print_status "SUCCESS" "Configuration file created"
    fi
    
    # Check if running on Proxmox VE
    if [ ! -d "$PROXMOX_CONFIG_DIR" ]; then
        print_status "WARN" "Proxmox VE not detected. Running in standalone mode."
        export ZYNEX_STANDALONE=true
    else
        export ZYNEX_STANDALONE=false
        print_status "SUCCESS" "Proxmox VE integration enabled"
    fi
    
    # Load configuration
    source_config
}

# Function to load configuration
source_config() {
    if [ -f "$ZYNEX_CONFIG_DIR/zynex.conf" ]; then
        # Parse configuration
        AUTO_BACKUP=$(grep -E "^auto_backup=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2)
        BACKUP_RETENTION=$(grep -E "^backup_retention_days=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2)
        HIGH_PERFORMANCE_MODE=$(grep -E "^high_performance_mode=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2)
        DEFAULT_STORAGE=$(grep -E "^default_storage=" "$ZYNEX_CONFIG_DIR/zynex.conf" | cut -d'=' -f2)
        
        print_status "DEBUG" "Configuration loaded: Performance Mode=$HIGH_PERFORMANCE_MODE"
    fi
}

# Function to check dependencies
check_dependencies() {
    print_status "INFO" "Checking system dependencies..."
    
    local deps=("qm" "pvesm" "pveversion" "wget" "curl" "jq" "xmlstarlet")
    local missing_deps=()
    
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &> /dev/null; then
            missing_deps+=("$dep")
        fi
    done
    
    if [ ${#missing_deps[@]} -ne 0 ]; then
        print_status "ERROR" "Missing dependencies: ${missing_deps[*]}"
        
        if [ "$ZYNEX_STANDALONE" = false ]; then
            print_status "INFO" "On Proxmox VE, install missing packages:"
            for dep in "${missing_deps[@]}"; do
                case $dep in
                    "jq"|"xmlstarlet"|"wget"|"curl")
                        print_status "INFO" "  apt install $dep"
                        ;;
                esac
            done
        else
            print_status "INFO" "Install required packages: apt install ${missing_deps[*]}"
        fi
        exit 1
    fi
    
    print_status "SUCCESS" "All dependencies satisfied"
}

# Function to get next available VMID
get_next_vmid() {
    if [ "$ZYNEX_STANDALONE" = false ]; then
        local last_vmid=$(qm list | tail -n +2 | awk '{print $1}' | sort -n | tail -1)
        local next_vmid=$((last_vmid + 1))
        
        # Ensure VMID is between 100 and 999999
        if [ "$next_vmid" -lt 100 ]; then
            next_vmid=100
        fi
        
        echo "$next_vmid"
    else
        # Standalone mode - use local counter
        local counter_file="$ZYNEX_CONFIG_DIR/vmid_counter"
        if [ ! -f "$counter_file" ]; then
            echo "100" > "$counter_file"
        fi
        
        local next_vmid=$(cat "$counter_file")
        echo $((next_vmid + 1)) > "$counter_file"
        echo "$next_vmid"
    fi
}

# Function to create high-performance VM
create_high_performance_vm() {
    print_status "HEADER"
    print_status "INFO" "Creating High-Performance Virtual Machine"
    print_status "FOOTER"
    
    local VM_NAME=""
    local VMID=""
    local OS_TYPE=""
    local MEMORY=""
    local CORES=""
    local STORAGE=""
    local DISK_SIZE=""
    local NETWORK_TYPE=""
    local VLAN_ID=""
    local TEMPLATE=""
    
    # Get VM details
    while [ -z "$VM_NAME" ]; do
        read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter VM name: ")" VM_NAME
        if [ -z "$VM_NAME" ]; then
            print_status "ERROR" "VM name cannot be empty"
        fi
    done
    
    # Get VMID
    VMID=$(get_next_vmid)
    print_status "INFO" "Assigned VM ID: $VMID"
    
    # OS Selection
    print_status "INFO" "Select Operating System:"
    local os_options=("Linux" "Windows" "BSD" "Other")
    select os in "${os_options[@]}"; do
        case $os in
            "Linux") OS_TYPE="linux"; break ;;
            "Windows") OS_TYPE="windows"; break ;;
            "BSD") OS_TYPE="bsd"; break ;;
            "Other") OS_TYPE="other"; break ;;
            *) print_status "ERROR" "Invalid selection" ;;
        esac
    done
    
    # Memory configuration
    while true; do
        read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter memory in MB (min 512, recommended 2048): ")" MEMORY
        if [[ "$MEMORY" =~ ^[0-9]+$ ]] && [ "$MEMORY" -ge 512 ]; then
            break
        else
            print_status "ERROR" "Invalid memory size"
        fi
    done
    
    # CPU configuration
    while true; do
        read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter number of CPU cores (min 1, recommended 2): ")" CORES
        if [[ "$CORES" =~ ^[0-9]+$ ]] && [ "$CORES" -ge 1 ]; then
            break
        else
            print_status "ERROR" "Invalid core count"
        fi
    done
    
    # Disk configuration
    print_status "INFO" "Select storage type:"
    local storage_options=("Local" "LVM-Thin" "NFS" "Ceph" "ZFS")
    select storage in "${storage_options[@]}"; do
        case $storage in
            "Local") STORAGE="local"; break ;;
            "LVM-Thin") STORAGE="local-lvm"; break ;;
            "NFS") STORAGE="nfs"; break ;;
            "Ceph") STORAGE="ceph"; break ;;
            "ZFS") STORAGE="zfspool"; break ;;
            *) print_status "ERROR" "Invalid selection" ;;
        esac
    done
    
    while true; do
        read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter disk size (e.g., 32G): ")" DISK_SIZE
        if [[ "$DISK_SIZE" =~ ^[0-9]+[GgMm]$ ]]; then
            break
        else
            print_status "ERROR" "Invalid disk size format"
        fi
    done
    
    # Network configuration
    print_status "INFO" "Select network type:"
    local net_options=("VirtIO (Recommended)" "E1000" "VMXNET3" "rtl8139")
    select net in "${net_options[@]}"; do
        case $net in
            "VirtIO (Recommended)") NETWORK_TYPE="virtio"; break ;;
            "E1000") NETWORK_TYPE="e1000"; break ;;
            "VMXNET3") NETWORK_TYPE="vmxnet3"; break ;;
            "rtl8139") NETWORK_TYPE="rtl8139"; break ;;
            *) print_status "ERROR" "Invalid selection" ;;
        esac
    done
    
    read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter VLAN ID (press Enter for none): ")" VLAN_ID
    
    # Template selection
    if [ "$ZYNEX_STANDALONE" = false ]; then
        print_status "INFO" "Available templates:"
        pveam list local | grep -E "(ubuntu|debian|centos|alma|rocky)" | head -10
        
        read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter template name or URL (press Enter for none): ")" TEMPLATE
    fi
    
    # Confirm creation
    print_status "HEADER"
    print_status "INFO" "VM Configuration Summary:"
    echo "  VM Name:      $VM_NAME"
    echo "  VM ID:        $VMID"
    echo "  OS Type:      $OS_TYPE"
    echo "  Memory:       ${MEMORY}MB"
    echo "  CPU Cores:    $CORES"
    echo "  Storage:      $STORAGE"
    echo "  Disk Size:    $DISK_SIZE"
    echo "  Network:      $NETWORK_TYPE"
    echo "  VLAN:         ${VLAN_ID:-None}"
    echo "  Template:     ${TEMPLATE:-None}"
    print_status "FOOTER"
    
    read -p "$(echo -e "${YELLOW}[CONFIRM]${NC} Create this VM? (y/N): ")" -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_status "INFO" "VM creation cancelled"
        return 1
    fi
    
    # Create VM
    create_proxmox_vm "$VMID" "$VM_NAME" "$OS_TYPE" "$MEMORY" "$CORES" "$STORAGE" "$DISK_SIZE" "$NETWORK_TYPE" "$VLAN_ID" "$TEMPLATE"
}

# Function to create Proxmox VM
create_proxmox_vm() {
    local vm_id=$1
    local vm_name=$2
    local os_type=$3
    local memory=$4
    local cores=$5
    local storage=$6
    local disk_size=$7
    local network_type=$8
    local vlan_id=$9
    local template=${10}
    
    print_status "INFO" "Creating VM $vm_id ($vm_name)..."
    
    if [ "$ZYNEX_STANDALONE" = false ]; then
        # Proxmox mode
        local qm_cmd=("qm" "create" "$vm_id")
        
        # Basic configuration
        qm_cmd+=("--name" "$vm_name")
        qm_cmd+=("--memory" "$memory")
        qm_cmd+=("--cores" "$cores")
        qm_cmd+=("--net0" "$network_type,bridge=vmbr0")
        
        # Add VLAN if specified
        if [ -n "$vlan_id" ]; then
            qm_cmd+=("--net0" "$network_type,bridge=vmbr0,tag=$vlan_id")
        fi
        
        # Add disk
        qm_cmd+=("--scsihw" "virtio-scsi-pci")
        qm_cmd+=("--scsi0" "$storage:$disk_size")
        
        # OS specific settings
        case $os_type in
            "linux")
                qm_cmd+=("--ostype" "l26")
                qm_cmd+=("--boot" "order=scsi0")
                ;;
            "windows")
                qm_cmd+=("--ostype" "win10")
                qm_cmd+=("--boot" "order=ide2")
                qm_cmd+=("--ide2" "$storage:cloudinit")
                ;;
            *)
                qm_cmd+=("--ostype" "other")
                ;;
        esac
        
        # High-performance optimizations
        if [ "$HIGH_PERFORMANCE_MODE" = "true" ]; then
            qm_cmd+=("--cpu" "host")
            qm_cmd+=("--machine" "q35")
            qm_cmd+=("--args" "-enable-kvm -cpu host,+x2apic")
            qm_cmd+=("--numa" "1")
            qm_cmd+=("--balloon" "0")
        fi
        
        # Execute command
        if "${qm_cmd[@]}"; then
            print_status "SUCCESS" "VM $vm_id created successfully"
            
            # Import template if specified
            if [ -n "$template" ]; then
                import_template "$vm_id" "$template"
            fi
            
            # Save VM configuration
            save_vm_config "$vm_id" "$vm_name" "$os_type" "$memory" "$cores" "$storage" \
                          "$disk_size" "$network_type" "$vlan_id" "$template"
            
            # Start VM if requested
            read -p "$(echo -e "${BLUE}[INPUT]${NC} Start VM now? (y/N): ")" -n 1 -r
            echo
            if [[ $REPLY =~ ^[Yy]$ ]]; then
                start_vm "$vm_id"
            fi
            
            return 0
        else
            print_status "ERROR" "Failed to create VM"
            return 1
        fi
    else
        # Standalone mode - simulate VM creation
        print_status "WARN" "Standalone mode: Simulating VM creation"
        
        # Create configuration file
        local vm_config_file="$ZYNEX_VM_DIR/$vm_id.conf"
        cat > "$vm_config_file" << EOF
# Zynex VE VM Configuration
VMID=$vm_id
NAME=$vm_name
OSTYPE=$os_type
MEMORY=$memory
CORES=$cores
STORAGE=$storage
DISK_SIZE=$disk_size
NETWORK=$network_type
VLAN=${vlan_id:-none}
TEMPLATE=${template:-none}
STATUS=stopped
CREATED=$(date)
UPDATED=$(date)
EOF
        
        print_status "SUCCESS" "VM configuration saved to $vm_config_file"
        save_vm_config "$vm_id" "$vm_name" "$os_type" "$memory" "$cores" "$storage" \
                      "$disk_size" "$network_type" "$vlan_id" "$template"
        
        return 0
    fi
}

# Function to import template
import_template() {
    local vm_id=$1
    local template=$2
    
    print_status "INFO" "Importing template: $template"
    
    if [[ "$template" =~ ^http ]]; then
        # Download template
        local template_file="${template##*/}"
        local template_path="/tmp/$template_file"
        
        print_status "INFO" "Downloading template from $template"
        if wget -q --show-progress "$template" -O "$template_path"; then
            print_status "SUCCESS" "Template downloaded"
            
            # Import to Proxmox
            if pveam import "$template_path" local; then
                # Attach to VM
                qm set "$vm_id" --ide2 "local:cloudinit"
                print_status "SUCCESS" "Template imported and attached"
            else
                print_status "ERROR" "Failed to import template"
            fi
        else
            print_status "ERROR" "Failed to download template"
        fi
    else
        # Use local template
        qm set "$vm_id" --ide2 "local:cloudinit"
        print_status "SUCCESS" "Local template attached"
    fi
}

# Function to save VM configuration
save_vm_config() {
    local vm_id=$1
    local vm_name=$2
    local os_type=$3
    local memory=$4
    local cores=$5
    local storage=$6
    local disk_size=$7
    local network_type=$8
    local vlan_id=$9
    local template=${10}
    
    local config_file="$ZYNEX_VM_DIR/${vm_id}_${vm_name}.conf"
    
    cat > "$config_file" << EOF
# Zynex VE VM Configuration
# Generated: $(date)

[VM]
ID=$vm_id
NAME=$vm_name
TYPE=high-performance
OS=$os_type
STATUS=created
CREATED=$(date '+%Y-%m-%d %H:%M:%S')
UPDATED=$(date '+%Y-%m-%d %H:%M:%S')

[RESOURCES]
MEMORY=${memory}MB
CORES=$cores
DISK=${disk_size}
STORAGE=$storage

[NETWORK]
TYPE=$network_type
VLAN=${vlan_id:-none}
BRIDGE=vmbr0
MAC=$(generate_mac_address)

[PERFORMANCE]
CPU_TYPE=host
ENABLE_KVM=true
MACHINE_TYPE=q35
NUMA_ENABLED=true
BALLOONING=false

[TEMPLATE]
SOURCE=${template:-none}
IMPORTED=true

[BACKUP]
ENABLED=true
SCHEDULE=daily
RETENTION=7
LAST_BACKUP=none
EOF
    
    print_status "DEBUG" "VM configuration saved to $config_file"
}

# Function to generate MAC address
generate_mac_address() {
    printf '52:54:%02x:%02x:%02x:%02x\n' \
        $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256))
}

# Function to start VM
start_vm() {
    local vm_id=$1
    
    print_status "INFO" "Starting VM $vm_id..."
    
    if [ "$ZYNEX_STANDALONE" = false ]; then
        if qm start "$vm_id"; then
            print_status "SUCCESS" "VM $vm_id started"
            
            # Get VM IP address
            sleep 3
            local vm_ip=$(qm guest exec "$vm_id" -- hostname -I 2>/dev/null | awk '{print $1}' || echo "unknown")
            print_status "INFO" "VM IP Address: $vm_ip"
        else
            print_status "ERROR" "Failed to start VM $vm_id"
        fi
    else
        print_status "WARN" "Standalone mode: Simulating VM start"
        print_status "INFO" "VM $vm_id would be started with Proxmox"
    fi
}

# Function to list all VMs
list_vms() {
    print_status "HEADER"
    print_status "INFO" "Virtual Machines List"
    print_status "FOOTER"
    
    if [ "$ZYNEX_STANDALONE" = false ]; then
        # Proxmox mode
        qm list | head -20
    else
        # Standalone mode
        if ls "$ZYNEX_VM_DIR"/*.conf 2>/dev/null; then
            for config in "$ZYNEX_VM_DIR"/*.conf; do
                local vm_id=$(grep "^ID=" "$config" | cut -d'=' -f2)
                local vm_name=$(grep "^NAME=" "$config" | cut -d'=' -f2)
                local vm_status=$(grep "^STATUS=" "$config" | cut -d'=' -f2)
                echo "  $vm_id  $vm_name  $vm_status"
            done
        else
            print_status "INFO" "No VMs found"
        fi
    fi
}

# Function to backup VM
backup_vm() {
    local vm_id=$1
    
    print_status "INFO" "Creating backup of VM $vm_id..."
    
    if [ "$ZYNEX_STANDALONE" = false ]; then
        local backup_file="$ZYNEX_BACKUP_DIR/vzdump-qemu-$vm_id-$(date +%Y%m%d_%H%M%S).vma"
        
        if vzdump "$vm_id" --compress lzo --mode snapshot --storage local --dumpdir "$ZYNEX_BACKUP_DIR"; then
            print_status "SUCCESS" "Backup created: $backup_file"
            
            # Cleanup old backups
            cleanup_old_backups
        else
            print_status "ERROR" "Backup failed"
        fi
    else
        print_status "WARN" "Standalone mode: Backup simulation"
        local backup_file="$ZYNEX_BACKUP_DIR/vm-$vm_id-$(date +%Y%m%d_%H%M%S).tar.gz"
        touch "$backup_file"
        print_status "INFO" "Simulated backup: $backup_file"
    fi
}

# Function to cleanup old backups
cleanup_old_backups() {
    if [ -n "$BACKUP_RETENTION" ]; then
        print_status "INFO" "Cleaning up backups older than $BACKUP_RETENTION days"
        find "$ZYNEX_BACKUP_DIR" -name "*.vma*" -mtime +"$BACKUP_RETENTION" -delete
        find "$ZYNEX_BACKUP_DIR" -name "*.tar.gz" -mtime +"$BACKUP_RETENTION" -delete
    fi
}

# Function to monitor VMs
monitor_vms() {
    print_status "HEADER"
    print_status "INFO" "VM Monitoring Dashboard"
    print_status "FOOTER"
    
    if [ "$ZYNEX_STANDALONE" = false ]; then
        # Get Proxmox cluster status
        echo "Proxmox Cluster Status:"
        pvecm status 2>/dev/null || echo "  Standalone node"
        echo
        
        # Get resource usage
        echo "Resource Usage:"
        echo "  Memory: $(free -h | awk '/^Mem:/ {print $3 "/" $2}')"
        echo "  CPU Load: $(uptime | awk -F'load average:' '{print $2}')"
        echo "  Disk Space: $(df -h /var/lib/vz | tail -1 | awk '{print $3 "/" $2}')"
        echo
        
        # List running VMs with details
        echo "Running VMs:"
        qm list | grep running | while read line; do
            local vm_id=$(echo "$line" | awk '{print $1}')
            local vm_name=$(echo "$line" | awk '{print $2}')
            local status=$(echo "$line" | awk '{print $3}')
            local mem=$(echo "$line" | awk '{print $4}')
            local disk=$(echo "$line" | awk '{print $5}')
            echo "  $vm_id: $vm_name - Mem: $mem, Disk: $disk"
        done
    else
        print_status "INFO" "Standalone monitoring mode"
        echo "  Total VMs: $(ls "$ZYNEX_VM_DIR"/*.conf 2>/dev/null | wc -l)"
        echo "  Disk Usage: $(du -sh "$ZYNEX_VM_DIR" 2>/dev/null | awk '{print $1}')"
    fi
}

# Function to show system information
show_system_info() {
    print_status "HEADER"
    print_status "INFO" "Zynex VE System Information"
    print_status "FOOTER"
    
    echo "Zynex VE Version: $ZYNEX_VERSION"
    echo "Operating System: $(lsb_release -ds 2>/dev/null || cat /etc/os-release | grep PRETTY_NAME | cut -d'=' -f2)"
    echo "Kernel Version: $(uname -r)"
    echo "Architecture: $(uname -m)"
    echo "Hostname: $(hostname)"
    echo "Uptime: $(uptime -p)"
    echo
    echo "CPU Information:"
    echo "  Cores: $(nproc)"
    echo "  Model: $(grep -m1 "model name" /proc/cpuinfo | cut -d':' -f2 | xargs)"
    echo
    echo "Memory Information:"
    free -h
    echo
    echo "Disk Information:"
    df -h --total / /var/lib/vz "$ZYNEX_VM_DIR" 2>/dev/null
    echo
    echo "Network Interfaces:"
    ip -br addr show | head -10
}

# Function to show main menu
main_menu() {
    while true; do
        display_header
        
        echo -e "${BOLD}${CYAN}Main Menu:${NC}"
        echo "  1) Create High-Performance VM"
        echo "  2) List All VMs"
        echo "  3) Start/Stop VM"
        echo "  4) Backup VM"
        echo "  5) Monitor VMs"
        echo "  6) System Information"
        echo "  7) Settings"
        echo "  8) Help"
        echo "  0) Exit"
        echo
        
        read -p "$(echo -e "${BLUE}[SELECT]${NC} Enter your choice (0-8): ")" choice
        
        case $choice in
            1)
                create_high_performance_vm
                ;;
            2)
                list_vms
                ;;
            3)
                read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter VM ID: ")" vm_id
                if [[ "$vm_id" =~ ^[0-9]+$ ]]; then
                    read -p "$(echo -e "${BLUE}[INPUT]${NC} Action (start/stop/restart): ")" action
                    case $action in
                        start) start_vm "$vm_id" ;;
                        stop) print_status "INFO" "Use: qm stop $vm_id" ;;
                        restart) print_status "INFO" "Use: qm restart $vm_id" ;;
                        *) print_status "ERROR" "Invalid action" ;;
                    esac
                fi
                ;;
            4)
                read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter VM ID to backup: ")" vm_id
                if [[ "$vm_id" =~ ^[0-9]+$ ]]; then
                    backup_vm "$vm_id"
                fi
                ;;
            5)
                monitor_vms
                ;;
            6)
                show_system_info
                ;;
            7)
                edit_settings
                ;;
            8)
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
        
        read -p "$(echo -e "${BLUE}[CONTINUE]${NC} Press Enter to continue...")"
    done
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
    echo "  5) Edit Configuration File"
    echo "  0) Back"
    echo
    
    read -p "$(echo -e "${BLUE}[SELECT]${NC} Choose setting to edit: ")" setting_choice
    
    case $setting_choice in
        1)
            toggle_setting "auto_backup"
            ;;
        2)
            read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter backup retention days: ")" new_retention
            if [[ "$new_retention" =~ ^[0-9]+$ ]]; then
                sed -i "s/^backup_retention_days=.*/backup_retention_days=$new_retention/" "$ZYNEX_CONFIG_DIR/zynex.conf"
                BACKUP_RETENTION=$new_retention
                print_status "SUCCESS" "Backup retention updated"
            fi
            ;;
        3)
            toggle_setting "high_performance_mode"
            ;;
        4)
            read -p "$(echo -e "${BLUE}[INPUT]${NC} Enter default storage: ")" new_storage
            sed -i "s/^default_storage=.*/default_storage=$new_storage/" "$ZYNEX_CONFIG_DIR/zynex.conf"
            DEFAULT_STORAGE=$new_storage
            print_status "SUCCESS" "Default storage updated"
            ;;
        5)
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
Zynex VE - Proxmox VE Power Manager v$ZYNEX_VERSION

COMMANDS:
  Create VM     - Create high-performance virtual machines
  List VMs      - Display all virtual machines
  Start/Stop    - Control VM power state
  Backup        - Create VM backups
  Monitor       - View system and VM metrics
  System Info   - Display host system information
  Settings      - Configure Zynex VE

FEATURES:
  • High-performance VM creation
  • Proxmox VE integration
  • Standalone mode support
  • Automated backups
  • Resource monitoring
  • Template management
  • VLAN support
  • Multiple storage backends

QUICK START:
  1. Run the script with sudo privileges
  2. Select "Create High-Performance VM"
  3. Follow the interactive prompts
  4. Start and manage your VMs

REQUIREMENTS:
  • Proxmox VE 6.0+ (recommended) or
  • Ubuntu/Debian with QEMU/KVM
  • Minimum 4GB RAM
  • 20GB free disk space

TROUBLESHOOTING:
  • Ensure Proxmox tools are installed
  • Check network connectivity
  • Verify storage availability
  • Review logs in $ZYNEX_LOG_DIR

For more information, visit the documentation.
EOF
}

# Main execution
main() {
    # Initialize environment
    init_zynex_environment
    
    # Check dependencies
    check_dependencies
    
    # Show welcome message
    print_status "INFO" "Zynex VE $ZYNEX_VERSION initialized"
    print_status "INFO" "Mode: $([ "$ZYNEX_STANDALONE" = false ] && echo "Proxmox VE" || echo "Standalone")"
    print_status "INFO" "Config directory: $ZYNEX_CONFIG_DIR"
    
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
