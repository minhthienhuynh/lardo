#!/bin/bash
set -euo pipefail

# Script to add domain to hosts file
# Usage: ./add-to-hosts.sh <domain> [service_name]

DOMAIN="$1"
SERVICE="${2:-$DOMAIN}"

# Function to add domain to hosts file
add_to_hosts() {
  local domain="$1"
  local service="$2"
  local hosts_file=""
  local hosts_entry="127.0.0.1 $domain"
  local is_wsl=false
  
  # Check if running in WSL
  if grep -qi microsoft /proc/version 2>/dev/null; then
    is_wsl=true
  fi
  
  # Detect OS and set hosts file path
  if [ "$is_wsl" = true ]; then
    # WSL - use Windows hosts file
    hosts_file="/mnt/c/Windows/System32/drivers/etc/hosts"
  else
    case "$(uname -s)" in
      Linux*)     hosts_file="/etc/hosts" ;;
      Darwin*)    hosts_file="/etc/hosts" ;;
      CYGWIN*|MINGW*|MSYS*) hosts_file="/c/Windows/System32/drivers/etc/hosts" ;;
      *)          
        echo "Warning: Unknown OS, cannot update hosts file automatically"
        echo "Please add this line to your hosts file manually:"
        echo "$hosts_entry"
        return 1
        ;;
    esac
  fi
  
  # Check if hosts file exists
  if [ ! -f "$hosts_file" ]; then
    echo "Warning: Hosts file not found at $hosts_file"
    echo "Please add this line to your hosts file manually:"
    echo "$hosts_entry"
    return 1
  fi
  
  # Check if entry already exists
  if grep -q "^127\.0\.0\.1[[:space:]]\+$domain" "$hosts_file" 2>/dev/null; then
    echo "Domain $domain already exists in hosts file"
    return 0
  fi
  
  # Add entry to hosts file
  echo "Adding $domain to hosts file..."
  if [ -w "$hosts_file" ]; then
    echo "# $service" >> "$hosts_file"
    echo "$hosts_entry" >> "$hosts_file"
    echo "Successfully added $domain to hosts file"
  else
    if [ "$is_wsl" = true ]; then
      echo "Permission denied. Run PowerShell as Administrator and execute:"
      echo "Add-Content -Path 'C:\\Windows\\System32\\drivers\\etc\\hosts' -Value '# $service'"
      echo "Add-Content -Path 'C:\\Windows\\System32\\drivers\\etc\\hosts' -Value '$hosts_entry'"
      echo ""
      echo "Or manually add this line to C:\\Windows\\System32\\drivers\\etc\\hosts:"
      echo "$hosts_entry"
    else
      echo "Permission denied. Please run with sudo or add manually:"
      echo "sudo sh -c 'echo \"# $service\" >> \"$hosts_file\"'"
      echo "sudo sh -c 'echo \"$hosts_entry\" >> \"$hosts_file\"'"
    fi
  fi
}

# Validate input
if [ -z "$DOMAIN" ]; then
  echo "Usage: $0 <domain> [service_name]"
  echo "Example: $0 demo.test demo"
  exit 1
fi

# Add domain to hosts file
add_to_hosts "$DOMAIN" "$SERVICE"