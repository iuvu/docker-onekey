#!/usr/bin/env bash
set -e

# ===============================
# Docker & Docker Compose Manager
# ===============================

# 必须 root
if [[ $EUID -ne 0 ]]; then
  echo "❌ 请使用 root 用户运行该脚本"
  exit 1
fi

# -------------------------------
# 系统识别
# -------------------------------
detect_os() {
  if [[ -f /etc/os-release ]]; then
    . /etc/os-release
    OS=$ID
  else
    echo "❌ 无法识别系统"
    exit 1
  fi
}

# -------------------------------
# Docker 是否已安装
# -------------------------------
docker_installed() {
  command -v docker >/dev/null 2>&1
}

# -------------------------------
# 安装 Docker Compose（官方 plugin）
# -------------------------------
install_docker_compose() {
  echo "🚀 安装 Docker Compose..."

  ARCH=$(uname -m)
  case "$ARCH" in
    x86_64|amd64)
      COMPOSE_ARCH="x86_64"
      ;;
    aarch64|arm64)
      COMPOSE_ARCH="aarch64"
      ;;
    *)
      echo "❌ 不支持的架构：$ARCH"
      exit 1
      ;;
  esac

  mkdir -p /usr/local/lib/docker/cli-plugins

  curl -fsSL \
    https://github.com/docker/compose/releases/latest/download/docker-compose-linux-${COMPOSE_ARCH} \
    -o /usr/local/lib/docker/cli-plugins/docker-compose

  chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

  # 兼容旧命令 docker-compose
  ln -sf /usr/local/lib/docker/cli-plugins/docker-compose /usr/local/bin/docker-compose

  echo "✅ Docker Compose 安装完成"
  docker compose version
}

# -------------------------------
# 安装 Docker
# -------------------------------
install_docker() {
  echo "🚀 开始安装 Docker..."
  detect_os

  case "$OS" in
    ubuntu|debian)
      apt update
      apt install -y ca-certificates curl gnupg lsb-release
      ;;
    centos|rocky|almalinux)
      yum install -y curl
      ;;
    *)
      echo "❌ 不支持的系统：$OS"
      exit 1
      ;;
  esac

  curl -fsSL https://get.docker.com | bash

  systemctl enable docker
  systemctl start docker

  install_docker_compose

  echo "✅ Docker 安装完成"
  docker --version
}

# -------------------------------
# 卸载 Docker（含数据）
# -------------------------------
uninstall_docker() {
  echo "⚠️ 即将【彻底卸载】 Docker（不可恢复）"
  echo "    - 所有容器 / 镜像 / 卷 / 网络"
  echo "    - Docker Compose / containerd / runc"
  echo "    - 所有配置与数据"
  read -rp "确认继续？请输入 yes 确认: " confirm
  [[ "$confirm" == "yes" ]] || {
    echo "❌ 已取消"
    return
  }

  detect_os

  echo "🛑 停止 Docker 服务..."
  systemctl stop docker docker.socket containerd 2>/dev/null || true
  systemctl disable docker docker.socket containerd 2>/dev/null || true

  echo "🧹 删除容器 / 镜像 / 卷 / 网络..."
  rm -rf /var/lib/docker
  rm -rf /var/lib/containerd

  echo "🧹 删除配置文件..."
  rm -rf /etc/docker
  rm -rf /etc/containerd
  rm -rf /etc/systemd/system/docker.service.d

  echo "🧹 删除 Docker Compose..."
  rm -rf /usr/local/lib/docker
  rm -f /usr/local/bin/docker-compose

  echo "🧹 卸载系统包..."
  case "$OS" in
    ubuntu|debian)
      apt purge -y docker* containerd* runc*
      apt autoremove -y
      ;;
    centos|rocky|almalinux)
      yum remove -y docker* containerd* runc*
      ;;
  esac

  echo "🧹 清理 systemd 残留..."
  systemctl daemon-reload
  systemctl reset-failed

  echo "🧹 删除 docker 用户组..."
  getent group docker >/dev/null && groupdel docker

  echo "🧹 清理日志..."
  rm -rf /var/log/docker*
  rm -rf /var/log/containerd*

  echo "✅ Docker 已卸载"
}

# -------------------------------
# 菜单
# -------------------------------
menu() {
  clear
  echo "=================================="
  echo " 一键安装 Docker & Docker Compose"
  echo "=================================="
  echo "1️⃣  安装 Docker + Docker Compose"
  echo "2️⃣  卸载 Docker（含数据）"
  echo "3️⃣  退出"
  echo "=================================="
  read -rp "请输入选项 [1-3]: " choice

  case "$choice" in
    1)
      if docker_installed; then
        echo "ℹ️ Docker 已安装："
        docker --version
        docker compose version || true
      else
        install_docker
      fi
      ;;
    2)
      if docker_installed; then
        uninstall_docker
      else
        echo "ℹ️ Docker 尚未安装"
      fi
      ;;
    3)
      exit 0
      ;;
    *)
      echo "❌ 无效选项"
      ;;
  esac
}

menu
