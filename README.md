<img src="Delete%20Inactive%20Users%20Icon.png" alt="Delete Inactive Users" width="128">

# Delete Inactive Users
![platform][platform-jamf-shield] ![language][language-zshell-shield]

A **Jamf Pro** policy script written in zsh that deletes local user accounts and their `/Users` home folders when the account has had no real login activity in a specified number of days. Intended for shared/lab Macs bound to AD.

---

## Script Overview

| Script | Login History Check | dscl Fallback | System Account Protection | Keep List | Dry Run |
|--------|---------------------|----------------|---------------------------|-----------|---------|
| [Delete Inactive Users](Delete%20Inactive%20Users.zsh) | ✅ | ✅ | ✅ | ✅ | ✅ |

---

## What It Does

- Uses `/Users` folder `mtime` only as a cheap first-pass filter to narrow candidates before checking real login history
- Confirms actual inactivity via `last`, the system's real login history, rather than trusting folder timestamps alone
- Falls back to `dscl`'s `accountPolicyData` (`lastLoginTimestamp`) when `last` has no record for an account
- Skips deletion entirely — flagging for manual review — when neither source has usable login data, rather than guessing
- Hardcoded skip for Apple system accounts (`root`, `_mbsetupuser`, `daemon`, `nobody`), independent of any UID lookup succeeding
- Skips any additional account with a UID under 500, or where the UID can't be determined at all
- Skips any usernames on a configurable keep list, matched whether given as a bare username or a full path (quoted or not)
- Optional dry run mode logs exactly what would be deleted without touching `dscl` or `rm`

---

## Requirements

- Run via **Jamf Pro** as a policy script
- Must run as **root** (standard for Jamf-deployed scripts)

### Parameters

| Parameter | Label | Description |
|-----------|-------|--------------|
| `$4` | Age (Days) | Days of inactivity before an account is eligible for deletion. Defaults to `90` |
| `$5` | Keep List | Space-separated usernames to always skip. Accepts bare usernames or full paths, quoted or not |
| `$6` | Dry Run | `true` to log what would be deleted without deleting anything. Any other value runs live |

---

## Example Log Output

| Scenario | Log Line |
|----------|----------|
| Hardcoded system account | `SKIPPING root (hardcoded system account)` |
| On keep list | `SKIPPING localadmin (in keep list)` |
| UID under 500 | `SKIPPING _mbsetupuser (system account, UID 248 is under 500)` |
| UID could not be determined | `SKIPPING njhsu (could not determine UID - account record may not exist locally)` |
| No login record found | `WARNING: No login record found for kwong (last or dscl) - skipping for manual review` |
| Still within threshold | `SKIPPING jsmith - logged in 4 day(s) ago (within 90-day threshold)` |
| Deleted | `Deleting bmliu - inactive for 2 day(s)` (threshold set to 1 day) |
| Dry run | `TEST - Did not delete account and home folder: /Users/eccalvillo` |

---

## Notes

- `last` reads from the system's login log, which macOS may rotate or truncate over time — this is a known limitation, which is why the dscl fallback and manual-review skip exist
- User data stored outside `/Users` is not affected
- `lastLoginTimestamp` in `accountPolicyData` isn't always populated — it mainly shows up when a password policy or FileVault is in play on the account
- Always test with the dry run parameter before running live against a new machine or keep list

<!-- LINKS AND IMAGES -->
[platform-jamf-shield]: https://img.shields.io/badge/platform-jamf-blue
[language-zshell-shield]: https://img.shields.io/badge/language-zshell-green
