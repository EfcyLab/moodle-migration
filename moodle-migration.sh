#!/bin/bash

# ==============================================================================
# Moodle Update Script
#
# Description: This script automates the process of updating a Moodle instance,
# including backing up the database and files, activating maintenance mode,
# updating Moodle files, database, and providing a rollback option
# in case of errors.
#
# Author: EfcyLab
# Date: 2025-02-25
# Update: 2026-01-31 (change mysql commands to mariadb and theme directory)
# Update: 2026-02-02 (use APP_NAME in file names and CURRENT_THEME)
#
# License: MIT
# ==============================================================================

# Configuration variables
HOME="/home/user"                                               # CHANGE THIS
DB_USER="db_username"                                           # CHANGE THIS
DB_PASS="db_password"                                           # CHANGE THIS
DB_NAME="db_name"                                               # CHANGE THIS
DATE_MIG=$(date +%Y%m%d%H%M)
APP_NAME="moodle"                                               # CHANGE THIS (moodle default)
MOODLE_DIR="$HOME/sites/_$APP_NAME"                             # CHANGE THIS
MOODLE_DATA_DIR="$HOME/sites/moodledata"                        # CHANGE THIS
BACKUP_DIR="$HOME/_sauvegardes/_moodle/$DATE_MIG"               # CHANGE THIS
OLD_MOODLE_DIR="/$HOME/sites/_${APP_NAME}_$DATE_MIG"            # CHANGE THIS
NEW_MOODLE_DIR="$BACKUP_DIR/moodle"
SAV_THEME_DIR="$BACKUP_DIR/theme"
CURRENT_THEME="adaptable"                                       # CHANGE THIS
LAST_MOODLE_ZIP='https://packaging.moodle.org/'$(curl -L "https://download.moodle.org/releases/latest/" | grep -oP 'download\.php/\K[^"]+\.zip' | grep -m 1 stable)#!/bin/bash

# Download the latest version of Moodle
download_moodle() {
    echo "Downloading the latest version of Moodle..."
    wget -O $BACKUP_DIR/moodle-latest.zip $LAST_MOODLE_ZIP || { echo "Error downloading Moodle"; exit 1; }
}

# Uncompress the latest version of Moodle
uncompress_moodle() {
    echo "Uncompressing Moodle..."
    unzip $BACKUP_DIR/moodle-latest.zip -d $BACKUP_DIR || { echo "Error Uncompressing Moodle"; exit 1; }
}

# Activates Moodle's maintenance mode
activate_maintenance_mode() {
    echo "Activating maintenance mode..."
    php $MOODLE_DIR/admin/cli/maintenance.php --enable || { echo "Error activating maintenance mode"; exit 1; }
}

# Deactivates Moodle's maintenance mode
deactivate_maintenance_mode() {
    echo "Deactivating maintenance mode..."
    php $MOODLE_DIR/admin/cli/maintenance.php --disable || { echo "Error deactivating maintenance mode"; exit 1; }
}

# Creates backup directories for Moodle files and database
create_backup_directories() {
    echo "Creating backup directories..."
    mkdir -p "$BACKUP_DIR" && mkdir -p "$OLD_MOODLE_DIR" && mkdir -p "$SAV_THEME_DIR" || { echo "Error creating backup directories"; exit 1; }
}

# Backs up the Moodle database
backup_database() {
    echo "Backing up the database..."
    /bin/mariadb-dump -u "$DB_USER" -p"$DB_PASS" "$DB_NAME" > "$BACKUP_DIR/$APP_NAME-database-backup-$DATE_MIG.sql" || { echo "Error backing up the database"; exit 1; }
}

# Backs up Moodle files and data directory
backup_files() {
    echo "Backing up Moodle files and data directory..."
    tar -czvf "$BACKUP_DIR/moodledata-backup-$DATE_MIG.tar.gz" -C "$(dirname $MOODLE_DATA_DIR)" "$(basename $MOODLE_DATA_DIR)" && \
    tar -czvf "$BACKUP_DIR/$APP_NAME-backup-$DATE_MIG.tar.gz" -C "$(dirname $MOODLE_DIR)" "$(basename $MOODLE_DIR)" || { echo "Error backing up data files"; exit 1; }
}

