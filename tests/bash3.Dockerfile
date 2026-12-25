FROM bash:3.2
RUN apk add --no-cache git make && git clone -q --depth 1 --branch v1.14.0 https://github.com/bats-core/bats-core /bats && /bats/install.sh /usr/local
