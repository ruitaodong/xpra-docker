#!/bin/sh

IMAGE=ghcr.io/ruitaodong/xpra-docker

docker run --rm -ti\
  --name xpra-server\
  --user $(id -u)\
  --hostname=$(hostname)\
  --device /dev/dri\
  --group-add video\
  -v /tmp/.X11-unix:/tmp/.X11-unix\
  -v /etc/passwd:/etc/passwd:ro\
  -v ${HOME}/.xpra:/run/user/$(id -u)/xpra\
  -v ${HOME}/.xpra:${HOME}\
  -v ${HOME}/.xpra/xpra:${HOME}/xpra\
  -v ${HOME}/.xpra/xpra:/run/xpra\
  -e XDG_RUNTIME_DIR=${HOME}/xpra\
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

