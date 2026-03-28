#!/bin/bash
# =============================================================================
# SCRIPT DE CONFIGURATION FIREWALL - VM1 (Passerelle/Firewall)
# Projet : Architecture Réseau 3-Tiers sur OpenShift
# Auteur  : Projet Fin de Module — Dr. BABOU
# =============================================================================
# 
# POLITIQUE DE SÉCURITÉ APPLIQUÉE :
#   ✅ Internet  → VM2 (port 80/443) : AUTORISÉ
#   ❌ Internet  → VM3               : BLOQUÉ
#   ❌ VM2       → VM3               : BLOQUÉ
#   ✅ VM3       → VM2               : AUTORISÉ
#   ✅ VM1       → VM2 (SSH)         : AUTORISÉ
#   ✅ VM1       → VM3 (SSH)         : AUTORISÉ
# =============================================================================

set -e  # Arrêter en cas d'erreur

echo "=============================================="
echo " Configuration Firewall iptables - VM1"
echo "=============================================="

# ------------------------------------------------------------------------------
# VARIABLES — Adapter selon votre environnement
# ------------------------------------------------------------------------------
WAN_IF="enp1s0"           # Interface WAN (Internet/NAT)
DMZ_IF="enp2s0"           # Interface DMZ (192.168.100.0/24)
LAN_IF="enp3s0"           # Interface LAN (192.168.10.0/24)

VM1_DMZ_IP="192.168.100.1"   # IP de VM1 sur la DMZ
VM1_LAN_IP="192.168.10.1"    # IP de VM1 sur le LAN
VM2_IP="192.168.100.10"      # IP de VM2 (Serveur Web)
VM3_IP="192.168.10.10"       # IP de VM3 (Base de données)

DMZ_NET="192.168.100.0/24"
LAN_NET="192.168.10.0/24"

echo "[1/7] Activation du forwarding IP..."
# Activation immédiate
echo 1 > /proc/sys/net/ipv4/ip_forward
# Persistant au redémarrage
grep -q "net.ipv4.ip_forward=1" /etc/sysctl.conf || \
    echo "net.ipv4.ip_forward=1" >> /etc/sysctl.conf

echo "[2/7] Réinitialisation des règles existantes..."
# Vider toutes les chaînes
iptables -F
iptables -X
iptables -Z
# Vider les tables NAT et MANGLE
iptables -t nat -F
iptables -t nat -X
iptables -t mangle -F
iptables -t mangle -X

echo "[3/7] Application des politiques par défaut (tout bloquer)..."
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT ACCEPT

echo "[4/7] Configuration des règles de base..."
# Autoriser le loopback
iptables -A INPUT -i lo -j ACCEPT

# Autoriser les connexions établies/liées (stateful firewall)
iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT

# Autoriser SSH vers VM1 depuis le réseau local (administration)
iptables -A INPUT -i $LAN_IF -p tcp --dport 22 -j ACCEPT
iptables -A INPUT -i $DMZ_IF -p tcp --dport 22 -j ACCEPT

# Autoriser ICMP (ping) pour le diagnostic réseau
iptables -A INPUT -p icmp --icmp-type echo-request -j ACCEPT
iptables -A FORWARD -p icmp --icmp-type echo-request -j ACCEPT

echo "[5/7] Configuration du NAT (accès Internet)..."
# Masquerading pour permettre aux VMs d'accéder à Internet via VM1
iptables -t nat -A POSTROUTING -o $WAN_IF -j MASQUERADE

# DNAT : Rediriger le trafic HTTP/HTTPS entrant vers VM2
iptables -t nat -A PREROUTING -i $WAN_IF -p tcp --dport 80 \
    -j DNAT --to-destination $VM2_IP:80
iptables -t nat -A PREROUTING -i $WAN_IF -p tcp --dport 443 \
    -j DNAT --to-destination $VM2_IP:443

echo "[6/7] Application des règles de filtrage..."

# ==========================================
# RÈGLE 1 : Internet → VM2 (HTTP/HTTPS) ✅
# ==========================================
echo "  → RÈGLE 1 : Internet → VM2 (HTTP/HTTPS) AUTORISÉ"
iptables -A FORWARD -i $WAN_IF -o $DMZ_IF \
    -d $VM2_IP -p tcp --dport 80 \
    -m state --state NEW,ESTABLISHED \
    -m comment --comment "Internet→VM2 HTTP" \
    -j ACCEPT

iptables -A FORWARD -i $WAN_IF -o $DMZ_IF \
    -d $VM2_IP -p tcp --dport 443 \
    -m state --state NEW,ESTABLISHED \
    -m comment --comment "Internet→VM2 HTTPS" \
    -j ACCEPT

