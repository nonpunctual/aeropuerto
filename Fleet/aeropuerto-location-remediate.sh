#!/bin/sh
# Fleet run_script for aeropuerto Location Services: re-prompt if undecided,
# open System Settings > Location Services if denied.

plist='/private/var/db/locationd/clients.plist'
app_bundle='/Applications/Utilities/aeropuerto.app'
settings_url='x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices'

console_user="$(stat -f "%Su" /dev/console)"
case "$console_user" in
    root|_mbsetupuser|loginwindow|"" ) echo "no console user, skipping"; exit 1 ;;
esac
console_uid="$(stat -f "%u" /dev/console)"

# Key has a per-host UUID prefix and contains ':' and '.', which PlistBuddy
# and plutil -extract treat as path separators, so read plutil -p output.
authorized="$(plutil -p "$plist" | awk '
    /:icom\.nonpunctual\.aeropuerto:" => \{/ {p=1}
    p && /"Authorized" =>/ {print $3; exit}
    p && /^  \}/ {exit}')"

if [ "$authorized" = "false" ]
then
    launchctl asuser "$console_uid" sudo -u "$console_user" open "$settings_url"
    echo "denied: opened Location Services settings"
else
    launchctl asuser "$console_uid" sudo -u "$console_user" open -a "$app_bundle"
    echo "not determined (authorized='$authorized'): relaunched app"
fi
exit 0
