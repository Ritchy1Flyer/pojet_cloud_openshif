# Guide Technique Détaillé — Dépannage et Vérifications

## Dépannage des VMs OpenShift

### La VM ne démarre pas

```bash
# Vérifier les événements
oc describe vm <nom-vm> -n projet-reseau
oc get events -n projet-reseau --sort-by='.lastTimestamp'

# Vérifier les pods KubeVirt
oc get pods -n kubevirt
oc describe vmi <nom-vm> -n projet-reseau
```

### Pas de connexion réseau entre VMs

```bash
# Vérifier que les NetworkAttachmentDefinitions existent
oc get network-attachment-definitions -n projet-reseau

# Vérifier les interfaces dans la VM
virtctl console vm1-firewall -n projet-reseau
# Puis dans la VM :
ip link show
ip addr show
ip route show
```

### Vérifier les règles iptables

```bash
# Connecté à VM1 :
sudo iptables -L -v -n --line-numbers
sudo iptables -L FORWARD -v -n
sudo iptables -t nat -L -v -n

# Statistiques (paquets/octets par règle)
sudo iptables -L -v -n -x
```

## Commandes virtctl utiles

```bash
# Installer virtctl
VERSION=$(oc get kubevirt kubevirt -n kubevirt -o=jsonpath='{.status.observedKubeVirtVersion}')
curl -L -o virtctl https://github.com/kubevirt/kubevirt/releases/download/${VERSION}/virtctl-${VERSION}-linux-amd64
chmod +x virtctl
sudo mv virtctl /usr/local/bin/

# Gestion des VMs
virtctl start   <vm> -n projet-reseau
virtctl stop    <vm> -n projet-reseau
virtctl restart <vm> -n projet-reseau
virtctl pause   <vm> -n projet-reseau

# Accès
virtctl console <vm> -n projet-reseau      # Console série
virtctl vnc     <vm> -n projet-reseau      # Console VNC (GUI)
virtctl ssh ubuntu@<vm> -n projet-reseau   # SSH

# Transfert de fichiers
virtctl scp fichier.sh ubuntu@<vm>:/home/ubuntu/ -n projet-reseau
```

## Tests réseau complets

```bash
# Depuis votre machine → VM2 (doit fonctionner)
curl -v http://<IP_PUBLIQUE>/
curl -v http://<IP_PUBLIQUE>/health
curl -v http://<IP_PUBLIQUE>/db-test

# Depuis VM2 → VM3 (doit échouer)
# Connecté à VM2 :
curl -m 5 http://192.168.10.10/ 2>&1
# Attendu : curl: (28) Connection timed out

# Test MySQL depuis VM2 (doit échouer)
mysql -h 192.168.10.10 -u webuser -p --connect-timeout=5
# Attendu : ERROR 2003 (HY000): Can't connect

# Depuis VM3 → VM2 (doit fonctionner)
# Connecté à VM3 :
curl http://192.168.100.10/
# Attendu : réponse JSON de l'application

# Depuis VM3 → MySQL local (doit fonctionner)
mysql -h 127.0.0.1 -u webuser -pSecurePass123! appdb -e "SHOW TABLES;"
```

## Exposer VM2 depuis OpenShift

Pour rendre VM2 accessible depuis Internet, créer un Service et une Route :

```yaml
# service-vm2.yaml
apiVersion: v1
kind: Service
metadata:
  name: vm2-web-service
  namespace: projet-reseau
spec:
  selector:
    app: webserver
  ports:
    - name: http
      port: 80
      targetPort: 80
    - name: https
      port: 443
      targetPort: 443
  type: ClusterIP
---
apiVersion: route.openshift.io/v1
kind: Route
metadata:
  name: vm2-web-route
  namespace: projet-reseau
spec:
  to:
    kind: Service
    name: vm2-web-service
  port:
    targetPort: http
  tls:
    termination: edge   # HTTPS terminé au niveau du routeur
```

```bash
oc apply -f service-vm2.yaml
oc get routes -n projet-reseau
# L'URL publique sera affichée dans la colonne HOST/PORT
```

## Monitoring et Logs

```bash
# Logs en temps réel (Node.js via pm2)
pm2 logs webapp --lines 50

# Logs Nginx
sudo tail -f /var/log/nginx/access.log
sudo tail -f /var/log/nginx/error.log

# Logs MySQL
sudo journalctl -u mysql -f
sudo tail -f /var/log/mysql/error.log

# Utilisation des ressources
htop
free -h
df -h
```
