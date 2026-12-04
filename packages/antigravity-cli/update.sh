package=packages/antigravity-cli/default.nix
base=https://storage.googleapis.com/antigravity-public/antigravity-cli
version=$(curl -fsSL "$base/latest")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
manifest=$(curl -fsSL "$base/$version/manifest.json")
build=$(jq -er '.platforms."linux-x64".url | split("/") | .[-3]' <<< "$manifest")
[[ $build == "$version"-* && ${build#*-} =~ ^[0-9]+$ ]]

current=$(nix eval --raw .#antigravity-cli.wholeVersion)
if [[ $current == "$build" ]]; then
  exit 0
fi

updated=$(sed -e "s/version = \"[0-9.]*\"/version = \"$version\"/" \
  -e "s/buildId = \"[0-9]*\"/buildId = \"${build#*-}\"/" "$package")
for system in x86_64-linux aarch64-linux aarch64-darwin; do
  src=$(nix eval --raw ".#packages.$system.antigravity-cli.src.url")
  hash=$(nix store prefetch-file --json "${src//"$current"/"$build"}" | jq -er .hash)
  old_hash=$(nix eval --raw ".#packages.$system.antigravity-cli.src.outputHash")
  updated=${updated//"$old_hash"/"$hash"}
done
printf '%s\n' "$updated" > "$package"
