#!/bin/bash

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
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

print_step() {
    echo -e "${MAGENTA}[STEP]${NC} $1"
}

# Welcome message
clear
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║         NKP Deployment Orchestrator Script                 ║"
echo "║         Multi-VM Setup & Registry Manager                  ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

# Script paths - modify these if your scripts are in different locations
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SETUP_BASTION_SCRIPT="${SCRIPT_DIR}/setup_vm.sh"
SETUP_HARBOR_SCRIPT="${SCRIPT_DIR}/setup_harbor.sh"
PUSH_SCRIPT="${SCRIPT_DIR}/push_nkp_images.sh"

# ==========================================
# LAYER 1: VM Role Selection
# ==========================================
print_header "LAYER 1: Pilih Role VM"

echo ""
echo "VM ini akan bertindak sebagai:"
echo ""
echo "  1) Registry VM (Harbor)"
echo "     → Setup Harbor Registry dengan SSL"
echo "     → Menerima push images dari Bastion VM"
echo "     → Menyediakan private registry untuk NKP"
echo "     (Menjalankan: setup_harbor.sh)"
echo ""
echo "  2) Bastion VM (NKP Management)"
echo "     → Setup environment untuk manage NKP"
echo "     → Download & push images ke Registry VM"
echo "     → Deploy dan manage NKP clusters"
echo "     (Menjalankan: setup_vm.sh + push_nkp_images.sh)"
echo ""
echo "  3) Exit"
echo ""

while true; do
    read -p "Pilih role VM (1-3): " VM_ROLE
    
    case $VM_ROLE in
        1)
            ROLE="registry"
            print_success "Role dipilih: Registry VM (Harbor)"
            break
            ;;
        2)
            ROLE="bastion"
            print_success "Role dipilih: Bastion VM (NKP Management)"
            break
            ;;
        3)
            print_info "Keluar dari orchestrator"
            exit 0
            ;;
        *)
            print_error "Opsi tidak valid! Pilih 1-3"
            ;;
    esac
done

echo ""

# ==========================================
# Execute Based on VM Role
# ==========================================

if [ "$ROLE" == "registry" ]; then
    # ==========================================
    # REGISTRY VM PATH
    # ==========================================
    print_header "Setup Registry VM (Harbor)"
    
    echo ""
    print_info "VM ini akan di-setup sebagai Harbor Registry"
    print_info "Harbor akan berfungsi sebagai private container registry"
    print_info "untuk menyimpan NKP images yang akan di-push dari Bastion VM"
    echo ""
    
    # Verify Harbor script exists
    if [ ! -f "$SETUP_HARBOR_SCRIPT" ]; then
        print_error "Harbor setup script tidak ditemukan: $SETUP_HARBOR_SCRIPT"
        print_info "Pastikan 'setup_harbor.sh' berada di direktori yang sama"
        exit 1
    fi
    
    # Check if script is executable
    if [ ! -x "$SETUP_HARBOR_SCRIPT" ]; then
        print_warning "Harbor script tidak executable, mengubah permission..."
        chmod +x "$SETUP_HARBOR_SCRIPT"
    fi
    
    print_success "Harbor setup script found: $SETUP_HARBOR_SCRIPT"
    echo ""
    
    read -p "Lanjutkan setup Harbor Registry? (y/n): " CONFIRM
    
    if [[ ! $CONFIRM =~ ^[Yy]$ ]]; then
        print_error "Setup Harbor dibatalkan oleh user"
        exit 1
    fi
    
    echo ""
    print_step "Menjalankan Harbor Setup"
    echo ""
    sleep 1
    
    if bash "$SETUP_HARBOR_SCRIPT"; then
        print_success "Harbor Registry berhasil di-setup!"
        
        # Final message for Registry VM
        print_header "Registry VM Setup Selesai!"
        echo ""
        echo "╔════════════════════════════════════════════════════════════╗"
        echo "║              REGISTRY VM SUMMARY                           ║"
        echo "╚════════════════════════════════════════════════════════════╝"
        echo ""
        print_success "Harbor Registry siap digunakan!"
        echo ""
        echo "📋 Next Steps:"
        echo "   1. Catat informasi Harbor berikut untuk Bastion VM:"
        echo "      • Harbor URL (hostname)"
        echo "      • Admin username & password"
        echo "      • CA certificate location (untuk client trust)"
        echo ""
        echo "   2. Pastikan Harbor dapat diakses dari Bastion VM:"
        echo "      • Konfigurasi DNS atau /etc/hosts"
        echo "      • Firewall rules untuk port 443"
        echo ""
        echo "   3. Di Bastion VM, jalankan orchestrator dan pilih:"
        echo "      • Role: Bastion VM"
        echo "      • Skenario: Fresh Install atau Redeploy"
        echo ""
        echo "   4. Copy CA certificate ke Bastion VM jika diperlukan"
        echo ""
    else
        print_error "Harbor setup gagal!"
        exit 1
    fi
    
