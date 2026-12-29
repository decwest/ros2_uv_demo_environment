#!/usr/bin/env bash
# Runs one procedure for the "Installing via a virtual environment" section of
# the ROS 2 documentation inside a throwaway container, then checks that the
# built nodes can import a package that exists only in the virtual environment.
#
# Usage: docs_proposal_case.sh <procedure> <py|msgs> <install|symlink>
#   current     the section as it is on docs.ros.org today (baseline)
#   pythonpath  current, plus adding the venv to PYTHONPATH before running
#               the node, as proposed in ros2/ros2_documentation#7578
#   site-packages-only  current, plus --system-site-packages; colcon stays the
#               system one (shows which change fixes which failure)
#   virtualenv  proposed virtualenv tab
#   uv          proposed uv tab
#   py          workspace with one ament_python package
#   msgs        workspace with a message package and an ament_python package using it
# Called by verify_docs_proposal.sh. Expects the repository at /src and a
# writable /output.
set -o pipefail
PROCEDURE=$1 WORKSPACE=$2 MODE=$3
SRC=/src/demos/docs_proposal/src
COMMANDS=/output/commands.log

# The demo image presets these for its other tests. Remove them so that the
# commands behave as they would on a user's machine.
unset UV_PYTHON_DOWNLOADS UV_PYTHON_PREFERENCE UV_LINK_MODE UV_CACHE_DIR \
  PYTHONDONTWRITEBYTECODE PYTHONUNBUFFERED PYTHONPATH AMENT_PREFIX_PATH \
  CMAKE_PREFIX_PATH
export HOME=/root

finish() {  # status detail
  printf 'RESULT|%s|%s|%s|%s|%s|%s\n' "$ROS_DISTRO" "$PROCEDURE" "$WORKSPACE" "$MODE" "$1" "$2" \
    | tee /output/result.txt
  exit 0
}
# Run one documented command: record it, and stop the case if it fails.
run() {
  printf '$ %s\n' "$*" >> "$COMMANDS"
  "$@" >> "$COMMANDS" 2>&1 || finish SETUP-FAIL "$*"
}

: > "$COMMANDS"
if [[ $PROCEDURE != uv ]]; then  # prerequisite of the virtualenv procedures
  apt-get update > /output/apt.log 2>&1 \
    && apt-get install -y --no-install-recommends python3-virtualenv >> /output/apt.log 2>&1 \
    || finish SETUP-FAIL 'apt-get install python3-virtualenv'
fi

run mkdir -p ~/colcon_venv/src
run cd ~/colcon_venv/
case $WORKSPACE in
  py) cp -r "$SRC/my_package" src/ ;;
  msgs) cp -r "$SRC/my_msgs" "$SRC/my_msgs_node" src/ ;;
  *) echo "Unknown workspace: $WORKSPACE" >&2; exit 2 ;;
esac

# ---- The commands under test. Keep them identical to the documentation. ----
case $PROCEDURE in
  current|pythonpath)
    VENV=./venv
    run virtualenv -p python3 ./venv
    run source ./venv/bin/activate
    run touch ./venv/COLCON_IGNORE
    run python3 -m pip install pyserial
    ;;
  site-packages-only)
    VENV=./venv
    run virtualenv -p /usr/bin/python3 --system-site-packages ./venv
    run source ./venv/bin/activate
    run touch ./venv/COLCON_IGNORE
    run python3 -m pip install pyserial
    ;;
  virtualenv)
    VENV=./venv
    run virtualenv -p /usr/bin/python3 --system-site-packages ./venv
    run source ./venv/bin/activate
    run touch ./venv/COLCON_IGNORE
    run python3 -m pip install --ignore-installed colcon-common-extensions
    run python3 -m pip install pyserial
    ;;
  uv)
    VENV=./.venv
    run uv init --bare --python /usr/bin/python3
    run uv venv --system-site-packages --python /usr/bin/python3
    run source .venv/bin/activate
    run uv add --dev colcon-common-extensions
    run uv add pyserial
    ;;
  *) echo "Unknown procedure: $PROCEDURE" >&2; exit 2 ;;
esac
run source "/opt/ros/$ROS_DISTRO/setup.bash"
BUILD=(colcon build)
[[ $MODE == symlink ]] && BUILD+=(--symlink-install)
printf '$ %s\n' "${BUILD[*]}" >> "$COMMANDS"
# -----------------------------------------------------------------------------

venv_dir=$(cd "$VENV" && pwd)
colcon_path=$(command -v colcon)
if ! "${BUILD[@]}" > /output/build.log 2>&1; then
  error=$(grep -E 'Error|No module named' /output/build.log | sort -u | head -n 1)
  finish BUILD-FAIL "colcon=$colcon_path; $error"
fi

# Extra command before "ros2 run". Only the pythonpath procedure has one.
PRE_RUN=true
if [[ $PROCEDURE == pythonpath ]]; then
  PRE_RUN="export PYTHONPATH=\"\$PYTHONPATH:\$(\"$venv_dir/bin/python\" -c 'import sysconfig; print(sysconfig.get_paths()[\"purelib\"])')\""
  printf '$ %s\n' "$PRE_RUN" >> "$COMMANDS"
fi

packages=(my_package)
[[ $WORKSPACE == msgs ]] && packages=(my_msgs_node)
detail="colcon=$colcon_path"
status=PASS
for package in "${packages[@]}"; do
  shebang=$(head -n 1 "install/$package/lib/$package/node")
  detail+="; shebang=$shebang"
  # "activated": the shell that built the workspace. "new shell": another
  # terminal where only the ROS setup files are sourced.
  for shell in activated new; do
    if [[ $shell == activated ]]; then
      out=$(source install/setup.bash && eval "$PRE_RUN" && timeout 60 ros2 run "$package" node 2>&1)
    else
      out=$(env -i HOME="$HOME" PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
        bash -c "source /opt/ros/$ROS_DISTRO/setup.bash && source install/setup.bash && $PRE_RUN && timeout 60 ros2 run $package node" 2>&1)
    fi
    printf '### %s (%s shell)\n%s\n' "$package" "$shell" "$out" >> /output/run.log
    line=$(grep -E '^NODE-OK' <<< "$out" | tail -n 1)
    read -r _ python_path module_path <<< "$line"
    if [[ -n $line && $module_path == "$venv_dir"/* ]]; then
      detail+="; $shell shell: OK with $python_path"
    else
      status=RUN-FAIL
      detail+="; $shell shell: $(grep -E 'Error' <<< "$out" | tail -n 1)"
    fi
  done
done
versions=$("$VENV/bin/python" -c 'import sys, importlib.metadata as m
def v(n):
    try: return m.version(n)
    except Exception: return "-"
print("python", sys.version.split()[0], "setuptools", v("setuptools"), "colcon-core", v("colcon-core"), "pyserial", v("pyserial"))' 2>&1)
finish "$status" "$detail; $versions"
