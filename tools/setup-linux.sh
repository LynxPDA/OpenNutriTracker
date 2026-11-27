#!/usr/bin/env bash
# =============================================================================
# OpenNutriTracker — Linux toolchain setup (Ubuntu/Debian, x86_64)
# =============================================================================
#
# The plain path: system packages from apt, everything else in the usual
# places. No prefix, no environment file, no wrapper.
#
#   apt        openjdk-17-jdk, unzip, xz-utils, libglu1-mesa, android-udev-rules,
#              just                     (root, small, upgradable like anything else)
#   ~/Android/Sdk                      Android SDK — the directory Flutter looks
#                                      in by itself, no ANDROID_HOME needed
#   ~/fvm/versions/3.44.6              the Flutter SDK .fvmrc pins (via FVM)
#   ~/.pub-cache, ~/.gradle            the normal Dart/Gradle caches
#
# After it runs, `flutter`, `dart` and `fvm` are on PATH for every shell and
# every tool (Android Studio, VS Code, IntelliJ) with no per-shell setup:
# Flutter's own settings file remembers the SDK path, and `flutter config
# --jdk-dir` remembers the JDK.
#
# Verified end to end: `flutter build apk --flavor develop --debug` with an
# empty environment (no JAVA_HOME / ANDROID_HOME / GRADLE_USER_HOME) works.
#
# Usage
#   sudo ./tools/setup-linux.sh                  # everything, incl. apt
#   ./tools/setup-linux.sh --no-apt              # user part only
#   ./tools/setup-linux.sh --check               # verify an existing setup
#
# Flags
#   --no-apt          skip the apt step (nothing then needs root)
#   --with-emulator   install emulator + android-36 play-store image, create
#                     the `flutter_emulator` AVD (needs kvm: run with sudo)
#   --bootstrap       after the toolchain: .env, pub get, codegen, gen-l10n
#   --build-apk       (implies --bootstrap) also build a debug APK
#   --repo DIR        checkout to bootstrap (default: this script's repo)
#   -h, --help        this text
#
# Safe to re-run: every step checks whether it is already done.
# =============================================================================
set -Eeuo pipefail

# --- pinned versions ---------------------------------------------------------
# Must match .fvmrc; Flutter 3.44.6 ships Dart 3.12.2.
FLUTTER_VERSION="3.44.6"
FVM_VERSION="4.3.2"

# Compile SDK 36 / target SDK 36 / min SDK 26 come from android/app/build.gradle.
# ndkVersion is flutter.ndkVersion — 28.2.13676358 in Flutter 3.44.6.
SDK_PACKAGES=(
  "platform-tools"
  "platforms;android-36"
  "build-tools;36.0.0"
  "ndk;28.2.13676358"
  "cmake;3.22.1"
)
EMULATOR_PACKAGES=(
  "emulator"
  "system-images;android-36;google_apis_playstore;x86_64"
)
EMULATOR_IMAGE="system-images;android-36;google_apis_playstore;x86_64"
AVD_NAME="flutter_emulator"

# --- defaults ----------------------------------------------------------------
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DO_APT=1
WITH_EMULATOR=0
BOOTSTRAP=0
BUILD_APK=0
CHECK_ONLY=0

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
trap 'die "aborted at line $LINENO"' ERR

usage() { sed -n '3,38p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0; }

# Keep the caller's arguments: the sudo path re-executes this script as the real
# user and must forward them unchanged.
orig_args=("$@")

while [ $# -gt 0 ]; do
  case "$1" in
    --no-apt)        DO_APT=0; shift ;;
    --with-emulator) WITH_EMULATOR=1; shift ;;
    --bootstrap)     BOOTSTRAP=1; shift ;;
    --build-apk)     BOOTSTRAP=1; BUILD_APK=1; shift ;;
    --repo)          REPO_DIR="${2:?--repo needs a value}"; shift 2 ;;
    --repo=*)        REPO_DIR="${1#*=}"; shift ;;
    --check)         CHECK_ONLY=1; shift ;;
    -h|--help)       usage ;;
    *)               die "unknown argument: $1 (try --help)" ;;
  esac
done

REPO_DIR="$(cd "$REPO_DIR" && pwd)"
SDK_DIR="${SDK_DIR:-$HOME/Android/Sdk}"
FVM_HOME="${FVM_HOME:-$HOME/fvm}"

