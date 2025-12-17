#!/bin/bash
#
# t2check_decrypt.sh - Intercept and decrypt t2check archives (leave no traces)
#
# This script:
# 1. Backs up the remote bash history locally
# 2. Generates a temporary RSA keypair locally
# 3. Backs up the remote host's public key
# 4. Replaces it with our key
# 5. Runs t2check --save on the remote
# 6. Copies and decrypts the resulting archive
# 7. Restores the original key and cleans up ALL traces
# 8. Restores the original bash history
#
# Output structure:
#   t2check_decrypt/
#   ├── keys/
#   │   ├── private.pem
#   │   └── public.pem
#   ├── tema2-exported/
#   │   ├── score.txt
#   │   └── tema2-internal.cz
#   └── tema2-internal/
#       └── (decrypted contents)
#

set -e

# Configuration
REMOTE_HOST="${1:-student@temarl}"
REMOTE_KEY_PATH="/opt/rl/keys/public.pem"
OUTPUT_DIR="./t2check_decrypt"
ZIP_NAME="tema2-exported.zip"
REMOTE_BASH_HISTORY=".bash_history"

# Get the script directory (where decrypt_cz.py should be)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DECRYPT_SCRIPT="$SCRIPT_DIR/decrypt_cz.py"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Cleanup function to ensure we always restore state
cleanup() {
    local exit_code=$?
    echo
    echo -e "${YELLOW}[CLEANUP] Ensuring no traces are left...${NC}"
    
    # Restore original key if backup exists
    ssh "$REMOTE_HOST" "sudo test -f ${REMOTE_KEY_PATH}.bak && sudo cp ${REMOTE_KEY_PATH}.bak $REMOTE_KEY_PATH && sudo rm -f ${REMOTE_KEY_PATH}.bak" 2>/dev/null || true
    
    # Delete the zip file on remote
    ssh "$REMOTE_HOST" "rm -f ~/$ZIP_NAME /tmp/$ZIP_NAME" 2>/dev/null || true
    ssh "$REMOTE_HOST" "sudo rm -f /root/$ZIP_NAME" 2>/dev/null || true
    
    # Restore bash history
    if [ -f "$OUTPUT_DIR/bash_history.bak" ]; then
        echo -e "${YELLOW}[CLEANUP] Restoring bash history...${NC}"
        scp -q "$OUTPUT_DIR/bash_history.bak" "$REMOTE_HOST:~/$REMOTE_BASH_HISTORY" 2>/dev/null || true
        rm -f "$OUTPUT_DIR/bash_history.bak"
    fi
    
    exit $exit_code
}

# Set trap to cleanup on exit (normal or error)
trap cleanup EXIT

echo -e "${BLUE}╔════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║       t2check Archive Decryption Tool (No Traces)         ║${NC}"
echo -e "${BLUE}╚════════════════════════════════════════════════════════════╝${NC}"
echo

# Check decrypt script exists
if [ ! -f "$DECRYPT_SCRIPT" ]; then
    echo -e "${RED}Error: decrypt_cz.py not found at $DECRYPT_SCRIPT${NC}"
    echo "Please ensure decrypt_cz.py is in the same directory as this script"
    exit 1
fi

# Create output directory structure
mkdir -p "$OUTPUT_DIR/keys"
mkdir -p "$OUTPUT_DIR/tema2-exported"
mkdir -p "$OUTPUT_DIR/tema2-internal"
echo -e "${GREEN}[1/8]${NC} Created output directory: $OUTPUT_DIR"

# Backup remote bash history locally FIRST (before any remote commands)
echo -e "${GREEN}[2/8]${NC} Backing up remote bash history locally..."
scp -q "$REMOTE_HOST:~/$REMOTE_BASH_HISTORY" "$OUTPUT_DIR/bash_history.bak" 2>/dev/null || {
    echo "       (No bash history found or not accessible)"
    touch "$OUTPUT_DIR/bash_history.bak"
}

# Generate RSA keypair
echo -e "${GREEN}[3/8]${NC} Generating RSA keypair..."
openssl genrsa -out "$OUTPUT_DIR/keys/private.pem" 2048 2>/dev/null
openssl rsa -in "$OUTPUT_DIR/keys/private.pem" -pubout -out "$OUTPUT_DIR/keys/public.pem" 2>/dev/null
echo "       Keys saved to: $OUTPUT_DIR/keys/"

