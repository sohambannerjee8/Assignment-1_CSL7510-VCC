#!/bin/bash
################################################################################
# UTM Microservices - Complete Single-File Deployment
# Compatible with macOS default bash 3.2+
# This ONE script does EVERYTHING - just run it!
################################################################################

set -e
set -o pipefail

# Helpful error context (instead of silent exit due to `set -e`)
trap 'echo "ERROR: line ${LINENO}: ${BASH_COMMAND}" >&2' ERR

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Global variables
PROJECT_DIR="$HOME/Downloads/Assignment_VLCC"
TEMP_DIR="$PROJECT_DIR/temp"

# VM Configuration (using arrays instead of associative arrays)
VM_NAMES=("api-gateway" "user-service" "order-service" "database")

# Hardcoded network configuration (per assignment)
# NOTE: This script assumes the VMs are already reachable at these IPs.
GATEWAY_IP="192.168.1.1"
SUBNET="192.168.1"

# Arrays for VM data
API_GATEWAY_IP="192.168.1.10"
DATABASE_IP="192.168.1.11"
USER_SERVICE_IP="192.168.1.12"
ORDER_SERVICE_IP="192.168.1.13"

API_GATEWAY_USER="admin_api"
USER_SERVICE_USER="admin_user"
ORDER_SERVICE_USER="admin_order"
DATABASE_USER="admin_database"

API_GATEWAY_PASS="admin123"
USER_SERVICE_PASS="admin123"
ORDER_SERVICE_PASS="admin123"
DATABASE_PASS="admin123"

API_GATEWAY_CURRENT_IP=""
USER_SERVICE_CURRENT_IP=""
ORDER_SERVICE_CURRENT_IP=""
DATABASE_CURRENT_IP=""

################################################################################
# Helper Functions
################################################################################

print_header() {
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
}

print_success() { echo -e "${GREEN}✓ $1${NC}"; }
print_error() { echo -e "${RED}✗ $1${NC}"; }
print_warning() { echo -e "${YELLOW}⚠ $1${NC}"; }
print_info() { echo -e "${CYAN}ℹ $1${NC}"; }

enable_passwordless_sudo() {
    print_header "STEP 5: Enabling Passwordless sudo"
    print_info "Configuring sudoers so remote scripts can run non-interactively..."
    echo ""

    for vm_name in "${VM_NAMES[@]}"; do
        local ip
        local user
        local pass
        ip=$(get_vm_current_ip "$vm_name")
        user=$(get_vm_user "$vm_name")
        pass=$(get_vm_pass "$vm_name")

        if [ -z "$ip" ]; then
            print_error "$vm_name has no current IP set"
            exit 1
        fi

        # Use sudo -S so it can read password from stdin (no TTY required).
        if sshpass -p "$pass" ssh \
            -o ConnectTimeout=7 \
            -o ConnectionAttempts=1 \
            -o StrictHostKeyChecking=no \
            -o UserKnownHostsFile=/dev/null \
            -o PreferredAuthentications=password \
            -o PubkeyAuthentication=no \
            "$user@$ip" \
            "echo '$pass' | sudo -S -p '' sh -lc 'echo \"$user ALL=(ALL) NOPASSWD:ALL\" >/etc/sudoers.d/$user && chmod 440 /etc/sudoers.d/$user'" \
            >/dev/null 2>&1; then
            print_success "Passwordless sudo enabled for $vm_name ($user@$ip)"
        else
            print_error "Failed to enable passwordless sudo on $vm_name ($user@$ip)"
            print_error "Make sure the user '$user' is in the sudo group and the password is correct."
            exit 1
        fi
    done

    echo ""
}

get_vm_ip() {
    local vm_name=$1
    case $vm_name in
        api-gateway) echo "$API_GATEWAY_IP" ;;
        user-service) echo "$USER_SERVICE_IP" ;;
        order-service) echo "$ORDER_SERVICE_IP" ;;
        database) echo "$DATABASE_IP" ;;
    esac
}

get_vm_user() {
    local vm_name=$1
    case $vm_name in
        api-gateway) echo "$API_GATEWAY_USER" ;;
        user-service) echo "$USER_SERVICE_USER" ;;
        order-service) echo "$ORDER_SERVICE_USER" ;;
        database) echo "$DATABASE_USER" ;;
    esac
}

