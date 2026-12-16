# Aseprite Linux Builder

This repo contains:

- a GitHub Actions workflow that builds Aseprite for Linux and publishes a draft release
- a local Linux build script that builds the latest Aseprite release and updates the app in the `asperite` parent directory

## Local Linux build (updates installed app)

From this directory:

```bash
./build-linux.sh
```

By default the script installs into `../../` relative to this repo (the `asperite` directory that contains the `aseprite` binary and `data/`).

You can also pass an explicit install directory:

```bash
./build-linux.sh /path/to/asperite
```

### Requirements (Ubuntu/Debian)

```bash
sudo apt-get update
sudo apt-get install -y g++ clang cmake ninja-build unzip curl python3 \
  libx11-dev libxcursor-dev libxi-dev libxrandr-dev libgl1-mesa-dev libfontconfig1-dev
```

The script downloads the matching prebuilt Skia (`m124`) and the latest Aseprite source release, builds it, then copies the resulting binary/data into the target directory.

## GitHub Actions workflow

The workflow in `.github/workflows/aseprite_build_deploy.yml`:

1. Checks the latest official Aseprite release
2. Downloads the matching prebuilt Skia
3. Builds Aseprite on `ubuntu-latest`
4. Packages the build and uploads it to a draft GitHub release

It runs on pushes to `master`, on a daily schedule, and manually via `workflow_dispatch`.

## Notes

- Keep supporting Aseprite at https://aseprite.org/#buy
- This project is only a build helper; Aseprite is developed by the Aseprite team.
