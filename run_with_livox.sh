#!/bin/bash
set -euo pipefail

LIVOX_PID=""

shutdown() {
  if [ -n "$LIVOX_PID" ] && kill -0 "$LIVOX_PID" 2>/dev/null; then
    echo "[container] Stopping Livox driver..."
    kill -INT "$LIVOX_PID" 2>/dev/null || true
    for _ in 1 2 3 4 5; do
      if ! kill -0 "$LIVOX_PID" 2>/dev/null; then
        wait "$LIVOX_PID" 2>/dev/null || true
        return
      fi
      sleep 1
    done
    kill -TERM "$LIVOX_PID" 2>/dev/null || true
    wait "$LIVOX_PID" 2>/dev/null || true
  fi
}

trap 'shutdown; exit 0' INT TERM

set +u
source /opt/ros/humble/setup.bash
source /root/ws_livox/install/setup.bash
set -u

if sysctl -w net.core.rmem_max=2147483647 >/dev/null 2>&1; then
  echo "[container] Kernel UDP receive buffer max set."
else
  echo "[container] WARNING: Could not set net.core.rmem_max; run privileged for best Livox UDP performance."
fi

sysctl -w net.core.rmem_default=2147483647 >/dev/null 2>&1 || true
sysctl -w net.core.wmem_max=2147483647 >/dev/null 2>&1 || true
sysctl -w net.core.wmem_default=2147483647 >/dev/null 2>&1 || true

echo "[container] Starting Livox MID360S driver..."
ros2 launch livox_ros_driver2 glim_MID360s_launch.py &
LIVOX_PID=$!

sleep "${LIVOX_PRIORITY_DELAY:-5}"
DRIVER_PID="$(pgrep -f livox_ros_driver2_node | head -n 1 || true)"
if [ -n "$DRIVER_PID" ]; then
  if chrt -f -p "${LIVOX_RT_PRIORITY:-90}" "$DRIVER_PID" 2>/dev/null; then
    echo "[container] Livox driver real-time priority set to ${LIVOX_RT_PRIORITY:-90}."
  else
    echo "[container] WARNING: Could not set Livox driver real-time priority."
  fi
else
  echo "[container] WARNING: Livox driver process was not found for priority tuning."
fi

echo "[container] Starting GLIM..."
"$@" &
GLIM_PID=$!

wait "$GLIM_PID"
STATUS=$?
shutdown
exit "$STATUS"