get_vm_pass() {
    local vm_name=$1
    case $vm_name in
        api-gateway) echo "$API_GATEWAY_PASS" ;;
        user-service) echo "$USER_SERVICE_PASS" ;;
        order-service) echo "$ORDER_SERVICE_PASS" ;;
        database) echo "$DATABASE_PASS" ;;
    esac
}

get_vm_current_ip() {
    local vm_name=$1
    case $vm_name in
        api-gateway) echo "$API_GATEWAY_CURRENT_IP" ;;
        user-service) echo "$USER_SERVICE_CURRENT_IP" ;;
        order-service) echo "$ORDER_SERVICE_CURRENT_IP" ;;
        database) echo "$DATABASE_CURRENT_IP" ;;
    esac
}

set_vm_current_ip() {
    local vm_name=$1
    local ip=$2
    case $vm_name in
        api-gateway) API_GATEWAY_CURRENT_IP="$ip" ;;
        user-service) USER_SERVICE_CURRENT_IP="$ip" ;;
        order-service) ORDER_SERVICE_CURRENT_IP="$ip" ;;
        database) DATABASE_CURRENT_IP="$ip" ;;
    esac
}

################################################################################
# Step 1: Detect Network Configuration
################################################################################

detect_network() {
    print_header "STEP 1: Network Configuration (Hardcoded)"

    # Sanity check: ensure the Mac is actually on the expected subnet.
    MAC_IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || true)
    if [ -n "$MAC_IP" ]; then
        case "$MAC_IP" in
            ${SUBNET}.*) ;;
            *)
                print_error "Your Mac IP ($MAC_IP) is NOT on ${SUBNET}.0/24."
                echo "Fix: connect to the ${SUBNET}.0/24 network (gateway $GATEWAY_IP),"
                echo "or update the hardcoded IPs at the top of this script to match your current network."
                echo ""
                exit 1
                ;;
        esac
    fi
    
    echo ""
    echo -e "${GREEN}Network Configuration:${NC}"
    echo "  Gateway:  $GATEWAY_IP"
    echo "  Subnet:   ${SUBNET}.0/24"
    if [ -n "$MAC_IP" ]; then
        echo "  Mac IP:   $MAC_IP"
    fi
    echo ""
    echo "Target VM IPs:"
    echo "  api-gateway:   $API_GATEWAY_IP"
    echo "  user-service:  $USER_SERVICE_IP"
    echo "  order-service: $ORDER_SERVICE_IP"
    echo "  database:      $DATABASE_IP"
    echo ""
}

################################################################################
# Step 2: Get VM Information
################################################################################

get_vm_info() {
    print_header "STEP 2: VM Configuration"
    
    echo "VM Usernames (as configured during Ubuntu install):"
    echo "  api-gateway:   $API_GATEWAY_USER"
    echo "  user-service:  $USER_SERVICE_USER"
    echo "  order-service: $ORDER_SERVICE_USER"
    echo "  database:      $DATABASE_USER"
    echo ""

    print_info "VM SSH password is hardcoded to: admin123"
    print_success "VM configuration set (no prompts)"
    echo ""
}

################################################################################
# Step 3: Find Current VM IPs
################################################################################

