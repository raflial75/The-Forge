#!/bin/bash

set -e  # Exit on error, except where we handle errors explicitly

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to print colored output
print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_info() {
    echo -e "${YELLOW}[INFO]${NC} $1"
}

print_header() {
    echo ""
    echo "=========================================="
    echo "$1"
    echo "=========================================="
}

# Welcome message
echo ""
echo "╔════════════════════════════════════════╗"
echo "║   VM Environment Setup Script          ║"
echo "║   Nutanix Kubernetes Platform          ║"
echo "╚════════════════════════════════════════╝"
echo ""

# Collect user inputs at the beginning
print_header "Input Configuration"

read -p "Masukkan versi NKP (contoh: 2.11.0): " NKP_VERSION
read -p "Masukkan URL download NKP CLI dari support portal: " NKP_CLI_URL

read -p "Apakah Anda ingin menambahkan CA trust dari remote server? (y/n): " ADD_CA_TRUST
if [[ $ADD_CA_TRUST =~ ^[Yy]$ ]]; then
    read -p "Masukkan user@ip_remote_server (contoh: admin@192.168.1.10): " REMOTE_HOST
    read -p "Masukkan path CA trust di remote server (contoh: /tmp/ca.crt): " CA_TRUST_PATH
fi

read -p "Masukkan URL download NKP Air-Gapped Bundle dari support portal: " NKP_BUNDLE_URL

echo ""
print_info "Konfigurasi telah diterima. Memulai setup..."
sleep 2

# ==========================================
# TASK 1: Install Docker
# ==========================================
print_header "TASK 1: Installing Docker"

print_info "Menambahkan repository Docker..."
sudo dnf config-manager --add-repo https://download.docker.com/linux/rhel/docker-ce.repo

print_info "Menginstall Docker packages..."
sudo dnf -y install docker-ce docker-ce-cli containerd.io docker-compose-plugin

print_info "Mengaktifkan Docker service..."
sudo systemctl --now enable docker

print_info "Menambahkan user ke Docker group..."
sudo usermod -a -G docker $(whoami)

print_success "Docker berhasil diinstall dan dikonfigurasi"

# ==========================================
# TASK 2: Install kubectl, Helm, and K9s
# ==========================================
print_header "TASK 2: Installing kubectl, Helm, and K9s"

print_info "Menginstall bash-completion..."
sudo dnf install -y bash-completion

print_info "Menginstall kubectl..."
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
rm -f kubectl

print_info "Mengkonfigurasi kubectl bash completion..."
kubectl completion bash > /tmp/kubectl_completion
sudo mv /tmp/kubectl_completion /etc/bash_completion.d/kubectl

# Add to bashrc if not already present
if ! grep -q "source <(kubectl completion bash)" ~/.bashrc; then
    echo "source <(kubectl completion bash)" >> ~/.bashrc
fi
if ! grep -q "alias k=kubectl" ~/.bashrc; then
    echo "alias k=kubectl" >> ~/.bashrc
    echo "complete -o default -F __start_kubectl k" >> ~/.bashrc
fi

print_info "Menginstall Helm..."
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

print_info "Mengkonfigurasi Helm bash completion..."
helm completion bash > /tmp/helm_completion
sudo mv /tmp/helm_completion /etc/bash_completion.d/helm

if ! grep -q "source <(helm completion bash)" ~/.bashrc; then
    echo "source <(helm completion bash)" >> ~/.bashrc
fi

print_info "Menginstall K9s..."
wget https://github.com/derailed/k9s/releases/latest/download/k9s_Linux_amd64.tar.gz
tar zxvf k9s_Linux_amd64.tar.gz 
sudo mv k9s /usr/local/bin
rm -f k9s_Linux_amd64.tar.gz

print_success "kubectl, Helm, dan K9s berhasil diinstall"

# ==========================================
# TASK 3: Install NKP CLI
# ==========================================
print_header "TASK 3: Installing NKP CLI"

print_info "Mendownload NKP CLI versi ${NKP_VERSION}..."
curl -Lo nkp_v${NKP_VERSION}_linux_amd64.tar.gz "${NKP_CLI_URL}"

print_info "Mengekstrak NKP CLI..."
tar -zvxf nkp_v${NKP_VERSION}_linux_amd64.tar.gz

print_info "Memindahkan NKP binary ke /usr/local/bin/..."
sudo mv nkp /usr/local/bin/

print_info "Membersihkan file download..."
rm -f nkp_v${NKP_VERSION}_linux_amd64.tar.gz

print_success "NKP CLI versi ${NKP_VERSION} berhasil diinstall"

# ==========================================
# TASK 4: Generate SSH Key
# ==========================================
print_header "TASK 4: Generating SSH Key"

print_info "Membuat SSH key pair..."
ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa -N ""

print_success "SSH key pair berhasil dibuat di ~/.ssh/id_rsa"

# ==========================================
# TASK 5 (OPTIONAL): Add CA Trust
# ==========================================
if [[ $ADD_CA_TRUST =~ ^[Yy]$ ]]; then
    print_header "TASK 5: Adding CA Trust from Remote Server"
    
    print_info "Mencoba menyalin CA trust dari ${REMOTE_HOST}:${CA_TRUST_PATH}..."
    
    # Run this task without stopping on error
    set +e
    sudo scp ${REMOTE_HOST}:${CA_TRUST_PATH} /etc/pki/ca-trust/source/anchors/
    SCP_EXIT_CODE=$?
    set -e
    
    if [ $SCP_EXIT_CODE -eq 0 ]; then
        print_info "Memperbarui CA trust..."
        sudo update-ca-trust
        print_success "CA trust berhasil ditambahkan dan diperbarui"
    else
        print_error "Gagal menyalin CA trust dari remote server"
        print_info "Melanjutkan ke task berikutnya..."
    fi
else
    print_info "Melewati penambahan CA trust (user memilih tidak)"
fi

# ==========================================
# TASK 6: Download and Extract NKP Air-Gapped Bundle
# ==========================================
print_header "TASK 6: Downloading NKP Air-Gapped Bundle"

print_info "Mendownload NKP Air-Gapped Bundle versi ${NKP_VERSION}..."
curl -Lo nkp-air-gapped-bundle_v${NKP_VERSION}_linux_amd64.tar.gz "${NKP_BUNDLE_URL}"

print_info "Mengekstrak NKP Air-Gapped Bundle..."
tar -zvxf nkp-air-gapped-bundle_v${NKP_VERSION}_linux_amd64.tar.gz

print_info "Berpindah ke direktori nkp-v${NKP_VERSION}..."
cd nkp-v${NKP_VERSION}

print_success "NKP Air-Gapped Bundle berhasil didownload dan diekstrak"

# ==========================================
# Final Message
# ==========================================
print_header "Setup Selesai!"

echo ""
print_success "Semua task telah selesai dijalankan!"
echo ""
echo "Catatan penting:"
echo "  - Anda perlu LOGOUT dan LOGIN kembali agar perubahan Docker group berlaku"
echo "  - Atau jalankan: newgrp docker"
echo "  - SSH public key tersimpan di: ~/.ssh/id_rsa.pub"
echo "  - Direktori kerja saat ini: $(pwd)"
echo ""
print_info "Untuk mengaktifkan bash completion pada session ini, jalankan:"
echo "  source ~/.bashrc"
echo ""