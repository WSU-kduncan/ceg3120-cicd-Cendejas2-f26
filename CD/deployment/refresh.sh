#!/bin/bash

CONTAINER_NAME="webapp"
IMAGE_NAME="loosegoose38/project6:latest"
HOST_PORT=8080
CONTAINER_PORT=80

docker stop $CONTAINER_NAME 2>/dev/null || true
docker rm $CONTAINER_NAME 2>/dev/null || true

docker pull $IMAGE_NAME

docker run -d \
	--name $CONTAINER_NAME \
	--restart always \
	-p $HOST_PORT:$CONTAINER_PORT \
	$IMAGE_NAME