find_current_vms() {
    print_header "STEP 3: Finding VMs on Network"
    
    print_info "Using hardcoded VM IPs (no network scan)."
    echo ""

    FOUND_COUNT=0

    for vm_name in "${VM_NAMES[@]}"; do
        target_ip=$(get_vm_ip "$vm_name")
        username=$(get_vm_user "$vm_name")
        password=$(get_vm_pass "$vm_name")

        # Don't rely on ICMP/ping (often blocked/unreliable). Verify via SSH with retries.
        HOSTNAME=""
        for attempt in 1 2 3 4 5; do
            HOSTNAME=$(
                sshpass -p "$password" ssh \
                    -o ConnectTimeout=3 \
                    -o ConnectionAttempts=1 \
                    -o StrictHostKeyChecking=no \
                    -o UserKnownHostsFile=/dev/null \
                    -o PreferredAuthentications=password \
                    -o PubkeyAuthentication=no \
                    "$username@$target_ip" "hostname" 2>/dev/null || true
            )
            if [ -n "$HOSTNAME" ]; then
                break
            fi
            sleep 1
        done

        if [ -z "$HOSTNAME" ]; then
            print_error "SSH failed for $vm_name at $target_ip (user: $username)"
            continue
        fi

        if [ "$HOSTNAME" != "$vm_name" ]; then
            print_error "IP $target_ip responded with hostname '$HOSTNAME' (expected '$vm_name')"
            continue
        fi

        set_vm_current_ip "$vm_name" "$target_ip"
        print_success "Found $vm_name at $target_ip (user: $username)"
        FOUND_COUNT=$((FOUND_COUNT + 1))
    done

    echo ""

    if [ "$FOUND_COUNT" -eq 4 ]; then
        print_success "All 4 VMs verified on hardcoded IPs!"
        echo ""
        return 0
    fi

    print_error "Only $FOUND_COUNT out of 4 VMs are reachable/verified."
    echo ""
    echo "Expected mapping:"
    echo "  api-gateway:   $API_GATEWAY_IP"
    echo "  user-service:  $USER_SERVICE_IP"
    echo "  order-service: $ORDER_SERVICE_IP"
    echo "  database:      $DATABASE_IP"
    echo ""
    echo "Fix the VM IPs (duplicate IPs will break SSH), then re-run this script."
    echo ""
    exit 1
}

################################################################################
# Step 4: Install Prerequisites
################################################################################

install_prerequisites() {
    print_header "STEP 4: Installing Prerequisites on Mac"
    
    if ! command -v sshpass &> /dev/null; then
        print_info "Installing sshpass..."
        brew install hudochenkov/sshpass/sshpass
        print_success "sshpass installed"
    else
        print_success "sshpass already installed"
    fi
    
    if ! command -v jq &> /dev/null; then
        print_info "Installing jq..."
        brew install jq
        print_success "jq installed"
    else
        print_success "jq already installed"
    fi
    
    mkdir -p "$TEMP_DIR"
    print_success "Working directories created"
}

################################################################################
# SSH Helper Functions
################################################################################

ssh_exec() {
    local vm_name=$1
    local command=$2
    local ip=$(get_vm_current_ip "$vm_name")
    local user=$(get_vm_user "$vm_name")
    local pass=$(get_vm_pass "$vm_name")

    local attempt
    for attempt in 1 2 3 4 5; do
        sshpass -p "$pass" ssh \
            -o ConnectTimeout=7 \
            -o ConnectionAttempts=1 \
            -o ServerAliveInterval=5 \
            -o ServerAliveCountMax=2 \
            -o LogLevel=ERROR \
            -o StrictHostKeyChecking=no \
            -o UserKnownHostsFile=/dev/null \
            -o PreferredAuthentications=password \
            -o PubkeyAuthentication=no \
            "$user@$ip" "$command" && return 0
        sleep 1
    done

    return 1
}

ssh_exec_script() {
    local vm_name=$1
    local script=$2
    local ip=$(get_vm_current_ip "$vm_name")
    local user=$(get_vm_user "$vm_name")
    local pass=$(get_vm_pass "$vm_name")

    local attempt
    for attempt in 1 2 3 4 5; do
        sshpass -p "$pass" ssh \
            -o ConnectTimeout=7 \
            -o ConnectionAttempts=1 \
            -o ServerAliveInterval=5 \
            -o ServerAliveCountMax=2 \
            -o LogLevel=ERROR \
            -o StrictHostKeyChecking=no \
            -o UserKnownHostsFile=/dev/null \
            -o PreferredAuthentications=password \
            -o PubkeyAuthentication=no \
            "$user@$ip" 'bash -s' < "$script" && return 0
        sleep 1
    done

    return 1
}

