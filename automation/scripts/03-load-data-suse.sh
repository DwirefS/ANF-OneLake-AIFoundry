#!/bin/bash
# ============================================================================
# Load Test Data onto ANF NFS Volume via SUSE VM
#
# This script runs ON the SUSE VM after test_data has been SCP'd to it.
# It mounts the ANF NFS volume and copies test_data files to it.
#
# Usage:
#   ./03-load-data-suse.sh <ANF_MOUNT_IP> <VOLUME_PATH> [DATA_DIR]
#
# Example:
#   ./03-load-data-suse.sh 10.0.1.4 /anf-finance-vol /home/azureuser/test_data
# ============================================================================

set -euo pipefail

ANF_MOUNT_IP="${1:?Usage: $0 <ANF_MOUNT_IP> <VOLUME_PATH> [DATA_DIR]}"
VOLUME_PATH="${2:?Usage: $0 <ANF_MOUNT_IP> <VOLUME_PATH> [DATA_DIR]}"
DATA_DIR="${3:-/home/azureuser/test_data}"
MOUNT_POINT="/mnt/anf"

echo "=============================================="
echo "  ANF Data Loader — SUSE VM"
echo "=============================================="
echo "  ANF Mount IP:   $ANF_MOUNT_IP"
echo "  Volume Path:    $VOLUME_PATH"
echo "  Data Directory: $DATA_DIR"
echo "  Mount Point:    $MOUNT_POINT"
echo "=============================================="

# --- Install NFS client if needed ---
echo "[1/5] Checking NFS client..."
if ! command -v mount.nfs &> /dev/null; then
    echo "  Installing nfs-client..."
    sudo zypper install -y nfs-client
else
    echo "  NFS client already installed."
fi

# --- Create mount point ---
echo "[2/5] Creating mount point..."
sudo mkdir -p "$MOUNT_POINT"

# --- Mount ANF volume ---
echo "[3/5] Mounting ANF volume..."
if mountpoint -q "$MOUNT_POINT"; then
    echo "  Already mounted at $MOUNT_POINT"
else
    sudo mount -t nfs -o rw,hard,rsize=65536,wsize=65536,vers=3,tcp \
        "${ANF_MOUNT_IP}:${VOLUME_PATH}" "$MOUNT_POINT"
    echo "  Mounted successfully."
fi

# --- Verify mount ---
df -h "$MOUNT_POINT"

# --- Copy test data ---
echo "[4/5] Copying test data to ANF volume..."
if [ ! -d "$DATA_DIR" ]; then
    echo "ERROR: Data directory not found: $DATA_DIR"
    echo "  SCP test_data to the VM first:"
    echo "  scp -r test_data/ azureuser@<SUSE_VM_IP>:/home/azureuser/test_data"
    exit 1
fi

# Copy all subdirectories preserving structure
for subdir in "$DATA_DIR"/*/; do
    if [ -d "$subdir" ]; then
        dirname=$(basename "$subdir")
        echo "  Copying $dirname/..."
        sudo cp -r "$subdir" "$MOUNT_POINT/$dirname"
    fi
done

# Copy top-level files (CSVs, Excel, etc.)
for file in "$DATA_DIR"/*; do
    if [ -f "$file" ]; then
        filename=$(basename "$file")
        echo "  Copying $filename..."
        sudo cp "$file" "$MOUNT_POINT/$filename"
    fi
done

# --- Verify ---
echo "[5/5] Verifying files on ANF volume..."
echo "  Files on ANF volume:"
find "$MOUNT_POINT" -type f | while read -r f; do
    size=$(stat -c%s "$f" 2>/dev/null || stat -f%z "$f" 2>/dev/null)
    echo "    $(basename "$f") (${size} bytes)"
done

FILE_COUNT=$(find "$MOUNT_POINT" -type f | wc -l)
echo ""
echo "=============================================="
echo "  DATA LOAD COMPLETE"
echo "  Files on ANF volume: $FILE_COUNT"
echo "  Mount point: $MOUNT_POINT"
echo "  NFS path: ${ANF_MOUNT_IP}:${VOLUME_PATH}"
echo "=============================================="
