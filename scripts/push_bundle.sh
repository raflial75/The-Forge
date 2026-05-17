#!/bin/bash

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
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

print_warning() {
    echo -e "${CYAN}[WARNING]${NC} $1"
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
echo "║   NKP Air-Gapped Images Push Script    ║"
echo "║   Push Konvoy & Kommander Images       ║"
echo "╚════════════════════════════════════════╝"
echo ""

# ==========================================
# Collect user inputs
# ==========================================
print_header "Input Configuration"

read -p "Masukkan versi NKP (contoh: 2.11.0): " NKP_VERSION

if [ -z "$NKP_VERSION" ]; then
    print_error "Versi NKP tidak boleh kosong!"
    exit 1
fi

echo ""
print_info "Registry Configuration:"
read -p "Masukkan URL Registry (contoh: https://reg.mydomain.com atau reg.mydomain.com): " REGISTRY_URL
read -p "Masukkan Registry Username: " REGISTRY_USER
read -sp "Masukkan Registry Password: " REGISTRY_PASSWORD
echo ""

if [ -z "$REGISTRY_URL" ] || [ -z "$REGISTRY_USER" ] || [ -z "$REGISTRY_PASSWORD" ]; then
    print_error "URL Registry, Username, dan Password tidak boleh kosong!"
    exit 1
fi

# Remove https:// or http:// prefix if exists for certain operations
REGISTRY_FQDN=$(echo "$REGISTRY_URL" | sed -e 's|^https://||' -e 's|^http://||' -e 's|/$||')

# Ensure REGISTRY_URL has protocol for push commands
if [[ ! "$REGISTRY_URL" =~ ^https?:// ]]; then
    REGISTRY_URL_FULL="https://${REGISTRY_URL}"
else
    REGISTRY_URL_FULL="$REGISTRY_URL"
fi

echo ""
print_info "Configuration Summary:"
echo "  NKP Version: ${NKP_VERSION}"
echo "  Registry URL: ${REGISTRY_URL_FULL}"
echo "  Registry FQDN: ${REGISTRY_FQDN}"
echo "  Registry Username: ${REGISTRY_USER}"
echo "  Registry Password: ********"
echo ""

read -p "Apakah konfigurasi sudah benar? (y/n): " CONFIRM

if [[ ! $CONFIRM =~ ^[Yy]$ ]]; then
    print_error "Push images dibatalkan oleh user"
    exit 1
fi

# ==========================================
# Verify prerequisites
# ==========================================
print_header "Verifying Prerequisites"

print_info "Memeriksa nkp CLI..."
if ! command -v nkp &> /dev/null; then
    print_error "nkp CLI tidak ditemukan! Pastikan nkp sudah terinstall."
    exit 1
fi
print_success "nkp CLI ditemukan: $(nkp version 2>&1 | head -n 1 || echo 'version check failed')"

print_info "Memeriksa Docker..."
if ! command -v docker &> /dev/null; then
    print_error "Docker tidak ditemukan! Pastikan Docker sudah terinstall."
    exit 1
fi
print_success "Docker ditemukan: $(docker --version)"

print_info "Memeriksa Docker daemon..."
if ! docker info &> /dev/null; then
    print_error "Docker daemon tidak berjalan! Jalankan: sudo systemctl start docker"
    exit 1
fi
print_success "Docker daemon berjalan"

# Check if we're in the correct directory (nkp-v<version>)
print_info "Memeriksa direktori kerja..."
CURRENT_DIR=$(basename "$PWD")
if [[ ! "$CURRENT_DIR" =~ ^nkp-v ]]; then
    print_warning "Anda tidak berada di direktori nkp-v${NKP_VERSION}"
    read -p "Masukkan path ke direktori nkp-v${NKP_VERSION} atau tekan Enter jika sudah benar: " NKP_DIR
    
    if [ ! -z "$NKP_DIR" ]; then
        if [ -d "$NKP_DIR" ]; then
            cd "$NKP_DIR"
            print_info "Berpindah ke direktori: $NKP_DIR"
        else
            print_error "Direktori tidak ditemukan: $NKP_DIR"
            exit 1
        fi
    fi
fi

print_info "Direktori kerja: $(pwd)"

# Verify container-images directory exists
if [ ! -d "./container-images" ]; then
    print_error "Direktori ./container-images tidak ditemukan!"
    print_info "Pastikan Anda berada di direktori yang berisi ekstraksi NKP air-gapped bundle"
    exit 1
fi

# Verify bundle files exist
KONVOY_BUNDLE="./container-images/konvoy-image-bundle-v${NKP_VERSION}.tar"
KOMMANDER_BUNDLE="./container-images/kommander-image-bundle-v${NKP_VERSION}.tar"

if [ ! -f "$KONVOY_BUNDLE" ]; then
    print_error "Konvoy bundle tidak ditemukan: $KONVOY_BUNDLE"
    exit 1
fi

if [ ! -f "$KOMMANDER_BUNDLE" ]; then
    print_error "Kommander bundle tidak ditemukan: $KOMMANDER_BUNDLE"
    exit 1
fi

print_success "Semua file bundle ditemukan"

# ==========================================
# Docker Login to Registry
# ==========================================
print_header "Docker Login to Registry"

print_info "Melakukan login ke registry ${REGISTRY_FQDN}..."
echo "$REGISTRY_PASSWORD" | docker login "$REGISTRY_FQDN" -u "$REGISTRY_USER" --password-stdin

if [ $? -eq 0 ]; then
    print_success "Login ke registry berhasil"
else
    print_error "Login ke registry gagal!"
    exit 1
fi

# ==========================================
# TASK 1: Tag and Push Images
# ==========================================
print_header "TASK 1: Tagging and Pushing NKP Images"

# Load image using docker
docker load -i konvoy-bootstrap-image-v${NKP_VERSION}.*

# Tag konvoy-bootstrap image
print_info "Tagging konvoy-bootstrap image..."
docker tag mesosphere/konvoy-bootstrap:v${NKP_VERSION} docker.io/mesosphere/konvoy-bootstrap:v${NKP_VERSION}

if [ $? -eq 0 ]; then
    print_success "Konvoy-bootstrap image berhasil di-tag"
else
    print_warning "Tagging konvoy-bootstrap gagal, melanjutkan ke push bundle..."
fi

echo ""
print_info "Pushing Konvoy image bundle ke registry..."
print_info "Bundle: $KONVOY_BUNDLE"
print_info "Target: ${REGISTRY_URL_FULL}"
echo ""

# Push konvoy image bundle
nkp push bundle \
    --bundle "$KONVOY_BUNDLE" \
    --to-registry="${REGISTRY_URL_FULL}" \
    --to-registry-username="${REGISTRY_USER}" \
    --to-registry-password="${REGISTRY_PASSWORD}"

if [ $? -eq 0 ]; then
    print_success "Konvoy image bundle berhasil di-push"
else
    print_error "Push Konvoy image bundle gagal!"
    exit 1
fi

echo ""
print_info "Pushing Kommander image bundle ke registry..."
print_info "Bundle: $KOMMANDER_BUNDLE"
print_info "Target: ${REGISTRY_URL_FULL}/library"
echo ""

# Push kommander image bundle
nkp push bundle \
    --bundle "$KOMMANDER_BUNDLE" \
    --to-registry="${REGISTRY_URL_FULL}/library" \
    --to-registry-username="${REGISTRY_USER}" \
    --to-registry-password="${REGISTRY_PASSWORD}"

if [ $? -eq 0 ]; then
    print_success "Kommander image bundle berhasil di-push"
else
    print_error "Push Kommander image bundle gagal!"
    exit 1
fi

# ==========================================
# Final Message
# ==========================================
print_header "Push Images Selesai!"

echo ""
print_success "Semua NKP images berhasil di-push ke registry!"
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                    INFORMASI PUSH                          ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "📦 Images yang di-push:"
echo "   ✓ Konvoy Bootstrap: mesosphere/konvoy-bootstrap:v${NKP_VERSION}"
echo "   ✓ Konvoy Image Bundle: konvoy-image-bundle-v${NKP_VERSION}.tar"
echo "   ✓ Kommander Image Bundle: kommander-image-bundle-v${NKP_VERSION}.tar"
echo ""
echo "🎯 Registry Target:"
echo "   Registry: ${REGISTRY_URL_FULL}"
echo "   Konvoy Images: ${REGISTRY_URL_FULL}"
echo "   Kommander Images: ${REGISTRY_URL_FULL}/library"
echo ""
echo "📊 Bundle Statistics:"
echo "   Konvoy Bundle Size: $(du -h "$KONVOY_BUNDLE" | cut -f1)"
echo "   Kommander Bundle Size: $(du -h "$KOMMANDER_BUNDLE" | cut -f1)"
echo ""
echo "✅ Next Steps:"
echo "   1. Verify images di Harbor UI: ${REGISTRY_URL_FULL}"
echo "   2. Lanjutkan dengan NKP cluster deployment"
echo "   3. Gunakan registry ini saat membuat cluster configuration"
echo ""
echo "💡 Tips:"
echo "   - Untuk list images di registry:"
echo "     curl -u ${REGISTRY_USER}:******** ${REGISTRY_URL_FULL}/v2/_catalog"
echo "   - Untuk verify specific image:"
echo "     curl -u ${REGISTRY_USER}:******** ${REGISTRY_URL_FULL}/v2/mesosphere/konvoy-bootstrap/tags/list"
echo ""
print_info "Push process completed successfully!"
echo ""