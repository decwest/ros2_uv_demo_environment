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
