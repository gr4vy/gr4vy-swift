#!/usr/bin/env bash
# Prepare one QA case in a client app on the booted simulator: gr4vy-swift-client-app
# (SwiftUI, the default) or gr4vy-uikit-client-app (UIKit).
#
# Creates a fresh sandbox checkout session, writes the app's settings (token, Gr4vy ID,
# session, card, Authenticate, preferred scheme) and relaunches the app with its console
# captured to $QA_LOG. Then open Tokenize in the app and tap PUT.
#
# Usage: [APP=swiftui|uikit] [PRESENTER=auto|host|unattached] QA_LOG=case1.log scripts/qa/ios-seed.sh <currency> <card_number> <cvv> [preferred_scheme] [authenticate]
#   QA_LOG=case2.log scripts/qa/ios-seed.sh EUR 4556557955726624 123 visa true
#   APP=uikit QA_LOG=case3.log scripts/qa/ios-seed.sh GBP 4024007189449340 456
#   PRESENTER=host QA_LOG=case8.log scripts/qa/ios-seed.sh GBP 4024007189449340 456
#
# Both apps read the same settings keys, except PRESENTER, which only the SwiftUI app reads: how
# it presents the 3DS challenge. auto (the default) resolves the top view controller, host uses a
# SwiftUI view with gr4vyThreeDSHost(_:) attached, and unattached passes a presentation context
# that no view has attached. Needs the gr4vy CLI with an active sandbox profile and the chosen app
# installed on the booted simulator. Never prints the token.
set -euo pipefail

case "${APP:-swiftui}" in
  swiftui) BUNDLE=app.gr4vy.Gr4vy-SwiftUI-Sample-App ;;
  uikit) BUNDLE=app.gr4vy.Gr4vy-UIKit-Sample-App ;;
  *) echo "APP must be swiftui or uikit" >&2; exit 1 ;;
esac
case "${PRESENTER:-auto}" in
  auto|host|unattached) ;;
  *) echo "PRESENTER must be auto, host or unattached" >&2; exit 1 ;;
esac
CURRENCY=$1; PAN=$2; CVV=$3; PREFERRED=${4:-}; AUTHENTICATE=${5:-true}
xcrun simctl get_app_container booted "$BUNDLE" > /dev/null || { echo "$BUNDLE isn't installed on a booted simulator" >&2; exit 1; }
ID=$(gr4vy config show | awk '$1=="id"{print $2}')
MERCHANT=$(gr4vy config show | awk '$1=="merchant_account_id"{print $2}')
[ "$(gr4vy config show | awk '$1=="environment"{print $2}')" = "sandbox" ] || { echo "Sandbox profiles only" >&2; exit 1; }

SESSION=$(gr4vy checkout-sessions create --compact \
  --data "{\"amount\":1299,\"currency\":\"$CURRENCY\",\"country\":\"GB\"}" |
  python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')

xcrun simctl terminate booted "$BUNDLE" 2>/dev/null || true
w() { xcrun simctl spawn booted defaults write "$BUNDLE" "$@"; }
w gr4vyId -string "$ID"
w merchantId -string "${MERCHANT:-default}"
w serverEnvironment -string sandbox
w apiToken -string "$(gr4vy token -e 30m)"
w fields_checkout_session_id -string "$SESSION"
w fields_payment_method_type -string card
w fields_test_card -string custom
w fields_card_number -string "$PAN"
w fields_expiration_date -string "01/30"
w fields_security_code -string "$CVV"
w fields_authenticate -bool "$AUTHENTICATE"
w fields_preferred_scheme -string "$PREFERRED"
w fields_challenge_presenter -string "${PRESENTER:-auto}"

nohup xcrun simctl launch --console-pty --terminate-running-process booted "$BUNDLE" > "${QA_LOG:-/dev/null}" 2>&1 &
LAUNCH=$!
sleep 2
kill -0 "$LAUNCH" 2>/dev/null || { echo "App launch failed${QA_LOG:+, see $QA_LOG}" >&2; exit 1; }
echo "session=$SESSION app=${APP:-swiftui} currency=$CURRENCY card=${PAN:0:6}… preferred='$PREFERRED' authenticate=$AUTHENTICATE presenter=${PRESENTER:-auto} log=${QA_LOG:-none}"