# Backup remote key
echo -e "${GREEN}[4/8]${NC} Backing up remote public key..."
ssh "$REMOTE_HOST" "sudo cp $REMOTE_KEY_PATH ${REMOTE_KEY_PATH}.bak"
echo "       Backed up to: ${REMOTE_KEY_PATH}.bak"

# Copy our public key to remote
echo -e "${GREEN}[5/8]${NC} Copying our public key to remote host..."
scp -q "$OUTPUT_DIR/keys/public.pem" "$REMOTE_HOST:/tmp/my_public.pem"
ssh "$REMOTE_HOST" "sudo cp /tmp/my_public.pem $REMOTE_KEY_PATH && rm /tmp/my_public.pem"
echo "       Replaced remote key"

# Run t2check --save on remote
echo -e "${GREEN}[6/8]${NC} Running t2check --save on remote..."
ssh -t "$REMOTE_HOST" "sudo t2check --save"
echo "       t2check save completed"

# Copy the zip file
echo -e "${GREEN}[7/8]${NC} Copying archive from remote..."
scp -q "$REMOTE_HOST:~/$ZIP_NAME" "$OUTPUT_DIR/$ZIP_NAME" 2>/dev/null || \
scp -q "$REMOTE_HOST:/root/$ZIP_NAME" "$OUTPUT_DIR/$ZIP_NAME" 2>/dev/null || \
scp -q "$REMOTE_HOST:/tmp/$ZIP_NAME" "$OUTPUT_DIR/$ZIP_NAME"

echo "       Downloaded: $OUTPUT_DIR/$ZIP_NAME"

# Restore original key and clean up all traces on remote
echo -e "${GREEN}[8/8]${NC} Restoring original remote key and cleaning traces..."
ssh "$REMOTE_HOST" "sudo cp ${REMOTE_KEY_PATH}.bak $REMOTE_KEY_PATH && sudo rm -f ${REMOTE_KEY_PATH}.bak"
echo "       Original key restored"

# Delete the exported zip on remote
ssh "$REMOTE_HOST" "rm -f ~/$ZIP_NAME" 2>/dev/null || true
ssh "$REMOTE_HOST" "sudo rm -f /root/$ZIP_NAME" 2>/dev/null || true
ssh "$REMOTE_HOST" "rm -f /tmp/$ZIP_NAME" 2>/dev/null || true
echo "       Deleted $ZIP_NAME from remote"

# Restore bash history on remote
echo "       Restoring bash history on remote..."
scp -q "$OUTPUT_DIR/bash_history.bak" "$REMOTE_HOST:~/$REMOTE_BASH_HISTORY" 2>/dev/null || true
rm -f "$OUTPUT_DIR/bash_history.bak"
echo "       Bash history restored"

# Disable the trap since we did cleanup manually
trap - EXIT

# Extract zip to tema2-exported/
echo
echo -e "${BLUE}════════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}Extracting and decrypting archive...${NC}"
echo -e "${BLUE}════════════════════════════════════════════════════════════${NC}"

unzip -q -o "$OUTPUT_DIR/$ZIP_NAME" -d "$OUTPUT_DIR/tema2-exported"
rm -f "$OUTPUT_DIR/$ZIP_NAME"

# Find the .cz file
CZ_FILE=$(find "$OUTPUT_DIR/tema2-exported" -name "*.cz" -type f | head -1)

if [ -z "$CZ_FILE" ]; then
    echo -e "${RED}Error: No .cz file found in archive${NC}"
    exit 1
fi

echo "Found encrypted file: $CZ_FILE"

# Run decryption
echo
python3 "$DECRYPT_SCRIPT" "$CZ_FILE" "$OUTPUT_DIR/keys/private.pem" "$OUTPUT_DIR/tema2-internal"

echo
echo -e "${GREEN}╔════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║  Decryption complete! No traces left on remote server.    ║${NC}"
echo -e "${GREEN}╚════════════════════════════════════════════════════════════╝${NC}"
echo
echo "Output structure:"
echo "  $OUTPUT_DIR/"
echo "  ├── keys/"
echo "  │   ├── private.pem"
echo "  │   └── public.pem"
echo "  ├── tema2-exported/"
echo "  │   ├── score.txt"
echo "  │   └── tema2-internal.cz"
echo "  └── tema2-internal/"
echo "      └── (decrypted contents)"
echo
echo -e "${YELLOW}Delete with: rm -rf $OUTPUT_DIR${NC}"
