#!/bin/bash

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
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
echo "║   Harbor Registry Setup Script         ║"
echo "║   With SSL Certificate Generation      ║"
echo "╚════════════════════════════════════════╝"
echo ""

# ==========================================
# Collect user inputs at the beginning
# ==========================================
print_header "Input Configuration"

# SSL Certificate Information
print_info "Informasi untuk SSL Certificate Generation:"
read -p "Masukkan hostname Harbor (contoh: reg.mydomain.com): " HARBOR_HOSTNAME
read -p "Masukkan Country Code (contoh: ID) [ID]: " COUNTRY
COUNTRY=${COUNTRY:-ID}
read -p "Masukkan State/Province (contoh: Jakarta) [Jakarta]: " STATE
STATE=${STATE:-Jakarta}
read -p "Masukkan City (contoh: Jakarta) [Jakarta]: " CITY
CITY=${CITY:-Jakarta}
read -p "Masukkan Organization (contoh: MyCompany) [MyCompany]: " ORGANIZATION
ORGANIZATION=${ORGANIZATION:-MyCompany}
read -p "Masukkan Organizational Unit (contoh: IT) [IT]: " ORG_UNIT
ORG_UNIT=${ORG_UNIT:-IT}

echo ""
print_info "Informasi Harbor Installation:"
read -p "Masukkan versi Harbor [2.11.1]: " HARBOR_VERSION
HARBOR_VERSION=${HARBOR_VERSION:-2.11.1}
read -p "Masukkan URL download Harbor (kosongkan untuk default): " HARBOR_URL

# Set default URL if empty
if [ -z "$HARBOR_URL" ]; then
    HARBOR_URL="https://github.com/goharbor/harbor/releases/download/v${HARBOR_VERSION}/harbor-online-installer-v${HARBOR_VERSION}.tgz"
fi

echo ""
print_info "Konfigurasi:"
echo "  Hostname: $HARBOR_HOSTNAME"
echo "  Country: $COUNTRY"
echo "  State: $STATE"
echo "  City: $CITY"
echo "  Organization: $ORGANIZATION"
echo "  Org Unit: $ORG_UNIT"
echo "  Harbor Version: $HARBOR_VERSION"
echo "  Download URL: $HARBOR_URL"
echo ""
read -p "Apakah konfigurasi sudah benar? (y/n): " CONFIRM

if [[ ! $CONFIRM =~ ^[Yy]$ ]]; then
    print_error "Setup dibatalkan oleh user"
    exit 1
fi

print_info "Memulai setup Harbor..."
sleep 2

# ==========================================
# TASK 3: Generate SSL Certificates (Done First)
# ==========================================
print_header "TASK 3: Generating SSL Certificates"

print_info "Membuat direktori certs..."
CERTS_DIR="$HOME/harbor_certs"
mkdir -p $CERTS_DIR
cd $CERTS_DIR

print_info "Generating CA private key..."
openssl genrsa -out ca.key 4096

print_info "Generating CA certificate..."
openssl req -x509 -new -nodes -sha512 -days 3650 \
    -subj "/C=${COUNTRY}/ST=${STATE}/L=${CITY}/O=${ORGANIZATION}/OU=${ORG_UNIT}/CN=${HARBOR_HOSTNAME} CA" \
    -key ca.key \
    -out ca.crt

print_info "Generating server private key..."
openssl genrsa -out ${HARBOR_HOSTNAME}.key 4096

print_info "Generating certificate signing request (CSR)..."
openssl req -sha512 -new \
    -subj "/C=${COUNTRY}/ST=${STATE}/L=${CITY}/O=${ORGANIZATION}/OU=${ORG_UNIT}/CN=${HARBOR_HOSTNAME}" \
    -key ${HARBOR_HOSTNAME}.key \
    -out ${HARBOR_HOSTNAME}.csr

print_info "Creating x509 v3 extension file..."
cat > v3.ext <<-EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage = digitalSignature, nonRepudiation, keyEncipherment, dataEncipherment
extendedKeyUsage = serverAuth
subjectAltName = @alt_names

[alt_names]
DNS.1=${HARBOR_HOSTNAME}
DNS.2=$(echo $HARBOR_HOSTNAME | sed 's/[^.]*\.//')
DNS.3=localhost
IP.1=$(hostname -I | awk '{print $1}')
EOF

print_info "Generating server certificate..."
openssl x509 -req -sha512 -days 3650 \
    -extfile v3.ext \
    -CA ca.crt -CAkey ca.key -CAcreateserial \
    -in ${HARBOR_HOSTNAME}.csr \
    -out ${HARBOR_HOSTNAME}.crt

print_info "Converting certificate for Docker..."
openssl x509 -inform PEM -in ${HARBOR_HOSTNAME}.crt -out ${HARBOR_HOSTNAME}.cert

print_info "Creating CA chain certificate..."
cat ${HARBOR_HOSTNAME}.crt ca.crt > ca-chain.crt

print_success "SSL Certificates berhasil digenerate di: $CERTS_DIR"
echo ""
print_info "Files yang digenerate:"
ls -lh $CERTS_DIR/
echo ""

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
# TASK 2: Download and Extract Harbor
# ==========================================
print_header "TASK 2: Downloading Harbor"

WORK_DIR="$HOME/harbor_install"
mkdir -p $WORK_DIR
cd $WORK_DIR

print_info "Mendownload Harbor versi ${HARBOR_VERSION}..."
curl -Lo harbor-online-installer-v${HARBOR_VERSION}.tgz "${HARBOR_URL}"

print_info "Mengekstrak Harbor installer..."
tar -zvxf harbor-online-installer-v${HARBOR_VERSION}.tgz
cd harbor

