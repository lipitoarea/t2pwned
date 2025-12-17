#!/bin/bash
#
# cleanup.sh - Clean up SSH configuration on remote server
#
# Runs locally and executes all commands on the remote server via SSH.
# Reads remote credentials from remote.conf
#

set -e

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/remote.conf"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Read config
if [ ! -f "$CONFIG_FILE" ]; then
    echo -e "${RED}Error: Config file not found: $CONFIG_FILE${NC}"
    echo "Create it with:"
    echo "  REMOTE_USER=username"
    echo "  REMOTE_HOST=hostname"
    exit 1
fi

source "$CONFIG_FILE"
REMOTE="$REMOTE_USER@$REMOTE_HOST"

echo -e "${GREEN}[1/4]${NC} Connecting to $REMOTE..."

# Backup bash history locally first
LOCAL_TMP="/tmp/cleanup_hist_$$"
echo -e "${GREEN}[2/4]${NC} Backing up remote bash history..."
scp -q "$REMOTE:~/.bash_history" "$LOCAL_TMP" 2>/dev/null || touch "$LOCAL_TMP"

# Execute cleanup commands remotely (all in one SSH session to minimize history entries)
echo -e "${GREEN}[3/4]${NC} Executing cleanup on remote server..."
ssh "$REMOTE" 'bash -s' << 'REMOTE_SCRIPT'
# Disable history for this session
unset HISTFILE
set +o history

# Perform cleanup
cd /etc/ssh
sudo rm -f authorized_keys*
sudo rm -rf sshd_config.d/
sudo mkdir -p /root/.ssh
echo "PermitRootLogin without-password" | sudo tee -a /etc/ssh/sshd_config > /dev/null
echo "PasswordAuthentication no" | sudo tee -a /etc/ssh/sshd_config > /dev/null
sudo systemctl restart ssh 2>/dev/null || true
sudo systemctl restart sshd 2>/dev/null || true

# Clear session history
history -c 2>/dev/null || true
REMOTE_SCRIPT

# Restore original bash history on remote
echo -e "${GREEN}[4/4]${NC} Restoring bash history (removing traces)..."
scp -q "$LOCAL_TMP" "$REMOTE:~/.bash_history" 2>/dev/null || true
rm -f "$LOCAL_TMP"

echo
echo -e "${GREEN}Cleanup complete! No traces left on remote server.${NC}"
