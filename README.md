# GLIM + Livox MID360S — Dockerised SLAM

Real-time LiDAR-inertial SLAM using [GLIM](https://github.com/koide3/glim) and the Livox MID360S, fully containerised with Docker.  Updated for the **MID360S** (default). The original MID360 is also supported — see [Switching sensors](#switching-sensors) below.

---

## Prerequisites

Tested on Ubuntu 20.04, 22.04, and 24.04.

### 1. Docker

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
# Log out and back in for the group change to take effect
```

### 2. Docker Compose v2

```bash
sudo apt-get install -y docker-compose-plugin
docker compose version   # should print v2.x
```

### 3. NVIDIA Container Toolkit (for GPU-accelerated GLIM)

```bash
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
  | sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
  | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
  | sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list
sudo apt-get update && sudo apt-get install -y nvidia-container-toolkit
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
```

### 4. Fix Docker DNS (if builds fail resolving package mirrors)

If `docker compose build` times out resolving `archive.ubuntu.com` or `packages.ros.org`:

```bash
echo '{"dns": ["8.8.8.8", "8.8.4.4"]}' | sudo tee /etc/docker/daemon.json
sudo systemctl restart docker
```

---

## Network setup

The Livox MID360S communicates over a dedicated Ethernet link.

### Assign a static IP to your Ethernet interface

```bash
# Find your Ethernet interface name (e.g. eno1, eth0)
ip link show

# Add a static IP on the same subnet as the lidar
sudo ip addr add 192.168.1.50/24 dev <interface>
```

To make it persistent across reboots, create `/etc/netplan/99-livox.yaml`:

```yaml
network:
  version: 2
  ethernets:
    <interface>:
      addresses:
        - 192.168.1.50/24
```

```bash
sudo netplan apply
```

### Verify connectivity

```bash
ping 192.168.1.156   # default MID360S IP
```

If ping fails, check that your host IP and the lidar IP are on the same subnet.

### Update the sensor config

Edit `MID360s_config.json` and set the correct IPs:

| Field | Value |
|---|---|
| `lidar_configs[0].ip` | your lidar's IP (default `192.168.1.156`) |
| `host_net_info[0].host_ip` | your machine's IP on that interface (default `192.168.1.50`) |

---

## Clone and build

```bash
git clone <this-repo> GLIM-Mid360
cd GLIM-Mid360

xhost +local:docker          # allow the container to open GUI windows
docker compose build         # builds the image (~10 min first time)
docker compose up
```

The container will:
1. Tune UDP kernel buffers for reliable high-rate point cloud reception
2. Start the Livox MID360S driver (publishing `PointCloud2` on `/livox/lidar` and IMU on `/livox/imu`)
3. Set the driver thread to real-time priority 90
4. Start GLIM SLAM

### Visualise in RViz2

Open a second terminal on the host:

```bash
# Install RViz2 if needed
sudo apt-get install -y ros-$(ros2 version | grep -oP '\w+(?= \()' | head -1)-rviz2

source /opt/ros/$(ls /opt/ros | tail -1)/setup.bash
rviz2
```

Useful topics to add in RViz2:

| Topic | Type | Shows |
|---|---|---|
| `/glim_ros/aligned_points` | `PointCloud2` | Live aligned scan |
| `/glim_ros/map` | `PointCloud2` | Accumulated map |
| `/glim_ros/odom` | `Odometry` | Odometry estimate |
| `/livox/lidar` | `PointCloud2` | Raw lidar points |

---

## Switching sensors

### Default — MID360S

`docker-compose.yaml` uses `glim_MID360s_launch.py` (via `run_with_livox.sh`) and reads `MID360s_config.json`.

### Switch to the original MID360

**1.** Edit `run_with_livox.sh` — change the driver launch line:

```bash
# From:
ros2 launch livox_ros_driver2 glim_MID360s_launch.py &
# To:
ros2 launch livox_ros_driver2 glim_MID360_launch.py &
```

**2.** Edit `MID360_config.json` and set your IPs:

```json
"cmd_data_ip": "<your-host-ip>",
"push_msg_ip": "<your-host-ip>",
"point_data_ip": "<your-host-ip>",
"imu_data_ip": "<your-host-ip>",
...
"ip": "<lidar-ip>"
```

**3.** Rebuild and run:

```bash
docker compose build
docker compose up
```

The MID360 and MID360S use the same `lidar_type: 8` and publish on the same `/livox/lidar` and `/livox/imu` topics, so the GLIM config does not need to change.

---

## GLIM configuration

GLIM reads its config from `glim_config/` which is bind-mounted into the container at `/glim/config`. Edit the JSON files there to tune SLAM behaviour — no rebuild required.

Key files:

| File | Controls |
|---|---|
| `config_ros.json` | ROS topics, TF frames, extension modules |
| `config_sensors.json` | IMU noise params, LiDAR–IMU extrinsics |
| `config_odometry_gpu.json` | Odometry estimation (GPU) |
| `config_sub_mapping.json` | Local submap building |
| `config_global_mapping.json` | Loop closure and global optimisation |

---

## Troubleshooting

**No topics published after driver starts**
- Check `ping <lidar-ip>` from the host
- Verify `host_ip` in the sensor config matches your actual interface IP (`ip addr show`)
- Ensure no firewall is blocking UDP ports 56100–56500

**GLIM crashes immediately**
- Confirm `config_ros.json` has `imu_topic` and `points_topic` set (empty strings will crash)
- Check the `glim_config/` directory is not empty

**X11 / RViz2 fails to open**
- Run `xhost +local:docker` before `docker compose up`
- On Wayland: `export DISPLAY=:0` (or check `echo $DISPLAY`) before running

**Docker build DNS failure**
- See [Fix Docker DNS](#4-fix-docker-dns-if-builds-fail-resolving-package-mirrors) above
