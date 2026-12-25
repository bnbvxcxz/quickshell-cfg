#!/usr/bin/env bash
# Stress-tests notifications, markup, action callbacks, and bar module states (Wi-Fi, battery, updates).

mode="${1:-all}"

run_notif_tests() {
  echo "--- 1. XML / HTML / Pango Markup Injection ---"
  notify-send "Test: <b>Bold</b> <i>Italic</i> <span color='red'>Red</span>" \
    "Payload: <script>alert('xss')</script> &amp; &lt;tag&gt; \"quotes\" 'single' \nNewline 1\nNewline 2" \
    -a "MarkupApp"

  echo "--- 2. Single Action Button (click button to verify callback) ---"
  (
    act=$(notify-send "Single Action" "Click the Confirm button to verify DBus ActionInvoked." \
      -a "SingleAct" \
      --action="confirm=Confirm" 2>/dev/null)
    if [ -n "$act" ]; then
      echo "[PASS] SingleAct button invoked: $act"
      notify-send "Action Callback OK" "SingleAct invoked action: $act" -a "TestRunner"
    fi
  ) &

  echo "--- 3. Button Flooding (7 Actions on Flow Wrap, click any to verify callback) ---"
  (
    act=$(notify-send "Multiple Actions" "Seven distinct action buttons to test multi-line flow wrapping." \
      -a "MultiAct" \
      --action="act1=Approve" \
      --action="act2=Reject" \
      --action="act3=Defer" \
      --action="act4=Mark as Read" \
      --action="act5=Open in Browser" \
      --action="act6=Forward" \
      --action="act7=Delete Permanently" 2>/dev/null)
    if [ -n "$act" ]; then
      echo "[PASS] MultiAct button invoked: $act"
      notify-send "Action Callback OK" "MultiAct invoked action: $act" -a "TestRunner"
    fi
  ) &
  sleep 0.2

  echo "--- 4. Unbroken Monolithic String (No spaces / Boundary overflow) ---"
  notify-send "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" \
    "https://verylongdomainname.example.internal/path/to/resource?query=1&param=verylongtokenstringwithoutanyspacesorbreakstotesttextelisionandwrappingbounds1234567890" \
    -a "ELIDE_TEST"

  echo "--- 5. Rapid Notification Spam (Grouping & Repeat Counter Stress) ---"
  for i in {1..12}; do
    notify-send "Spam Burst Message" "Identical payload stress sequence index: $i" \
      -a "SpamDaemon" \
      -u low
  done

  echo "--- 6. Unicode, RTL, Emoji, & Null-like strings ---"
  notify-send "Unicode & RTL: ﷽ 💖 ⚡  󰥔" \
    "Zero-width: a​b​c | Whitespace test: [           ] | Null strings: undefined null NaN" \
    -a "SpecialGlyphs"

  echo "--- 7. Timeouts & Urgency (-t 0 sticky, -t 2000 short, -u critical default) ---"
  notify-send "Sticky Normal (-t 0)" "Should stay visible until dismissed manually." -a "TimeoutTest" -t 0
  notify-send "Short Timeout (-t 2000)" "Should auto-dismiss after 2 seconds." -a "TimeoutTest" -t 2000
  notify-send "Critical Default (-u critical)" "Should not auto-dismiss even without -t 0." -a "UrgencyTest" -u critical

  echo "--- 8. Transient Notification & Replace-ID Progress (-r <id>) ---"
  notify-send "Transient Notification" "Should appear as toast only (not in history)." \
    -a "TransientTest" --hint=boolean:transient:true
  rid=$(notify-send -p "Download Progress" "Starting transfer..." -a "ProgressTest" --hint=int:value:0 2>/dev/null || true)
  if [ -n "$rid" ]; then
    sleep 0.5
    notify-send -r "$rid" "Download Progress" "Halfway there (50%)..." -a "ProgressTest" --hint=int:value:50
    sleep 0.5
    notify-send -r "$rid" "Download Progress" "Complete (100%)." -a "ProgressTest" --hint=int:value:100
  fi

  echo "--- 9. Image Hint (Valid Path + Nonexistent Path) ---"
  tmp_img=$(mktemp /tmp/qs-test-img.XXXXXX.png)
  printf '\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00\x90wS\xde\x00\x00\x00\x0cIDATx\x9cc\xf8\xcf\xc0\x00\x00\x03\x01\x01\x00\xc9\xfe\x92\xef\x00\x00\x00\x00IEND\xaeB`\x82' > "$tmp_img"
  notify-send "Image Hint (Valid)" "Attached valid PNG via image-path hint." -a "ImageTest" --hint="string:image-path:$tmp_img"
  notify-send "Image Hint (Missing)" "Nonexistent image-path should fail gracefully." -a "ImageTest" --hint="string:image-path:/tmp/nonexistent-qs-image-404.png"
  sleep 0.5
  rm -f "$tmp_img"

  echo "--- 10. Grouped Notification Re-Popup After Toast Timeout ---"
  notify-send "Group Repeat" "Initial toast (expires in 1.5s)." -a "GroupRepeatTest" -t 1500
  sleep 2.2
  notify-send "Group Repeat" "Second message after toast timeout (should re-popup)." -a "GroupRepeatTest" -t 3000
}

