#!/bin/zsh --no-rcs

####################################################################################################
#
# Delete Inactive Users
#
####################################################################################################
#
# Description
#
#   Deletes local user accounts and their /Users home folders when the account has had no login
#   activity in the specified number of days. Intended for shared/lab Macs bound to AD.
#
#   Caveat: `last` reads from the system's login log, which macOS may rotate/truncate over time.
#   If no record is found for a user, this script will NOT delete them, it logs a warning for
#   manual review instead, to stay on the safe side.
#
#   User data stored outside /Users is not affected.
#
####################################################################################################
#
# HISTORY
#
#   Version 1.0.0, 12.17.2026, Mike Fredette (@beatlemike)
#
####################################################################################################

####################################################################################################
#
# Global Variables
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Jamf Parameters
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

age_days="${4:-"90"}"      # Days of inactivity before an account is deleted
keep_list=(${=5})          # Usernames to always skip (space-separated; bare or full path, quoted or not)

# Logs what would be deleted without actually deleting anything
dry_run="false"
if [[ "${6:l}" == "true" ]]; then
    dry_run="true"
fi

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Variable Types
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

hard_skip=(root _mbsetupuser daemon nobody)   # Apple system accounts that are never touched

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# User
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Get the logged in user and their home folder
logged_in_user=$(/usr/bin/stat -f %Su /dev/console)
user_home=$(/usr/bin/dscl . -read "/Users/$logged_in_user" NFSHomeDirectory | /usr/bin/awk '{print $2}')

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Use the user's Logs folder if someone's logged in, otherwise the system Logs folder
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	log_dir="/Library/Logs/ORG"
else
	log_dir="$user_home/Library/Logs/ORG"
fi
log_name="Delete Inactive Users $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
logfile="$log_dir/$log_name"

####################################################################################################
#
# Functions
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging & Exit
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Logs a timestamped message to terminal
logMe() {
	local msg="$1"
	local notimestamp="$2"

	if [[ -z "$msg" || -n "$notimestamp" ]]; then
		echo "$msg"
		[[ -n "$logfile" ]] && echo "$msg" >> "$logfile"
		return
	fi

	local ts
	ts=$(date "+%b %e %T")

	echo "$ts $msg"
	[[ -n "$logfile" ]] && echo "$ts $msg" >> "$logfile"
}

# Logs a success message
logSuccess() {
	logMe "✅ $1"
}

# Logs a warning message
logWarn() {
	logMe "⚠️ $1"
}

# Logs an error message
logError() {
	logMe "❌ $1"
}

