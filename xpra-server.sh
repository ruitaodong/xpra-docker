#!/bin/sh

IMAGE=ghcr.io/ruitaodong/xpra-docker

docker run --rm -d\
  --name xpra-server\
  --user $(id -u)\
  --hostname=$(hostname)\
  --device /dev/dri\
  --group-add video\
  -v /tmp/.X11-unix:/tmp/.X11-unix\
  -v /etc/passwd:/etc/passwd:ro\
  -v ${HOME}/.xpra:${HOME}/.xpra\
  -e XDG_RUNTIME_DIR=${HOME}/.xpra\
  -e XPRA_PRIVATE_XAUTH=True\
  ${IMAGE} xpra start :100\
  --daemon=no\
  --mdns=no\
  --dbus-launch=no\
  --dbus-proxy=no\
  --webcam=no\
  --printing=no\
  --pulseaudio=no\
  --speaker=disabled\
  --microphone=disabled\
  --bell=no\
  --system-tray=no\
  --notifications=no\
  --xsettings=no\
  --file-transfer=no\
  --open-files=no\
  --forward-xdg-open=no\
  --start-new-commands=no\
  --remote-logging=no\
  --sharing=no\
  --av-sync=no\
  "$@"
