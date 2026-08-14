#!/usr/bin/env bash
# ====================================================================
# RGEN - Unified Document Generator Auto-Setup Script
# Compatible with: Android Termux & Linux (Ubuntu, Debian, Kali, Arch)
# ====================================================================

set -e

# ANSI Colors
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${CYAN}${BOLD}"
echo "╔═══════════════════════════════════════════════════════════════════╗"
echo "║            RGEN - UNIFIED GENERATOR AUTO SETUP                    ║"
echo "║             Termux (Android) & Linux Installer                    ║"
echo "╚═══════════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# 1. Detect Environment (Termux vs Standard Linux)
if [ -d "/data/data/com.termux/files/usr" ] || [ -n "$TERMUX_VERSION" ]; then
    echo -e "${YELLOW}[*] Android Termux environment detected...${NC}"
    echo -e "${CYAN}[*] Requesting storage permission (Click 'ALLOW' on popup if it appears)...${NC}"
    termux-setup-storage 2>/dev/null || true
    
    echo -e "${CYAN}[*] Updating package index and installing required system packages...${NC}"
    pkg update -y
    pkg install -y python python-pip clang libjpeg-turbo libpng freetype
else
    echo -e "${YELLOW}[*] Linux environment detected...${NC}"
    if command -v apt-get &> /dev/null; then
        echo -e "${CYAN}[*] Checking Python packages via APT...${NC}"
        sudo apt-get update -y || true
        sudo apt-get install -y python3 python3-pip python3-venv || true
    elif command -v pacman &> /dev/null; then
        sudo pacman -Sy --noconfirm python python-pip || true
    elif command -v dnf &> /dev/null; then
        sudo dnf install -y python3 python3-pip || true
    fi
fi

# 2. Python & Pip Check
if ! command -v python3 &> /dev/null && ! command -v python &> /dev/null; then
    echo -e "${RED}[X] Error: Python is not installed. Please install Python to proceed.${NC}"
    exit 1
fi

PY_CMD="python3"
if ! command -v python3 &> /dev/null; then
    PY_CMD="python"
fi

echo -e "${GREEN}[✓] Python Version:${NC} $($PY_CMD --version)"

# 3. Install Python Dependencies
echo -e "${CYAN}[*] Installing required Python libraries...${NC}"
$PY_CMD -m pip install --upgrade pip --quiet || true
$PY_CMD -m pip install -r requirements.txt

# 4. Set Execution Permissions
chmod +x main.py setup.sh run.sh batch_certificate.py batch_testimonial.py 2>/dev/null || true

# 5. Prepare Output Directories
mkdir -p output/certificates
mkdir -p output/routines
mkdir -p output/testimonials

# 6. Verify Installation
if [ -d "tests" ]; then
    echo -e "${CYAN}[*] Running the test suite (certificate, routine, testimonial, batch, raster)...${NC}"
    $PY_CMD -m unittest discover -s tests -q
else
    echo -e "${CYAN}[*] Running self-test generation for both Certificate & Routine...${NC}"
    $PY_CMD -c "
from modules.certificate_engine import generate_certificate
from modules.routine_engine import generate_routine

test_cert = {
    'sl_no': 'TEST-01',
    'student_name': 'Test Student',
    'father_name': 'Test Father',
    'mother_name': 'Test Mother',
    'reg_no': '0000',
    'roll_no': '00000000',
    'session': '2021-22',
    'institute_name': 'Sample Institute',
    'course_name': 'Sample Course',
    'held_date': 'NOVEMBER-2023',
    'period_text': '03 (Three) Months.',
    'placement': 'Emergency, Indoor & Outdoor',
    'from_date': '01-01-2026',
    'to_date': '01-04-2026',
    'total_months': '03 (Three)',
    'date': '12-08-2026',
    'rating': 'Excellent'
}
generate_certificate(test_cert, 'output/certificates/setup_test_cert.pdf')
generate_routine('12/08/2026', 'output/routines/setup_test_routine.pdf')
print('Verification successful!')
"
fi

echo -e "\n${GREEN}${BOLD}═══════════════════════════════════════════════════════════════════"
echo -e " [✓] RGEN Setup completed successfully!"
echo -e "═══════════════════════════════════════════════════════════════════${NC}"
echo -e "\n${BOLD}To start the generator, run:${NC}"
echo -e "  ${YELLOW}./run.sh${NC}  or  ${YELLOW}$PY_CMD main.py${NC}\n"
