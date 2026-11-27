#!/usr/bin/env bash
# =============================================================================
# OpenNutriTracker — Linux toolchain bootstrap
# Tested on Ubuntu 26.04 x86_64; expects 22.04+ (apt, systemd, glibc 2.35+).
# =============================================================================
#
# Installs everything needed to build, run and debug an Android APK into ONE
# self-contained prefix instead of scattering it across your home directory:
#
#   $ONT_PREFIX/                     (default: ~/ont-toolchain)
#     jdk17/            Temurin 17.0.21.1+2 — Gradle needs Java 17, not 21
#     android-sdk/      cmdline-tools 19.0, platform-tools, platforms;android-36,
#                       build-tools;36.0.0, ndk;28.2.13676358, cmake;3.22.1
#     android-home/     ANDROID_USER_HOME — adb keys, AVDs, sdk caches
#     fvm-cache/        FVM_CACHE_PATH — versions/3.44.6, the SDK .fvmrc pins
#     pub-cache/        PUB_CACHE — Dart/pub packages
#     gradle-home/      GRADLE_USER_HOME — Gradle wrapper + Maven cache
#     downloads/        verified archives, reused on re-run
#     bin/              flutter, dart, fvm, sdkmanager, avdmanager, adb
#     env.sh            `source` this to enter the toolchain
#
# Delete the prefix and the machine is clean again — the venv property. The only
# global side effects are apt packages (install-time, root-owned, small) and
# membership in the `kvm` group for the emulator.
#
# Measured cold sizes: Flutter SDK 2.3 GiB, Android SDK incl. NDK 3.3 GiB,
# pub 0.45 GiB, Gradle 8.2 GiB. Budget ~20 GiB free, ~15 min at 30 Mbit/s.
#
# Usage
#   sudo ./tools/dev/setup-linux-toolchain.sh --user "$USER"
#   ./tools/dev/setup-linux-toolchain.sh --skip-apt        # no root at all
#
# Flags
#   --user NAME        required under sudo; user-space work runs as NAME
#   --prefix DIR       install root (default: /home/NAME/ont-toolchain)
#   --repo DIR         checkout to bootstrap (default: this script's repo)
#   --skip-apt         skip the apt step (implies no root needed)
#   --with-emulator    also install emulator + android-36 play-store x86_64
#                      system image, and create the `flutter_emulator` AVD
#   --with-repo        bootstrap the checkout: .env, pub get, codegen, gen-l10n
#   --build-apk        (implies --with-repo) also build a debug APK
#   --no-rc            do not add the `source env.sh` line to ~/.bashrc
#   --check            verify an existing prefix and exit
#   -h, --help         this text
#
# Every archive is pinned by SHA-256/SHA-1 and re-checked on every run, so the
# script is idempotent and safe to interrupt and re-execute.
# =============================================================================
set -Eeuo pipefail

# --- pinned versions ---------------------------------------------------------
FLUTTER_VERSION="3.44.6"          # must equal .fvmrc; ships Dart 3.12.2
FLUTTER_SHA256="a6320fd72e9a2690c08e2a6a70874a30cb120dee7c78f49d2c628bd7c9e20525"
FLUTTER_URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"

FVM_VERSION="4.3.2"
FVM_SHA256="17dfced05f5b0cb32398dadd0691acc2bc458e8c4b0045a781cd5aa6c85f6ecb"
FVM_URL="https://github.com/btwld/fvm/releases/download/${FVM_VERSION}/fvm-${FVM_VERSION}-linux-x64.tar.gz"

# cmdline-tools 19.0 on purpose: 20.0+ still resolves packages fine, but 23.0.0
# declares --licenses "no longer needed" and writes no license files — after
# which Gradle cannot auto-fetch the NDK. 19.0 still writes them.
CLT_VERSION="19.0"
CLT_SHA1="5fdcc763663eefb86a5b8879697aa6088b041e70"
CLT_URL="https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip"
CLT_ZIP="commandlinetools-linux-13114758_latest.zip"

