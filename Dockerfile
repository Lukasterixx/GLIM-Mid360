FROM koide3/glim_ros2:humble_cuda12.2

ENV DEBIAN_FRONTEND=noninteractive
SHELL ["/bin/bash", "-lc"]

ENV LIVOX_WS=/root/ws_livox
ENV LIVOX_SDK_DIR=/root/Livox-SDK2
ENV LIVOX_SDK_PREFIX=/usr/local

# Install CycloneDDS and Livox build dependencies
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      git \
      build-essential \
      cmake \
      python3-colcon-common-extensions \
      ros-humble-rmw-cyclonedds-cpp \
      ros-humble-rviz2 \
      ros-humble-pcl-ros \
      ros-humble-pcl-conversions \
      libpcl-dev && \
    rm -rf /var/lib/apt/lists/*

# Install Livox SDK2
RUN git clone --depth 1 https://github.com/Livox-SDK/Livox-SDK2.git ${LIVOX_SDK_DIR} && \
    cd ${LIVOX_SDK_DIR} && \
    mkdir -p build && cd build && \
    cmake .. -DCMAKE_INSTALL_PREFIX="${LIVOX_SDK_PREFIX}" && \
    make -j$(nproc) && \
    make install && \
    echo "${LIVOX_SDK_PREFIX}/lib" >/etc/ld.so.conf.d/livox_sdk.conf && \
    ldconfig

# Build Livox ROS driver in its own overlay workspace
WORKDIR ${LIVOX_WS}/src
RUN git clone --depth 1 https://github.com/Livox-SDK/livox_ros_driver2.git
COPY MID360_config.json ${LIVOX_WS}/src/livox_ros_driver2/config/MID360_config.json
COPY MID360s_config.json ${LIVOX_WS}/src/livox_ros_driver2/config/MID360s_config.json
COPY glim_MID360s_launch.py ${LIVOX_WS}/src/livox_ros_driver2/launch_ROS2/glim_MID360s_launch.py
COPY mid360_driver_only.launch.py ${LIVOX_WS}/src/livox_ros_driver2/launch_ROS2/glim_MID360_launch.py

RUN source /opt/ros/humble/setup.bash && \
    cd ${LIVOX_WS}/src/livox_ros_driver2 && \
    ./build.sh humble

COPY run_with_livox.sh /usr/local/bin/run_with_livox.sh
RUN chmod +x /usr/local/bin/run_with_livox.sh && \
    echo 'source /opt/ros/humble/setup.bash' >> /root/.bashrc && \
    echo 'source /root/ws_livox/install/setup.bash' >> /root/.bashrc

# Set CycloneDDS as the default RMW implementation
ENV RMW_IMPLEMENTATION=rmw_cyclonedds_cpp

WORKDIR /root
