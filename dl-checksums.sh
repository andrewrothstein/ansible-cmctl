#!/usr/bin/env bash
set -e
DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT

# cmctl < 2.0.0 was released from cert-manager/cert-manager, without a checksums file:
# https://github.com/cert-manager/cert-manager/releases/download/v1.7.1/cmctl-linux-amd64.tar.gz
# cmctl >= 2.0.0 is released from cert-manager/cmctl, with a checksums file
# (the tar.gz archives start at 2.1.0):
# https://github.com/cert-manager/cmctl/releases/download/v2.6.2/cmctl_linux_amd64.tar.gz
# https://github.com/cert-manager/cmctl/releases/download/v2.6.2/checksums.txt
MIRROR_V1=https://github.com/cert-manager/cert-manager/releases/download
MIRROR_V2=https://github.com/cert-manager/cmctl/releases/download

fetch() {
    local url=$1
    local lfile=$2
    if ! curl -fsSL --proto '=https' --tlsv1.2 -o "$lfile" "$url"; then
        echo "ERROR: failed to download $url" >&2
        exit 1
    fi
}

emit() {
    local url=$1
    local platform=$2
    local sum=$3
    if ! [[ "$sum" =~ ^[0-9a-f]{64}$ ]]; then
        echo "ERROR: bad sha256 for $url: '$sum'" >&2
        exit 1
    fi
    printf "    # %s\n" "$url"
    printf "    %s: sha256:%s\n" "$platform" "$sum"
}

# hash the downloaded archive
dl_v1() {
    local ver=$1
    local os=$2
    local arch=$3
    local archive_type=${4:-tar.gz}
    local platform="${os}-${arch}"
    local file="cmctl-${platform}.${archive_type}"
    local url="${MIRROR_V1}/v${ver}/${file}"
    local lfile="${DIR}/cmctl-${platform}-${ver}.${archive_type}"
    fetch "$url" "$lfile"
    emit "$url" "$platform" "$(sha256sum "$lfile" | awk '{print $1}')"
    rm -f "$lfile"
}

# look the archive up in the upstream checksums file
dl_v2() {
    local ver=$1
    local lchecksums=$2
    local os=$3
    local arch=$4
    local archive_type=${5:-tar.gz}
    local platform="${os}-${arch}"
    local file="cmctl_${os}_${arch}.${archive_type}"
    local url="${MIRROR_V2}/v${ver}/${file}"
    emit "$url" "$platform" "$(awk -v f="$file" '$2 == f || $2 == "*" f {print $1}' "$lchecksums")"
}

dl_ver() {
    local ver=$1
    if [ "${ver%%.*}" -ge 2 ]; then
        local lchecksums="${DIR}/checksums-${ver}.txt"
        fetch "${MIRROR_V2}/v${ver}/checksums.txt" "$lchecksums"
        printf "  # %s\n" "${MIRROR_V2}/v${ver}/checksums.txt"
        printf "  '%s':\n" "$ver"
        dl_v2 "$ver" "$lchecksums" darwin amd64
        dl_v2 "$ver" "$lchecksums" darwin arm64
        dl_v2 "$ver" "$lchecksums" linux amd64
        dl_v2 "$ver" "$lchecksums" linux arm
        dl_v2 "$ver" "$lchecksums" linux arm64
        dl_v2 "$ver" "$lchecksums" linux ppc64le
        dl_v2 "$ver" "$lchecksums" linux s390x
        dl_v2 "$ver" "$lchecksums" windows amd64
    else
        printf "  '%s':\n" "$ver"
        dl_v1 "$ver" darwin amd64
        dl_v1 "$ver" darwin arm64
        dl_v1 "$ver" linux amd64
        dl_v1 "$ver" linux arm
        dl_v1 "$ver" linux arm64
        dl_v1 "$ver" linux ppc64le
        dl_v1 "$ver" linux s390x
        dl_v1 "$ver" windows amd64
    fi
}

for v in "${@:-2.7.0}"; do
    dl_ver "$v"
done
