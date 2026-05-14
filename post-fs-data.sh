#!/system/bin/sh
MODDIR=${0%/*}
LOGFILE="$MODDIR/blocker.log"

# Function to write timestamped logs
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] [BOOT] $1" >> "$LOGFILE"; }

# Dump current state of critical APEX directories
# Useful for debugging cleanup behavior
dump_dirs() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [BOOT] === $1 ===" >> "$LOGFILE"
    for d in /data/apex/sessions /data/apex/decompressed /data/apex/active /data/apex/backup /data/pkg_staging; do
        if [ -d "$d" ]; then
            HAS_FILES=$(ls -A "$d" 2>/dev/null)
            if [ -n "$HAS_FILES" ]; then
                echo ">>> Contents of $d:" >> "$LOGFILE"
                ls -lh "$d" 2>/dev/null >> "$LOGFILE"
            fi
        fi
    done
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [BOOT] =================================" >> "$LOGFILE"
}

echo "=========================================" > "$LOGFILE"
echo "ART UPDATE BLOCKER LOG STARTED" >> "$LOGFILE"
echo "=========================================" >> "$LOGFILE"

# Lock APEX updatable properties
# Disable APEX updatable flags early during boot
log "Locking ro.apex.updatable properties..."
resetprop ro.apex.updatable false
resetprop persist.vendor.apex.updatable false
resetprop persist.apex.updatable false

dump_dirs "BEFORE CLEANUP"

# Android 12-14: Remove staged ART sessions
# Prevent apexd from processing pending ART updates during boot
log "Checking /data/apex/sessions (Android 12-14)..."
for dir in /data/apex/sessions/*/; do
    [ -d "$dir" ] || continue
    IS_ART=0
    find "$dir" -name "*.apex" 2>/dev/null | grep -qiE "android\.art" && IS_ART=1
    [ "$IS_ART" -eq 0 ] && grep -rqiE "android\.art" "$dir" 2>/dev/null && IS_ART=1
    if [ "$IS_ART" -eq 1 ]; then
        rm -rf "$dir"
        log "WARNING: Staged session destroyed: $dir"
    fi
done

# Android 12+: Remove decompressed ART payloads
# These may remain linked to active APEX directories
log "Checking /data/apex/decompressed..."
FIND_DECOMP=$(find /data/apex/decompressed \
    \( -name "*com.android.art*" -o -name "*com.google.android.art*" \) 2>/dev/null)
if [ -n "$FIND_DECOMP" ]; then
    echo "$FIND_DECOMP" | xargs -r rm -rf
    log "WARNING: Decompressed APEX destroyed."
fi

# Android 12+: Remove active ART modules
# Force apexd to mount the factory ART module
log "Checking /data/apex/active..."
FIND_ACTIVE=$(find /data/apex/active \
    \( -name "*com.android.art*" -o -name "*com.google.android.art*" \) 2>/dev/null)
if [ -n "$FIND_ACTIVE" ]; then
    echo "$FIND_ACTIVE" | xargs -r rm -rf
    log "WARNING: Active APEX destroyed."
fi

# Android 12+: Remove backup ART modules
# Prevent rollback restoration of updated ART versions
log "Checking /data/apex/backup..."
FIND_BACKUP=$(find /data/apex/backup \
    \( -name "*com.android.art*" -o -name "*com.google.android.art*" \) 2>/dev/null)
if [ -n "$FIND_BACKUP" ]; then
    echo "$FIND_BACKUP" | xargs -r rm -rf
    log "WARNING: Backup APEX destroyed."
fi

# Android 15+: Remove pkg_staging ART payloads
# Android 15+ staging path replacing traditional sessions
log "Checking /data/pkg_staging (Android 15+)..."
FIND_STAGING=$(find /data/pkg_staging \
    \( -name "*com.android.art*" -o -name "*com.google.android.art*" \) 2>/dev/null)
if [ -n "$FIND_STAGING" ]; then
    echo "$FIND_STAGING" | xargs -r rm -rf
    log "WARNING: pkg_staging ART destroyed."
fi

dump_dirs "AFTER CLEANUP"

# Log factory ART locations
# Reference paths for debugging
log "Factory ART locations:"
find /system/apex /product/apex /vendor/apex \
    -name "*com.android.art*" -o -name "*com.google.android.art*" \
    2>/dev/null >> "$LOGFILE"

log "Network Shield logic delegated to Watcher service."
log "post-fs-data done."
