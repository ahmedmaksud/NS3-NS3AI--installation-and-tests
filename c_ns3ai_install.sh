#!/bin/bash
#
# Author: Ahmed Maksud; email: ahmed.maksud@email.ucr.edu
# PI: Marcelo Menezes De Carvalho; email: mmcarvalho@txstate.edu
# Texas State University
#
# NS3-AI Installation Script
# Important notes:
# There is a problem with the multi-bss example, in multi-bss.cc line 1786
# The MaxSlrc and MaxSsrc are outdated, the alternative is not clear, I just omitted the burst option
#
# This script intentionally does NOT install the libtensorflow / libtorch C++
# libraries. ns3-ai's CMakeLists.txt only uses those to build two extra
# "pure C++" bonus examples (ns3ai_ltecqi_purecpp and ns3ai_rltcp_purecpp),
# neither of which is part of the standard 9-example build/test matrix used
# by run_all_install.sh. Skipping them avoids x86_64-only prebuilt archives
# (no official aarch64 builds exist) with zero loss of functionality for the
# tested examples. The Python tensorflow/torch packages (installed in
# a_ns3_prep.sh) are what the example .py scripts actually use.

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NS3_VERSION="3.44"
PYTHON_VERSION="3.11"
VENV_FILE="venv_name.txt"
NS3AI_REPO="https://github.com/hust-diangroup/ns3-ai.git"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
	echo -e "${BLUE}ℹ️  $1${NC}"
}

log_success() {
	echo -e "${GREEN}✅ $1${NC}"
}

log_warning() {
	echo -e "${YELLOW}⚠️  $1${NC}"
}

log_error() {
	echo -e "${RED}❌ $1${NC}"
}

# Function to validate virtual environment
validate_venv() {
	if [ ! -f "$VENV_FILE" ]; then
		log_error "Virtual environment name file '$VENV_FILE' not found."
		log_info "Please create the file and add the virtual environment name."
		exit 1
	fi

	VENV_NAME=$(cat "$VENV_FILE" | tr -d '\n\r' | xargs)

	if [ -z "$VENV_NAME" ]; then
		log_error "Virtual environment name is empty in '$VENV_FILE'."
		exit 1
	fi

	echo "$VENV_NAME"
}

# Function to activate virtual environment
activate_venv() {
	local venv_name="$1"
	local venv_path="${SCRIPT_DIR}/../$venv_name"

	# Check if the virtual environment exists, create if it doesn't
	if [ ! -d "$venv_path" ]; then
		log_info "Virtual environment '$venv_name' does not exist. Creating it with Python 3.11..."
		if python3.11 -m venv "$venv_path"; then
			log_success "Virtual environment '$venv_name' created successfully with Python 3.11"
		else
			log_error "Failed to create virtual environment '$venv_name' with Python 3.11"
			exit 1
		fi
	else
		log_success "Virtual environment '$venv_name' already exists."
	fi

	if [ -z "$VIRTUAL_ENV" ] || [ "$VIRTUAL_ENV" != "$(realpath "$venv_path")" ]; then
		log_info "Virtual environment is not active."
		log_info "🔗 Activating virtual environment '$venv_name'..."
		source "$venv_path/bin/activate"
	else
		log_success "Virtual environment '$venv_name' is already active."
	fi
}

# Function to setup environment variables
setup_environment() {
	log_info "Setting up environment variables..."
	local multiarch
	multiarch=$(gcc -print-multiarch)
	export LD_LIBRARY_PATH=/usr/lib/${multiarch}:$LD_LIBRARY_PATH
	export PYTHONPATH=$PYTHONPATH:$(pwd)/contrib/ai/model/gym-interface/py
	log_success "Environment variables configured"
}

# Function to clone NS3-AI repository
clone_ns3ai() {
	log_info "Now get on with ns3ai part"
	cd "../ns-allinone-${NS3_VERSION}/ns-${NS3_VERSION}"

	if [ -d "contrib/ai" ]; then
		log_warning "NS3-AI directory already exists, removing old version..."
		sudo rm -rf contrib/ai
	fi

	log_info "Cloning NS3-AI repository..."
	git clone "$NS3AI_REPO" contrib/ai
	log_success "NS3-AI repository cloned successfully"

	# There is a problem with the protocol buffer.
	# The protobuf package does not ship with CMake support.
	# But the code takes care of that. Do not worry about the warning regarding protobuf.
}

# Function to install Python NS3-AI packages
install_python_ns3ai_packages() {
	log_info "Installing Python NS3-AI packages..."

	pip install -e contrib/ai/python_utils
	pip install -e contrib/ai/model/gym-interface/py

	log_success "Python NS3-AI packages installed successfully"
}

