#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'
# script use local snapshots, don´t tuch or delete them
REMOTE_USER="<USER NAME for SSH key>"
REMOTE_HOST="<IP>"
SSH_KEY="/home/<private_ssh_key_location>"
SRC_POOL="SOURCE POOL NAME"
DST_POOL="REMOTE POOL NAME"
REMOTE_ROOT="${DST_POOL}/BACKUP DATASET PATH/NAME"  # all datasets will be created under that root

LOCAL_DATASETS=(
    "${SRC_POOL}/<DATASET1 PATH/NAME>"
    "${SRC_POOL}/<DATASET2 PATH/NAME>"
    "${SRC_POOL}/<DATASET3 PATH/NAME>"
)

log_info() { echo ">>> [INFO] $*" >&2; }
log_warn() { echo ">>> ⚠️ [WARN] $*" >&2; }
log_error() { echo ">>> ❌ [ERROR] $*" >&2; }

run_remote() { 
    ssh -i "${SSH_KEY}" ${REMOTE_USER}@${REMOTE_HOST} "$1" 2>/dev/null || true
}

run_remote_sudo() { 
    ssh -i "${SSH_KEY}" ${REMOTE_USER}@${REMOTE_HOST} "sudo $1" 2>&1
}

for local_ds in "${LOCAL_DATASETS[@]}"; do
    echo "------------------------------------------------------------"
    log_info "Processing dataset: ${local_ds}"

    # Get snapshots sorted by creation time (newest first) - FIXED QUERY
    snaps=$(zfs list -H -t snapshot "$local_ds" -o name -S creation 2>&1 || true)
    
    if [ -z "$snaps" ]; then
        log_error "No snapshots found for $local_ds – skipping." >&2
        continue
    fi
    
    # Show what we actually found (debugging)
    log_info "Found snapshots:"
    echo "$snaps" | head -n3

    latest=$(echo "$snaps" | head -n1)
    previous=$(echo "$snaps" | sed -n '2p')

    log_info "Latest snapshot: ${latest}"
    if [ -n "${previous:-}" ]; then
        log_info "Previous snapshot: ${previous}"
    else
        log_warn "No previous snapshot found, will use full backup on first run only"
    fi

    ds_name=$(basename "$local_ds")
    remote_ds="${REMOTE_ROOT}/${ds_name}"
    parent_ds=$(dirname "$remote_ds")

    log_info "Remote target dataset: ${remote_ds}"

    # Create parent dataset on remote if needed (no removal of existing)
    if ! run_remote "zfs list -H '${parent_ds}'"; then
        log_info "Creating remote parents: ${parent_ds}"
        run_remote_sudo "zfs create -p '${parent_ds}'" || { 
            log_error "Failed to create parent dataset" >&2; continue; 
        } && sleep 1
    fi

    # Verify previous snapshot exists locally before incremental attempt
    if [ -n "${previous:-}" ]; then
        if ! zfs list -H "${previous}" >/dev/null 2>&1; then
            log_warn "Previous snapshot does not exist, using full backup"
            previous="" 
        fi
    fi

    # Decide whether to attempt incremental or full backup
    success=false
    
    if [ -n "${previous:-}" ]; then
        log_info "Attempting incremental backup..."
        
        # Send incremental stream with encryption info (-w) to remote receive (-u)
        if zfs send -wI "${previous}" "${latest}" | \
           run_remote_sudo "zfs receive -F -u '${remote_ds}'"; then
            
            success=true
        else
            log_warn "Incremental failed, falling back to full backup"
        fi
    fi

    if [ "$success" = false ]; then
        log_info "Sending fresh (full) encrypted backup..."
        
        # Full send with encryption flags
        zfs send -w "${latest}" | \
            run_remote_sudo "zfs receive -F -u '${remote_ds}'" || {
                log_error "Full backup failed on remote host" >&2
                continue
            }
    fi

    # Verify target dataset exists and is accessible on remote
    if run_remote "zfs list -H '${remote_ds}'"; then
        log_info "✓ Backup completed: ${local_ds} → ${remote_ds}"
    else
        log_error "Backup verification failed for ${remote_ds}" >&2
    fi
    
done

echo "============================================================"
log_info "All backups processed." >&2
