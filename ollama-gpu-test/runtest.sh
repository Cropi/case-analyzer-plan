#!/bin/bash
# vim: dict+=/usr/share/beakerlib/dictionary.vim cpt=.,w,b,u,t,i,k
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
#
#   runtest.sh of ollama-gpu-test
#   Description: Smoke test for Ollama AI server with NVIDIA GPU
#   Author: Your Name <your@email.com>
#
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
#
#   Copyright (c) 2025 Red Hat, Inc.
#
#   This copyrighted material is made available to anyone wishing
#   to use, modify, copy, or redistribute it subject to the terms
#   and conditions of the GNU General Public License version 2.
#
#   This program is distributed in the hope that it will be
#   useful, but WITHOUT ANY WARRANTY; without even the implied
#   warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR
#   PURPOSE. See the GNU General Public License for more details.
#
#   You should have received a copy of the GNU General Public
#   License along with this program; if not, write to the Free
#   Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
#   Boston, MA 02110-1301, USA.
#
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Include Beaker environment
. /usr/bin/rhts-environment.sh || :
. /usr/share/beakerlib/beakerlib.sh || exit 1


MODEL="llama3.1"
SSO_OFFLINE_TOKEN="${SSO_OFFLINE_TOKEN:?'SSO_OFFLINE_TOKEN must be set to the path of the SSO token file'}"
SERVICE_ACCOUNT_JSON="${SERVICE_ACCOUNT_JSON:?'SERVICE_ACCOUNT_JSON must be set to the path of the Google service account JSON file'}"
SPREADSHEET_NAME="${SPREADSHEET_NAME:-RHEL Case Analysis Report}"
WORKSHEET_NAME="${WORKSHEET_NAME:-tmp}"
START_DATE="${START_DATE:?'START_DATE must be set (e.g. 2025-09-01)'}"
END_DATE="${END_DATE:?'END_DATE must be set (e.g. 2025-09-01)'}"
PRODUCT="${PRODUCT:?'PRODUCT must be set (e.g. Red Hat Enterprise Linux)'}"
COOKIE=/var/tmp/ollama-gpu-test-setup-done

cleanup_secrets() {
    rm -f "$SSO_OFFLINE_TOKEN" "$SERVICE_ACCOUNT_JSON" 2>/dev/null
}

cleanup_server() {
    rlLog "Shutting down Ollama server..."
    systemctl stop ollama 2>/dev/null
    rlLog "Ollama service stopped"
}

