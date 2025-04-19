#!/usr/bin/env bash
# Exchange the four public files over a private Docker bridge.
set -euo pipefail
network=$(docker network create --internal "clock-peers-$$")
nodes=()
cleanup() {
  for node in "${nodes[@]}"; do docker rm -fv "$node" >/dev/null || true; done
  docker network rm "$network" >/dev/null
}
trap cleanup EXIT
for role in origin reader; do
  node=$(docker run --network "$network" --network-alias "$role" --read-only \
    --tmpfs /tmp --user 10001:10001 --env IPFS_PATH=/tmp/node -d \
    --entrypoint /bin/sh ipfs/kubo:v0.39.0 -eu -c '
      ipfs init --empty-repo >/dev/null
      ipfs bootstrap rm --all >/dev/null
      ipfs config --json Discovery.MDNS.Enabled false
      ipfs config Routing.Type none
      exec ipfs daemon --migrate=false
    ')
  nodes+=("$node")
done
origin=${nodes[0]}
reader=${nodes[1]}
for node in "${nodes[@]}"; do
  for attempt in {1..30}; do
    if docker exec "$node" ipfs swarm peers >/dev/null 2>&1; then break; fi
    if (( attempt == 30 )); then echo 'Peer startup timed out' >&2; exit 1; fi
    sleep 1
  done
  test -z "$(docker exec "$node" ipfs swarm peers)"
done

files=(index.html offline.js clock.css moscow.svg)
tar -C build/site -cf - "${files[@]}" |
  docker exec -i "$origin" sh -ec 'mkdir /tmp/site && tar -C /tmp/site -xf -'
cid=$(docker exec "$origin" ipfs add -Qr --cid-version=1 /tmp/site)
test "$cid" = "$(cat build/site.cid)"
peer=$(docker exec "$origin" ipfs id -f='<id>')
docker exec "$reader" ipfs swarm connect "/dns4/origin/tcp/4001/p2p/$peer" >/dev/null
test "$(docker exec "$reader" ipfs swarm peers | wc -l)" -eq 1
for file in "${files[@]}"; do
  docker exec "$reader" wget -qO- -T 20 "http://127.0.0.1:8080/ipfs/$cid/$file" |
    cmp - "build/site/$file"
done
echo "One peer, four HTTP gateway responses matched offline CID $cid"
# Kubo updates bandwidth counters asynchronously.
for attempt in {1..10}; do
  stats=$(docker exec "$reader" ipfs stats bw)
  if grep -Eq '^TotalIn: [1-9]' <<< "$stats"; then
    break
  fi
  sleep 1
done
echo "$stats"
grep -Eq '^TotalIn: [1-9]' <<< "$stats"