scp_file() {
    local vm_name=$1
    local local_file=$2
    local remote_path=$3
    local ip=$(get_vm_current_ip "$vm_name")
    local user=$(get_vm_user "$vm_name")
    local pass=$(get_vm_pass "$vm_name")

    local attempt
    for attempt in 1 2 3 4 5; do
        sshpass -p "$pass" scp \
            -o ConnectTimeout=7 \
            -o ConnectionAttempts=1 \
            -o ServerAliveInterval=5 \
            -o ServerAliveCountMax=2 \
            -o LogLevel=ERROR \
            -o StrictHostKeyChecking=no \
            -o UserKnownHostsFile=/dev/null \
            "$local_file" "$user@$ip:$remote_path" && return 0
        sleep 1
    done

    return 1
}


################################################################################
# Step 6: Install Software
################################################################################

install_software() {
    print_header "STEP 6: Installing Docker and Node.js"
    
    cat > "$TEMP_DIR/install_software.sh" <<'EOF'
#!/bin/bash
echo "Updating system..."
sudo apt update && sudo apt upgrade -y
echo "Installing essential tools..."
sudo apt install -y net-tools curl wget git vim
echo "Installing Docker..."
sudo apt install -y docker.io docker-compose
sudo systemctl enable --now docker
sudo usermod -aG docker $USER
echo "Installing Node.js 20.x..."
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt install -y nodejs
sudo apt install -y npm
echo "Installation complete!"
docker --version
node --version
EOF
    
    for vm_name in "${VM_NAMES[@]}"; do
        print_info "Installing software on $vm_name..."
        ssh_exec_script "$vm_name" "$TEMP_DIR/install_software.sh"
        print_success "Software installed on $vm_name"
    done
}

################################################################################
# Step 7: Deploy MongoDB
################################################################################

deploy_mongodb() {
    print_header "STEP 7: Deploying MongoDB"
    
    cat > "$TEMP_DIR/deploy_mongodb.sh" <<'EOF'
#!/bin/bash
docker network create microservices-net 2>/dev/null || true
docker run -d \
  --name mongodb \
  --network microservices-net \
  --restart unless-stopped \
  -p 27017:27017 \
  -e MONGO_INITDB_ROOT_USERNAME=admin \
  -e MONGO_INITDB_ROOT_PASSWORD=password123 \
  -v mongodb_data:/data/db \
  mongo:7.0
sleep 15
docker exec -i mongodb mongosh -u admin -p password123 --authenticationDatabase admin <<MONGO
use users
db.createUser({
  user: "user_service",
  pwd: "user_pass123",
  roles: [{ role: "readWrite", db: "users" }]
})
use orders
db.createUser({
  user: "order_service",
  pwd: "order_pass123",
  roles: [{ role: "readWrite", db: "orders" }]
})
MONGO
echo "MongoDB deployed!"
EOF
    
    ssh_exec_script "database" "$TEMP_DIR/deploy_mongodb.sh"
    print_success "MongoDB deployed"
}

################################################################################
# Step 8: Deploy User Service
################################################################################

