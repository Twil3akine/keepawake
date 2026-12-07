{ lib, stdenv, swift, writeShellApplication, writeShellScript, writeText, homeDirectory }:

let
  label = "local.keepawake";
  stateDirectory = "${homeDirectory}/Library/Caches/keepawake";
  watcher = stdenv.mkDerivation {
    pname = "keepawake-watch";
    version = "1.0.0";
    src = ../src/keepawake-watch.swift;
    dontUnpack = true;
    nativeBuildInputs = [ swift ];
    buildPhase = ''
      runHook preBuild
      swiftc "$src" -framework CoreWLAN -framework IOKit -o keepawake-watch
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm755 keepawake-watch "$out/bin/keepawake-watch"
      runHook postInstall
    '';
  };

  worker = writeShellScript "keepawake-worker" ''
    set -euo pipefail
    state_dir=${lib.escapeShellArg stateDirectory}
    /bin/mkdir -p "$state_dir"
    exec >>"$state_dir/worker.log" 2>&1
    exec 8>"$state_dir/worker.lock"
    /usr/bin/lockf -t 10 8
    caffeinate_pid=""
    watcher_pid=""
    watcher_ready="$state_dir/watcher.ready"
    sleep_state="$state_dir/sleep-state"

    cleanup() {
      trap - EXIT HUP INT TERM
      if [[ -n "$watcher_pid" ]]; then
        kill "$watcher_pid" 2>/dev/null || true
        wait "$watcher_pid" 2>/dev/null || true
      fi
      stop_caffeinate
      /usr/bin/sudo -n /usr/bin/pmset -a lowpowermode 0 2>/dev/null || true
      /usr/bin/sudo -n /usr/bin/pmset -a disablesleep 0
      /bin/rm -f "$state_dir/ready"
      /bin/rm -f "$state_dir/watcher.ready"
      /bin/rm -f "$state_dir/sleep-state"
    }

    trap cleanup EXIT
    trap 'exit 0' HUP INT TERM
    stop_caffeinate() {
      if [[ -n "$caffeinate_pid" ]]; then
        kill "$caffeinate_pid" 2>/dev/null || true
        wait "$caffeinate_pid" 2>/dev/null || true
        caffeinate_pid=""
      fi
    }
    reconcile_caffeinate() {
      if [[ -f "$sleep_state" ]] && [[ "$(/bin/cat "$sleep_state")" == prevent ]]; then
        if [[ -z "$caffeinate_pid" ]] || ! kill -0 "$caffeinate_pid" 2>/dev/null; then
          /usr/bin/caffeinate -is -w "$$" &
          caffeinate_pid=$!
        fi
      else
        stop_caffeinate
      fi
    }
    /bin/rm -f "$watcher_ready"
    ${watcher}/bin/keepawake-watch "$watcher_ready" "$sleep_state" &
    watcher_pid=$!
    for ((attempt = 0; attempt < 100; attempt++)); do
      if [[ -f "$watcher_ready" ]]; then
        break
      fi
      if ! kill -0 "$watcher_pid" 2>/dev/null; then
        echo "Could not start lid and Wi-Fi monitoring." >&2
        exit 1
      fi
      /bin/sleep 0.1
    done
    if [[ ! -f "$watcher_ready" ]]; then
      echo "Timed out starting lid and Wi-Fi monitoring." >&2
      exit 1
    fi
    /usr/bin/touch "$state_dir/ready"
    while kill -0 "$watcher_pid" 2>/dev/null; do
      reconcile_caffeinate
      /bin/sleep 0.5
    done
    exit 1
  '';

  agent = writeText "${label}.plist" (lib.generators.toPlist { escape = true; } {
    Label = label;
    ProgramArguments = [ "${worker}" ];
    RunAtLoad = true;
    KeepAlive = true;
    StandardOutPath = "${stateDirectory}/worker.log";
    StandardErrorPath = "${stateDirectory}/worker.log";
  });
in
writeShellApplication {
  name = "keepawake";

  text = ''
    usage() {
      echo "Usage: keepawake {open|close|status}"
      echo "  open    Keep this Mac awake in the background, including with the lid closed."
      echo "  close   Stop keepawake and allow sleep again."
      echo "  status  Show service and Wi-Fi sleep state."
    }

    if [[ $# -eq 0 ]]; then
      usage
      exit 0
    fi
    if [[ $# -ne 1 ]]; then
      usage >&2
      exit 1
    fi
    case "$1" in
      -h|--help|help) usage; exit 0 ;;
      open|close|status|run) ;;
      *) usage >&2; exit 1 ;;
    esac

    if [[ "$1" == run ]]; then
      exec ${worker}
    fi

    state_dir=${lib.escapeShellArg stateDirectory}
    label=${lib.escapeShellArg label}
    service="gui/$UID/$label"
    umask 077
    /bin/mkdir -p "$state_dir"

    exec 9>"$state_dir/control.lock"
    /usr/bin/lockf -t 15 9

    running() {
      /bin/launchctl list "$label" 2>/dev/null | /usr/bin/grep -q '"PID" = '
    }

    stop_worker() {
      if /bin/launchctl print "$service" >/dev/null 2>&1; then
        /bin/launchctl bootout "$service"
      fi
      exec 8>"$state_dir/worker.lock"
      /usr/bin/lockf -t 10 8
      /usr/bin/sudo -n /usr/bin/pmset -a lowpowermode 0 2>/dev/null || true
      /usr/bin/sudo -n /usr/bin/pmset -a disablesleep 0
      /bin/rm -f "$state_dir/ready"
      /bin/rm -f "$state_dir/watcher.ready"
      /bin/rm -f "$state_dir/sleep-state"
    }

    case "$1" in
      open)
        if running; then
          echo "keepawake is already running. Use 'keepawake close' to allow sleep."
          exit 0
        fi
        /bin/rm -f "$state_dir/ready"
        if ! /bin/launchctl print "$service" >/dev/null 2>&1; then
          /bin/launchctl bootstrap "gui/$UID" ${agent}
        fi
        /bin/launchctl kickstart "$service"
        for ((attempt = 0; attempt < 50; attempt++)); do
          if [[ -f "$state_dir/ready" ]] && running; then
            echo "keepawake started in the background. Use 'keepawake close' to allow sleep."
            exit 0
          fi
          /bin/sleep 0.1
        done
        stop_worker
        echo "Could not start keepawake. See $state_dir/worker.log" >&2
        exit 1
        ;;
      close)
        stop_worker
        echo "keepawake stopped. Sleep is allowed."
        ;;
      status)
        if running; then
          if [[ -f "$state_dir/sleep-state" ]] && [[ "$(/bin/cat "$state_dir/sleep-state")" == prevent ]]; then
            echo "keepawake is running. Sleep is disabled (Wi-Fi connected)."
          else
            echo "keepawake is running. Sleep is allowed (Wi-Fi disconnected)."
          fi
        else
          echo "keepawake is stopped."
        fi
        ;;
    esac
  '';
}
