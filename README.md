# Using uv (venv) with ROS 2

English | [日本語](README.ja.md)

## Background

- I want to use ROS 2 installed from apt while managing Python modules with uv (venv). Here, the `pyproject.toml` is assumed to sit directly under the workspace root (`ros2_ws`).

Intended setup of the Python environments:

![System Python and venv Python, and the apt-managed and uv-managed packages each one can import](python_structure_en.png)

## Problem

- **Even in a shell where the venv is activated, nodes built from `ament_python` ROS packages run with the system Python when started with `ros2 run` or similar, so they cannot import modules installed in the venv.**

How this happens:

1. `activate` prepends `.venv/bin` to `PATH`, the list of directories searched for commands.
2. During `colcon build`, if `.venv/bin/colcon` does not exist, `colcon` resolves to `/usr/bin/colcon`, whose shebang is `#!/usr/bin/python3`.
3. colcon runs the `setup.py` of each `ament_python` package with the Python that is running colcon itself (`sys.executable`). setuptools then generates a launcher script for each node, but **its shebang is set to the path of the Python that is currently running**.
4. When `ros2 run` or similar starts the generated script, it ends up running with the system Python because of that shebang.

## Option 1: Install colcon in the venv

- Just install colcon in the venv, and `colcon` in step 2 resolves to `.venv/bin/colcon` and runs with the venv's Python!

```shell
uv add --dev colcon-common-extensions
```

![With Option 1, colcon is installed among the uv-managed venv packages, so the venv colcon is used instead of apt colcon](python_structure_plan1_en.png)

### Results

- Both a regular install and `--symlink-install` worked on Jazzy, Lyrical and Rolling with a minimal `ament_python` package. No problems within the tested scope.

### Concerns

- Note that colcon's documentation recommends installing colcon from apt where Debian packages are available:

> On platforms which support Debian packages using those is preferred since they will be updated using apt together with other system packages.

https://colcon.readthedocs.io/en/released/user/installation.html

## Option 2: Run colcon explicitly with the venv's Python

Always prefix `colcon build` with `.venv/bin/python -m`:

```shell
.venv/bin/python -m colcon build --symlink-install
```

### Results

- Both a regular install and `--symlink-install` worked on Jazzy, Lyrical and Rolling with a minimal `ament_python` package. No problems within the tested scope.

### Concerns

- Typing the prefix every time is tedious (an alias solves this, though).

## Recommendation

- **Option 1.** I have been using it since 2026-10-27 and have not run into any problems so far.

## Applying Option 1 to the ROS 2 documentation

The [Installing via a virtual environment](https://docs.ros.org/en/rolling/Developer-Tools/Build/Using-Python-Packages.html#installing-via-a-virtual-environment) section of the ROS 2 documentation fails in two ways, and each has its own cause.

| Workspace | What fails | Cause | Fix |
| --- | --- | --- | --- |
| `ament_python` package only | `ros2 run` fails with `No module named 'serial'` | The build runs the system colcon, so the node starts with `#!/usr/bin/python3` (the problem described above). | Install colcon in the venv (Option 1). |
| With a message package | `colcon build` fails with `No module named 'em'` | With the venv activated, CMake runs the interface generators with the venv's Python, which cannot import the Python packages installed from apt. | Create the venv with `--system-site-packages`. |

The commands below apply both fixes, with one tab for virtualenv and one for uv.

virtualenv:

```console
$ virtualenv -p /usr/bin/python3 --system-site-packages ./venv
$ source ./venv/bin/activate
$ touch ./venv/COLCON_IGNORE
$ python3 -m pip install --ignore-installed colcon-common-extensions
$ python3 -m pip install pyserial
```

uv:

```console
$ uv init --bare --python /usr/bin/python3
$ uv venv --system-site-packages --python /usr/bin/python3
$ source .venv/bin/activate
$ uv add --dev colcon-common-extensions
$ uv add pyserial
```

Both:

```console
$ source /opt/ros/{DISTRO}/setup.bash
$ colcon build
```

Each added option has one purpose.

| Option | Purpose |
| --- | --- |
| `-p /usr/bin/python3`, `--python /usr/bin/python3` | Use the Python that the ROS 2 binary packages are built for. |
| `--system-site-packages` | Let the venv import the Python packages installed from apt, such as `rclpy` and `em`. |
| `--ignore-installed` | Make pip install colcon in the venv even though the apt colcon is visible through `--system-site-packages`. uv does not need this option. |

### Results

Both proposed procedures passed in all tested conditions on Jazzy, Lyrical and Rolling. The table also shows the current commands and two partial changes for comparison. The three distributions gave the same results, and so did `colcon build` and `colcon build --symlink-install` (2026-12-30, uv 0.11.28).

| Procedure | `ament_python` package only | With a message package |
| --- | --- | --- |
| Current section | Fails at run time | Build fails |
| Current section, with the venv added to `PYTHONPATH` ([ros2/ros2_documentation#7578](https://github.com/ros2/ros2_documentation/pull/7578)) | PASS | Build fails |
| Current section, with `--system-site-packages` | Fails at run time | Fails at run time |
| virtualenv (proposed) | PASS | PASS |
| uv (proposed) | PASS | PASS |

PASS means that the build succeeded and that the node imported `pyserial` from the venv. Each node was started with `ros2 run` twice: in the shell that built the workspace, and in a new shell where the venv was not activated.

### Reproducing the results

The check can be reproduced with one script, after building the Docker images as described in [Test environment](#test-environment):

```bash
./scripts/verify_docs_proposal.sh
```

The script runs every cell of the table in its own new container, with and without `--symlink-install`, for each of the three distributions, and writes a report and the log of each case to `output/docs-proposal/`. The containers need network access, because the procedures install packages from apt and PyPI. The commands under test are in [scripts/docs_proposal_case.sh](scripts/docs_proposal_case.sh), and the test packages are in [demos/docs_proposal](demos/docs_proposal).

## Test environment

### Requirements

- Docker
- Python 3

### Setup (first time only)

From the repository root, build the Docker image used for the tests:

```bash
./scripts/demo.sh doctor
./scripts/demo.sh build jazzy
```

### Running the tests

```bash
DEMO_IMAGE=ros2-uv-demo:jazzy ./scripts/compare_venv_solutions.sh
```

The tests succeed if all four cases report `PASS`: Option 1 and Option 2, each with a regular install and with `--symlink-install`.

For Lyrical or Rolling, replace `jazzy` in the setup and test commands with `lyrical` or `rolling`.

[What is tested, versions used and detailed results](docs/venv-solutions.md) (in Japanese)
