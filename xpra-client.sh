#!/bin/sh

IMAGE=ghcr.io/ruitaodong/xpra-docker-client

docker_run="docker run --hostname=$(hostname)"
if command -v container; then
    export CONTAINER_DEFAULT_PLATFORM=linux/arm64
    docker_run="container run";
fi

exec ${docker_run} --rm --no-dns -d\
  -v /var/run:/var/run/systemd/resolve:ro\
  -v /tmp/.X11-unix/X0:/tmp/.X11-unix/X0\
  -v ${SSH_AUTH_SOCK}:/var/host-services/ssh-auth.sock\
  -v ${HOME}/.xpra:/etc/xpra:ro\
  -e SSH_AUTH_SOCK=/var/host-services/ssh-auth.sock\
  -e DISPLAY=:0\
  --name=$(hostname)\
  "$IMAGE" sh -c "ln -sf /var/run/systemd/resolve/resolv.conf /etc; sleep infinity"
