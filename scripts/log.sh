#!/usr/bin/env bash
# Shared log utility for Just recipes

# Color codes
R='\033[0m'
B='\033[1m'
RED='\033[31m'
GREEN='\033[32m'
YELLOW='\033[33m'
BLUE='\033[34m'
MAGENTA='\033[35m'
CYAN='\033[36m'

# Define log function
log() {
  local type="$1"
  local msg="$2"

  case "$type" in
    success) echo -e "${GREEN}✅ $msg${R}" ;;
    error) echo -e "${RED}❌ $msg${R}" ;;
    info) echo -e "${CYAN}ℹ️  $msg${R}" ;;
    warning) echo -e "${YELLOW}⚠️  $msg${R}" ;;
    cmd) echo -e "${MAGENTA}🚀 $msg${R}" ;;
    *) echo -e "${B}$msg${R}" ;;
  esac
}