# This project's build requires Java 17 (android/app/build.gradle: JavaVersion
# VERSION_17, kotlinOptions.jvmTarget 17); Ubuntu's openjdk-17-jdk is the same
# build CI uses. Override JDK_DIR if your 17 lives somewhere else.
JDK_DIR="${JDK_DIR:-/usr/lib/jvm/java-17-openjdk-amd64}"

as_root() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }
need_root() { [ "$(id -u)" -eq 0 ] || sudo -n true 2>/dev/null || die "this step needs root: re-run with sudo"; }

# =============================================================================
# 1. system packages
# =============================================================================
install_apt() {
  step "apt packages"
  # openjdk-17-jdk  Gradle/AGP run on 17 (21 is not what this project tests)
  # unzip, xz-utils  archives (cmdline-tools zip, Flutter tar.xz)
  # libglu1-mesa    Flutter tool + emulator link against GLU
  # android-udev-rules  adb over USB as a normal user (51-android.rules)
  # usbutils        lsusb, for when a phone is not detected
  # just            the repo's task runner; Ubuntu ships 1.45, which is enough
  as_root apt-get update -qq
  DEBIAN_FRONTEND=noninteractive as_root apt-get install -y -qq --no-install-recommends \
    openjdk-17-jdk unzip xz-utils libglu1-mesa android-udev-rules usbutils just
  as_root udevadm control --reload-rules >/dev/null 2>&1 || true
  as_root udevadm trigger >/dev/null 2>&1 || true
  ok "$(java -version 2>&1 | sed -n 1p)"
}

