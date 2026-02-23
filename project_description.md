# Ollama GPU Test with tmt

Automated test for deploying a GPU-accelerated AI server using [Ollama](https://github.com/ollama/ollama) on a Fedora Beaker machine. The test is orchestrated by [tmt](https://tmt.readthedocs.io/en/stable/) and uses [BeakerLib](https://github.com/beakerlib/beakerlib) as the test framework.

## Overview

The test automates the full lifecycle of a GPU-accelerated AI environment through three layers:

1. **Hardware Enablement** -- Enable RPM Fusion repositories, install NVIDIA proprietary drivers and CUDA libraries.
2. **Container Integration** -- Install the `nvidia-container-toolkit` and generate the CDI (Container Device Interface) specification so Podman can pass the GPU to the container.
3. **Application Deployment** -- Install `ollama`, pull an AI model, and start the serving process as a background task.

A verification step queries the server's REST API endpoint to confirm availability.

## Prerequisites

- Fedora (with a Beaker-provisioned machine recommended)
- An NVIDIA GPU
- Root access (required for driver installation and Podman configuration)
- Internet access (for downloading packages and AI models)

## Project Structure

```
case-analyzer/
├── .fmf/
│   └── version                    # tmt metadata root
├── plans/
│   └── ollama-gpu.fmf           # tmt plan definition
├── tests/
│   └── ollama-gpu-test/
│       ├── main.fmf               # test metadata (variants, requirements, tags)
│       └── runtest.sh             # BeakerLib test script
├── tmp/                           # reference rsyslog test case
│   ├── main.fmf
│   └── runtest.sh
├── setup.sh                       # setup script (installs tmt, beakerlib, etc.)
└── project_description.md         # this file
```

## Test Metadata -- `tests/ollama-gpu-test/main.fmf`

Defines the test requirements, tags, tier, and test variants. Uses `require+:` (append syntax) for dependencies and `adjust+:` for conditional gating. Test variants are defined as sub-paths:

| Variant | Description |
|---|---|
| `/nocontainer/default_model` | Serve `granite-tiny` without container runtime |
| `/nocontainer/custom_port` | Serve on a custom port without container runtime |
| `/container/default_model` | Serve `granite-tiny` using Podman with GPU passthrough |

Each variant sets environment variables (`OLLAMA_NOCONTAINER`, `OLLAMA_PORT`) that the test script reads at runtime.

## Test Script -- `tests/ollama-gpu-test/runtest.sh`

The script follows the BeakerLib conventions used in existing Red Hat test suites (see `tmp/` for the rsyslog reference):

- Sources both `/usr/bin/rhts-environment.sh` and `/usr/share/beakerlib/beakerlib.sh`
- Uses `rlJournalStart && { ... rlJournalEnd; }` block structure
- Uses `rlPhaseStartSetup && { ... rlPhaseEnd; }` block structure
- Registers cleanup actions with `CleanupRegister` and executes them with `CleanupDo`
- Uses `rlCheckRecommended` / `rlCheckRequired` to validate dependencies before running
- Reads environment variables (`OLLAMA_MODEL`, `OLLAMA_PORT`, `OLLAMA_NOCONTAINER`) to support the test variants defined in `main.fmf`
- Polls the server endpoint in a retry loop instead of a fixed `sleep`

### Phases

1. **Setup** -- Enables RPM Fusion, installs NVIDIA drivers + CUDA + Ollama, sets up the NVIDIA Container Toolkit, generates the CDI spec, and verifies `nvidia-smi`.
2. **Test** -- Starts the Ollama server, waits for it to become ready, queries `/v1/models`, and sends a chat completion request.
3. **Cleanup** -- Kills the server process and removes any leftover Podman containers via `CleanupDo`.

## tmt Plan -- `plans/ollama-gpu.fmf`

The plan ties everything together, defining how tmt discovers and runs the test.

```yaml
summary: Ollama GPU smoke test
description: >
    Provision a Beaker machine with an NVIDIA GPU, install drivers
    and the NVIDIA container toolkit, then start an Ollama AI
    server and verify it responds to API requests.

discover:
    how: fmf

provision:
    how: beaker

prepare:
    how: install
    package:
      - beakerlib
      - dnf-plugins-core
      - curl
      - podman

execute:
    how: tmt
```

## Key Considerations

- **Rebooting** -- NVIDIA driver installation usually requires a reboot to load kernel modules. In a standard Beaker/tmt workflow, try `modprobe nvidia` or rely on `akmods` to build them immediately. If the test fails at `nvidia-smi`, you may need to add a reboot step to the tmt plan provisioning.
- **Permissions** -- The script runs as `root` (standard for Beaker setup phases), which simplifies Podman and driver configuration.
- **Model Size** -- The script uses `granite-tiny` by default to avoid timeouts from downloading multi-gigabyte models. Override via `OLLAMA_MODEL` or adjust `duration` in the fmf metadata for a larger model.
- **Architecture** -- The test is gated to `x86_64` only via `adjust+:` in `main.fmf`.

## Quick Start

```bash
# Install tmt and project dependencies
sudo ./setup.sh

# List discovered tests (including all variants)
tmt test ls

# Show test details
tmt test show

# List plans
tmt plan ls

# Run the test locally (requires NVIDIA GPU)
tmt run

# Run a specific variant
tmt run test --name /tests/ollama-gpu-test/nocontainer/default_model
```

## References

- [tmt documentation](https://tmt.readthedocs.io/en/stable/)
- [BeakerLib documentation](https://github.com/beakerlib/beakerlib/wiki)
- [Ollama](https://github.com/ollama/ollama)
- [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/index.html)
- [RPM Fusion](https://rpmfusion.org/)