JDK_SHA256="0b0ac5eab6db6abaec68c9913bcddb31321e5da411c45073d520d9c125e6f7b4"
JDK_URL="https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_x64_linux_hotspot_17.0.21.1_2.tar.gz"
JDK_TGZ="OpenJDK17U-jdk_x64_linux_hotspot_17.0.21.1_2.tar.gz"

FLUTTER_TGZ="flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
FVM_TGZ="fvm-${FVM_VERSION}-linux-x64.tar.gz"

# --- SDK packages ------------------------------------------------------------
# compileSdk/targetSdk 36 and minSdk 26 come from android/app/build.gradle;
# ndkVersion is flutter.ndkVersion, which is 28.2.13676358 in Flutter 3.44.6.
NDK_VERSION="28.2.13676358"
SDK_PACKAGES=(
  "platform-tools"
  "platforms;android-36"
  "build-tools;36.0.0"
  "ndk;${NDK_VERSION}"
  "cmake;3.22.1"
)
EMULATOR_PACKAGES=(
  "emulator"
  "system-images;android-36;google_apis_playstore;x86_64"
)
EMULATOR_IMAGE="system-images;android-36;google_apis_playstore;x86_64"
AVD_NAME="flutter_emulator"

# --- defaults ----------------------------------------------------------------
TARGET_USER=""
PREFIX=""
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DO_APT=1
WITH_EMULATOR=0
WITH_REPO=0
BUILD_APK=0
UPDATE_RC=1
CHECK_ONLY=0
USER_PHASE=0

# --- output ------------------------------------------------------------------
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_OK=$'\033[32m'; C_WARN=$'\033[33m'; C_ERR=$'\033[31m'; C_HDR=$'\033[1m'; C_OFF=$'\033[0m'
else
  C_OK=""; C_WARN=""; C_ERR=""; C_HDR=""; C_OFF=""
fi
step() { printf '\n%s==> %s%s\n' "$C_HDR" "$*" "$C_OFF"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '    %s%s%s\n' "$C_OK" "$*" "$C_OFF"; }
warn() { printf '    %sWARN: %s%s\n' "$C_WARN" "$*" "$C_OFF" >&2; }
die()  { printf '\n%sFAIL: %s%s\n' "$C_ERR" "$*" "$C_OFF" >&2; exit 1; }

# --- args --------------------------------------------------------------------
usage() { sed -n '3,46p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --user)          TARGET_USER="${2:?--user needs a value}"; shift 2 ;;
    --user=*)        TARGET_USER="${1#*=}"; shift ;;
    --prefix)        PREFIX="${2:?--prefix needs a value}"; shift 2 ;;
    --prefix=*)      PREFIX="${1#*=}"; shift ;;
    --repo)          REPO_DIR="${2:?--repo needs a value}"; shift 2 ;;
    --repo=*)        REPO_DIR="${1#*=}"; shift ;;
    --skip-apt)      DO_APT=0; shift ;;
    --with-emulator) WITH_EMULATOR=1; shift ;;
    --with-repo)     WITH_REPO=1; shift ;;
    --build-apk)     WITH_REPO=1; BUILD_APK=1; shift ;;
    --no-rc)         UPDATE_RC=0; shift ;;
    --check)         CHECK_ONLY=1; shift ;;
    --user-phase)    USER_PHASE=1; shift ;;   # internal: set by the root phase
    -h|--help)       usage ;;
    *)               die "unknown argument: $1 (try --help)" ;;
  esac
done

REPO_DIR="$(cd "$REPO_DIR" && pwd)"
SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"