run_pill_tests() {
  echo "--- 11. Bar Module State Simulation (Battery, Wi-Fi, Ethernet, Updates) ---"
  echo "  -> Battery: Critical (10% Discharging)"
  quickshell ipc call test battery 10 Discharging
  sleep 1.2

  echo "  -> Battery: Warning (25% Discharging)"
  quickshell ipc call test battery 25 Discharging
  sleep 1.2

  echo "  -> Battery: Medium (50% Discharging)"
  quickshell ipc call test battery 50 Discharging
  sleep 1.2

  echo "  -> Battery: Charging (85% Charging)"
  quickshell ipc call test battery 85 Charging
  sleep 1.2

  echo "  -> Wi-Fi: Weak Signal (20%)"
  quickshell ipc call test wifi "TestNet-5G" 20
  sleep 1.2

  echo "  -> Wi-Fi: Medium Signal (55%)"
  quickshell ipc call test wifi "TestNet-5G" 55
  sleep 1.2

  echo "  -> Wi-Fi: Strong Signal (95%)"
  quickshell ipc call test wifi "TestNet-5G" 95
  sleep 1.2

  echo "  -> Wi-Fi: Disconnected"
  quickshell ipc call test wifi "disconnected" 0
  sleep 1.2

  echo "  -> Ethernet: Connected (10.0.0.2/24)"
  quickshell ipc call test ethernet 10.0.0.2/24
  sleep 1.2

  echo "  -> Updates: Low Tier (3 Arch, 1 AUR, 0 Flatpak)"
  quickshell ipc call test updates 3 1 0
  sleep 1.2

  echo "  -> Updates: Noticeable Tier (25 Arch, 4 AUR, 5 Flatpak)"
  quickshell ipc call test updates 25 4 5
  sleep 1.2

  echo "  -> Updates: Critical Tier (60 Arch, 12 AUR, 10 Flatpak)"
  quickshell ipc call test updates 60 12 10
  sleep 2.0

  echo "  -> Resetting bar modules to live system state"
  quickshell ipc call test reset

  echo "--- 12. OSD & Hardware IPC ---"
  echo "  -> OSD IPC: Volume 65%"
  quickshell ipc call osd show '{"type":"volume","value":0.65,"icon":"󰕾","muted":false}'
  sleep 0.8

  echo "  -> OSD IPC: Muted"
  quickshell ipc call osd show '{"type":"volume","value":0.0,"icon":"󰖁","muted":true}'
  sleep 0.8

  echo "  -> OSD IPC: Caps Lock"
  quickshell ipc call osd show '{"type":"capslock","value":1,"icon":"󰪛","muted":false}'
  sleep 0.8

  echo "  -> Hardware IPC: volUp / volMute / briDown"
  quickshell ipc call hw volUp
  sleep 0.6
  quickshell ipc call hw volMute
  sleep 0.6
  quickshell ipc call hw volMute
  sleep 0.6
  quickshell ipc call hw briDown
}

run_lint_tests() {
  echo "--- Static Checks (qmllint + bash -n) ---"
  qmllint $(find . -name '*.qml')
  bash -n scripts/*.sh tests.sh
  echo "[PASS] qmllint and bash -n passed"
}

case "$mode" in
  notifs) run_notif_tests ;;
  pills|hw) run_pill_tests ;;
  lint) run_lint_tests ;;
  reset) quickshell ipc call test reset ;;
  *)
    run_notif_tests
    run_pill_tests
    ;;
esac