# =============================================================================
# 2. Android SDK in ~/Android/Sdk
# =============================================================================
install_android_sdk() {
  step "Android SDK → $SDK_DIR"
  local sdm="$SDK_DIR/cmdline-tools/latest/bin/sdkmanager"
  mkdir -p "$SDK_DIR"

  if [ ! -x "$sdm" ]; then
    local tmp; tmp="$(mktemp -d)"
    info "sdkmanager missing — installing Google's command-line tools"
    curl -fsSL --retry 3 -o "$tmp/clt.zip" \
      https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip
    unzip -q "$tmp/clt.zip" -d "$tmp"
    rm -rf "$SDK_DIR/cmdline-tools/latest"
    mkdir -p "$SDK_DIR/cmdline-tools"
    # the zip unpacks as cmdline-tools/…; the SDK wants cmdline-tools/latest/…
    mv "$tmp/cmdline-tools" "$SDK_DIR/cmdline-tools/latest"
    rm -rf "$tmp"
    ok "cmdline-tools installed"
  else
    ok "cmdline-tools already installed"
  fi

  # Accepting licenses is what later lets Gradle fetch the NDK on its own.
  # ('yes' answers every prompt; sdkmanager exits 0 either way.)
  if [ ! -s "$SDK_DIR/licenses/android-sdk-license" ]; then
    info "accepting SDK licenses"
    yes | "$sdm" --sdk_root="$SDK_DIR" --licenses >/dev/null 2>&1 || true
    [ -s "$SDK_DIR/licenses/android-sdk-license" ] || die "licenses were not written"
    ok "licenses accepted"
  else
    ok "licenses already accepted"
  fi

  local -a want=("${SDK_PACKAGES[@]}")
  if [ "$WITH_EMULATOR" -eq 1 ]; then want+=("${EMULATOR_PACKAGES[@]}"); fi
  local -a missing=()
  for pkg in "${want[@]}"; do
    case "$pkg" in
      'platform-tools')   [ -x "$SDK_DIR/platform-tools/adb" ] || missing+=("$pkg") ;;
      'platforms;android-36') [ -d "$SDK_DIR/platforms/android-36" ] || missing+=("$pkg") ;;
      'build-tools;36.0.0')   [ -d "$SDK_DIR/build-tools/36.0.0" ] || missing+=("$pkg") ;;
      'ndk;'*)            [ -d "$SDK_DIR/ndk/${pkg#ndk;}" ] || missing+=("$pkg") ;;
      'cmake;'*)          [ -d "$SDK_DIR/cmake/${pkg#cmake;}" ] || missing+=("$pkg") ;;
      'emulator')         [ -d "$SDK_DIR/emulator" ] || missing+=("$pkg") ;;
      'system-images;'*)  [ -d "$SDK_DIR/system-images/android-36/google_apis_playstore/x86_64" ] || missing+=("$pkg") ;;
      *)                  missing+=("$pkg") ;;
    esac
  done
  if [ ${#missing[@]} -eq 0 ]; then
    ok "all SDK packages already present"
  else
    info "installing: ${missing[*]}  (NDK is ~700 MB)"
    "$sdm" --sdk_root="$SDK_DIR" --install "${missing[@]}" || die "sdkmanager --install failed"
    ok "SDK packages installed"
  fi

  if [ "$WITH_EMULATOR" -eq 1 ]; then
    step "emulator AVD '$AVD_NAME'"
    if ! ls /dev/kvm >/dev/null 2>&1; then
      warn "no /dev/kvm — the emulator will be unusably slow without hardware acceleration"
    elif [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
      warn "you are not in the 'kvm' group: run  sudo usermod -aG kvm $USER  and log back in"
    fi
    if [ -f "$HOME/.android/avd/$AVD_NAME.ini" ]; then
      ok "AVD already exists"
    else
      echo no | "$SDK_DIR/cmdline-tools/latest/bin/avdmanager" \
        create avd -n "$AVD_NAME" -k "$EMULATOR_IMAGE" -d pixel --force >/dev/null \
        || die "avdmanager create avd failed"
      ok "AVD created"
    fi
  fi
}

# =============================================================================
# 3. FVM + the pinned Flutter SDK
# =============================================================================
install_fvm() {
  step "FVM $FVM_VERSION"
  # IMPORTANT: every fvm invocation in this script runs from a neutral
  # directory. FVM 4 walks up from the CWD, finds this repo's .fvmrc, and
  # "migrates" the project — which rewrites the *tracked* .vscode/settings.json
  # to .fvm/versions/<x> and creates .fvm/. Running from /tmp keeps the
  # checkout pristine.
  local fvm_run=(env -C /tmp "$FVM_HOME/bin/fvm")
  if [ -x "$FVM_HOME/bin/fvm" ] && [ "$("${fvm_run[@]}" --version 2>/dev/null || true)" = "$FVM_VERSION" ]; then
    ok "already installed"
  else
    # Google's own installer: places the binary in ~/fvm/bin and keeps the SDK
    # cache beside it, which is the layout the Flutter project expects.
    curl -fsSL https://fvm.app/install.sh | bash -s -- "$FVM_VERSION" >/dev/null 2>&1 || true
    [ -x "$FVM_HOME/bin/fvm" ] || die "FVM installer did not produce $FVM_HOME/bin/fvm"
    ok "fvm $("${fvm_run[@]}" --version)"
  fi
  export PATH="$FVM_HOME/bin:$PATH"
}

install_flutter() {
  step "Flutter $FLUTTER_VERSION"
  if [ -x "$FVM_HOME/versions/$FLUTTER_VERSION/bin/flutter" ]; then
    ok "already installed"
  else
    info "fvm install $FLUTTER_VERSION  (clones the SDK; a few minutes)"
    # Explicit version + neutral CWD: `fvm install` with no argument re-reads
    # .fvmrc and migrates the project (see install_fvm).
    ( cd /tmp && PATH="$FVM_HOME/bin:$PATH" fvm install "$FLUTTER_VERSION" ) 2>&1 | tail -4
  fi
  # `fvm global` points ~/fvm/default at the version, giving a stable
  # ~/fvm/default/bin to put on PATH. It touches no project files.
  ( cd /tmp && PATH="$FVM_HOME/bin:$PATH" fvm global "$FLUTTER_VERSION" ) >/dev/null 2>&1 || true
  [ -x "$FVM_HOME/default/bin/flutter" ] || die "no ~/fvm/default/bin/flutter after fvm global"

  # Drop the version into a plain `flutter` on PATH. Symlinks (not a shell
  # wrapper) so the toolchain works from IDEs, tmux, cron — anything.
  local bindir="$HOME/.local/bin"
  mkdir -p "$bindir"
  ln -sfn "$FVM_HOME/default/bin/flutter" "$bindir/flutter"
  ln -sfn "$FVM_HOME/default/bin/dart"    "$bindir/dart"
  # adb too: Flutter finds it through the SDK, but `adb install` and the
  # android-udev-rules workflow assume it is callable from a plain shell.
  [ -x "$SDK_DIR/platform-tools/adb" ] && ln -sfn "$SDK_DIR/platform-tools/adb" "$bindir/adb"
  case ":$PATH:" in
    *":$bindir:"*) ;;
    *)
      # Not on PATH *in this process*. Under sudo the re-exec starts from a
      # minimal PATH, so this is often true even when the shell is fine —
      # check the shell config before claiming anything.
      if grep -qs '\.local/bin' "$HOME/.profile" "$HOME/.bashrc" "$HOME/.zshrc" 2>/dev/null; then
        ok "~/.local/bin (already on PATH via your shell config)"
      else
        warn "$bindir is not on PATH — add it, e.g. in ~/.profile:
       export PATH=\"\$HOME/.local/bin:\$PATH\""
      fi ;;
  esac
  ok "$("$FVM_HOME/default/bin/flutter" --version | sed -n 1p)"
}