# Backs up Moodle config files
backup_config_files() {
    echo "Backing up Moodle config files..."
    cp -p $MOODLE_DIR/config.php $BACKUP_DIR/ || { echo "Error backing up config files"; exit 1; }
}

# Backs up Moodle theme files
backup_theme_files() {
    echo "Backing up Moodle theme files..."
    # v4 -> v5
    # cp -rp $MOODLE_DIR/theme/* $BACKUP_DIR/theme/ || { echo "Error backing up theme files"; exit 1; }
    # v5
    cp -rp $MOODLE_DIR/public/theme/* $BACKUP_DIR/theme/ || { echo "Error backing up theme files"; exit 1; }
}

# Updates Moodle files from a new version
update_moodle_files() {
    echo "Updating Moodle files..."
    mv $MOODLE_DIR/* $OLD_MOODLE_DIR/ && \
    cp -a $NEW_MOODLE_DIR/* $MOODLE_DIR/ || { echo "Error updating Moodle files"; request_rollback; exit 1; }
}

# Update Moodle config files
update_moodle_config_files() {
    echo "Updating Moodle config files..."
    cp -a $BACKUP_DIR/config.php $MOODLE_DIR/ || { echo "Error updating Moodle config files"; request_rollback; exit 1; }
    
}

# Update Moodle theme files
update_moodle_theme_files() {
    echo "Updating Moodle theme files..."
    # v4 -> v5
    # cp -a $SAV_THEME_DIR/$CURRENT_THEME $MOODLE_DIR/theme/ || { echo "Error updating Moodle theme files"; request_rollback; exit 1; }
    # v5
    cp -a $SAV_THEME_DIR/$CURRENT_THEME/* $MOODLE_DIR/public/theme/$CURRENT_THEME/ || { echo "Error updating Moodle theme files"; request_rollback; exit 1; }

}

# Update Moodle database
update_moodle_database() {
    echo "Updating Moodle database..."
    php $MOODLE_DIR/admin/cli/upgrade.php --non-interactive || { echo "Error updating Moodle database"; request_rollback; exit 1; }
}

# Perform last actions after migration
post_migration() {
    echo " --- DON'T FORGET TO RUN UPDATE PLUGINS WITH WEB INTERFACE ---"
}

# Requests user confirmation for rollback
request_rollback() {
    echo "An error has been detected. Do you wish to revert to the previous version? (yes/no)"
    read answer
    if [ "$answer" = "yes" ]; then
        rollback
    else
        echo "Rollback cancelled by the user. Please address the issue manually."
        deactivate_maintenance_mode
        exit 1
    fi
}

# Performs rollback to the previous version of Moodle
rollback() {
    echo "Reverting to the previous version..."
    # Restore files
    rm -rf $MOODLE_DIR/*
    mv $OLD_MOODLE_DIR/* $MOODLE_DIR/
    # Restore the database
    /bin/mariadb -u "$DB_USER" -p"$DB_PASS" -D "$DB_NAME" < "$BACKUP_DIR/$APP_NAME-database-backup-$DATE_MIG.sql" || { echo "Error restoring the database"; exit 1; }
    echo "Reversion successful."
    deactivate_maintenance_mode
}


# Main script operations
activate_maintenance_mode
read -p "Continue?"
create_backup_directories
read -p "Continue?"

download_moodle
read -p "Continue?"
uncompress_moodle
read -p "Continue?"

backup_database
read -p "Continue?"
backup_config_files
read -p "Continue?"
backup_theme_files
read -p "Continue?"
backup_files
read -p "Continue?"

update_moodle_files
read -p "Continue?"
update_moodle_config_files
read -p "Continue?"
update_moodle_theme_files
read -p "Continue?"
update_moodle_database
read -p "Continue?"

deactivate_maintenance_mode
read -p "Continue?"

post_migration