# ==========================================
# RÈGLE 2 : Internet → VM3 (TOUT) ❌
# ==========================================
echo "  → RÈGLE 2 : Internet → VM3 BLOQUÉ"
iptables -A FORWARD -i $WAN_IF -o $LAN_IF \
    -d $VM3_IP \
    -m comment --comment "Internet→VM3 BLOQUÉ" \
    -j DROP

# Bloquer aussi tout trafic WAN vers le réseau LAN
iptables -A FORWARD -i $WAN_IF -o $LAN_IF \
    -d $LAN_NET \
    -m comment --comment "Internet→LAN BLOQUÉ" \
    -j DROP

# ==========================================
# RÈGLE 3 : VM2 → VM3 (TOUT) ❌
# ==========================================
echo "  → RÈGLE 3 : VM2 → VM3 BLOQUÉ"
iptables -A FORWARD -i $DMZ_IF -o $LAN_IF \
    -s $VM2_IP -d $VM3_IP \
    -m comment --comment "VM2→VM3 BLOQUÉ" \
    -j DROP

# Bloquer tout trafic DMZ vers LAN (sauf VM3→VM2 géré par RÈGLE 4)
iptables -A FORWARD -i $DMZ_IF -o $LAN_IF \
    -s $DMZ_NET -d $LAN_NET \
    -m comment --comment "DMZ→LAN BLOQUÉ (général)" \
    -j DROP

# ==========================================
# RÈGLE 4 : VM3 → VM2 (TOUT) ✅
# ==========================================
echo "  → RÈGLE 4 : VM3 → VM2 AUTORISÉ"
iptables -A FORWARD -i $LAN_IF -o $DMZ_IF \
    -s $VM3_IP -d $VM2_IP \
    -m comment --comment "VM3→VM2 AUTORISÉ" \
    -j ACCEPT

# ==========================================
# RÈGLE 5 : VM1 → VM2 (SSH/Admin) ✅
# ==========================================
echo "  → RÈGLE 5 : VM1 → VM2 (SSH) AUTORISÉ"
iptables -A OUTPUT -o $DMZ_IF \
    -d $VM2_IP -p tcp --dport 22 \
    -m comment --comment "VM1→VM2 SSH admin" \
    -j ACCEPT

# ==========================================
# RÈGLE 6 : VM1 → VM3 (SSH/Admin) ✅
# ==========================================
echo "  → RÈGLE 6 : VM1 → VM3 (SSH) AUTORISÉ"
iptables -A OUTPUT -o $LAN_IF \
    -d $VM3_IP -p tcp --dport 22 \
    -m comment --comment "VM1→VM3 SSH admin" \
    -j ACCEPT

# Permettre à VM2 d'accéder au DNS et à Internet (pour mises à jour)
iptables -A FORWARD -i $DMZ_IF -o $WAN_IF \
    -s $VM2_IP -p udp --dport 53 -j ACCEPT
iptables -A FORWARD -i $DMZ_IF -o $WAN_IF \
    -s $VM2_IP -p tcp --dport 443 -j ACCEPT
iptables -A FORWARD -i $DMZ_IF -o $WAN_IF \
    -s $VM2_IP -p tcp --dport 80 -j ACCEPT

# Permettre à VM3 d'accéder au DNS (pour mises à jour via VM1)
iptables -A FORWARD -i $LAN_IF -o $WAN_IF \
    -s $VM3_IP -p udp --dport 53 -j ACCEPT
iptables -A FORWARD -i $LAN_IF -o $WAN_IF \
    -s $VM3_IP -p tcp --dport 443 -j ACCEPT

echo "[7/7] Sauvegarde des règles..."
# Sauvegarder de manière persistante
if command -v netfilter-persistent &> /dev/null; then
    netfilter-persistent save
    echo "  Règles sauvegardées avec netfilter-persistent"
elif command -v iptables-save &> /dev/null; then
    mkdir -p /etc/iptables
    iptables-save > /etc/iptables/rules.v4
    echo "  Règles sauvegardées dans /etc/iptables/rules.v4"
fi

echo ""
echo "=============================================="
echo " RÉCAPITULATIF DES RÈGLES APPLIQUÉES"
echo "=============================================="
iptables -L FORWARD -v -n --line-numbers
echo ""
echo "TABLE NAT :"
iptables -t nat -L -v -n
echo ""
echo "✅ Configuration firewall terminée avec succès !"
echo ""
echo "Pour vérifier les règles à tout moment :"
echo "  sudo iptables -L -v -n --line-numbers"
echo "  sudo iptables -t nat -L -v -n"