# =============================================================================
# 4. Remember the SDK + JDK in Flutter's own settings
# =============================================================================
configure_flutter() {
  step "flutter config"
  export PATH="$HOME/.local/bin:$FVM_HOME/default/bin:$PATH"
  # Flutter writes these to ~/.config/flutter/settings, so they apply to every
  # shell, IDE and build — no environment variables to keep in sync.
  flutter config --android-sdk "$SDK_DIR" >/dev/null
  ok "android-sdk → $SDK_DIR"
  if [ -d "$JDK_DIR" ]; then
    flutter config --jdk-dir "$JDK_DIR" >/dev/null
    ok "jdk-dir → $JDK_DIR"
  elif command -v java >/dev/null && java -version 2>&1 | grep -qE '"(1\.)?17\.'; then
    warn "$JDK_DIR not found, but java 17 is on PATH — Flutter will use it"
  else
    die "no Java 17: install openjdk-17-jdk, or point JDK_DIR at your JDK"
  fi
  flutter --disable-analytics >/dev/null 2>&1 || true
}

# =============================================================================
# 5. verification
# =============================================================================
verify() {
  step "verification"
  export PATH="$HOME/.local/bin:$FVM_HOME/default/bin:$FVM_HOME/bin:$PATH"
  printf '    %-9s %s\n' java    "$(java -version 2>&1 | sed -n 1p)"
  printf '    %-9s %s\n' flutter "$(flutter --version | sed -n 1p)"
  printf '    %-9s %s\n' dart    "$(dart --version 2>&1 | sed -n 1p)"
  printf '    %-9s %s\n' fvm     "$( env -C /tmp "$FVM_HOME/bin/fvm" --version )"
  printf '    %-9s %s\n' adb     "$("$SDK_DIR/platform-tools/adb" version | sed -n 1p)"
  printf '    %-9s %s\n' just    "$(just --version 2>/dev/null || echo 'MISSING (apt install just)')"
  echo
  flutter doctor 2>&1 | sed 's/^/    /' || true
  info ""
  info "Chrome and Linux-desktop stay red on purpose — this project has no web/"
  info "or linux/ target. The Android toolchain line must read [OK]."
}

# =============================================================================
# 6. checkout bootstrap
# =============================================================================
bootstrap_repo() {
  step "checkout: $REPO_DIR"
  [ -f "$REPO_DIR/pubspec.yaml" ] || die "not a Flutter checkout: $REPO_DIR"
  export PATH="$HOME/.local/bin:$FVM_HOME/default/bin:$PATH"

  if [ -f "$REPO_DIR/.env" ]; then
    ok ".env already present"
  else
    cp "$REPO_DIR/.env.example" "$REPO_DIR/.env"
    ok ".env created from .env.example (placeholders — see the notes below)"
  fi

  ( cd "$REPO_DIR" && flutter pub get >/dev/null && echo "    ok   flutter pub get" )
  # Required: lib/core/utils/env.dart is @Envied(path: '.env'); without all
  # three keys build_runner fails outright. The check is on env.g.dart rather
  # than the cache: a failed run leaves an empty output and a cached error,
  # so a plain re-run keeps failing — deleting .dart_tool/build is what clears
  # it.
  ( cd "$REPO_DIR" && dart run build_runner build --delete-conflicting-outputs >/dev/null \
      && echo "    ok   codegen (.g.dart / env.g.dart / hive_registrar.g.dart)" ) \
    || die "codegen failed — if it says an env variable is missing, check $REPO_DIR/.env"
  [ -f "$REPO_DIR/lib/core/utils/env.g.dart" ] \
    || die "build_runner wrote no lib/core/utils/env.g.dart"
  # gen-l10n output is gitignored and needed to compile.
  ( cd "$REPO_DIR" && flutter gen-l10n >/dev/null )
  [ -f "$REPO_DIR/lib/generated/l10n.dart" ] || die "flutter gen-l10n produced nothing"
  echo "    ok   localizations (lib/generated/)"

  if [ "$BUILD_APK" -eq 1 ]; then
    step "debug APK (first Gradle run fetches ~1–2 GB of Maven artifacts)"
    ( cd "$REPO_DIR" && flutter build apk --flavor develop --debug )
    local apk="$REPO_DIR/build/app/outputs/flutter-apk/app-develop-debug.apk"
    [ -f "$apk" ] || die "APK not found at $apk"
    ok "$apk ($(du -h "$apk" | cut -f1))"
  fi
}

