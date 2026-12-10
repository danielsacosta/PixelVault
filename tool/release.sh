#!/usr/bin/env bash
# The phone APK, from the "apk" GitHub Release (android-apk.yml).
#   tool/release.sh        builds the pushed HEAD in Actions (~15 min), then downloads it
#   tool/release.sh get    downloads the current release only
# The file lands in .logs/apk/PixelVault-<sha>.apk.
source "$(dirname "$0")/_lib.sh"
cd "$ROOT"
REPO=$(git remote get-url origin | sed -E 's#.*github.com[:/]##; s#\.git$##')
WF=android-apk.yml
OUT="$LOGS/apk"; mkdir -p "$OUT"
api() { gh api "repos/$REPO/$@"; }

download() {
  local id name
  read -r id name < <(api releases/tags/apk --jq '.assets[0] | "\(.id) \(.name)"' 2>/dev/null) || { echo "✗ there is no apk release yet: run tool/release.sh"; exit 1; }
  rm -f "$OUT"/*.apk
  api "releases/assets/$id" -H "Accept: application/octet-stream" >"$OUT/$name"
  echo "✓ ${OUT#$ROOT/}/$name ($(du -h "$OUT/$name" | cut -f1))"
}

if [[ "${1:-}" == get ]]; then download; exit; fi

git fetch -q origin "$(git rev-parse --abbrev-ref HEAD)"
[[ "$(git rev-parse HEAD)" == "$(git rev-parse FETCH_HEAD)" ]] || { echo "✗ push HEAD first: the release is built from the pushed commit"; exit 1; }
before=$(api "actions/workflows/$WF/runs?per_page=1" --jq '.workflow_runs[0].id // 0')
api "actions/workflows/$WF/dispatches" -X POST -f "ref=$(git rev-parse --abbrev-ref HEAD)" -f "inputs[ref]=$(git rev-parse HEAD)" >/dev/null
echo "… building $(git rev-parse --short HEAD) in Actions"
end=$((SECONDS + 60 * 60))
while ((SECONDS < end)); do
  sleep 30
  r=$(api "actions/workflows/$WF/runs?per_page=1" --jq '.workflow_runs[0] | "\(.id) \(.status) \(.conclusion) \(.html_url)"')
  read -r id status conclusion url <<<"$r"
  [[ "$id" == "$before" || "$status" != completed ]] && continue
  [[ "$conclusion" == success ]] || { echo "✗ build $conclusion: $url"; exit 1; }
  echo "✓ build ($url)"; download; exit
done
echo "✗ no build after 60 min"; exit 1