# =============================================================================
# ident / paths
# =============================================================================
resolve_identity() {
  if [ "$(id -u)" -eq 0 ] && [ "$USER_PHASE" -eq 0 ]; then
    [ -n "$TARGET_USER" ] || die "run as: sudo $0 --user <your-login>   (or run it without sudo)"
  elif [ -z "$TARGET_USER" ]; then
    TARGET_USER="$(id -un)"
  fi
  TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
  [ -n "$TARGET_HOME" ] && [ -d "$TARGET_HOME" ] || die "no home directory for user '$TARGET_USER'"
  TARGET_GROUP="$(id -gn "$TARGET_USER")"
  PREFIX="${PREFIX:-$TARGET_HOME/ont-toolchain}"
  case "$PREFIX" in /*) ;; *) die "--prefix must be an absolute path (got: $PREFIX)" ;; esac
  PREFIX="${PREFIX%/}"
  DL="$PREFIX/downloads"
}

# The environment every toolchain command runs with.
toolchain_env() {
  printf '%s\n' \
    "ONT_PREFIX=$PREFIX" \
    "JAVA_HOME=$PREFIX/jdk17" \
    "ANDROID_HOME=$PREFIX/android-sdk" \
    "ANDROID_SDK_ROOT=$PREFIX/android-sdk" \
    "ANDROID_USER_HOME=$PREFIX/android-home" \
    "ANDROID_AVD_HOME=$PREFIX/android-home/avd" \
    "FVM_CACHE_PATH=$PREFIX/fvm-cache" \
    "PUB_CACHE=$PREFIX/pub-cache" \
    "GRADLE_USER_HOME=$PREFIX/gradle-home" \
    "FLUTTER_SUPPRESS_ANALYTICS=true" \
    "HOME=$TARGET_HOME"
}

# Run a command with the toolchain environment (and, when root, as the user).
as_user() {
  local -a envp=()
  while IFS= read -r line; do envp+=("$line"); done < <(toolchain_env)
  if [ "$(id -u)" -eq 0 ]; then
    runuser -u "$TARGET_USER" -- env "${envp[@]}" \
      "PATH=$PREFIX/bin:$PREFIX/jdk17/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" "$@"
  else
    env "${envp[@]}" \
      "PATH=$PREFIX/bin:$PREFIX/jdk17/bin:$PATH" "$@"
  fi
}

# =============================================================================
# root phase
# =============================================================================
# =============================================================================
# root phase
# =============================================================================
prepare_prefix() {
  step "prefix $PREFIX"
  mkdir -p "$PREFIX"/{bin,downloads,android-home,fvm-cache/versions,gradle-home,pub-cache}
  chown -R "$TARGET_USER:$TARGET_GROUP" "$PREFIX"
  ok "created and owned by $TARGET_USER"

  [ "$WITH_EMULATOR" -eq 1 ] || return 0
  step "kvm access"
  if ! getent group kvm >/dev/null; then
    warn "no 'kvm' group here — the emulator will fall back to software rendering"
  elif id -nG "$TARGET_USER" | tr ' ' '\n' | grep -qx kvm; then
    ok "$TARGET_USER is already in the kvm group"
  else
    usermod -aG kvm "$TARGET_USER"
    warn "added $TARGET_USER to group kvm — log out and back in for it to apply"
  fi
}

install_apt_packages() {
  step "apt packages"
  # unzip/xz-utils: archive extraction.  libglu1-mesa: Flutter tool + emulator.
  # android-udev-rules: lets a normal user talk to a USB phone over adb without
  #   root (it is the 51-android.rules payload).  just: the repo's task runner.
  # fonts-dejavu-core: keeps emulator tooling output legible.
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    curl ca-certificates unzip xz-utils tar git \
    libglu1-mesa android-udev-rules usbutils just fonts-dejavu-core
  udevadm control --reload-rules >/dev/null 2>&1 || true
  udevadm trigger >/dev/null 2>&1 || true
  ok "installed"
}

root_phase() {
  if [ "$DO_APT" -eq 1 ]; then install_apt_packages; else step "apt packages (skipped)"; fi
  prepare_prefix

  step "continuing as $TARGET_USER"
  local -a fwd=(--user-phase --user "$TARGET_USER" --prefix "$PREFIX" --repo "$REPO_DIR" --skip-apt)
  if [ "$WITH_EMULATOR" -eq 1 ]; then fwd+=(--with-emulator); fi
  if [ "$WITH_REPO" -eq 1 ]; then fwd+=(--with-repo); fi
  if [ "$BUILD_APK" -eq 1 ]; then fwd+=(--build-apk); fi
  if [ "$UPDATE_RC" -eq 0 ]; then fwd+=(--no-rc); fi
  if [ "$CHECK_ONLY" -eq 1 ]; then fwd+=(--check); fi
  runuser -u "$TARGET_USER" -- env -i \
    HOME="$TARGET_HOME" TERM="${TERM:-dumb}" PATH="/usr/local/bin:/usr/bin:/bin" \
    NO_COLOR="${NO_COLOR:-}" \
    bash "$SCRIPT_PATH" "${fwd[@]}"
}

# =============================================================================
# downloads
# =============================================================================
fetch() { # <url> <dest> <sha256|sha1> <expected>
  local url="$1" dest="$2" algo="$3" want="$4" got
  if [ -f "$dest" ]; then
    got="$("${algo}sum" "$dest" | cut -d' ' -f1)"
    if [ "$got" = "$want" ]; then info "cached  $(basename "$dest")"; return 0; fi
    warn "cached $(basename "$dest") has the wrong hash — fetching again"
    rm -f "$dest"
  fi
  info "fetch   $(basename "$dest")"
  curl --fail --location --retry 3 --retry-delay 2 --connect-timeout 20 \
       --progress-bar -o "$dest.part" "$url" || die "download failed: $url"
  got="$("${algo}sum" "$dest.part" | cut -d' ' -f1)"
  if [ "$got" != "$want" ]; then
    rm -f "$dest.part"
    die "$(basename "$dest") checksum mismatch
      want $algo $want
      got  $algo $got
      (a proxy or mirror rewriting the archive looks exactly like this)"
  fi
  mv "$dest.part" "$dest"
}

download_all() {
  step "pinned archives"
  fetch "$FLUTTER_URL" "$DL/$FLUTTER_TGZ" sha256 "$FLUTTER_SHA256"
  fetch "$JDK_URL"     "$DL/$JDK_TGZ"     sha256 "$JDK_SHA256"
  fetch "$FVM_URL"     "$DL/$FVM_TGZ"     sha256 "$FVM_SHA256"
  fetch "$CLT_URL"     "$DL/$CLT_ZIP"     sha1   "$CLT_SHA1"
  ok "4 archives verified"
}

# =============================================================================
# JDK
# =============================================================================
install_jdk() {
  step "JDK 17 (Temurin 17.0.21.1+2)"
  if [ -x "$PREFIX/jdk17/bin/java" ]; then
    ok "already installed"
  else
    rm -rf "$PREFIX/jdk17"; mkdir -p "$PREFIX/jdk17"
    tar -xzf "$DL/$JDK_TGZ" -C "$PREFIX/jdk17" --strip-components=1
  fi
  ok "$("$PREFIX/jdk17/bin/java" -version 2>&1 | head -1)"
}

# =============================================================================
# Android SDK
# =============================================================================
install_android_sdk() {
  step "Android SDK"
  local sdk="$PREFIX/android-sdk"
  local sdm="$sdk/cmdline-tools/latest/bin/sdkmanager"
  mkdir -p "$sdk/cmdline-tools"

  if [ -x "$sdm" ]; then
    ok "cmdline-tools $CLT_VERSION already unpacked"
  else
    local tmp="$DL/.clt-extract"
    rm -rf "$tmp" "$sdk/cmdline-tools/latest"; mkdir -p "$tmp"
    unzip -q "$DL/$CLT_ZIP" -d "$tmp"
    # The zip unpacks as cmdline-tools/…; the SDK wants cmdline-tools/latest/…
    mv "$tmp/cmdline-tools" "$sdk/cmdline-tools/latest"
    rm -rf "$tmp"
    ok "cmdline-tools $CLT_VERSION → cmdline-tools/latest"
  fi

  info "accepting licenses (this is what lets Gradle fetch the NDK by itself)"
  yes | JAVA_HOME="$PREFIX/jdk17" "$sdm" --sdk_root="$sdk" --licenses >/dev/null 2>&1 || true
  [ -s "$sdk/licenses/android-sdk-license" ] \
    || die "sdkmanager wrote no license files into $sdk/licenses"
  ok "licenses accepted"

  local -a pkgs=("${SDK_PACKAGES[@]}")
  if [ "$WITH_EMULATOR" -eq 1 ]; then pkgs+=("${EMULATOR_PACKAGES[@]}"); fi
  info "installing: ${pkgs[*]}"
  JAVA_HOME="$PREFIX/jdk17" "$sdm" --sdk_root="$sdk" --install "${pkgs[@]}" || die "sdkmanager --install failed"

  for pkg in "platforms/android-36" "build-tools/36.0.0" "ndk/$NDK_VERSION" "platform-tools"; do
    [ -d "$sdk/$pkg" ] || die "expected $sdk/$pkg after install"
  done
  ok "platforms/android-36, build-tools/36.0.0, ndk/$NDK_VERSION, platform-tools"

  ln -sfn "$sdm" "$PREFIX/bin/sdkmanager"
  ln -sfn "$sdk/cmdline-tools/latest/bin/avdmanager" "$PREFIX/bin/avdmanager"
  ln -sfn "$sdk/platform-tools/adb" "$PREFIX/bin/adb"

  if [ "$WITH_EMULATOR" -eq 1 ]; then
    step "emulator AVD '$AVD_NAME'"
    if [ -f "$PREFIX/android-home/avd/$AVD_NAME.ini" ]; then
      ok "already created"
    else
      mkdir -p "$PREFIX/android-home/avd"
      echo no | JAVA_HOME="$PREFIX/jdk17" "$sdk/cmdline-tools/latest/bin/avdmanager" \
        create avd -n "$AVD_NAME" -k "$EMULATOR_IMAGE" -d pixel --force >/dev/null \
        || die "avdmanager create avd failed"
      ok "created (start with: flutter emulators --launch $AVD_NAME)"
    fi
  fi
}

# =============================================================================
# FVM + Flutter
# =============================================================================
install_fvm() {
  step "FVM $FVM_VERSION"
  if [ -x "$PREFIX/fvm-bin/fvm" ]; then
    ok "already installed"
  else
    rm -rf "$PREFIX/fvm-bin"; mkdir -p "$PREFIX/fvm-bin"
    # tarball layout: fvm/fvm (binary) + fvm/src/LICENSE
    tar -xzf "$DL/$FVM_TGZ" -C "$PREFIX/fvm-bin" --strip-components=1
    chmod +x "$PREFIX/fvm-bin/fvm"
  fi
  ln -sfn "$PREFIX/fvm-bin/fvm" "$PREFIX/bin/fvm"
  ok "fvm $("$PREFIX/fvm-bin/fvm" --version)"
}

install_flutter() {
  step "Flutter $FLUTTER_VERSION"
  local dest="$PREFIX/fvm-cache/versions/$FLUTTER_VERSION"
  if [ -x "$dest/bin/flutter" ] && [ -d "$dest/bin/cache/dart-sdk" ]; then
    ok "already unpacked"
  else
    rm -rf "$dest"; mkdir -p "$dest"
    info "unpacking 1.5 GiB archive (about 20 s; no progress bar on purpose)"
    tar -xJf "$DL/$FLUTTER_TGZ" -C "$dest" --strip-components=1
  fi

  # `default` → `versions/<v>` is the shortcut `fvm global` creates. Symlinks are
  # made directly because `fvm use`/`fvm install` also rewrite the *tracked*
  # .vscode/settings.json; a plain `flutter` on PATH already honours .fvmrc.
  ln -sfn "versions/$FLUTTER_VERSION" "$PREFIX/fvm-cache/default"
  ln -sfn "$dest/bin/flutter" "$PREFIX/bin/flutter"
  ln -sfn "$dest/bin/dart"    "$PREFIX/bin/dart"

  local reported
  reported="$("$dest/bin/flutter" --version 2>/dev/null | head -1)"
  case "$reported" in
    "Flutter $FLUTTER_VERSION "*) ok "$reported" ;;
    *) die "unpacked SDK reports '$reported', expected Flutter $FLUTTER_VERSION" ;;
  esac
}

# =============================================================================
# env file + shell rc
# =============================================================================
write_env() {
  step "environment"
  cat > "$PREFIX/env.sh" <<EOF
# OpenNutriTracker toolchain. Enter it with:  . $PREFIX/env.sh
# Uninstall: rm -rf $PREFIX  (plus the source line in ~/.bashrc)
export ONT_PREFIX="$PREFIX"
export JAVA_HOME="\$ONT_PREFIX/jdk17"
export ANDROID_HOME="\$ONT_PREFIX/android-sdk"
export ANDROID_SDK_ROOT="\$ANDROID_HOME"
# Keeps adb keys, emulator AVDs and SDK caches out of ~/.android
export ANDROID_USER_HOME="\$ONT_PREFIX/android-home"
export ANDROID_AVD_HOME="\$ANDROID_USER_HOME/avd"
# Where FVM looks for the pinned SDK (\`fvm flutter …\` in the justfile)
export FVM_CACHE_PATH="\$ONT_PREFIX/fvm-cache"
# Isolated package and Gradle caches (~0.5 GiB pub, ~8 GiB Gradle on first build)
export PUB_CACHE="\$ONT_PREFIX/pub-cache"
export GRADLE_USER_HOME="\$ONT_PREFIX/gradle-home"
export FLUTTER_SUPPRESS_ANALYTICS=true
case ":\$PATH:" in
  *":\$ONT_PREFIX/bin:"*) ;;
  *) export PATH="\$ONT_PREFIX/bin:\$JAVA_HOME/bin:\$ANDROID_HOME/platform-tools:\$ANDROID_HOME/cmdline-tools/latest/bin:\$PATH" ;;
esac
EOF
  ok "wrote $PREFIX/env.sh"

  if [ "$UPDATE_RC" -eq 1 ]; then
    local rc="$TARGET_HOME/.bashrc" marker="# OpenNutriTracker toolchain"
    touch "$rc"
    if grep -qF "$marker" "$rc"; then
      ok "$rc already sources it"
    else
      printf '\n%s\n[ -f "%s/env.sh" ] && . "%s/env.sh"\n' "$marker" "$PREFIX" "$PREFIX" >> "$rc"
      ok "added the source line to $rc — open a new shell to pick it up"
    fi
  fi
}

# =============================================================================
# verification
# =============================================================================
verify() {
  step "verification"
  as_user bash -lc '
    set -e
    printf "    %-10s %s\n" java    "$(java -version 2>&1 | sed -n 1p)"
    printf "    %-10s %s\n" flutter "$(flutter --version | sed -n 1p)"
    printf "    %-10s %s\n" dart    "$(dart --version 2>&1 | sed -n 1p)"
    printf "    %-10s %s\n" fvm     "$(fvm --version)"
    printf "    %-10s %s\n" adb     "$(adb version | sed -n 1p)"
    printf "    %-10s %s\n" sdk     "$ANDROID_HOME"
    printf "    %-10s %s\n" ndk     "$(ls "$ANDROID_HOME/ndk")"
    if command -v just >/dev/null; then
      printf "    %-10s %s\n" just "$(just --version)"
    else
      printf "    %-10s %s\n" just "MISSING — \x60sudo apt install just\x60 (the --skip-apt run skips it)"
      exit 1
    fi
  ' || warn "one or more tools are missing (see above)"
  echo
  as_user bash -lc 'flutter doctor' 2>&1 | sed 's/^/    /' || true
  info ""
  info "Chrome and Linux-desktop stay red on purpose: this project has no web/"
  info "or linux/ target (only android/ and ios/). The Android line is the one"
  info "that matters, and it must read [OK]."
}

# =============================================================================
# repo bootstrap
# =============================================================================
bootstrap_repo() {
  step "checkout: $REPO_DIR"
  [ -f "$REPO_DIR/pubspec.yaml" ] || die "not a Flutter checkout: $REPO_DIR"

  if [ -f "$REPO_DIR/.env" ]; then
    ok ".env already present"
  else
    cp "$REPO_DIR/.env.example" "$REPO_DIR/.env"
    ok ".env created from .env.example (placeholders; see notes at the end)"
  fi

  as_user bash -lc "set -e; cd '$REPO_DIR'; flutter pub get"
  ok "flutter pub get"

  # Required, not optional: lib/core/utils/env.dart is @Envied(path: '.env') and
  # build_runner hard-fails without all three keys present.
  as_user bash -lc "set -e; cd '$REPO_DIR'; dart run build_runner build --delete-conflicting-outputs"
  ok "codegen (.g.dart, env.g.dart, hive_registrar.g.dart)"

  # gen-l10n output is gitignored and needed to compile.
  as_user bash -lc "set -e; cd '$REPO_DIR'; flutter gen-l10n" >/dev/null
  [ -f "$REPO_DIR/lib/generated/l10n.dart" ] || die "flutter gen-l10n produced nothing"
  ok "localizations (lib/generated/)"

  if [ "$BUILD_APK" -eq 1 ]; then
    step "debug APK (first Gradle run downloads ~8 GiB; 5–15 min)"
    as_user bash -lc "set -e; cd '$REPO_DIR'; flutter build apk --flavor develop --debug"
    local apk="$REPO_DIR/build/app/outputs/flutter-apk/app-develop-debug.apk"
    [ -f "$apk" ] || die "APK missing at $apk"
    ok "$apk ($(du -h "$apk" | cut -f1))"
  fi
}

# =============================================================================
# main
# =============================================================================
resolve_identity

if [ "$(id -u)" -eq 0 ] && [ "$USER_PHASE" -eq 0 ]; then
  printf '%s\n' "${C_HDR}OpenNutriTracker toolchain — root phase${C_OFF}"
  info "user:   $TARGET_USER ($TARGET_HOME)"
  info "prefix: $PREFIX"
  info "repo:   $REPO_DIR"
  root_phase
  exit 0
fi

# --- user phase --------------------------------------------------------------
printf '%s\n' "${C_HDR}OpenNutriTracker toolchain${C_OFF}"
info "user:   $TARGET_USER ($TARGET_HOME)"
info "prefix: $PREFIX"
info "repo:   $REPO_DIR"
[ "$(id -u)" -eq 0 ] && die "user phase must not run as root"

mkdir -p "$PREFIX"/{bin,downloads,android-home,fvm-cache/versions,gradle-home,pub-cache}
trap 'die "aborted at line $LINENO"' ERR

if [ "$CHECK_ONLY" -eq 1 ]; then
  [ -f "$PREFIX/env.sh" ] || die "no toolchain at $PREFIX — run without --check first"
  verify
  exit 0
fi

download_all
install_jdk
install_android_sdk
install_fvm
install_flutter
write_env
verify
if [ "$WITH_REPO" -eq 1 ]; then bootstrap_repo; fi

step "done"
cat <<EOF

  Enter the toolchain (new shells get it from ~/.bashrc automatically):

    . $PREFIX/env.sh

  Then:

    cd $REPO_DIR
    just install                     # flutter pub get
    just build                       # build_runner codegen
    just gen_l10n                    # lib/generated/ (gitignored)
    just test                        # flutter test
    just dev                         # run on a device/emulator
    flutter build apk --flavor develop --debug
      -> build/app/outputs/flutter-apk/app-develop-debug.apk
    adb install -r build/app/outputs/flutter-apk/app-develop-debug.apk

  Notes
    * .env is gitignored and mandatory. Placeholders are enough to build and to
      search Open Food Facts; the Supabase multi-source search returns nothing
      until you self-host (docs/supabase-self-hosting.md) or paste credentials.
    * Do not run 'fvm use' / 'fvm install' in this checkout unless you mean to
      commit the result: both rewrite the tracked .vscode/settings.json to
      .fvm/versions/$FLUTTER_VERSION. Plain 'flutter' from this prefix already
      matches .fvmrc, and 'fvm' works for the justfile recipes.
    * Release builds need a keystore: android/key.properties plus
      'flutter build apk --flavor full --release' (see RELEASE.md).
    * Uninstall: rm -rf $PREFIX and delete the one source line in ~/.bashrc.
EOF