print_info "Membuat harbor.yml dari template..."
cp harbor.yml.tmpl harbor.yml

print_success "Harbor installer berhasil didownload dan diekstrak"

# ==========================================
# TASK 4: Edit harbor.yml
# ==========================================
print_header "TASK 4: Configuring harbor.yml"

print_info "Mengedit harbor.yml dengan konfigurasi SSL..."

# Backup original file
cp harbor.yml harbor.yml.backup

# Edit hostname
sed -i "s/^hostname:.*/hostname: ${HARBOR_HOSTNAME}/" harbor.yml

# Edit certificate path
sed -i "s|^  certificate:.*|  certificate: ${CERTS_DIR}/${HARBOR_HOSTNAME}.crt|" harbor.yml

# Edit private key path
sed -i "s|^  private_key:.*|  private_key: ${CERTS_DIR}/${HARBOR_HOSTNAME}.key|" harbor.yml

print_success "harbor.yml berhasil dikonfigurasi"
echo ""
print_info "Perubahan yang dilakukan:"
echo "  - hostname: ${HARBOR_HOSTNAME}"
echo "  - certificate: ${CERTS_DIR}/${HARBOR_HOSTNAME}.crt"
echo "  - private_key: ${CERTS_DIR}/${HARBOR_HOSTNAME}.key"
echo ""

# Show diff
print_info "Review perubahan harbor.yml:"
diff -u harbor.yml.backup harbor.yml || true
echo ""

# ==========================================
# TASK 5: Configure Docker and System Trust
# ==========================================
print_header "TASK 5: Configuring Docker and System Trust"

print_info "Membuat direktori Docker certs untuk ${HARBOR_HOSTNAME}..."
sudo mkdir -p /etc/docker/certs.d/${HARBOR_HOSTNAME}/

print_info "Menyalin certificate dan key ke Docker certs directory..."
sudo cp ${CERTS_DIR}/${HARBOR_HOSTNAME}.cert /etc/docker/certs.d/${HARBOR_HOSTNAME}/
sudo cp ${CERTS_DIR}/${HARBOR_HOSTNAME}.key /etc/docker/certs.d/${HARBOR_HOSTNAME}/
sudo cp ${CERTS_DIR}/ca.crt /etc/docker/certs.d/${HARBOR_HOSTNAME}/

print_info "Menambahkan CA certificate ke system trust anchors..."
sudo cp ${CERTS_DIR}/ca-chain.crt /etc/pki/ca-trust/source/anchors/${HARBOR_HOSTNAME}-ca-chain.crt

print_info "Memperbarui system CA trust..."
sudo update-ca-trust

print_success "Docker dan system trust berhasil dikonfigurasi"

# ==========================================
# TASK 6: Prepare Harbor
# ==========================================
print_header "TASK 6: Preparing Harbor"

print_info "Menjalankan Harbor prepare script..."
sudo ./prepare

print_success "Harbor preparation berhasil"

# ==========================================
# TASK 7: Install Harbor
# ==========================================
print_header "TASK 7: Installing Harbor with Trivy"

print_info "Menjalankan Harbor installer dengan Trivy scanner..."
sudo ./install.sh --with-trivy

print_success "Harbor berhasil diinstall dengan Trivy scanner"

# ==========================================
# Final Message
# ==========================================
print_header "Harbor Setup Selesai!"

echo ""
print_success "Harbor Registry berhasil diinstall dan dikonfigurasi!"
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                    INFORMASI PENTING                       ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "📍 Harbor URL: https://${HARBOR_HOSTNAME}"
echo "👤 Default Admin Credentials:"
echo "   Username: admin"
echo "   Password: Harbor12345"
echo ""
echo "📁 Lokasi Files:"
echo "   Harbor Installation: ${WORK_DIR}/harbor"
echo "   SSL Certificates: ${CERTS_DIR}"
echo "   Docker Certs: /etc/docker/certs.d/${HARBOR_HOSTNAME}/"
echo ""
echo "🔐 SSL Certificate Files:"
echo "   CA Certificate: ${CERTS_DIR}/ca.crt"
echo "   Server Certificate: ${CERTS_DIR}/${HARBOR_HOSTNAME}.crt"
echo "   Server Key: ${CERTS_DIR}/${HARBOR_HOSTNAME}.key"
echo "   CA Chain: ${CERTS_DIR}/ca-chain.crt"
echo ""
echo "⚙️  Harbor Management:"
echo "   Start Harbor:   cd ${WORK_DIR}/harbor && sudo docker compose up -d"
echo "   Stop Harbor:    cd ${WORK_DIR}/harbor && sudo docker compose down"
echo "   View Logs:      cd ${WORK_DIR}/harbor && sudo docker compose logs -f"
echo ""
echo "🔄 Next Steps:"
echo "   1. LOGOUT dan LOGIN kembali untuk mengaktifkan Docker group"
echo "      Atau jalankan: newgrp docker"
echo "   2. Akses Harbor UI di: https://${HARBOR_HOSTNAME}"
echo "   3. Login dengan credentials di atas"
echo "   4. Ubah password admin segera!"
echo "   5. Test Docker login: docker login ${HARBOR_HOSTNAME}"
echo ""
echo "📝 Catatan:"
echo "   - Pastikan DNS atau /etc/hosts sudah mengarah ke ${HARBOR_HOSTNAME}"
echo "   - Jika menggunakan IP, tambahkan ke /etc/hosts:"
echo "     echo \"$(hostname -I | awk '{print $1}') ${HARBOR_HOSTNAME}\" | sudo tee -a /etc/hosts"
echo "   - CA certificate telah ditambahkan ke system trust"
echo ""
print_info "Untuk client machines, distribute CA certificate dari:"
echo "   ${CERTS_DIR}/ca.crt"
echo ""