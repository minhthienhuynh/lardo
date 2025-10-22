#!/bin/bash
set -euo pipefail

# Script to remove domain from hosts file
# Usage: ./remove-from-hosts.sh <domain> [service_name]

DOMAIN="$1"
SERVICE="${2:-$DOMAIN}"

# Function to remove domain from hosts file
remove_from_hosts() {
  local domain="$1"
  local service="$2"
  local hosts_file=""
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
        echo "Please remove this line from your hosts file manually:"
        echo "127.0.0.1 $domain"
        return 1
        ;;
    esac
  fi
  
  # Check if hosts file exists
  if [ ! -f "$hosts_file" ]; then
    echo "Warning: Hosts file not found at $hosts_file"
    return 1
  fi
  
  # Check if entry exists
  if ! grep -q "^127\.0\.0\.1[[:space:]]\+$domain" "$hosts_file" 2>/dev/null; then
    echo "Domain $domain not found in hosts file"
    return 0
  fi
  
  # Remove entry from hosts file
  echo "Removing $domain from hosts file..."
  if [ -w "$hosts_file" ]; then
    # Create temp file without the domain entries
    temp_file=$(mktemp)
    # Remove both the comment line and the domain line
    grep -v "^# $service$" "$hosts_file" | grep -v "^127\.0\.0\.1[[:space:]]\+$domain" > "$temp_file"
    mv "$temp_file" "$hosts_file"
    echo "Successfully removed $domain from hosts file"
  else
    if [ "$is_wsl" = true ]; then
      echo "Permission denied. Run PowerShell as Administrator and manually remove:"
      echo "127.0.0.1 $domain"
      echo "from C:\\Windows\\System32\\drivers\\etc\\hosts"
    else
      echo "Permission denied. Please run with sudo or remove manually:"
      echo "sudo sed -i '/^127\.0\.0\.1[[:space:]]\+$domain/d' \"$hosts_file\""
      echo "sudo sed -i '/^# $service$/d' \"$hosts_file\""
    fi
  fi
}

# Validate input
if [ -z "$DOMAIN" ]; then
  echo "Usage: $0 <domain> [service_name]"
  echo "Example: $0 demo.test demo"
  exit 1
fi

# Remove domain from hosts file
remove_from_hosts "$DOMAIN" "$SERVICE"