elif [ "$ROLE" == "bastion" ]; then
    # ==========================================
    # BASTION VM PATH
    # ==========================================
    print_header "Setup Bastion VM (NKP Management)"
    
    echo ""
    print_info "VM ini akan di-setup sebagai Bastion untuk manage NKP"
    echo ""
    
    # Verify scripts exist
    if [ ! -f "$SETUP_BASTION_SCRIPT" ]; then
        print_error "Bastion setup script tidak ditemukan: $SETUP_BASTION_SCRIPT"
        print_info "Pastikan 'setup_vm.sh' berada di direktori yang sama"
        exit 1
    fi
    
    if [ ! -f "$PUSH_SCRIPT" ]; then
        print_error "Push images script tidak ditemukan: $PUSH_SCRIPT"
        print_info "Pastikan 'push_nkp_images.sh' berada di direktori yang sama"
        exit 1
    fi
    
    # Check if scripts are executable
    if [ ! -x "$SETUP_BASTION_SCRIPT" ]; then
        print_warning "Setup script tidak executable, mengubah permission..."
        chmod +x "$SETUP_BASTION_SCRIPT"
    fi
    
    if [ ! -x "$PUSH_SCRIPT" ]; then
        print_warning "Push script tidak executable, mengubah permission..."
        chmod +x "$PUSH_SCRIPT"
    fi
    
    print_success "Bastion setup script found: $SETUP_BASTION_SCRIPT"
    print_success "Push images script found: $PUSH_SCRIPT"
    echo ""
    
    # ==========================================
    # LAYER 2: Deployment Scenario Selection
    # ==========================================
    print_header "LAYER 2: Pilih Skenario Deployment"
    
    echo ""
    echo "Pilih skenario deployment NKP Anda:"
    echo ""
    echo "  1) Fresh Install / Upgrade"
    echo "     → Setup Bastion VM environment baru"
    echo "     → Download NKP air-gapped bundle (versi baru)"
    echo "     → Push images ke Registry VM"
    echo "     → Untuk: Install pertama kali atau upgrade ke versi baru"
    echo "     (Menjalankan: setup_vm.sh + push_nkp_images.sh)"
    echo ""
    echo "  2) Redeploy"
    echo "     → Setup Bastion VM environment"
    echo "     → Skip download & push images (images sudah ada di Registry)"
    echo "     → Untuk: Redeploy cluster atau setup Bastion VM baru"
    echo "     (Menjalankan: setup_vm.sh saja)"
    echo ""
    echo "  3) Push Images Only"
    echo "     → Hanya push images ke Registry VM"
    echo "     → Skip VM setup (environment sudah ready)"
    echo "     → Untuk: Re-push images atau update images saja"
    echo "     (Menjalankan: push_nkp_images.sh saja)"
    echo ""
    echo "  4) Back to Layer 1"
    echo ""
    echo "  5) Exit"
    echo ""
    
    while true; do
        read -p "Pilih opsi (1-5): " DEPLOYMENT_OPTION
        
        case $DEPLOYMENT_OPTION in
            1)
                SCENARIO="fresh_install"
                print_success "Skenario dipilih: Fresh Install / Upgrade"
                break
                ;;
            2)
                SCENARIO="redeploy"
                print_success "Skenario dipilih: Redeploy"
                break
                ;;
            3)
                SCENARIO="push_only"
                print_success "Skenario dipilih: Push Images Only"
                break
                ;;
            4)
                print_info "Kembali ke Layer 1..."
                exec "$0"
                ;;
            5)
                print_info "Keluar dari orchestrator"
                exit 0
                ;;
            *)
                print_error "Opsi tidak valid! Pilih 1-5"
                ;;
        esac
    done
    
    echo ""
    read -p "Lanjutkan dengan skenario ini? (y/n): " CONFIRM
    
    if [[ ! $CONFIRM =~ ^[Yy]$ ]]; then
        print_error "Deployment dibatalkan oleh user"
        exit 1
    fi
    
    # ==========================================
    # Execute Based on Scenario
    # ==========================================
    
    case $SCENARIO in
        "fresh_install")
            print_header "Memulai Fresh Install / Upgrade"
            echo ""
            print_info "Skenario ini akan menjalankan 2 tahap:"
            print_info "  Tahap 1: Setup Bastion VM Environment"
            print_info "  Tahap 2: Push NKP Images ke Registry VM"
            echo ""
            sleep 2
            
            # TAHAP 1: Run setup script
            print_step "TAHAP 1/2: Setup Bastion VM Environment"
            echo ""
            print_info "Menjalankan setup_vm.sh..."
            sleep 1
            
            if bash "$SETUP_BASTION_SCRIPT"; then
                print_success "Bastion VM Setup berhasil diselesaikan!"
                echo ""
                
                print_warning "PENTING: Anda mungkin perlu logout/login untuk Docker group changes"
                print_info "Atau jalankan: newgrp docker"
                echo ""
                
                read -p "Apakah Anda sudah logout/login atau jalankan 'newgrp docker'? (y/n): " DOCKER_GROUP_CONFIRM
                
                if [[ ! $DOCKER_GROUP_CONFIRM =~ ^[Yy]$ ]]; then
                    print_warning "Silakan logout/login atau jalankan 'newgrp docker' terlebih dahulu"
                    print_info "Setelah itu, jalankan script ini lagi dan pilih:"
                    print_info "  • Role: Bastion VM"
                    print_info "  • Skenario: Push Images Only"
                    exit 0
                fi
                
                # TAHAP 2: Run push script
                echo ""
                print_step "TAHAP 2/2: Push NKP Images ke Registry VM"
                echo ""
                sleep 2
                
                # Check if we need to navigate to nkp directory
                print_info "Mencari direktori NKP air-gapped bundle..."
                
                # Look for nkp-v* directory in common locations
                NKP_DIR=""
                if ls -d ~/nkp-v* 2>/dev/null | head -n 1 > /dev/null; then
                    NKP_DIR=$(ls -d ~/nkp-v* 2>/dev/null | head -n 1)
                    print_info "Ditemukan direktori NKP: $NKP_DIR"
                fi
                
                if [ -z "$NKP_DIR" ]; then
                    print_warning "Direktori NKP tidak ditemukan otomatis"
                    read -p "Masukkan path ke direktori nkp-v<version>: " NKP_DIR
                fi
                
                if [ ! -d "$NKP_DIR" ]; then
                    print_error "Direktori tidak valid: $NKP_DIR"
                    print_info "Silakan jalankan push_nkp_images.sh secara manual dari direktori yang benar"
                    exit 1
                fi
                
                cd "$NKP_DIR"
                print_info "Berpindah ke direktori: $(pwd)"
                echo ""
                
                print_info "Menjalankan push_nkp_images.sh..."
                sleep 1
                
                if bash "$PUSH_SCRIPT"; then
                    print_success "Push images berhasil diselesaikan!"
                else
                    print_error "Push images gagal!"
                    exit 1
                fi
            else
                print_error "Bastion VM Setup gagal!"
                exit 1
            fi
            ;;
            
        "redeploy")
            print_header "Memulai Redeploy"
            echo ""
            print_info "Skenario ini hanya akan setup Bastion VM environment"
            print_info "Images sudah tersedia di Registry VM, tidak perlu push ulang"
            echo ""
            sleep 2
            
            print_step "Menjalankan Setup Bastion VM Environment"
            echo ""
            print_info "Menjalankan setup_vm.sh..."
            sleep 1
            
            if bash "$SETUP_BASTION_SCRIPT"; then
                print_success "Bastion VM Setup berhasil diselesaikan!"
                echo ""
                print_warning "PENTING: Jangan lupa logout/login untuk Docker group changes"
                print_info "Atau jalankan: newgrp docker"
            else
                print_error "Bastion VM Setup gagal!"
                exit 1
            fi
            ;;
            
        "push_only")
            print_header "Memulai Push Images Only"
            echo ""
            print_info "Skenario ini hanya akan push images ke Registry VM"
            print_info "Pastikan Bastion VM environment sudah di-setup sebelumnya"
            echo ""
            sleep 2
            
            # Check if we're in nkp directory or need to navigate
            print_info "Mencari direktori NKP air-gapped bundle..."
            
            if [[ $(basename "$PWD") =~ ^nkp-v ]]; then
                print_info "Sudah berada di direktori NKP: $(pwd)"
            else
                NKP_DIR=""
                if ls -d ~/nkp-v* 2>/dev/null | head -n 1 > /dev/null; then
                    NKP_DIR=$(ls -d ~/nkp-v* 2>/dev/null | head -n 1)
                    print_info "Ditemukan direktori NKP: $NKP_DIR"
                fi
                
                if [ -z "$NKP_DIR" ]; then
                    print_warning "Direktori NKP tidak ditemukan otomatis"
                    read -p "Masukkan path ke direktori nkp-v<version>: " NKP_DIR
                fi
                
                if [ ! -d "$NKP_DIR" ]; then
                    print_error "Direktori tidak valid: $NKP_DIR"
                    exit 1
                fi
                
                cd "$NKP_DIR"
                print_info "Berpindah ke direktori: $(pwd)"
            fi
            
            echo ""
            print_step "Menjalankan Push NKP Images"
            echo ""
            print_info "Menjalankan push_nkp_images.sh..."
            sleep 1
            
            if bash "$PUSH_SCRIPT"; then
                print_success "Push images berhasil diselesaikan!"
            else
                print_error "Push images gagal!"
                exit 1
            fi
            ;;
    esac
    
    # ==========================================
    # Final Summary for Bastion VM
    # ==========================================
    print_header "Bastion VM Deployment Selesai!"
    
    echo ""
    echo "╔════════════════════════════════════════════════════════════╗"
    echo "║              BASTION VM SUMMARY                            ║"
    echo "╚════════════════════════════════════════════════════════════╝"
    echo ""
    
    case $SCENARIO in
        "fresh_install")
            print_success "Fresh Install / Upgrade berhasil diselesaikan!"
            echo ""
            echo "✅ Completed Tasks:"
            echo "   • Bastion VM environment setup"
            echo "     - Docker, kubectl, Helm, K9s installed"
            echo "     - NKP CLI installed"
            echo "     - SSH key generated"
            echo "   • NKP air-gapped bundle downloaded & extracted"
            echo "   • Images pushed to Registry VM"
            echo ""
            echo "📋 Next Steps:"
            echo "   1. Verify images di Registry VM (Harbor UI)"
            echo "   2. Prepare NKP cluster configuration"
            echo "   3. Use NKP CLI to create cluster:"
            echo "      nkp create cluster --help"
            echo "   4. Point cluster to use Registry VM for images"
            ;;
            
        "redeploy")
            print_success "Redeploy berhasil diselesaikan!"
            echo ""
            echo "✅ Completed Tasks:"
            echo "   • Bastion VM environment setup"
            echo "     - Docker, kubectl, Helm, K9s installed"
            echo "     - NKP CLI installed"
            echo "     - SSH key generated"
            echo "   • NKP air-gapped bundle downloaded & extracted"
            echo ""
            echo "📋 Next Steps:"
            echo "   1. Verify connection to Registry VM"
            echo "   2. Prepare NKP cluster configuration"
            echo "   3. Use existing images from Registry VM"
            echo "   4. Deploy or redeploy NKP cluster"
            ;;
            
        "push_only")
            print_success "Push Images berhasil diselesaikan!"
            echo ""
            echo "✅ Completed Tasks:"
            echo "   • Images pushed to Registry VM"
            echo ""
            echo "📋 Next Steps:"
            echo "   1. Verify images di Registry VM (Harbor UI)"
            echo "   2. Continue with deployment process"
            echo "   3. Update cluster configuration if needed"
            ;;
    esac
    
    echo ""
    echo "💡 Useful Commands:"
    echo "   • Check NKP version: nkp version"
    echo "   • Check Docker images: docker images"
    echo "   • Test registry connection: docker login <registry-url>"
    echo "   • View kubectl config: kubectl config view"
    echo ""
fi

echo ""
print_success "Terima kasih telah menggunakan NKP Deployment Orchestrator!"
echo ""