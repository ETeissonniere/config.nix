# The release list is dominated by nightlies and mobile builds.
release=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/pingdotgg/t3code/releases/latest)
version=${release#https://github.com/pingdotgg/t3code/releases/tag/v}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]

if [[ $(nix eval --raw .#t3code.version) == "$version" ]]; then
  exit 0
fi

nix-update --flake --version "$version" t3code.unwrapped
nix-update --flake --version=skip --no-src t3code.resourceMonitor
for backend in kde hyprland; do
  nix-update --flake --version=skip --no-src "t3code.unwrapped.captureHelpers.$backend"
done
