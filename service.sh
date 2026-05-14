#!/system/bin/sh
MODDIR=${0%/*}
LOGFILE="$MODDIR/blocker.log"

# Function to write timestamped logs
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] [WATCHER] $1" >> "$LOGFILE"; }

# Wait for boot completion to avoid slowing down startup
sleep 45
log "Background watcher service started."

# Clear pending reboot prompts after ART cleanup
STATUS=$(getprop apexd.status)
if [ "$STATUS" = "ready" ] || [ "$STATUS" = "staged" ]; then
    resetprop apexd.status activated 2>/dev/null
    log "apexd.status reset to activated."
fi

# Detect currently mounted factory ART version
# Used to detect rebootless ART remounts
EXPECTED_VER=$(ls /apex/ 2>/dev/null | grep -E "com.android.art@" | \
               grep -oE "@[0-9]+" | tr -d "@" | sort -n | tail -1)
log "Expected ART version: $EXPECTED_VER"

# Manage network blocking rules
# Integrates seamlessly with AdAway/Systemless Hosts if present
check_network_shield() {
    if ! grep -q "apex.googleapis.com" /etc/hosts 2>/dev/null; then
        # Check if hosts is writable (Systemless Hosts is active)
        if touch /etc/hosts 2>/dev/null; then
            echo -e "\n# ART Update Blocker Shield" >> /etc/hosts
            for d in apex.googleapis.com android.clients.google.com dl.google.com redirector.gvt1.com r.gvt1.com; do
                echo "127.0.0.1 $d" >> /etc/hosts
            done
            log "Network Shield dynamically injected (AdAway compatible)."
        else
            # Fallback: Read-only hosts detected (No AdAway, Standalone mode)
            cp /etc/hosts "$MODDIR/hosts_art" 2>/dev/null
            chmod 644 "$MODDIR/hosts_art"
            for d in apex.googleapis.com android.clients.google.com dl.google.com redirector.gvt1.com r.gvt1.com; do
                grep -q "$d" "$MODDIR/hosts_art" || echo "127.0.0.1 $d" >> "$MODDIR/hosts_art"
            done
            mount --bind "$MODDIR/hosts_art" /etc/hosts
            log "Network Shield bind-mounted (Standalone mode)."
        fi
    fi
}

# Background loop monitoring ART update activity
(
while true; do
    check_network_shield

    # Monitor decompressed ART payloads (Android 12+)
    FIND_DECOMP=$(find /data/apex/decompressed \
        \( -name "*com.android.art*" -o -name "*com.google.android.art*" \) 2>/dev/null)
    if [ -n "$FIND_DECOMP" ]; then
        log "INTERCEPTED: Decompressed update found!"
        ls -lh $FIND_DECOMP 2>/dev/null >> "$LOGFILE"
        echo "$FIND_DECOMP" | xargs -r rm -rf
        resetprop apexd.status activated 2>/dev/null
        log "Decompressed removed in runtime."
    fi

    # Monitor staged ART sessions (Android 12-14)
    for dir in /data/apex/sessions/*/; do
        [ -d "$dir" ] || continue
        if find "$dir" -name "*.apex" 2>/dev/null | grep -qiE "android\.art" || \
           grep -rqiE "android\.art" "$dir" 2>/dev/null; then
            log "INTERCEPTED: Staged session found! ($dir)"
            ls -lh "$dir" 2>/dev/null >> "$LOGFILE"
            rm -rf "$dir"
            resetprop apexd.status activated 2>/dev/null
            log "Staged session removed in runtime."
        fi
    done

    # Monitor pkg_staging ART payloads (Android 15+)
    FIND_STAGING=$(find /data/pkg_staging \
        \( -name "*com.android.art*" -o -name "*com.google.android.art*" \) 2>/dev/null)
    if [ -n "$FIND_STAGING" ]; then
        log "INTERCEPTED: pkg_staging ART found!"
        ls -lh $FIND_STAGING 2>/dev/null >> "$LOGFILE"
        echo "$FIND_STAGING" | xargs -r rm -rf
        log "pkg_staging ART removed in runtime."
    fi

    # Monitor active ART modules (Android 12+)
    FIND_ACTIVE=$(find /data/apex/active \
        \( -name "*com.android.art*" -o -name "*com.google.android.art*" \) 2>/dev/null)
    if [ -n "$FIND_ACTIVE" ]; then
        log "INTERCEPTED: Active ART found!"
        ls -lh $FIND_ACTIVE 2>/dev/null >> "$LOGFILE"
        echo "$FIND_ACTIVE" | xargs -r rm -rf
        log "Active ART removed in runtime."
    fi

    # Monitor backup ART modules (Android 12+)
    # Prevent rollback restoration of updated ART versions
    FIND_BACKUP=$(find /data/apex/backup \
        \( -name "*com.android.art*" -o -name "*com.google.android.art*" \) 2>/dev/null)
    if [ -n "$FIND_BACKUP" ]; then
        log "INTERCEPTED: Backup ART found!"
        ls -lh $FIND_BACKUP 2>/dev/null >> "$LOGFILE"
        echo "$FIND_BACKUP" | xargs -r rm -rf
        log "Backup ART removed in runtime."
    fi

    # Detect runtime ART remounts without reboot
    # Attempt to restore the original mounted ART state
    LIVE_VER=$(ls /apex/ 2>/dev/null | grep -E "com.android.art@" | \
               grep -oE "@[0-9]+" | tr -d "@" | sort -n | tail -1)
    if [ -n "$LIVE_VER" ] && [ -n "$EXPECTED_VER" ] && \
       [ "$LIVE_VER" != "$EXPECTED_VER" ]; then
        log "INTERCEPTED: Rebootless update detected! expected=v$EXPECTED_VER live=v$LIVE_VER"
        # Aggressively attempt to revert the update to save the current runtime state
        umount /apex/com.android.art 2>/dev/null && \
            log "Rebootless mount reverted." || \
            log "WARNING: Could not revert rebootless mount - reboot needed."
        EXPECTED_VER="$LIVE_VER"
    fi

    sleep 30
done
) &