# Logs the closing banner and exits with the given code
exitScript() {
	logMe ""
	logMe "================================================================" "banner"
	if [[ "$1" -eq 0 ]]; then
		logMe " ✅ Delete Inactive Users Complete" "banner"
	else
		logMe " ❌ Delete Inactive Users Failed ($1)" "banner"
	fi
	logMe "================================================================" "banner"

	exit "$1"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Hardcoded System Account Guard
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Apple system accounts that are never touched
isHardSkip() {
    local username="$1"
    local skip_name
    for skip_name in "${hard_skip[@]}"; do
        if [[ "${username}" == "${skip_name}" ]]; then
            return 0
        fi
    done
    return 1
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Keep List Check
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Strips quote characters, a trailing slash, and any path prefix down to a bare username
normalizeUsername() {
    local raw="$1"
    raw="${raw//\"/}"
    raw="${raw%/}"
    raw="${raw:t}"
    echo "${raw}"
}

# Checks whether a username is in the keep_list array
isKeepUser() {
    local username="$1"
    local keep_name normalized_username normalized_keep
    normalized_username=$(normalizeUsername "${username}")
    for keep_name in "${keep_list[@]}"; do
        normalized_keep=$(normalizeUsername "${keep_name}")
        if [[ "${normalized_username}" == "${normalized_keep}" ]]; then
            return 0
        fi
    done
    return 1
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# UID Lookup
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Returns the username's UID, or an empty string if it can't be looked up
getUID() {
    local username="$1"
    /usr/bin/dscl . -read "/Users/${username}" UniqueID 2>/dev/null | /usr/bin/awk '{print $2}'
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Login History Lookup
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Finds the most recent login record for a username using `last`, returns it as epoch seconds
getLastLoginEpoch() {
    local username="$1"
    local last_line date_string epoch current_year current_epoch

    last_line=$(/usr/bin/last -1 "${username}" 2>/dev/null | /usr/bin/head -1)

    if [[ -z "${last_line}" || "${last_line}" == *"wtmp begins"* ]]; then
        echo ""
        return
    fi

    # Grab the date/time fields and append a year
    date_string=$(echo "${last_line}" | /usr/bin/awk '{print $3, $4, $5, $6}')
    current_year=$(/bin/date '+%Y')
    current_epoch=$(/bin/date '+%s')

    epoch=$(/bin/date -j -f "%a %b %e %H:%M %Y" "${date_string} ${current_year}" "+%s" 2>/dev/null)

    # If login is in the future, it must have actually happened last year
    if [[ -n "${epoch}" && "${epoch}" -gt "${current_epoch}" ]]; then
        epoch=$(/bin/date -j -f "%a %b %e %H:%M %Y" "${date_string} $((current_year - 1))" "+%s" 2>/dev/null)
    fi

    echo "${epoch}"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Login History Fallback (dscl)
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Reads lastLoginTimestamp out of accountPolicyData; an empty result just means no login data
getAccountPolicyLastLogin() {
    local username="$1"
    local raw_value tmp_file epoch

    raw_value=$(/usr/bin/dscl -plist . -read "/Users/${username}" accountPolicyData 2>/dev/null)

    if [[ -z "${raw_value}" ]]; then
        echo ""
        return
    fi

    tmp_file=$(/usr/bin/mktemp)
    echo "${raw_value}" > "${tmp_file}"

    # Pull inner string out into its own plist file
    local inner_plist inner_file
    inner_plist=$(/usr/libexec/PlistBuddy -c "Print :dsAttrTypeNative\:accountPolicyData:0" "${tmp_file}" 2>/dev/null)
    /bin/rm -f "${tmp_file}"

    if [[ -z "${inner_plist}" ]]; then
        echo ""
        return
    fi

    inner_file=$(/usr/bin/mktemp)
    echo "${inner_plist}" > "${inner_file}"

    epoch=$(/usr/libexec/PlistBuddy -c "Print :lastLoginTimestamp" "${inner_file}" 2>/dev/null)
    /bin/rm -f "${inner_file}"

    # lastLoginTimestamp can be a raw epoch number, or a formatted date string - handle both
    if [[ -z "${epoch}" ]]; then
        echo ""
        return
    fi

    if [[ "${epoch}" == <-> ]]; then
        echo "${epoch}"
        return
    fi

    epoch=$(/bin/date -j -f "%b %d %H:%M:%S %Y" "${epoch}" "+%s" 2>/dev/null)
    echo "${epoch}"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Evaluate Candidate
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Runs every skip/delete check for a single candidate user folder
evaluateUser() {
    local user_path="$1"
    local username last_login_epoch now_epoch days_since_login uid

    username="${user_path:t}"

    if isHardSkip "${username}"; then
        logMe " SKIPPING ${username} (hardcoded system account)"
        return
    fi

    if isKeepUser "${username}"; then
        logMe " SKIPPING ${username} (in keep list)"
        return
    fi

    uid=$(getUID "${username}")

    if [[ -z "${uid}" ]]; then
        logWarn " SKIPPING ${username} (could not determine UID - account record may not exist locally)"
        return
    fi

    if [[ "${uid}" -lt 500 ]]; then
        logMe " SKIPPING ${username} (system account, UID ${uid} is under 500)"
        return
    fi

    last_login_epoch=$(getLastLoginEpoch "${username}")

    if [[ -z "${last_login_epoch}" ]]; then
        logMe " No 'last' record for ${username}, trying dscl accountPolicyData"
        last_login_epoch=$(getAccountPolicyLastLogin "${username}")
    fi

    # Validate whatever we got is actually a plain integer - anything else is treated the same as no record found
    if [[ -n "${last_login_epoch}" && "${last_login_epoch}" != <-> ]]; then
        logWarn " Unparseable login timestamp for ${username}, treating as no record"
        last_login_epoch=""
    fi

    if [[ -z "${last_login_epoch}" ]]; then
        logWarn " No login record found for ${username} (last or dscl) - skipping for manual review"
        return
    fi

    now_epoch=$(/bin/date '+%s')
    days_since_login=$(( (now_epoch - last_login_epoch) / 86400 ))

    if [[ "${days_since_login}" -lt "${age_days}" ]]; then
        logMe " SKIPPING ${username} - logged in ${days_since_login} day(s) ago (within ${age_days}-day threshold)"
        return
    fi

    logSuccess " Deleting ${username} - inactive for ${days_since_login} day(s)"

    if [[ "${dry_run}" == "true" ]]; then
        logMe " TEST - Did not delete account and home folder: ${user_path}"
        return
    fi

    # delete user account
    /usr/bin/dscl . delete "${user_path}" > /dev/null 2>&1

    # delete home folder
    /bin/rm -rf "${user_path}"
}

####################################################################################################
#
# Do The Thing
#
####################################################################################################

/bin/mkdir -p "$log_dir"
[[ "$log_dir" == "$user_home"* ]] && /usr/sbin/chown -R "$logged_in_user" "$log_dir"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Begin Log
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "================================================================" "banner"
logMe " Delete Inactive Users" "banner"
logMe "================================================================" "banner"
logMe ""

logSuccess "Age threshold: ${age_days} day(s)"
[[ "${dry_run}" == "true" ]] && logWarn "DRY RUN - no accounts or data will be deleted"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Evaluate Candidates
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Evaluating Candidates" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

# mtime is just a first-pass filter here, not the deletion decision
user_folders=($(/usr/bin/find /Users -type d -maxdepth 1 -mindepth 1 -not -name "." -mtime +"${age_days}"))

for user_path in "${user_folders[@]}"; do
    evaluateUser "${user_path}"
done

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0
