FROM eclipse-temurin:17-jdk

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    unzip \
    git \
    ca-certificates \
    openssl \
    golang-go \
    && rm -rf /var/lib/apt/lists/*

ENV GOPATH=/root/go \
    PATH="/root/go/bin:${PATH}"

RUN go install github.com/lindell/connect-iq-sdk-manager-cli@latest

RUN mkdir -p /root/.Garmin/ConnectIQ

COPY docker/garmin-builder/build.sh /usr/local/bin/garmin-build
RUN chmod +x /usr/local/bin/garmin-build

WORKDIR /workspace
CMD ["/usr/local/bin/garmin-build"]
