#!/bin/sh

IMAGE=ghcr.io/ruitaodong/xpra-docker-client
export CONTAINER_DEFAULT_PLATFORM=linux/arm64

exec container run --rm -d\
  -v /tmp/.X11-unix/X0:/tmp/.X11-unix/X0\
  -v ${SSH_AUTH_SOCK}:/var/host-services/ssh-auth.sock\
  -v ${HOME}/.xpra:/etc/xpra:ro\
  -e SSH_AUTH_SOCK=/var/host-services/ssh-auth.sock\
  -e DISPLAY=:0\
  --name=$(hostname)\
  "$IMAGE" sleep infinity