# Function to configure NS3 with AI support
configure_ns3_ai() {
	local venv_name="$1"

	log_info "Configuring NS3 with AI support..."
	log_warning "This may show warnings about protobuf - these can be ignored"

	# Configure and build again
	# Apparently there is a problem with the protobuf library.
	# The protobuf could not be found, so we added the path to the protobuf library.
	# We have checked the protobuf thing. It has built-in moves to ensure that protobuf is on
	# Unless there is an error, or some execution fails, we will not worry about it.
	local multiarch
	multiarch=$(gcc -print-multiarch)

	./ns3 configure --enable-examples --enable-tests -- \
		-DNS3_PYTHON_BINDINGS=ON \
		-DPython3_EXECUTABLE="../../$venv_name/bin/python" \
		-DNS3_BINDINGS_INSTALL_DIR="../../$venv_name/lib/python${PYTHON_VERSION}/site-packages" \
		-DPython3_LIBRARY="/usr/lib/${multiarch}/libpython${PYTHON_VERSION}.so" \
		-DProtobuf_LIBRARY="/usr/lib/${multiarch}/libprotobuf.so" \
		-DProtobuf_INCLUDE_DIRS="/usr/include" \
		-DProtobuf_DIR="/usr/lib/${multiarch}/cmake/protobuf"

	log_success "NS3 AI configuration completed"
}

# Function to fix burst-sink header and build
fix_and_build() {
	log_info "Fixing burst-sink.h header issue..."

	# While building for the first time, it will fail for the 'burst-sink.h'
	# Open and edit it>>#include <map>
	# gedit contrib/ai/examples/multi-bss/vr-app/model/burst-sink.h
	# Then run the build multiple times. It will come down to the last error.

	sed -i '33i #include <map>' contrib/ai/examples/multi-bss/vr-app/model/burst-sink.h
	log_success "Fixed burst-sink.h header"

	log_info "Building NS3 with AI support..."
	./ns3 build
	log_success "NS3 AI build completed successfully"
}

# Function to build all NS3-AI examples
build_all_examples() {
	log_info "Building all NS3-AI examples..."

	# Define all example targets
	local all_examples=(
		"ns3ai_apb_gym"
		"ns3ai_apb_msg_stru"
		"ns3ai_apb_msg_vec"
		"ns3ai_multibss"
		"ns3ai_rltcp_gym"
		"ns3ai_rltcp_msg"
		"ns3ai_ratecontrol_constant"
		"ns3ai_ratecontrol_ts"
		"ns3ai_ltecqi_msg"
	)

	# build all examples in all versions
	log_info "Building all examples in batch..."
	./ns3 build "${all_examples[@]}"

	log_success "All examples built in batch"
}

# Function to build individual examples with documentation
build_individual_examples() {
	log_info "Building individual examples with detailed documentation..."

	# build A-Plus-B example
	log_info "Building A-Plus-B examples..."
	# with Gym interface
	log_info "  - Building A-Plus-B with Gym interface..."
	./ns3 build ns3ai_apb_gym
	# with Message interface - struct based
	log_info "  - Building A-Plus-B with Message interface (struct-based)..."
	./ns3 build ns3ai_apb_msg_stru
	# with Message interface - vector based
	log_info "  - Building A-Plus-B with Message interface (vector-based)..."
	./ns3 build ns3ai_apb_msg_vec

	# build Multi-BSS example
	log_info "Building Multi-BSS example..."
	# with Message interface - vector based
	log_info "  - Building Multi-BSS with Message interface (vector-based)..."
	./ns3 build ns3ai_multibss

	# build RL-TCP example
	log_info "Building RL-TCP examples..."
	# with Gym interface
	log_info "  - Building RL-TCP with Gym interface..."
	./ns3 build ns3ai_rltcp_gym
	# with Message interface - struct based
	log_info "  - Building RL-TCP with Message interface (struct-based)..."
	./ns3 build ns3ai_rltcp_msg

	# build Rate-Control examples
	log_info "Building Rate-Control examples..."
	# constant rate example, with Message interface - struct based
	log_info "  - Building Rate-Control constant rate with Message interface (struct-based)..."
	./ns3 build ns3ai_ratecontrol_constant
	# Thompson Sampling example, with Message interface - struct based
	log_info "  - Building Rate-Control Thompson Sampling with Message interface (struct-based)..."
	./ns3 build ns3ai_ratecontrol_ts

	# build LTE-CQI example
	log_info "Building LTE-CQI example..."
	# with Message interface - struct based
	log_info "  - Building LTE-CQI with Message interface (struct-based)..."
	./ns3 build ns3ai_ltecqi_msg

	log_success "All individual examples built successfully"
}

# Main execution
main() {
	# Set exit on error for the main script execution
	set -e

	log_info "Starting NS3-AI installation script..."

	# Validate and activate virtual environment
	VENV_NAME=$(validate_venv)
	activate_venv "$VENV_NAME"

	# Setup environment variables
	setup_environment

	# Clone NS3-AI repository
	clone_ns3ai

	# Install Python NS3-AI packages
	install_python_ns3ai_packages

	# Configure NS3 with AI support
	configure_ns3_ai "$VENV_NAME"

	# Fix header issue and build
	fix_and_build

	# Build all examples
	build_all_examples

	# Build individual examples with documentation
	build_individual_examples

	log_success "NS3-AI installation completed successfully!"
	log_info "All NS3-AI examples have been built and are ready to use"
	log_warning "Remember: Multi-BSS example has known issues with MaxSlrc and MaxSsrc (burst option omitted)"
	log_info "Note: ns3ai_ltecqi_purecpp and ns3ai_rltcp_purecpp are not built (require libtensorflow/libtorch C++ libs, not available for aarch64)"
}

# Run main function
main "$@"
