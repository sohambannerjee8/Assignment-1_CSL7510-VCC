# Assignment_VLCC – Microservices on UTM (Apple Silicon)

This repo contains:

- **Manual implementation guide**: `virtualbox-microservices-guide.pdf` (UTM-focused for Apple Silicon; includes networking + architecture diagram + manual deployment steps)
- **Automated deployment script**: `deploy_everything.sh` (installs prerequisites on VMs, deploys MongoDB + user-service + order-service + Nginx gateway, then runs health checks)

---

## Manual flow (UTM)

### VM plan (4 Ubuntu Server VMs)

Create **4 Ubuntu Server ARM64** VMs in **UTM**:

- `api-gateway` (Nginx on port `80`)
- `user-service` (Node.js on port `3001`)
- `order-service` (Node.js on port `3002`)
- `database` (MongoDB on port `27017`)

### Network (bridged)

Use **Bridged** networking so VMs are reachable from your Mac on the same LAN.

Hardcoded/static IP plan used by this repo:

- **Gateway (router)**: `192.168.1.1`
- **API gateway**: `192.168.1.10`
- **Database**: `192.168.1.11`
- **User service**: `192.168.1.12`
- **Order service**: `192.168.1.13`

On each VM, configure a static IP (netplan) matching the table above.

### SSH users / password

This repo assumes:

- `admin_api@192.168.1.10`
- `admin_database@192.168.1.11`
- `admin_user@192.168.1.12`
- `admin_order@192.168.1.13`
- Password for all: **`admin123`**

### Manual deployment steps

Follow the full step-by-step deployment in:

- `virtualbox-microservices-guide.pdf`

It includes:

- MongoDB deployment on the `database` VM (with application DB users)
- User Service deployment on the `user-service` VM
- Order Service deployment on the `order-service` VM
- Nginx gateway deployment on the `api-gateway` VM
- Health checks and functional testing commands

---

## Automated flow (`deploy_everything.sh`)

### Where the script runs (important)

`deploy_everything.sh` is meant to be executed on your **macOS host machine (your laptop)** from this repo directory.

It **does not** create Ubuntu, **does not** create VMs, and **will not work on an “empty machine”** with no VMs / no network / no SSH access.

### Mandatory manual steps (cannot be skipped)

Before running the script, you **must** complete the VM provisioning steps from the manual PDF:

- Follow **`virtualbox-microservices-guide.pdf`** through:
  - **Step 1**: UTM Installation
  - **Step 2**: Download Ubuntu Server ARM64
  - **Step 3**: Network Configuration Overview (choose Bridged)
  - **Step 4**: Create Virtual Machines (create all 4 VMs)
  - **Step 5**: Ubuntu Server Installation (**install OpenSSH server** during setup)
  - **Step 6**: Post-Installation Configuration (basic updates/tools)
  - **Step 7**: Configure Static IP Addresses (set `.10/.11/.12/.13` exactly)

After Step 7, verify from your Mac that you can SSH to all VMs (password `admin123`) and that hostnames match:

```bash
ssh admin_api@192.168.1.10 hostname
ssh admin_database@192.168.1.11 hostname
ssh admin_user@192.168.1.12 hostname
ssh admin_order@192.168.1.13 hostname
```

Only once the above works, run the automated script.

### What it does

`deploy_everything.sh` automates:

- verifying VM reachability via SSH (by hostname)
- enabling **passwordless sudo** on the VMs (so remote scripts can run non-interactively)
- installing Docker + Node.js
- deploying MongoDB, user-service, order-service, and Nginx gateway
- running health checks and sample functional tests

### Requirements (before you run it)

- **On the VMs (pre-created)**:
  - 4 Ubuntu Server VMs already created in UTM and booted
  - SSH server installed and reachable on port `22`
  - Static IPs configured exactly as in the table above
  - Hostnames set to: `api-gateway`, `user-service`, `order-service`, `database`
  - Users present: `admin_api`, `admin_user`, `admin_order`, `admin_database` with password `admin123`
- **On the Mac (host)**:
  - Connected to the same subnet as the VMs (example: Mac IP should be `192.168.1.x`)
  - `sshpass` and `jq` available (script installs via Homebrew if missing)
  - Run from the repo root: `cd ~/Downloads/Assignment_VLCC`

### Run (full deployment)

From repo root:

```bash
bash ./deploy_everything.sh --yes
```

### Run (connectivity check only)

```bash
bash ./deploy_everything.sh --check
```

### Optional: configure static IPs from script

If you want the script to rewrite netplan (not required when you already set static IPs):

```bash
bash ./deploy_everything.sh --configure-ips --yes
```

---

## Verification (quick)

From your Mac:

```bash
curl "http://192.168.1.10/health"
curl "http://192.168.1.12:3001/health"
curl "http://192.168.1.13:3002/health"
```

---

## Common fixes

### SSH host key changed

```bash
ssh-keygen -R 192.168.1.10
ssh-keygen -R 192.168.1.11
ssh-keygen -R 192.168.1.12
ssh-keygen -R 192.168.1.13
```

### Intermittent SSH / wrong VM answering

Ensure each VM has a **unique MAC address** for its network adapter in UTM (duplicate MACs will break ARP and cause random SSH timeouts).

