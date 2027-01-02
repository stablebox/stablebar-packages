#!/bin/sh
# control.sh ACTION [PHONE_ID] [NOTIFICATION_ID]
exec osascript -l JavaScript "$PACKAGE_DIR/scripts/control.js" "$@"
