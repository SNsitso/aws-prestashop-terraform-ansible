# PrestaShop sur AWS avec Terraform et Ansible

![Terraform](https://img.shields.io/badge/Terraform-IaC-7B42BC?logo=terraform&logoColor=white)
![Ansible](https://img.shields.io/badge/Ansible-configuration-EE0000?logo=ansible&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20RDS-FF9900?logo=amazonwebservices&logoColor=white)
![PrestaShop](https://img.shields.io/badge/PrestaShop-9.2.1-DF0067?logo=prestashop&logoColor=white)
![Statut](https://img.shields.io/badge/statut-en%20construction-lightgrey)

Ce projet déploie une boutique PrestaShop de démonstration sur AWS.

- **Terraform** crée l'infrastructure : réseau, serveur web EC2, base Amazon RDS MySQL et supervision CloudWatch.
- **Ansible** configure le serveur, puis installe la boutique sans passer par l'assistant web : Apache, PHP, certificat HTTPS et installation de PrestaShop en ligne de commande.

Il fait suite au laboratoire local [Reference-Ansible-project](https://github.com/SNsitso/Reference-Ansible-project). Ce laboratoire faisait tourner deux machines virtuelles Vagrant : l'une hébergeait MySQL, l'autre PrestaShop.

> **Statut : en construction.** La structure du dépôt et le rôle `prestashop` d'origine sont en place. Le code Terraform et l'adaptation des rôles Ansible restent à écrire, et aucun déploiement AWS n'a encore été validé. Ce README sera complété avec les résultats réellement obtenus.

## Objectif

À la fin du déploiement, un visiteur ouvre la boutique en HTTPS, choisit un article de démonstration et l'ajoute à son panier. Le déploiement doit aussi être **reproductible** :

- une seconde exécution du playbook conserve le catalogue et les réglages, et vise `changed=0` ;
- `terraform plan` ne signale ensuite aucun changement.

La boutique utilise uniquement des données fictives. Les éléments suivants sont hors périmètre :

- la migration de données existantes ;
- les paiements réels ;
- la haute disponibilité.

## Du laboratoire local à AWS

| Élément | Laboratoire Vagrant | Version AWS |
| --- | --- | --- |
| Infrastructure | Vagrant + VirtualBox, deux VM Ubuntu 20.04 | Terraform : VPC, EC2 Ubuntu 24.04, RDS |
| Base de données | MySQL installé par le rôle `mysql` | Amazon RDS MySQL 8.4, privée, chiffrée |
| Contrôleur Ansible | VM MySQL | Poste local (Ubuntu ou WSL) |
| PHP / PrestaShop | PHP 7.4 (PPA) / PrestaShop 8.1.2 | PHP 8.3 (paquets Ubuntu) / PrestaShop 9.2.1 |
| Installation de la boutique | Assistant web manuel | CLI `install/index_cli.php`, idempotente |
| Accès | HTTP sur `localhost:8081` | HTTPS Let's Encrypt sur un sous-domaine |
| Clés d'hôte SSH | Non vérifiées | Vérifiées (`host_key_checking = True`) |

## Architecture

```mermaid
flowchart TB
    TF["Terraform sur le poste local"] -->|API AWS| AWS["Ressources AWS"]
    PC["Ansible sur le poste local"] -->|SSH 22| WEB
    CLIENT["Navigateur"] -->|HTTPS 443| WEB
    subgraph VPC["VPC 10.20.0.0/16"]
        subgraph PUBLIC["Sous-réseau public 10.20.1.0/24"]
            WEB["EC2 Ubuntu · Apache · PHP · PrestaShop"]
        end
        subgraph PRIVATE["Sous-réseaux privés 10.20.11.0/24 et 10.20.12.0/24"]
            DB[("RDS MySQL · Single-AZ")]
        end
        WEB -->|MySQL 3306| DB
    end
    AWS -.->|Provisionne| WEB
    AWS -.->|Provisionne| DB
    WEB -.->|Métriques| CW["CloudWatch"]
    DB -.->|Métriques| CW
```

- **Région :** une seule, par exemple `eu-west-3` (Paris).
- **Serveur web :** l'instance EC2 se trouve dans un sous-réseau public. Une adresse Elastic IP garde son nom DNS stable. Son volume EBS est chiffré et IMDSv2 est obligatoire.
- **Base de données :**
  - RDS se trouve dans un groupe de sous-réseaux privés répartis sur deux zones, sans route vers Internet, avec `publicly_accessible = false`.
  - Le mot de passe maître est géré par AWS Secrets Manager (`manage_master_user_password`). Terraform ne le lit ni ne l'affiche.

### Flux réseau autorisés

| Cible | Port | Source | Usage |
| --- | --- | --- | --- |
| `sg-web` | 22 | IP d'administration en `/32` | SSH et Ansible |
| `sg-web` | 80 | Internet | Défi ACME HTTP-01 et redirection HTTPS |
| `sg-web` | 443 | IP de démonstration en `/32`, puis public si souhaité | Boutique |
| `sg-db` | 3306 | Groupe `sg-web` uniquement | Connexion de PrestaShop à RDS |

## Structure du dépôt

```text
.
├── infra/                         # Terraform
│   ├── versions.tf  variables.tf  # Versions, région, domaine, tailles, CIDR autorisé
│   ├── network.tf   security.tf   # VPC, sous-réseaux, routes, groupes de sécurité
│   ├── ec2.tf       rds.tf        # Serveur web, Elastic IP, base et sauvegardes
│   ├── monitoring.tf outputs.tf   # Tableau de bord CloudWatch, inventaire Ansible
│   └── terraform.tfvars.example   # Valeurs d'exemple, sans identifiants
├── ansible/
│   ├── ansible.cfg  requirements.yml  site.yml
│   ├── inventory/
│   │   ├── aws.yml                # Généré par Terraform, ignoré par Git
│   │   └── group_vars/all/        # Variables communes + vault.yml chiffré (local)
│   └── roles/
│       ├── prestashop/            # Repris du laboratoire, adapté à AWS
│       ├── rds_bootstrap/         # Compte SQL applicatif créé depuis EC2
│       └── tls/                   # Certificat Let's Encrypt (Certbot webroot)
└── docs/
    ├── demo.md                    # Scénario de démonstration
    └── screenshots/               # Preuves, sans secrets
```

## Prérequis

- **Outils :** Git, AWS CLI v2, Terraform, Ansible, Python 3, OpenSSH, `curl` et `dig`.
- **Profil AWS :** un profil à droits limités. Les exemples supposent qu'il s'appelle `prestashop-lab`.
- **Clé SSH :** une clé dédiée au projet, chargée dans l'agent SSH.
- **Domaine :** un sous-domaine dont vous pouvez modifier les enregistrements DNS.
- **Budget :** une alerte [AWS Budgets](https://aws.amazon.com/aws-cost-management/aws-budgets/) configurée. Une alerte prévient, mais n'arrête aucune ressource.

```bash
export AWS_PROFILE=prestashop-lab
export AWS_REGION=eu-west-3
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
aws sts get-caller-identity
```

## Déploiement

> Les commandes ci-dessous décrivent la procédure prévue. Elles seront confirmées après le premier déploiement réel.

### 1. Infrastructure

```bash
cp infra/terraform.tfvars.example infra/terraform.tfvars   # puis renseigner les valeurs
terraform -chdir=infra fmt -recursive
terraform -chdir=infra init
terraform -chdir=infra validate
terraform -chdir=infra plan -out=demo.tfplan
```

Relisez le plan avant de l'appliquer : ressources payantes, règles entrantes, chiffrement et politique de suppression. **La commande suivante crée des ressources facturables.**

```bash
terraform -chdir=infra apply demo.tfplan
terraform -chdir=infra output -json ansible_inventory > ansible/inventory/aws.yml
ansible-inventory -i ansible/inventory/aws.yml --graph
```

Créez ensuite un enregistrement DNS de type A vers l'Elastic IP, puis vérifiez qu'il est bien propagé :

```bash
export SHOP_DOMAIN=shop.example.com
dig +short A "$SHOP_DOMAIN"
```

### 2. Configuration et installation

```bash
ansible-galaxy collection install -r ansible/requirements.yml
ansible-vault create ansible/inventory/group_vars/all/vault.yml
ansible -i ansible/inventory/aws.yml web_servers -m ansible.builtin.ping --ask-vault-pass
ansible-playbook -i ansible/inventory/aws.yml ansible/site.yml --ask-vault-pass
```

Le fichier Vault contient deux mots de passe distincts :

- `vault_prestashop_db_password`, pour le compte SQL applicatif ;
- `vault_prestashop_admin_password`, pour le back-office.

Le playbook enchaîne les étapes suivantes :

1. Préparation du serveur : Apache, PHP 8.3 et ses extensions, contrôles `php -m` et `apachectl configtest`.
2. Attente du port 3306 de RDS depuis EC2.
3. `rds_bootstrap` :
   - lecture du secret maître via Secrets Manager, depuis le contrôleur ;
   - création de `prestashop_user`, avec des droits limités à `prestashop_db` ;
   - connexion TLS vérifiée avec le certificat d'autorité RDS.
4. `tls` : certificat Let's Encrypt en mode webroot, VirtualHost HTTPS, redirection HTTP vers HTTPS.
5. Installation de PrestaShop, détaillée dans la section suivante.

### 3. Vérification

```bash
curl --silent --show-error --head "http://$SHOP_DOMAIN/"
curl --fail --silent --show-error --location --max-redirs 5 \
  --output /dev/null --write-out '%{http_code} %{url_effective}\n' "https://$SHOP_DOMAIN/"

# Reproductibilité : seconde exécution puis plan sans changement
ansible-playbook -i ansible/inventory/aws.yml ansible/site.yml --ask-vault-pass
terraform -chdir=infra plan -detailed-exitcode
```

| Contrôle | Critère de réussite |
| --- | --- |
| Terraform | `plan -detailed-exitcode` renvoie `0` |
| Ansible | `failed=0`, `unreachable=0`, `changed=0` au second passage |
| HTTPS | Redirection vers HTTPS et certificat reconnu sans `-k`, réponse `200` |
| Boutique | Produit modifié conservé après la relance, panier fonctionnel |
| Base | Accès public désactivé, port 3306 limité à `sg-web` |
| Supervision | Métriques CloudWatch EC2 et RDS alimentées |

## Installation de PrestaShop

- **Version :** PrestaShop **9.2.1**, compatible avec PHP 8.1 à 8.5.
- **Source :** depuis la version 9, les archives officielles ne sont plus publiées sur GitHub. Le rôle télécharge une archive à version fixe depuis le serveur de distribution de prestashop.com.
- **Empreinte :** PrestaShop ne publie aucune empreinte officielle. L'empreinte SHA-256 ci-dessous a été calculée lors du choix de la version, le 12/12/2026. Le rôle la vérifie à chaque téléchargement.

| Paramètre | Valeur |
| --- | --- |
| Archive | `prestashop_edition_classic_version_9.2.1-6.1.zip` |
| SHA-256 | `eb9d701e11baa5bf13f7afbd9179ef8653d6a99e50713cbf4ba85b73910c289b` |

L'archive est extraite hors de la racine publique, en deux temps, car elle contient elle-même `prestashop.zip`. L'installation passe ensuite par la CLI, avec `--db_create=0` et `--db_clear=0`.

Avant d'agir, le playbook contrôle à la fois la configuration locale et l'état de la base. Ainsi, une relance ne peut pas réinstaller la boutique par accident.

| Configuration locale | État de la base | Action |
| --- | --- | --- |
| Absente | Schéma vide | Installer une seule fois |
| Présente | Tables PrestaShop présentes | Conserver la boutique et exécuter les contrôles |
| Absente | Tables présentes | Arrêter : restaurer la configuration et les fichiers |
| Présente | Schéma vide ou inaccessible | Arrêter : diagnostiquer la connexion ou la restauration |

Après l'installation, le playbook :

- supprime le répertoire `install/` et les archives ;
- protège `app/config/parameters.php` ;
- limite les droits d'écriture aux répertoires qui en ont besoin.

L'installateur web n'est jamais accessible publiquement.

## Sécurité et secrets

- Aucun secret n'est versionné. L'état Terraform, les fichiers `*.tfvars`, l'inventaire généré, le fichier Vault et les clés sont exclus par le [.gitignore](.gitignore).
- Le compte maître RDS reste dans Secrets Manager. La boutique utilise un compte applicatif aux droits limités.
- Les tâches sensibles utilisent `no_log: true`. Les modèles qui contiennent des secrets n'affichent pas de différences.
- Les clés d'hôte SSH sont vérifiées. L'empreinte de l'instance est contrôlée via AWS avant son ajout à `known_hosts`.
- Les captures d'écran publiées ne montrent ni mot de passe, ni état Terraform, ni identifiant de compte.

## Nettoyage

Une sauvegarde RDS ne couvre que la base. Les médias, les modules et la configuration de la boutique se trouvent sur le volume EBS. Sauvegardez-les avant toute suppression si la boutique doit resservir.

```bash
aws sts get-caller-identity
terraform -chdir=infra plan -destroy -out=cleanup.tfplan
terraform -chdir=infra show cleanup.tfplan
# Action destructive, après relecture du plan :
terraform -chdir=infra apply cleanup.tfplan
```

Retirez l'enregistrement DNS avant de libérer l'adresse IP. Vérifiez ensuite dans la console AWS qu'il ne reste ni volume, ni instantané, ni secret, ni tableau de bord.

## Références

- [PrestaShop 9 : configuration requise](https://devdocs.prestashop-project.org/9/basics/installation/system-requirements/) · [installation en ligne de commande](https://devdocs.prestashop-project.org/9/basics/installation/advanced/install-from-cli/)
- [Amazon RDS dans un VPC](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_VPC.WorkingWithRDSInstanceinaVPC.html) · [RDS et Secrets Manager](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-secrets-manager.html) · [SSL/TLS avec RDS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.SSL.html)
- [Terraform : `aws_db_instance`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/db_instance) · [données sensibles](https://developer.hashicorp.com/terraform/language/manage-sensitive-data)
- [Ansible Vault](https://docs.ansible.com/projects/ansible/latest/vault_guide/vault.html) · [lookup Secrets Manager](https://docs.ansible.com/projects/ansible/latest/collections/amazon/aws/secretsmanager_secret_lookup.html)
- [Let's Encrypt : types de défis](https://letsencrypt.org/docs/challenge-types/)
