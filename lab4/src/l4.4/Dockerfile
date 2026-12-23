# Lab 4, L4.4: the published alwayson image of abox feat/temporal-demo with one file replaced:
# the alwayson binary, built from commit 8ee46f37 plus lab4/patches/0001-*.patch. The MCP servers,
# the entrypoint and the CA bundle are those of the published image.
# Build context: a directory that holds only the binary, named "alwayson".
#   docker build -t alwayson-lab4:TAG -f lab4/src/l4.4/Dockerfile /tmp/lab4-l4.4/ctx
FROM ghcr.io/triageagent-dev/alwayson@sha256:22f536ff1cda47714b0e214278a2f3b513123c21a6e5866e9ac33c2741f7985f
# go build writes the file with mode 0755; COPY keeps the mode.
COPY alwayson /usr/local/bin/alwayson