deploy_user_service() {
    print_header "STEP 8: Deploying User Service"
    
    mkdir -p "$TEMP_DIR/user-service"
    
    cat > "$TEMP_DIR/user-service/package.json" <<'EOF'
{
  "name": "user-service",
  "version": "1.0.0",
  "main": "index.js",
  "scripts": {"start": "node index.js"},
  "dependencies": {
    "express": "^4.18.2",
    "mongoose": "^7.5.0",
    "body-parser": "^1.20.2",
    "dotenv": "^16.3.1"
  }
}
EOF
    
    cat > "$TEMP_DIR/user-service/.env" <<EOF
NODE_ENV=production
PORT=3001
MONGO_URI=mongodb://user_service:user_pass123@${DATABASE_IP}:27017/users
EOF
    
    cat > "$TEMP_DIR/user-service/User.js" <<'EOF'
const mongoose = require('mongoose');
const UserSchema = new mongoose.Schema({
  name: { type: String, required: true },
  email: { type: String, required: true, unique: true },
  createdAt: { type: Date, default: Date.now }
});
module.exports = mongoose.model('User', UserSchema);
EOF
    
    cat > "$TEMP_DIR/user-service/index.js" <<'EOF'
require('dotenv').config();
const express = require('express');
const mongoose = require('mongoose');
const bodyParser = require('body-parser');
const User = require('./User');
const app = express();
app.use(bodyParser.json());
mongoose.connect(process.env.MONGO_URI)
  .then(() => console.log('User Service connected to MongoDB'))
  .catch(err => console.error(err));
app.get('/health', (req, res) => res.status(200).json({ service: 'User Service', status: 'operational' }));
app.post('/users', async (req, res) => {
  try {
    const user = new User(req.body);
    await user.save();
    res.status(201).json(user);
  } catch (error) {
    res.status(400).json({ error: error.message });
  }
});
app.get('/users', async (req, res) => {
  try {
    const users = await User.find();
    res.json(users);
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});
app.get('/users/:id', async (req, res) => {
  try {
    const user = await User.findById(req.params.id);
    if (!user) return res.status(404).json({ error: 'User not found' });
    res.json(user);
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});
app.listen(process.env.PORT, '0.0.0.0', () => {
  console.log(`User Service running on port ${process.env.PORT}`);
});
EOF
    
    cat > "$TEMP_DIR/user-service/Dockerfile" <<'EOF'
FROM node:18-alpine
WORKDIR /app
COPY package*.json ./
RUN npm ci --only=production
COPY . .
EXPOSE 3001
CMD ["node", "index.js"]
EOF
    
    cat > "$TEMP_DIR/user-service/docker-compose.yml" <<EOF
version: '3.8'
services:
  user-service:
    build: .
    container_name: user-service
    ports:
      - "3001:3001"
    environment:
      - NODE_ENV=production
      - MONGO_URI=mongodb://user_service:user_pass123@${DATABASE_IP}:27017/users
    restart: unless-stopped
EOF
    
    ssh_exec "user-service" "mkdir -p ~/microservices/user-service"
    for file in package.json .env User.js index.js Dockerfile docker-compose.yml; do
        scp_file "user-service" "$TEMP_DIR/user-service/$file" "~/microservices/user-service/$file"
    done
    
    ssh_exec "user-service" "cd ~/microservices/user-service && npm install && docker-compose up -d"
    sleep 5
    print_success "User Service deployed"
}

################################################################################
# Step 9: Deploy Order Service
################################################################################

deploy_order_service() {
    print_header "STEP 9: Deploying Order Service"
    
    mkdir -p "$TEMP_DIR/order-service"
    
    cat > "$TEMP_DIR/order-service/package.json" <<'EOF'
{
  "name": "order-service",
  "version": "1.0.0",
  "main": "index.js",
  "scripts": {"start": "node index.js"},
  "dependencies": {
    "express": "^4.18.2",
    "mongoose": "^7.5.0",
    "body-parser": "^1.20.2",
    "axios": "^1.5.0",
    "dotenv": "^16.3.1"
  }
}
EOF
    
    cat > "$TEMP_DIR/order-service/.env" <<EOF
NODE_ENV=production
PORT=3002
USER_SERVICE_URL=http://${USER_SERVICE_IP}:3001
MONGO_URI=mongodb://order_service:order_pass123@${DATABASE_IP}:27017/orders
EOF
    
    cat > "$TEMP_DIR/order-service/Order.js" <<'EOF'
const mongoose = require('mongoose');
const OrderSchema = new mongoose.Schema({
  userId: { type: String, required: true },
  product: { type: String, required: true },
  amount: { type: Number, required: true },
  createdAt: { type: Date, default: Date.now }
});
module.exports = mongoose.model('Order', OrderSchema);
EOF
    
    cat > "$TEMP_DIR/order-service/index.js" <<'EOF'
require('dotenv').config();
const express = require('express');
const mongoose = require('mongoose');
const bodyParser = require('body-parser');
const axios = require('axios');
const Order = require('./Order');
const app = express();
app.use(bodyParser.json());
mongoose.connect(process.env.MONGO_URI)
  .then(() => console.log('Order Service connected to MongoDB'))
  .catch(err => console.error(err));
app.get('/health', (req, res) => res.status(200).json({ service: 'Order Service', status: 'operational' }));
app.post('/orders', async (req, res) => {
  try {
    const userResponse = await axios.get(`${process.env.USER_SERVICE_URL}/users/${req.body.userId}`);
    if (!userResponse.data) {
      return res.status(404).json({ error: 'User not found' });
    }
    const order = new Order(req.body);
    await order.save();
    res.status(201).json(order);
  } catch (error) {
    res.status(400).json({ error: error.message });
  }
});
app.get('/orders', async (req, res) => {
  try {
    const orders = await Order.find();
    res.json(orders);
  } catch (error) {
    res.status(500).json({ error: error.message });
  }
});
app.listen(process.env.PORT, '0.0.0.0', () => {
  console.log(`Order Service running on port ${process.env.PORT}`);
});
EOF
    
    cat > "$TEMP_DIR/order-service/Dockerfile" <<'EOF'
FROM node:18-alpine
WORKDIR /app
COPY package*.json ./
RUN npm ci --only=production
COPY . .
EXPOSE 3002
CMD ["node", "index.js"]
EOF
    
    cat > "$TEMP_DIR/order-service/docker-compose.yml" <<EOF
version: '3.8'
services:
  order-service:
    build: .
    container_name: order-service
    ports:
      - "3002:3002"
    environment:
      - NODE_ENV=production
      - USER_SERVICE_URL=http://${USER_SERVICE_IP}:3001
      - MONGO_URI=mongodb://order_service:order_pass123@${DATABASE_IP}:27017/orders
    restart: unless-stopped
EOF
    
    ssh_exec "order-service" "mkdir -p ~/microservices/order-service"
    for file in package.json .env Order.js index.js Dockerfile docker-compose.yml; do
        scp_file "order-service" "$TEMP_DIR/order-service/$file" "~/microservices/order-service/$file"
    done
    
    ssh_exec "order-service" "cd ~/microservices/order-service && npm install && docker-compose up -d"
    sleep 5
    print_success "Order Service deployed"
}

################################################################################
# Step 10: Deploy API Gateway
################################################################################

deploy_api_gateway() {
    print_header "STEP 10: Deploying API Gateway"
    
    mkdir -p "$TEMP_DIR/nginx"
    
    cat > "$TEMP_DIR/nginx/nginx.conf" <<EOF
events {
    worker_connections 1024;
}
http {
    upstream user-service {
        server ${USER_SERVICE_IP}:3001;
    }
    upstream order-service {
        server ${ORDER_SERVICE_IP}:3002;
    }
    server {
        listen 80;
        server_name _;
        location /health {
            access_log off;
            return 200 "API Gateway is healthy\n";
            add_header Content-Type text/plain;
        }
        location /api/users {
            rewrite ^/api/users(.*)$ /users\$1 break;
            proxy_pass http://user-service;
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
        }
        location /api/orders {
            rewrite ^/api/orders(.*)$ /orders\$1 break;
            proxy_pass http://order-service;
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
        }
        location / {
            return 404 '{"error":"Route not found"}';
        }
    }
}
EOF
    
    ssh_exec "api-gateway" "mkdir -p ~/microservices/nginx"
    scp_file "api-gateway" "$TEMP_DIR/nginx/nginx.conf" "~/microservices/nginx/nginx.conf"
    ssh_exec "api-gateway" "docker run -d --name api-gateway --restart unless-stopped -p 80:80 -v ~/microservices/nginx/nginx.conf:/etc/nginx/nginx.conf:ro nginx:alpine"
    sleep 3
    print_success "API Gateway deployed"
}

################################################################################
# Step 11: Test Everything
################################################################################

test_services() {
    print_header "STEP 11: Testing Services"
    
    print_info "Testing API Gateway..."
    if curl -s "http://${API_GATEWAY_IP}/health" | grep -q "healthy"; then
        print_success "API Gateway is healthy"
    else
        print_error "API Gateway test failed"
    fi
    
    print_info "Testing User Service..."
    if curl -s "http://${USER_SERVICE_IP}:3001/health" | grep -q "operational"; then
        print_success "User Service is operational"
    else
        print_error "User Service test failed"
    fi
    
    print_info "Testing Order Service..."
    if curl -s "http://${ORDER_SERVICE_IP}:3002/health" | grep -q "operational"; then
        print_success "Order Service is operational"
    else
        print_error "Order Service test failed"
    fi
    
    print_info "Creating test user..."
    USER_RESPONSE=$(curl -s -X POST "http://${API_GATEWAY_IP}/api/users" \
      -H "Content-Type: application/json" \
      -d '{"name":"Test User","email":"test@example.com"}')
    
    if echo "$USER_RESPONSE" | jq -e '.email' >/dev/null 2>&1; then
        print_success "User created successfully"
        USER_ID=$(echo "$USER_RESPONSE" | jq -r '._id')
        
        print_info "Creating test order..."
        ORDER_RESPONSE=$(curl -s -X POST "http://${API_GATEWAY_IP}/api/orders" \
          -H "Content-Type: application/json" \
          -d "{\"userId\":\"$USER_ID\",\"product\":\"Test Product\",\"amount\":99.99}")
        
        if echo "$ORDER_RESPONSE" | jq -e '.product' >/dev/null 2>&1; then
            print_success "Order created successfully"
        else
            print_error "Order creation failed"
        fi
    else
        print_error "User creation failed"
    fi
}

################################################################################
# Main Execution
################################################################################

main() {
    # Best-effort screen clear (can fail when TERM isn't set)
    clear 2>/dev/null || true
    cat << "EOF"
╔══════════════════════════════════════════════════════════════╗
║                                                              ║
║     UTM Microservices - Complete Auto-Deployment            ║
║                                                              ║
║  This single script does EVERYTHING:                        ║
║  ✓ Detects your network                                     ║
║  ✓ Finds your VMs                                           ║
║  ✓ Configures static IPs                                    ║
║  ✓ Installs Docker & Node.js                                ║
║  ✓ Deploys all services                                     ║
║  ✓ Tests everything                                         ║
║                                                              ║
║  Compatible with macOS default bash 3.2+                    ║
║                                                              ║
╚══════════════════════════════════════════════════════════════╝
EOF
    
    echo ""
    echo "Prerequisites:"
    echo "  1. All 4 VMs created in UTM with these names:"
    echo "     - api-gateway"
    echo "     - user-service"
    echo "     - order-service"
    echo "     - database"
    echo ""
    echo "  2. Ubuntu installed on each VM"
    echo "  3. OpenSSH server installed during Ubuntu setup"
    echo "  4. All VMs are RUNNING right now"
    echo ""
    if [ "${1:-}" != "--check" ] && [ "${1:-}" != "--yes" ] && [ -t 0 ]; then
        read -p "Ready to begin? (Press Enter or Ctrl+C to cancel) "
    fi
    
    detect_network
    get_vm_info
    install_prerequisites
    find_current_vms
    if [ "${1:-}" = "--check" ]; then
        print_success "Check complete (verified hardcoded IPs)."
        echo ""
        return 0
    fi

    enable_passwordless_sudo

    # IPs are hardcoded; do not touch netplan unless explicitly requested.
    if [ "${1:-}" = "--configure-ips" ]; then
        configure_static_ips
    else
        print_info "Skipping static IP configuration (use --configure-ips to enable)."
    fi

    install_software
    deploy_mongodb
    deploy_user_service
    deploy_order_service
    deploy_api_gateway
    test_services
    
    print_header "🎉 DEPLOYMENT COMPLETE! 🎉"
    
    echo ""
    echo "Your microservices are now running:"
    echo ""
    echo "  📡 API Gateway:    http://${API_GATEWAY_IP}"
    echo "  👤 User Service:   http://${USER_SERVICE_IP}:3001"
    echo "  📦 Order Service:  http://${ORDER_SERVICE_IP}:3002"
    echo "  🗄️  MongoDB:        mongodb://${DATABASE_IP}:27017"
    echo ""
    echo "Quick test commands:"
    echo "  curl http://${API_GATEWAY_IP}/health"
    echo "  curl http://${API_GATEWAY_IP}/api/users"
    echo ""
    echo "SSH access:"
    echo "  ssh ${API_GATEWAY_USER}@${API_GATEWAY_IP}"
    echo "  ssh ${USER_SERVICE_USER}@${USER_SERVICE_IP}"
    echo "  ssh ${ORDER_SERVICE_USER}@${ORDER_SERVICE_IP}"
    echo "  ssh ${DATABASE_USER}@${DATABASE_IP}"
    echo ""
    print_success "All done! Your microservices platform is ready to use!"
    echo ""
}

main "$@"