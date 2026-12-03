#!/bin/sh

IMAGE=ghcr.io/ruitaodong/xpra-docker

docker run -d\
  --restart=unless-stopped\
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
  ${IMAGE} xpra start :100 --daemon=no "$@"
