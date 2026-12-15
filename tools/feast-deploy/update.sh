#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

# The timer is the sole writer of the release symlink. Manual invocations share its lock.
exec 9>/run/lock/kawari-deploy.lock
flock -n 9 || exit 0

root=/opt/kawari
state=/var/lib/kawari
build=/var/lib/kawari-build
repo=$build/source
branch=master
services=(admin frontier lobby login patch web world)

build_as() {
    runuser -u kawari-build -- env HOME="$build" PATH="$build/.cargo/bin:/usr/bin:/bin" \
        CARGO_BUILD_JOBS=2 CARGO_PROFILE_RELEASE_DEBUG=0 CARGO_PROFILE_RELEASE_LTO=false "$@"
}

write_config() {
    local address=$1
    cat > "$state/config.yaml.new" <<EOF
filesystem:
  game_path: $root/bundle/game
  additional_search_paths: [$root/bundle/data]
  navimesh_path: $root/bundle/navimesh
world:
  generate_navmesh: false
  language: en
  listen_address: 0.0.0.0
  server_name: $address
admin:
  listen_address: 127.0.0.1
frontier:
  listen_address: 0.0.0.0
  server_name: http://$address:21058
lobby:
  listen_address: 0.0.0.0
  server_name: $address
login:
  listen_address: 0.0.0.0
  server_name: http://$address:21060
patch:
  listen_address: 0.0.0.0
  server_name: http://$address:21061
web:
  listen_address: 0.0.0.0
  server_name: http://$address:21062
EOF
    chmod 644 "$state/config.yaml.new"
    mv -f "$state/config.yaml.new" "$state/config.yaml"
}

healthy() {
    for attempt in {1..45}; do
        if systemctl is-active --quiet kawari.service &&
            [[ "$(curl -fsS --max-time 2 http://127.0.0.1:21064/healthcheck 2>/dev/null)" == 1 ]] &&
            curl -fsS --max-time 2 http://127.0.0.1:21062/.well-known/xiv >/dev/null 2>&1 &&
            curl -fsS --max-time 2 http://127.0.0.1:21060/_private/users >/dev/null 2>&1; then
            return 0
        fi
        sleep 2
    done
    return 1
}

if [[ ! -d "$repo/.git" ]]; then
    build_as git clone --single-branch --branch "$branch" https://github.com/eigne/Kawari.git "$repo"
fi
build_as git -C "$repo" fetch origin "$branch"
revision=$(build_as git -C "$repo" rev-parse "origin/$branch")
release="$root/releases/$revision"
previous=$(readlink -f "$root/current" || true)
address=$(tailscale ip -4 2>/dev/null || true)
address=${address:-127.0.0.1}
old_address=$(cat "$root/address" 2>/dev/null || true)

if [[ "$release" == "$previous" ]]; then
    if [[ "$address" != "$old_address" ]]; then
        write_config "$address"
        systemctl restart kawari.service
        healthy
        printf '%s\n' "$address" > "$root/address"
    fi
    exit 0
fi

if [[ "$revision" == "$(cat "$root/rejected-revision" 2>/dev/null || true)" ]]; then
    exit 0
fi

if [[ ! -d "$release" ]]; then
    build_as git -C "$repo" checkout --detach "$revision"
    bundled_version=$(tr -d '\r\n' < "$root/bundle/game/ffxivgame.ver")
    if ! grep -Fx "SUPPORTED_GAME_VERSION: \"$bundled_version\"" "$repo/resources/data/constants.yml"; then
        printf 'Commit %s requires different game data. Keeping the current release.\n' "$revision" >&2
        exit 1
    fi
    ln -sfn "$root/oodle" "$repo/oodle"
    (
        cd "$repo"
        build_as cargo build --locked --release --features kawari/oodle \
            -p kawari-admin -p kawari-frontier -p kawari-lobby -p kawari-login \
            -p kawari-patch -p kawari-web -p kawari-world
    )
    staged=$(mktemp -d "$root/releases/.stage.XXXXXX")
    trap 'rm -rf -- "$staged"' EXIT
    chmod 755 "$staged"
    mkdir "$staged/bin"
    for service in "${services[@]}"; do
        install -m 755 "$repo/target/release/kawari-$service" "$staged/bin/"
    done
    cp -a "$repo/resources" "$staged/resources"
    chown -R root:root "$staged"
    mv "$staged" "$release"
    trap - EXIT
fi

systemctl stop kawari.service
backup=$(mktemp -d "$root/rollback.XXXXXX")
for database in "$state"/{world,login}.db*; do
    [[ ! -f "$database" ]] || cp -a "$database" "$backup/"
done
if [[ -f "$state/config.yaml" ]]; then cp -a "$state/config.yaml" "$backup/"; fi
switch_release() {
    ln -sfn "$1" "$root/current.next"
    mv -Tf "$root/current.next" "$root/current"
}
switch_release "$release"
write_config "$address"
if systemctl start kawari.service && healthy; then
    printf '%s\n' "$address" > "$root/address"
    printf 'Deployed %s\n' "$revision"
    rm -rf -- "$backup"
    # Keep the deployed release and its predecessor. Cargo retains its own separate build cache.
    for candidate in "$root"/releases/[0-9a-f]*; do
        [[ "$candidate" == "$release" || "$candidate" == "$previous" ]] || rm -rf -- "$candidate"
    done
else
    journalctl -u kawari.service -n 50 --no-pager >&2
    systemctl stop kawari.service
    rm -f -- "$state"/{world,login}.db*
    for saved in "$backup"/*; do cp -a "$saved" "$state/"; done
    rm -rf -- "$backup"
    if [[ -n "$previous" && -d "$previous" ]]; then
        switch_release "$previous"
        systemctl start kawari.service
    else
        rm -f "$root/current"
    fi
    printf '%s\n' "$revision" > "$root/rejected-revision"
    exit 1
fi
