# 🏗️ Projet de Fin de Module — Architecture 3-Tiers sur OpenShift

> **Titre** : Déploiement d'une architecture réseau 3-tiers virtualisée sur OpenShift  
> **Encadrant** : Dr. BABOU  
> **Plateforme** : OpenShift Virtualization (Trial 30 jours)

---

## 📋 Table des Matières

1. [Architecture du Projet](#architecture)
2. [Prérequis](#prérequis)
3. [Étape 0 — Accès à OpenShift](#étape-0--accès-à-openshift-trial-30-jours)
4. [Étape 1 — Sélection du Projet OpenShift](#étape-1--sélection-du-projet-openshift)
5. [Étape 2 — Réseaux Virtuels (optionnel)](#étape-2--réseaux-virtuels-optionnel)
6. [Étape 3 — Création de VM1 (Firewall)](#étape-3--création-de-vm1--passerelle--firewall)
7. [Étape 4 — Création du Pod Web (VM2 logique)](#étape-4--création-du-pod-web-vm2-logique)
8. [Étape 5 — Création de VM3 (Base de données)](#étape-5--création-de-vm3--base-de-données)
9. [Étape 6 — Configuration du Firewall iptables](#étape-6--configuration-du-firewall-iptables)
10. [Étape 7 — Déploiement des Services](#étape-7--déploiement-des-services)
11. [Étape 8 — NetworkPolicies](#étape-8--networkpolicies-kubernetes)
12. [Étape 9 — Intégration GitHub](#étape-9--intégration-github)
13. [Étape 10 — Tests et Validation](#étape-10--tests-et-validation)
14. [Structure du Dépôt](#structure-du-dépôt)
15. [Règles de Sécurité](#règles-de-sécurité)

---

## Architecture

```
                    ┌─────────────────────────────────────────┐
                    │           Internet (NAT)                 │
                    └──────────────────┬──────────────────────┘
                                       │
                    ┌──────────────────▼──────────────────────┐
                    │     VM1 — Passerelle / Firewall          │
                    │     (pfSense ou iptables)                │
                    │  WAN: DHCP  |  DMZ: 192.168.100.1        │
                    │             |  LAN: 192.168.10.1          │
                    └────────┬──────────────┬──────────────────┘
                             │              │
             ┌───────────────▼───┐    ┌────▼──────────────────┐
             │  Réseau DMZ       │    │  Réseau LAN            │
             │  192.168.100.0/24 │    │  192.168.10.0/24       │
             └───────────────┬───┘    └────┬──────────────────-┘
                             │              │
             ┌───────────────▼───┐    ┌────▼──────────────────┐
             │  VM2 — Serveur Web│    │  VM3 — Base de données │
             │  Nginx + Node.js  │    │  MySQL 8.0             │
             │  192.168.100.10   │    │  192.168.10.10         │
             └───────────────────┘    └────────────────────────┘
```

### Règles de sécurité appliquées

| Source      | Destination | Ports   | Action    |
| ----------- | ----------- | ------- | --------- |
| Internet    | VM2         | 80, 443 | ✅ ACCEPT |
| Internet    | VM3         | tous    | ❌ DROP   |
| VM2         | VM3         | tous    | ❌ DROP   |
| VM3         | VM2         | tous    | ✅ ACCEPT |
| VM1 (admin) | VM2         | 22      | ✅ ACCEPT |
| VM1 (admin) | VM3         | 22      | ✅ ACCEPT |

---

## Prérequis & Resource Quotas

- Compte Red Hat Developer (gratuit) : https://developers.redhat.com
- `oc` CLI installé sur votre machine locale
- `kubectl` installé (optionnel, `oc` suffit)
- `git` installé

### ⚠️ Quotas OpenShift (Developer Sandbox)

Ce projet est optimisé pour le **free tier OpenShift** avec quotas typiques:

```bash
oc get resourcequotas -n diegane-seck-dev
```

**Consommation du projet** :

- CPU requests : 2.2 / 3 ✅ (VM1: 1, VM3: 1, Pod web: 0.2)
- Memory requests : 5.256 Gi / 30 Gi ✅
- Storage : 40 Gi / 80 Gi ✅
- Persistent Volume Claims : 1 / 10 ✅

Si vos quotas sont plus restreints, réduisez davantage les CPU ou passez VM3 en Pod.

### ⚠️ Contraintes réelles du sandbox (validées)

- Le projet `diegane-seck-dev` est imposé (création de namespace interdite).
- `NetworkAttachmentDefinition` (Multus/NAD) est interdit pour l'utilisateur (`oc auth can-i ...` = `no`).
- En KubeVirt Dev Sandbox, seules les VMs avec `runStrategy: Manual` sont autorisées.
- Le PVC `vm3-data-pvc` reste `Pending` tant que VM3 n'est pas démarrée (StorageClass `gp3`, mode `WaitForFirstConsumer`).

### Installation du client `oc`

```bash
# Linux
wget https://mirror.openshift.com/pub/openshift-v4/clients/ocp/latest/openshift-client-linux.tar.gz
tar -xzf openshift-client-linux.tar.gz
sudo mv oc /usr/local/bin/

# macOS
brew install openshift-cli

# Vérification
oc version
```

---

## Étape 0 — Accès à OpenShift (Trial 30 jours)

### 0.1 Créer votre compte Red Hat Developer

1. Rendez-vous sur : https://developers.redhat.com/register
2. Remplissez le formulaire d'inscription (gratuit)
3. Vérifiez votre email et activez votre compte

### 0.2 Accéder au Developer Sandbox

1. Connectez-vous sur : https://console.redhat.com/openshift
2. Cliquez sur **"Create cluster"** → **"Developer Sandbox"**
3. Cliquez sur **"Start your sandbox for free"**
4. Attendez l'activation (1-2 minutes)
5. Cliquez sur **"Open Console"** pour accéder à la console web OpenShift

### 0.3 Activer OpenShift Virtualization

> ⚠️ L'opérateur OpenShift Virtualization doit être installé pour créer des VMs.

1. Dans la console OpenShift, allez dans **Operators → OperatorHub**
2. Recherchez **"OpenShift Virtualization"**
3. Cliquez dessus → **"Install"**
4. Laissez les options par défaut → **"Install"**
5. Attendez que le statut passe à **"Succeeded"** (~5 minutes)

### 0.4 Se connecter avec le CLI

```bash
# Dans la console web OpenShift : cliquez sur votre nom en haut à droite
# → "Copy login command" → "Display Token"
# Copiez et exécutez la commande affichée :

oc login --token=sha256~XXXXXXXXXXXX --server=https://api.sandbox-XXXX.openshiftapps.com:6443

# Vérification
oc whoami
oc get nodes
```

---

## Étape 1 — Sélection du Projet OpenShift

Sur Developer Sandbox, on déploie directement dans le projet existant `diegane-seck-dev`.

```bash
oc project diegane-seck-dev
```

> Ne pas appliquer `openshift/namespace.yaml` sur ce cluster (droits insuffisants).

---

## Étape 2 — Réseaux Virtuels (optionnel)

Les fichiers `network/dmz-network.yaml` et `network/lan-network.yaml` sont conservés pour un cluster complet, mais **non applicables** sur ce sandbox (RBAC interdit sur NAD).

```bash
oc auth can-i list network-attachment-definitions.k8s.cni.cncf.io -n diegane-seck-dev
oc auth can-i create network-attachment-definitions.k8s.cni.cncf.io -n diegane-seck-dev
```

Si la réponse est `no`, continuer avec le mode sandbox (sans NAD).

---

## Étape 3 — Création de VM1 : Passerelle / Firewall

VM1 est le cœur de la sécurité : elle filtre tout le trafic entre Internet, la DMZ et le LAN.

### 3.1 Déployer la VM

```bash
oc apply -f openshift/vm1-firewall.yaml

# Surveiller le démarrage
oc get vms -n diegane-seck-dev
oc get vmis -n diegane-seck-dev  # VMI = instance en cours d'exécution
```

### 3.2 Démarrer la VM (runStrategy Manual)

```bash
# Démarrage manuel requis en sandbox
virtctl start vm1-firewall -n diegane-seck-dev
watch oc get vmi vm1-firewall -n diegane-seck-dev
```

### 3.3 Se connecter à VM1 via la console

```bash
# Ouvrir la console VNC dans le navigateur
virtctl console vm1-firewall -n diegane-seck-dev

# Ou via SSH une fois le réseau configuré
virtctl ssh ubuntu@vm1-firewall -n diegane-seck-dev
```

### 3.4 Configurer les interfaces réseau dans VM1

Une fois connecté à VM1 :

```bash
# Voir les interfaces réseau disponibles
ip link show

# Configurer l'interface DMZ (eth1)
sudo ip addr add 192.168.100.1/24 dev eth1
sudo ip link set eth1 up

# Configurer l'interface LAN (eth2)
sudo ip addr add 192.168.10.1/24 dev eth2
sudo ip link set eth2 up

# Rendre la config persistante (Ubuntu/Netplan)
sudo nano /etc/netplan/01-netcfg.yaml
```

Contenu du fichier netplan :

```yaml
network:
  version: 2
  ethernets:
    eth0:
      dhcp4: true # Interface WAN (Internet)
    eth1:
      addresses:
        - 192.168.100.1/24 # Interface DMZ
    eth2:
      addresses:
        - 192.168.10.1/24 # Interface LAN
```

```bash
sudo netplan apply
```

📄 Fichier : `openshift/vm1-firewall.yaml`

---

## Étape 4 — Création du Pod Web (VM2 logique)

Le serveur web est déployé en **Pod Kubernetes** (nom conservé `vm2-webserver`) en mode sandbox.

### 4.1 Déployer le Pod

```bash
oc apply -f openshift/vm2-webserver.yaml

# Surveiller
oc get pod vm2-webserver -n diegane-seck-dev -w
```

### 4.2 Vérifier le Pod

```bash
# Vérifier le Pod
oc get pod vm2-webserver -n diegane-seck-dev -o wide
oc describe pod vm2-webserver -n diegane-seck-dev

# Vérifier l'application
oc logs vm2-webserver -n diegane-seck-dev --tail=50
```

📄 Fichier : `openshift/vm2-webserver.yaml`

---

## Étape 5 — Création de VM3 : Base de Données

VM3 héberge MySQL dans le LAN privé, inaccessible depuis Internet.

### 5.1 Déployer la VM

```bash
oc apply -f openshift/vm3-database.yaml

# Démarrer manuellement (sandbox)
virtctl start vm3-database -n diegane-seck-dev

# Surveiller
watch oc get vmi vm3-database -n diegane-seck-dev
```

### 5.2 Configurer l'interface réseau dans VM3

```bash
virtctl console vm3-database -n diegane-seck-dev

# Dans VM3 :
sudo nano /etc/netplan/01-netcfg.yaml
```

```yaml
network:
  version: 2
  ethernets:
    eth0:
      addresses:
        - 192.168.10.10/24
      routes:
        - to: default
          via: 192.168.10.1
      nameservers:
        addresses: [8.8.8.8, 8.8.4.4]
```

```bash
sudo netplan apply

# Test
ping 192.168.10.1      # VM1 (gateway)
```

📄 Fichier : `openshift/vm3-database.yaml`

---

## Étape 6 — Configuration du Firewall iptables

Cette étape est **critique** : elle implémente toutes les règles de sécurité.

### 6.1 Copier et exécuter le script

```bash
# Depuis votre machine locale, copier le script vers VM1
virtctl scp firewall/iptables-rules.sh ubuntu@vm1-firewall:/home/ubuntu/ -n diegane-seck-dev

# Se connecter à VM1
virtctl ssh ubuntu@vm1-firewall -n diegane-seck-dev

# Sur VM1 : rendre le script exécutable et le lancer
chmod +x /home/ubuntu/iptables-rules.sh
sudo /home/ubuntu/iptables-rules.sh
```

### 6.2 Vérifier les règles

```bash
# Sur VM1 :
sudo iptables -L -v -n          # Afficher toutes les règles
sudo iptables -t nat -L -v -n   # Règles NAT
sudo iptables -S                 # Format condensé
```

### 6.3 Rendre les règles persistantes

```bash
# Sur VM1 :
sudo apt install -y iptables-persistent
sudo netfilter-persistent save
# Les règles survivront aux redémarrages
```

📄 Fichier : `firewall/iptables-rules.sh`

---

## Étape 7 — Déploiement des Services

### 7.1 VM2 logique (Pod) — Déploiement Node.js

```bash
# Le Pod web est créé par openshift/vm2-webserver.yaml
oc apply -f openshift/vm2-webserver.yaml

# Vérifier le démarrage
oc get pod vm2-webserver -n diegane-seck-dev -w
oc logs vm2-webserver -n diegane-seck-dev --tail=100
```

### 7.2 Vérifier l'application web

```bash
# Test local dans le Pod
oc exec -n diegane-seck-dev vm2-webserver -- wget -qO- http://127.0.0.1:3000/health
oc exec -n diegane-seck-dev vm2-webserver -- wget -qO- http://127.0.0.1:3000/db-test
```

### 7.3 VM3 — Installation MySQL

```bash
# Se connecter à VM3
virtctl ssh ubuntu@vm3-database -n diegane-seck-dev

# Installer MySQL
sudo apt update && sudo apt install -y mysql-server
sudo systemctl enable mysql
sudo systemctl start mysql

# Sécuriser l'installation
sudo mysql_secure_installation
# Répondre : Y, définir mot de passe root, Y, Y, Y, Y

# Copier la config MySQL personnalisée
virtctl scp database/mysqld.cnf ubuntu@vm3-database:/home/ubuntu/ -n diegane-seck-dev
# Sur VM3 :
sudo cp /home/ubuntu/mysqld.cnf /etc/mysql/mysql.conf.d/mysqld.cnf
sudo systemctl restart mysql

# Initialiser la base de données
virtctl scp database/init.sql ubuntu@vm3-database:/home/ubuntu/ -n diegane-seck-dev
sudo mysql < /home/ubuntu/init.sql
```

📄 Fichiers : `webserver/app.js`, `webserver/nginx.conf`, `database/mysqld.cnf`, `database/init.sql`

---

## Étape 8 — NetworkPolicies Kubernetes

Les NetworkPolicies ajoutent une couche de sécurité au niveau du cluster OpenShift, en complément des règles iptables.

```bash
# Appliquer toutes les NetworkPolicies
oc apply -f network/networkpolicy-deny-web-to-db.yaml -n diegane-seck-dev
oc apply -f network/networkpolicy-allow-db-to-web.yaml -n diegane-seck-dev
oc apply -f network/networkpolicy-allow-internet-to-web.yaml -n diegane-seck-dev

# Vérification
oc get networkpolicies -n diegane-seck-dev
```

📄 Fichiers : `network/networkpolicy-*.yaml`

---

## Étape 9 — Intégration GitHub

Tout le projet est versionné en YAML sur GitHub.

### 9.1 Initialiser le dépôt

```bash
# Sur votre machine locale (dans le dossier du projet)
git init
git remote add origin https://github.com/<votre-username>/projet-reseau-3tiers.git

# Premier commit
git add .
git commit -m "feat: initialisation du projet architecture 3-tiers"
git push -u origin main
```

### 9.2 Workflow de branches recommandé

```bash
# Branche pour chaque partie
git checkout -b feature/partie1-virtualisation
git add openshift/
git commit -m "feat(partie1): configuration VM1 + VM3 + Pod web"
git push origin feature/partie1-virtualisation

git checkout -b feature/partie2-services
git add webserver/ database/
git commit -m "feat(partie2): déploiement Nginx, Node.js et MySQL"
git push origin feature/partie2-services

git checkout -b feature/partie3-reseau
git add network/
git commit -m "feat(partie3): policies réseau compatibles sandbox"
git push origin feature/partie3-reseau

git checkout -b feature/partie4-github
git add .gitignore README.md docs/
git commit -m "feat(partie4): intégration GitHub et documentation"
git push origin feature/partie4-github
```

### 9.3 Tags de version

```bash
# Après validation de chaque partie :
git tag -a v1.0-virtualisation -m "Partie 1 complète - VMs opérationnelles"
git tag -a v2.0-services -m "Partie 2 complète - Services déployés"
git tag -a v3.0-reseau -m "Partie 3 complète - Réseau sécurisé"
git tag -a v4.0-final -m "Projet complet avec intégration GitHub"
git push origin --tags
```

### 9.4 Déployer depuis GitHub (Infrastructure as Code)

```bash
# Cloner et déployer en une seule séquence
git clone https://github.com/<username>/projet-reseau-3tiers.git
cd projet-reseau-3tiers

oc login --token=<token> --server=<url>
oc project diegane-seck-dev
oc apply -f openshift/vm2-webserver.yaml -n diegane-seck-dev
oc apply -f openshift/vm1-firewall.yaml -n diegane-seck-dev
oc apply -f openshift/vm3-database.yaml -n diegane-seck-dev
oc apply -f network/networkpolicy-*.yaml -n diegane-seck-dev
```

---

## Étape 10 — Tests et Validation

### 10.1 Vérifier le statut des ressources

```bash
# VM1 et VM3 existent en Manual (sandbox)
oc get vms -n diegane-seck-dev

# Démarrage manuel
virtctl start vm1-firewall -n diegane-seck-dev
virtctl start vm3-database -n diegane-seck-dev

# VM2 (serveur web) est un Pod
oc get pod vm2-webserver -n diegane-seck-dev

# Résultat attendu :
# NAME            AGE   STATUS    READY
# vm1-firewall    ...   Running   True
# vm3-database    ...   Running   True
#
# Et pour le Pod :
# NAME            READY   STATUS    RESTARTS   AGE
# vm2-webserver   1/1     Running   0          10m
```

### 10.2 Tester la connectivité

```bash
# Test 1 : Accès web depuis Internet (doit réussir)
# Port-forward pour test local
oc port-forward -n diegane-seck-dev pod/vm2-webserver 3000:3000
# puis dans un autre terminal :
curl http://127.0.0.1:3000/

# Test 2 : Santé du web Pod
curl http://127.0.0.1:3000/health

# Test 3 : Le Pod web ne peut pas accéder à VM3 (doit échouer)
# Depuis le Pod web :
oc rsh -n diegane-seck-dev vm2-webserver
nc -zv -w 5 192.168.10.10 3306


# Test 4 : VM3 peut joindre VM2 (si routage actif)
# Depuis VM3 :
curl http://<IP_POD_VM2>:3000/

# Test 5 : Admin SSH depuis VM1 (doit réussir)
# Depuis VM1 :
ssh ubuntu@192.168.10.10    # VM3
```

### 10.3 Vérifier les NetworkPolicies

```bash
oc get networkpolicies -n diegane-seck-dev -o wide
```

### 10.4 Vérifier les logs

```bash
# Logs web (Pod VM2)
oc logs -f vm2-webserver -n diegane-seck-dev

# Logs MySQL (sur VM3)
sudo journalctl -u mysql -f
```

---

## Structure du Dépôt

```
projet-reseau-3tiers/
├── README.md                          ← Ce fichier
├── .gitignore
├── openshift/
│   ├── namespace.yaml                 ← Optionnel (non utilisable sur sandbox)
│   ├── vm1-firewall.yaml              ← VM Firewall/Passerelle
│   ├── vm2-webserver.yaml             ← Pod Serveur Web
│   └── vm3-database.yaml             ← VM Base de données
├── network/
│   ├── dmz-network.yaml               ← Optionnel (NAD/Multus)
│   ├── lan-network.yaml               ← Optionnel (NAD/Multus)
│   ├── networkpolicy-deny-web-to-db.yaml
│   ├── networkpolicy-allow-db-to-web.yaml
│   └── networkpolicy-allow-internet-to-web.yaml
├── firewall/
│   └── iptables-rules.sh              ← Script règles firewall
├── webserver/
│   ├── nginx.conf                     ← Config reverse proxy
│   ├── app.js                         ← Application Node.js
│   └── package.json
├── database/
│   ├── mysqld.cnf                     ← Config MySQL
│   └── init.sql                       ← Initialisation BDD
└── docs/
    └── GUIDE_DETAILLE.md              ← Guide technique complet
```

---

## Règles de Sécurité

### Récapitulatif IP

| VM    | Hostname      | IP DMZ          | IP LAN        | Services      |
| ----- | ------------- | --------------- | ------------- | ------------- |
| VM1   | vm1-firewall  | 192.168.100.1   | 192.168.10.1  | iptables, NAT |
| VM2\* | vm2-webserver | dynamique (Pod) | —             | Pod Node.js   |
| VM3   | vm3-database  | —               | 192.168.10.10 | MySQL 8.0     |

### Matrice de flux

```
Internet ──→ VM2 (via route/port-forward) ✅
Internet ──→ VM3                          ❌
VM2      ──→ VM3                          selon policy
VM3      ──→ VM2                          selon policy
VM1      ──→ VM3 (SSH 22)                 ✅
```

---

## Commandes Utiles

```bash
# Gestion des VMs
oc get vms -n diegane-seck-dev              # Lister les VMs
oc describe vm vm1-firewall -n diegane-seck-dev   # Détails d'une VM
virtctl start vm1-firewall -n diegane-seck-dev    # Démarrer une VM
virtctl stop vm1-firewall -n diegane-seck-dev     # Arrêter une VM
virtctl restart vm1-firewall -n diegane-seck-dev  # Redémarrer une VM
virtctl console vm1-firewall -n diegane-seck-dev  # Console VNC
virtctl ssh ubuntu@vm1-firewall -n diegane-seck-dev  # SSH

# Gestion des ressources
oc get all -n diegane-seck-dev              # Toutes les ressources
oc get events -n diegane-seck-dev          # Événements (dépannage)
oc logs <pod-name> -n diegane-seck-dev      # Logs d'un pod

# Nettoyage
oc delete -f openshift/vm2-webserver.yaml -n diegane-seck-dev
oc delete -f openshift/vm1-firewall.yaml -n diegane-seck-dev
oc delete -f openshift/vm3-database.yaml -n diegane-seck-dev
```

---

_Projet réalisé dans le cadre du module Infrastructure & Virtualisation Cloud — Dr. BABOU_