rlJournalStart

    # NVIDIA setup and reboot temporarily disabled -- jump straight to tests
    #if [[ ! -e $COOKIE ]]; then
    #    rlPhaseStartSetup "Install NVIDIA Drivers"
    #        rlRun "rlCheckRecommended; rlCheckRequired" || rlDie "cannot continue"
    #
    #        # Install prerequisites
    #        rlRun "dnf install -y pciutils kernel-devel-matched kernel-headers" \
    #            0 "Install prerequisites"
    #
    #        # Verify GPU is present
    #        rlRun "lspci | grep -iE 'VGA|3D|nvidia'" 0 "Verify NVIDIA GPU is present"
    #
    #        # Enable RPM Fusion for NVIDIA drivers
    #        rlRun "rpm -i \
    #            https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-\$(rpm -E %fedora).noarch.rpm \
    #            https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-\$(rpm -E %fedora).noarch.rpm" \
    #            0 "Enable RPM Fusion repositories"
    #
    #        # Install NVIDIA drivers and CUDA support
    #        rlRun "dnf install -y akmod-nvidia xorg-x11-drv-nvidia-cuda" \
    #            0 "Install NVIDIA drivers and CUDA support"
    #
    #        # Force-build the nvidia kernel module and wait for it to complete.
    #        # akmods runs asynchronously by default; without this the system may
    #        # reboot before the module is compiled, leaving nvidia-smi broken.
    #        rlRun "akmods --force" 0 "Build NVIDIA kernel module"
    #        rlRun "modinfo -F version nvidia" 0 "Verify nvidia kernel module is available"
    #
    #        # Install NVIDIA Container Toolkit (provides nvidia-ctk for CDI)
    #        rlRun "curl -s -L https://nvidia.github.io/libnvidia-container/stable/rpm/nvidia-container-toolkit.repo \
    #            | tee /etc/yum.repos.d/nvidia-container-toolkit.repo" \
    #            0 "Add NVIDIA Container Toolkit repository"
    #        rlRun "dnf config-manager setopt nvidia-container-toolkit-experimental.enabled=1" \
    #            0 "Enable experimental Container Toolkit packages"
    #        rlRun "dnf install -y nvidia-container-toolkit\* libnvidia-container-tools\* libnvidia-container1" \
    #            0 "Install NVIDIA Container Toolkit"
    #
    #        rlRun "touch $COOKIE"
    #    rlPhaseEnd
    #
    #    # tmt-reboot
    #    rhts-reboot
    #
    #elif [[ -e $COOKIE ]]; then
    if true; then
        trap cleanup_secrets EXIT

        # Post-reboot GPU verification temporarily disabled
        #rlPhaseStartSetup "Post-reboot GPU verification"
        #    # Generate CDI spec for GPU device discovery
        #    rlRun "nvidia-ctk cdi generate --output=/var/run/cdi/nvidia.yaml" \
        #        0 "Generate CDI specification"
        #
        #    # Verify CDI devices are exposed
        #    rlRun "nvidia-ctk cdi list" 0 "List available CDI devices"
        #
        #    # Log available GPU(s)
        #    rlRun "nvidia-smi --query-gpu=index,uuid --format=csv,noheader" \
        #        0 "List available GPUs"
        #
        #    # Enable persistent mode to speed up GPU usage
        #    rlRun "nvidia-smi -pm 1" 0 "Enable GPU persistence mode"
        #    rlRun "systemctl enable --now nvidia-persistenced" \
        #        0 "Enable nvidia-persistenced service"
        #rlPhaseEnd

        rlPhaseStartTest "Start and Verify Ollama Server"
            rlLog "Configuring Ollama to listen on all interfaces"
            rlRun "mkdir -p /etc/systemd/system/ollama.service.d" 0 "Create systemd override directory"
            rlRun "printf '[Service]\nEnvironment=OLLAMA_HOST=0.0.0.0\n' > /etc/systemd/system/ollama.service.d/override.conf" \
                0 "Set OLLAMA_HOST=0.0.0.0 via systemd override"
            rlRun "systemctl daemon-reload" 0 "Reload systemd configuration"

            rlLog "Starting Ollama via systemd"
            rlRun "systemctl start ollama" 0 "Start Ollama service"

            # Wait for the server to start
            rlLog "Waiting for server to start..."
            retries=0
            max_retries=1
            while ! curl -s "http://localhost:11434/v1/models" &>/dev/null; do
                sleep 5
                retries=$((retries + 1))
                if [[ $retries -ge $max_retries ]]; then
                    rlFail "Server did not become ready within $((max_retries * 5)) seconds"
                    break
                fi
                rlLog "Waiting for server... attempt $retries/$max_retries"
            done

            # Pull the model
            rlRun "ollama pull $MODEL" 0 "Pull model $MODEL"

            # Check if the server is responding
            rlRun -s "curl -s -o /dev/null -w '%{http_code}' http://localhost:11434/v1/models" \
                0 "Query /v1/models endpoint"
        rlPhaseEnd

        rlPhaseStartSetup "Install root-cause-analysis tool"
            rlRun "dnf copr enable -y copr.devel.redhat.com/alakatos/root-cause-analysis" \
                0 "Enable COPR repository"
            rlRun "dnf install -y root-cause-analysis" \
                0 "Install root-cause-analysis"
            rlRun "dnf copr disable -y copr.devel.redhat.com/alakatos/root-cause-analysis" \
                0 "Disable COPR repository"
            # ln -s /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem /etc/ssl/certs/ca-bundle.crt
        rlPhaseEnd

        rlPhaseStartTest "Run root-cause analysis for cases from $START_DATE to $END_DATE"
            rlRun -s "rca \
                --sso-offline-token $SSO_OFFLINE_TOKEN \
                --service-account $SERVICE_ACCOUNT_JSON \
                --spreadsheet-name '$SPREADSHEET_NAME' \
                --worksheet-name '$WORKSHEET_NAME' \
                --model $MODEL \
                --delay 3 \
                cases $START_DATE $END_DATE --product '$PRODUCT'" \
                0 "Analyze cases from $START_DATE to $END_DATE for $PRODUCT"
            rlLog "RCA output: $(cat $rlRun_LOG)"
        rlPhaseEnd

        rlPhaseStartCleanup
            rlRun "rm -f $COOKIE"
            rlRun "cleanup_secrets" 0 "Remove secret files from guest"
            rlRun "cleanup_server"
        rlPhaseEnd
    fi

    rlJournalPrintText
rlJournalEnd