# =============================================================================
# main
# =============================================================================

# sudo sets HOME=/root. The Android SDK, FVM and both caches must belong to the
# account that actually builds, so when started under sudo the script runs only
# the apt step as root and then re-runs itself as the invoking user.
if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ] \
   && [ "${ONT_SETUP_REEXEC:-}" != "1" ]; then
  target_home="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
  [ -n "$target_home" ] || die "cannot resolve the home directory of $SUDO_USER"

  # --check only inspects an existing setup, so it needs no root at all.
  if [ "$DO_APT" -eq 1 ] && [ "$CHECK_ONLY" -eq 0 ]; then
    install_apt
  elif [ "$DO_APT" -eq 1 ]; then
    step "apt packages (not needed for --check)"
  else
    step "apt packages (skipped)"
  fi

  # Hand over everything else, minus the flags this phase already handled:
  # --no-apt (apt is done) and --repo (passed below as the resolved path).
  user_args=()
  skip_next=0
  for arg in "${orig_args[@]}"; do
    if [ "$skip_next" -eq 1 ]; then skip_next=0; continue; fi
    case "$arg" in
      --no-apt)            ;;
      --repo)              skip_next=1 ;;
      --repo=*)            ;;
      *)                   user_args+=("$arg") ;;
    esac
  done

  # Keep the invoking user's PATH: the apt install is only found there.
  step "handing the user part to $SUDO_USER (home: $target_home)"
  exec runuser -u "$SUDO_USER" -- \
    env -i \
      HOME="$target_home" \
      USER="$SUDO_USER" \
      LOGNAME="$SUDO_USER" \
      PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}" \
      TERM="${TERM:-dumb}" \
      ONT_SETUP_REEXEC=1 \
      JDK_DIR="$JDK_DIR" \
    "${BASH_SOURCE[0]}" --no-apt --repo "$REPO_DIR" ${user_args[@]+"${user_args[@]}"}
fi

printf '%s\n' "${C_HDR}OpenNutriTracker — Linux toolchain${C_OFF}"
info "user: $USER   home: $HOME"
info "repo: $REPO_DIR"

if [ "$CHECK_ONLY" -eq 1 ]; then
  verify
  exit 0
fi

if [ "$DO_APT" -eq 1 ]; then
  need_root
  install_apt
else
  step "apt packages (skipped)"
  command -v java >/dev/null || die "no java on PATH — run without --no-apt, or: sudo apt install openjdk-17-jdk"
fi

install_android_sdk
install_fvm
install_flutter
configure_flutter
verify
if [ "$BOOTSTRAP" -eq 1 ]; then bootstrap_repo; fi

step "done"
# Quoted heredoc: an unquoted one would run `fvm use` / `fvm install` as command
# substitution while printing this message — and both rewrite tracked files.
done_msg="$(cat <<'EOF'

  Everything is on PATH for new shells already. For this one:

    export PATH="$HOME/.local/bin:$HOME/fvm/bin:$PATH"

  Then:

    cd __REPO__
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
      search Open Food Facts; the Supabase multi-source search stays empty until
      you self-host (docs/supabase-self-hosting.md) or paste real credentials.
    * Flutter is a symlink at ~/.local/bin/flutter -> ~/fvm/default/bin/flutter,
      so `flutter --version` reports __VER__ everywhere, matching .fvmrc. In this
      checkout prefer plain `flutter`/`dart`: `fvm use` and `fvm install` rewrite
      the tracked .vscode/settings.json, which is noise in a diff.
    * Release builds need a keystore: android/key.properties plus
      'flutter build apk --flavor full --release' (see RELEASE.md).
    * Uninstall: sudo apt remove openjdk-17-jdk just; rm -rf ~/fvm ~/Android/Sdk
      ~/.pub-cache ~/.gradle ~/.local/bin/flutter ~/.local/bin/dart ~/.local/bin/adb
EOF
)"
printf '%s\n' "${done_msg//__REPO__/$REPO_DIR}" | sed "s|__VER__|$FLUTTER_VERSION|"
